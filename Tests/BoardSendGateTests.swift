import ChessKit
import XCTest
@testable import Lichess_Board

/// Differential check of the send gate: the real model and request queue are driven through
/// every command and disruption, and compared with `Allowed` in `formal/BoardClient.dfy`.
@MainActor
final class BoardSendGateTests: XCTestCase {
  private enum Command: CaseIterable {
    case move, resign, abort, offerDraw, acceptDraw, declineDraw, requestTakeback, acceptTakeback, declineTakeback
    case claimVictory, claimDraw, berserk, chat
  }
  private enum Disruption: CaseIterable {
    case none, signOut, leave, reopenSameGame, newGame, newPosition, finished, offerWithdrawn, streamDrop, opponentReturned
  }

  /// The table form of `Allowed(state, command)` in the Dafny specification.
  private func specAllows(_ command: Command, after disruption: Disruption) -> Bool {
    // Account and board generation must be unchanged for everything.
    if [.signOut, .leave, .reopenSameGame, .newGame, .streamDrop].contains(disruption) { return false }
    switch command {
    case .chat: return true
    case .resign: return disruption != .finished
    case .move, .abort, .offerDraw, .requestTakeback, .berserk:
      return [.none, .offerWithdrawn, .opponentReturned].contains(disruption)
    // Answering needs the offer still there; claiming needs the opponent still gone.
    case .acceptDraw, .declineDraw, .acceptTakeback, .declineTakeback:
      return disruption == .none || disruption == .opponentReturned
    case .claimVictory, .claimDraw: return disruption == .none || disruption == .offerWithdrawn
    }
  }

  private let blocker = "/api/board/game/g1/chat"
  private var model: LichessClientModel!

  override func setUp() async throws { URLProtocol.registerClass(ClockStreamStub.self) }
  override func tearDown() async throws {
    stop()
    URLProtocol.unregisterClass(ClockStreamStub.self)
  }

  func testEveryCommandAgainstEveryDisruption() async throws {
    var cases = 0
    for command in Command.allCases {
      for disruption in Disruption.allCases {
        try await check(command, disruption)
        cases += 1
        stop()
      }
    }
    XCTAssertEqual(cases, 130)
  }

  func testTheGateIsAskedAgainBeforeAReadIsRetried() async throws {
    ClockStreamStub.reset()
    let waits = Waits()
    let client = LichessAPIClient(sleeper: { await waits.add($0) })
    let request = LichessBoardAPI(accessToken: ClockStreamStub.token).accountPlayingRequest()
    let path = "/api/account/playing"
    var wanted = true
    let result = Task { try await client.data(for: request) { wanted } }
    try await wait { ClockStreamStub.openCount(path) == 1 }
    wanted = false
    ClockStreamStub.answer(path: path, status: 429)
    do {
      _ = try await result.value
      XCTFail("Expected the retry to be dropped")
    } catch LichessAPIError.superseded {}
    XCTAssertEqual(ClockStreamStub.openCount(path), 1)
    let recorded = await waits.all
    XCTAssertEqual(recorded, [60])
  }

  func testASecond429HoldsTheNextRequestForAnotherMinute() async throws {
    ClockStreamStub.reset()
    let waits = Waits()
    let client = LichessAPIClient(sleeper: { await waits.add($0) })
    let api = LichessBoardAPI(accessToken: ClockStreamStub.token)
    let first = Task { try await client.data(for: api.accountPlayingRequest()) }
    let resign = "/api/account/playing"
    for attempt in 1...2 {
      try await wait { ClockStreamStub.openCount(resign) == attempt }
      ClockStreamStub.answer(path: resign, status: 429)
      try await Task.sleep(for: .milliseconds(100))
    }
    _ = await first.result
    let second = Task { try await client.data(for: api.abortRequest(gameId: "g1")) }
    let abort = "/api/board/game/g1/abort"
    try await wait { ClockStreamStub.openCount(abort) == 1 }
    let recorded = await waits.all
    XCTAssertEqual(recorded, [60, 60])
    ClockStreamStub.answer(path: abort, status: 200)
    _ = try await second.value
  }

  func testCancellingDuringTheWaitDoesNotShortenIt() async throws {
    ClockStreamStub.reset()
    let client = LichessAPIClient(sleeper: { _ in try? await Task.sleep(for: .milliseconds(800)) })
    let api = LichessBoardAPI(accessToken: ClockStreamStub.token)
    let resign = "/api/account/playing", abort = "/api/board/game/g1/abort"
    let first = Task { try await client.data(for: api.accountPlayingRequest()) }
    try await wait { ClockStreamStub.openCount(resign) == 1 }
    ClockStreamStub.answer(path: resign, status: 429)
    try await Task.sleep(for: .milliseconds(100))
    await client.cancelAll()
    let second = Task { try await client.data(for: api.abortRequest(gameId: "g1")) }
    try await Task.sleep(for: .milliseconds(200))
    XCTAssertEqual(ClockStreamStub.openCount(abort), 0, "Sent inside the rate-limit wait")
    try await wait { ClockStreamStub.openCount(abort) == 1 }
    ClockStreamStub.answer(path: abort, status: 200)
    _ = try await second.value
    _ = await first.result
  }

  func testARateLimitedStreamWaitsAFullMinute() {
    XCTAssertEqual(StreamRetry.delay(backoff: 1, statusCode: 429), 60)
    XCTAssertEqual(StreamRetry.delay(backoff: 90, statusCode: 429), 90)
    XCTAssertEqual(StreamRetry.delay(backoff: 4, statusCode: 500), 4)
    XCTAssertEqual(StreamRetry.delay(backoff: 1, statusCode: nil), 1)
  }

  /// Method and path of each game command, as in the OpenAPI operation named beside it.
  func testGameCommandsMatchTheDocumentedOperations() {
    let api = LichessBoardAPI(accessToken: "t")
    let table: [(URLRequest, String, String)] = [
      (api.gameStreamRequest(gameId: "g"), "GET", "/api/board/game/stream/g"),  // boardGameStream
      (api.eventStreamRequest(), "GET", "/api/stream/event"),  // apiStreamEvent
      (api.moveRequest(gameId: "g", move: "e2e4"), "POST", "/api/board/game/g/move/e2e4"),  // boardGameMove
      (api.drawRequest(gameId: "g", accept: true), "POST", "/api/board/game/g/draw/yes"),  // boardGameDraw
      (api.drawRequest(gameId: "g", accept: false), "POST", "/api/board/game/g/draw/no"),
      (api.takebackRequest(gameId: "g", accept: true), "POST", "/api/board/game/g/takeback/yes"),  // boardGameTakeback
      (api.takebackRequest(gameId: "g", accept: false), "POST", "/api/board/game/g/takeback/no"),
      (api.resignRequest(gameId: "g"), "POST", "/api/board/game/g/resign"),  // boardGameResign
      (api.abortRequest(gameId: "g"), "POST", "/api/board/game/g/abort"),  // boardGameAbort
      (api.claimVictoryRequest(gameId: "g"), "POST", "/api/board/game/g/claim-victory"),  // boardGameClaimVictory
      (api.claimDrawRequest(gameId: "g"), "POST", "/api/board/game/g/claim-draw"),  // boardGameClaimDraw
      (api.berserkRequest(gameId: "g"), "POST", "/api/board/game/g/berserk"),  // boardGameBerserk
      (api.chatRequest(gameId: "g", room: .player, text: "a+b"), "POST", "/api/board/game/g/chat"),  // boardGameChatPost
    ]
    for (request, method, path) in table {
      XCTAssertEqual(request.httpMethod, method, path)
      XCTAssertEqual(request.url?.path, path)
      XCTAssertEqual(request.url?.host, "lichess.org")
      XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer t", path)
    }
    XCTAssertEqual(table[2].0.url?.query, "offeringDraw=false")
    XCTAssertEqual(table.last?.0.httpBody, Data("room=player&text=a%2Bb".utf8))
    XCTAssertEqual(
      Set(SeekPreset.defaults.map { "\($0.time ?? -1)+\($0.increment ?? -1)" }), ["10+5", "15+10", "25+10"])
  }

  // MARK: Helpers

  private func check(_ command: Command, _ disruption: Disruption) async throws {
    let label = "\(command) after \(disruption)"
    ClockStreamStub.reset([ClockLines.events: [ClockLines.start()], ClockLines.game: [ClockLines.full()]])
    model = LichessClientModel(restoreSession: false)
    model.accessToken = ClockStreamStub.token
    model.accountUsername = "maple_knight"
    model.refreshMockStream()
    try await wait { self.model.hasLoadedGameState }
    model.draftMessage = "first"
    model.sendChat()
    try await wait { ClockStreamStub.openCount(self.blocker) == 1 }

    let path: String
    switch command {
    case .move:
      path = "move/g1f3"
      model.selectBoardSquare(Square("g1"))
      model.selectBoardSquare(Square("f3"))
    case .resign:
      path = "resign"
      model.resign()
    case .offerDraw:
      path = "draw/yes"
      model.offerDraw()
    case .acceptDraw, .declineDraw:
      path = command == .acceptDraw ? "draw/yes" : "draw/no"
      push(state("e2e4 e7e5", #","bdraw":true"#))
      try await wait { self.model.incomingOffers == [.draw] }
      model.answerOffer(.draw, accept: command == .acceptDraw)
    case .abort:
      path = "abort"
      model.abort()
    case .requestTakeback:
      path = "takeback/yes"
      model.requestTakeback()
    case .acceptTakeback, .declineTakeback:
      path = command == .acceptTakeback ? "takeback/yes" : "takeback/no"
      push(state("e2e4 e7e5", #","btakeback":true"#))
      try await wait { self.model.incomingOffers == [.takeback] }
      model.answerOffer(.takeback, accept: command == .acceptTakeback)
    case .claimVictory, .claimDraw:
      path = command == .claimVictory ? "claim-victory" : "claim-draw"
      push(#"{"type":"opponentGone","gone":true,"claimWinInSeconds":0,"claimDrawInSeconds":0}"#)
      try await wait { self.model.canClaimVictory && self.model.canClaimDraw }
      command == .claimVictory ? model.claimVictory() : model.claimDraw()
    case .berserk:
      path = "berserk"
      model.berserk()
    case .chat:
      path = "chat"
      model.isSendingChat = false
      model.draftMessage = "second"
      model.sendChat()
    }
    try await Task.sleep(for: .milliseconds(60))

    var signOut: Task<Void, Never>?
    switch disruption {
    case .none: break
    case .signOut:
      signOut = Task { await self.model.signOut() }
      try await wait { ClockStreamStub.openCount("/api/token") == 1 }
    case .leave: model.returnHome()
    case .reopenSameGame:
      model.returnHome()
      ClockStreamStub.push(ClockLines.start(), path: ClockLines.events)
      try await wait { self.model.hasLoadedGameState }
    case .newGame:
      ClockStreamStub.setOpening([ClockLines.full(id: "g2")], path: "/api/board/game/stream/g2")
      model.returnHome()
      ClockStreamStub.push(ClockLines.start(id: "g2"), path: ClockLines.events)
      try await wait { self.model.activeGame.id == "g2" && self.model.hasLoadedGameState }
    case .newPosition:
      push(state("e2e4 e7e5 b1c3 b8c6", ""))
      try await wait { self.model.activeGame.moves.count == 4 }
    case .finished:
      push(ClockLines.state("e2e4 e7e5", status: "resign"))
      try await wait { self.model.activeGame.status == "resign" }
    case .offerWithdrawn: push(state("e2e4 e7e5", ""))
    case .opponentReturned: push(#"{"type":"opponentGone","gone":false}"#)
    case .streamDrop:
      ClockStreamStub.drop(path: ClockLines.game)
      try await wait { GameState.isReconnecting(self.model.events) }
    }
    try await Task.sleep(for: .milliseconds(60))

    let target = "/api/board/game/g1/\(path)"
    let before = ClockStreamStub.openCount(target)
    XCTAssertEqual(before, command == .chat ? 1 : 0, "\(label): sent while another request was in flight")
    ClockStreamStub.answer(path: blocker, status: 200)
    try await Task.sleep(for: .milliseconds(150))
    XCTAssertEqual(ClockStreamStub.openCount(target) - before, specAllows(command, after: disruption) ? 1 : 0, label)
    if let signOut {
      ClockStreamStub.answer(path: "/api/token", status: 204)
      await signOut.value
    }
  }

  private func stop() {
    model?.accessToken = ""
    model?.returnHome()
    ClockStreamStub.drop(path: ClockLines.game)
    ClockStreamStub.drop(path: ClockLines.events)
  }

  private func state(_ moves: String, _ extra: String) -> String {
    String(ClockLines.state(moves).dropLast()) + extra + "}"
  }

  private func push(_ line: String) { ClockStreamStub.push(line, path: ClockLines.game) }

  private func wait(_ done: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async throws {
    for _ in 0..<160 where !done() { try await Task.sleep(for: .milliseconds(25)) }
    XCTAssertTrue(done(), "Timed out", file: file, line: line)
  }
}

private actor Waits {
  var all: [TimeInterval] = []
  func add(_ value: TimeInterval) { all.append(value) }
}
