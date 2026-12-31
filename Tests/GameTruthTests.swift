import ChessKit
import XCTest
@testable import Lichess_Board

/// What the app claims about a game must come from what Lichess sent. Every stream and write,
/// including the token revoke, is answered by `ClockStreamStub`; nothing reaches the network.
@MainActor
final class GameTruthTests: XCTestCase {
  private var model: LichessClientModel!

  override func setUp() async throws {
    URLProtocol.registerClass(ClockStreamStub.self)
  }

  override func tearDown() async throws {
    model?.accessToken = ""
    model?.returnHome()
    ClockStreamStub.drop(path: ClockLines.game)
    ClockStreamStub.drop(path: ClockLines.events)
    URLProtocol.unregisterClass(ClockStreamStub.self)
  }

  func testHeaderShowsTheIncrementInSeconds() async throws {
    try await play(ClockLines.full())
    XCTAssertEqual(model.activeGame.speed, "Rapid 10+5")
  }

  func testAGameAgainstTheAILoads() async throws {
    try await play(ClockLines.full(blackPlayer: #"{"aiLevel":3}"#))
    XCTAssertEqual(model.activeGame.opponent, "Lichess AI level 3")
    XCTAssertEqual(model.activeGame.moves, ["e2e4", "e7e5"])
  }

  func testAnAnonymousOpponentLoads() async throws {
    try await play(ClockLines.full(blackPlayer: "{}"))
    XCTAssertEqual(model.activeGame.opponent, "Anonymous")
  }

  func testTheFinishEventKeepsTheReasonTheGameEnded() async throws {
    try await play(ClockLines.full())
    ClockStreamStub.push(ClockLines.state("e2e4 e7e5", status: "resign"), path: ClockLines.game)
    try await wait { self.model.activeGame.status == "resign" }
    ClockStreamStub.push(#"{"type":"gameFinish","game":{"gameId":"g1"}}"#, path: ClockLines.events)
    try await wait { self.model.events.contains { $0.title == "Game finished" } }
    XCTAssertEqual(model.activeGame.status, "resign")
  }

  func testSigningOutLeavesTheGameAtOnceWithoutTouchingIt() async throws {
    try await play(ClockLines.full())
    let signOut = Task { await self.model.signOut() }
    try await wait { ClockStreamStub.openCount("/api/token") == 1 }
    // Before the revoke has even been answered.
    XCTAssertFalse(model.isInGame)
    XCTAssertFalse(model.isConfigured)
    ClockStreamStub.answer(path: "/api/token", status: 204)
    await signOut.value
    XCTAssertFalse(model.isInGame)
    XCTAssertFalse(model.hasLoadedGameState)
    XCTAssertEqual(ClockStreamStub.openCount("/api/board/game/g1/resign"), 0)
    XCTAssertEqual(ClockStreamStub.openCount("/api/board/game/g1/abort"), 0)
  }

  func testClockNotationUsesMinutesAndSeconds() async throws {
    for (initial, increment, expected) in [(900_000, 10_000, "Rapid 15+10"), (1_500_000, 0, "Rapid 25+0"), (90_000, 20_000, "Rapid 1.5+20")] {
      try await play(
        ClockLines.full(control: #""speed":"rapid","clock":{"initial":\#(initial),"increment":\#(increment)}"#))
      XCTAssertEqual(model.activeGame.speed, expected)
      tearDownStreams()
    }
  }

  func testRatingsAreOnlyEverTheOnesLichessSent() async throws {
    try await play(ClockLines.full(blackPlayer: #"{"name":"kestrel"}"#))
    XCTAssertEqual(model.activeGame.opponent, "kestrel")
    XCTAssertNil(model.activeGame.opponentRating, "Not the 1650 from gameStart, and not a default")
    tearDownStreams()
    try await play(ClockLines.full(blackPlayer: #"{"name":"kestrel","rating":1702}"#))
    XCTAssertEqual(model.activeGame.opponentRating, 1702)
  }

  func testTheWinnerComesFromLichess() async throws {
    try await play(ClockLines.full())
    XCTAssertNil(model.winner)
    try await send(state(#""winner":"black""#, status: "outoftime"))
    try await wait { self.model.winner == .black }
    XCTAssertEqual(result().title, "kestrel won")
    XCTAssertEqual(result().detail, "You ran out of time")
    try await send(state(#""winner":"purple""#, status: "resign"))
    try await wait { self.model.winner == nil }
    XCTAssertEqual(result().title, "Game over")
  }

  func testResultWordingNeverGuessesAWinner() {
    func result(_ status: String, _ winner: Piece.Color?) -> [String] {
      let value = GameState.result(
        status: status, winner: winner, boardState: .active, myColor: .white, opponent: "kestrel")
      return [value.title, value.detail]
    }
    XCTAssertEqual(result("resign", .white), ["You won", "kestrel resigned"])
    XCTAssertEqual(result("resign", .black), ["kestrel won", "You resigned"])
    XCTAssertEqual(result("timeout", .white), ["You won", "kestrel left the game"])
    XCTAssertEqual(result("outoftime", nil), ["Game over", "Time ran out"])
    XCTAssertEqual(result("noStart", .black), ["kestrel won", "You never made a move"])
    XCTAssertEqual(result("mate", nil), ["Game over", "Checkmate"])
    XCTAssertEqual(result("insufficientMaterialClaim", nil), ["Draw", "Insufficient material"])
    XCTAssertEqual(result("aborted", nil), ["Game aborted", "No result"])
    XCTAssertEqual(result("somethingNew", nil), ["Game over", "Finished on Lichess"])
  }

  func testOffersFollowTheLatestStateForEachSide() async throws {
    try await play(ClockLines.full(), color: "black")
    XCTAssertEqual(model.incomingOffers, [])
    try await send(state(#""wdraw":true,"btakeback":true"#))
    try await wait { !self.model.incomingOffers.isEmpty }
    XCTAssertEqual(model.incomingOffers, [.draw])
    XCTAssertEqual(model.outgoingOffers, [.takeback])
    try await send(state(""))
    try await wait { self.model.incomingOffers.isEmpty }
    XCTAssertEqual(model.outgoingOffers, [])
    try await send(state(#""wtakeback":true"#, status: "aborted"))
    try await wait { self.model.activeGame.status == "aborted" }
    XCTAssertEqual(model.incomingOffers, [], "Nothing to answer in a finished game")
    XCTAssertEqual(writes, 0)
  }

  func testAnOfferIsOnlyAnsweredWhenAskedTo() async throws {
    try await play(ClockLines.full())
    model.answerOffer(.draw, accept: true)
    XCTAssertFalse(model.isSubmittingGameAction, "With nothing pending, yes would be a new offer")

    let cases: [(String, LichessClientModel.GameOffer.Kind, Bool, String)] = [
      (#""bdraw":true"#, .draw, false, "draw/no"), (#""bdraw":true"#, .draw, true, "draw/yes"),
      (#""btakeback":true"#, .takeback, false, "takeback/no"), (#""btakeback":true"#, .takeback, true, "takeback/yes"),
    ]
    for (flag, kind, accept, suffix) in cases {
      try await send(state(flag))
      try await wait { self.model.incomingOffers == [kind] }
      let path = "/api/board/game/g1/\(suffix)"
      XCTAssertEqual(ClockStreamStub.openCount(path), 0)
      model.answerOffer(kind, accept: accept)
      model.answerOffer(kind, accept: accept)
      try await wait { ClockStreamStub.openCount(path) == 1 }
      XCTAssertEqual(model.incomingOffers, [kind], "Stays until Lichess replies")
      ClockStreamStub.answer(path: path, status: 200)
      try await wait { !self.model.isSubmittingGameAction && self.model.incomingOffers.isEmpty }
      XCTAssertEqual(ClockStreamStub.openCount(path), 1)
      XCTAssertEqual(model.activeGame.moves, ["e2e4", "e7e5"], "No move was made")
      XCTAssertEqual(model.activeGame.status, "started", "The result waits for Lichess")
    }
  }

  func testARefusedAnswerKeepsTheOffer() async throws {
    try await play(ClockLines.full())
    try await send(state(#""bdraw":true"#))
    try await wait { self.model.incomingOffers == [.draw] }
    model.answerOffer(.draw, accept: false)
    let path = "/api/board/game/g1/draw/no"
    try await wait { ClockStreamStub.openCount(path) == 1 }
    ClockStreamStub.answer(path: path, status: 400)
    try await wait { !self.model.isSubmittingGameAction }
    XCTAssertEqual(model.incomingOffers, [.draw])
  }

  func testADroppedStreamWithdrawsTheOffer() async throws {
    try await play(ClockLines.full())
    try await send(state(#""bdraw":true"#))
    try await wait { self.model.incomingOffers == [.draw] }
    ClockStreamStub.drop(path: ClockLines.game)
    try await wait { self.model.incomingOffers.isEmpty }
    model.answerOffer(.draw, accept: true)
    XCTAssertFalse(model.isSubmittingGameAction)
  }

  func testRepliesArrivingAfterSignOutChangeNothing() async throws {
    try await play(ClockLines.full())
    model.draftMessage = "good luck"
    model.sendChat()
    let chat = "/api/board/game/g1/chat"
    try await wait { ClockStreamStub.openCount(chat) == 1 }
    let signOut = Task { await self.model.signOut() }
    try await wait { ClockStreamStub.openCount("/api/token") == 1 }
    XCTAssertEqual(model.activeGame.id, LichessGame.sample.id)
    XCTAssertEqual(model.challenges.count, 0)
    ClockStreamStub.answer(path: chat, status: 400)
    ClockStreamStub.answer(path: "/api/token", status: 500)
    await signOut.value
    try await Task.sleep(for: .milliseconds(1_500))
    XCTAssertEqual(model.draftMessage, "", "The old account's message does not come back")
    XCTAssertEqual(model.events.map(\.title), ["Signed out"])
    XCTAssertNotNil(model.authError, "A failed revoke is still reported")
    XCTAssertFalse(model.isInGame)
    XCTAssertEqual(ClockStreamStub.openCount(ClockLines.game), 1, "No reconnect")
    XCTAssertEqual(ClockStreamStub.openCount(ClockLines.events), 1, "No reconnect")
  }

  func testSigningOutWhileSearchingEndsTheSearch() async throws {
    try await play(ClockLines.full())
    model.returnHome()
    await model.seek(SeekPreset.defaults[0])
    try await wait { ClockStreamStub.openCount("/api/board/seek") == 1 }
    let signOut = Task { await self.model.signOut() }
    try await wait { ClockStreamStub.openCount("/api/token") == 1 }
    ClockStreamStub.answer(path: "/api/token", status: 204)
    await signOut.value
    try await Task.sleep(for: .milliseconds(500))
    XCTAssertFalse(model.isSearching)
    XCTAssertEqual(model.events.map(\.title), ["Signed out"])
    XCTAssertNil(model.authError)
  }

  // MARK: Helpers

  private var writes: Int {
    ["draw/yes", "draw/no", "takeback/yes", "takeback/no"]
      .reduce(0) { $0 + ClockStreamStub.openCount("/api/board/game/g1/\($1)") }
  }

  private func state(_ extra: String, status: String = "started") -> String {
    let line = ClockLines.state("e2e4 e7e5", status: status)
    return extra.isEmpty ? line : String(line.dropLast()) + "," + extra + "}"
  }

  private func send(_ line: String) async throws {
    ClockStreamStub.push(line, path: ClockLines.game)
  }

  private func result() -> (title: String, detail: String) {
    GameState.result(
      status: model.activeGame.status, winner: model.winner, boardState: model.board.state,
      myColor: .white, opponent: model.activeGame.opponent)
  }

  private func tearDownStreams() {
    model.accessToken = ""
    model.returnHome()
    ClockStreamStub.drop(path: ClockLines.game)
    ClockStreamStub.drop(path: ClockLines.events)
  }

  private func play(_ full: String, color: String = "white") async throws {
    ClockStreamStub.reset([
      ClockLines.events: [ClockLines.start(color: color)], ClockLines.game: [full],
    ])
    model = LichessClientModel(restoreSession: false)
    model.accessToken = ClockStreamStub.token
    model.accountUsername = "maple_knight"
    model.refreshMockStream()
    try await wait { self.model.hasLoadedGameState }
  }

  private func wait(_ done: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async throws {
    for _ in 0..<120 where !done() { try await Task.sleep(for: .milliseconds(25)) }
    XCTAssertTrue(done(), "Timed out", file: file, line: line)
  }
}
