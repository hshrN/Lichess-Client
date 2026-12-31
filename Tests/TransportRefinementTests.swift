import ChessKit
import XCTest
@testable import Lichess_Board

/// The handoff to the network, ordering across reconnects, request identification and honest
/// outcomes. Everything is answered by `ClockStreamStub`; nothing reaches the network.
@MainActor
final class TransportRefinementTests: XCTestCase {
  private var model: LichessClientModel!
  private let move = "/api/board/game/g1/move/g1f3"
  private let finish = #"{"type":"gameFinish","game":{"gameId":"g1"}}"#

  override func setUp() async throws { URLProtocol.registerClass(ClockStreamStub.self) }

  override func tearDown() async throws {
    model?.accessToken = ""
    model?.returnHome()
    ClockStreamStub.drop(path: ClockLines.game)
    ClockStreamStub.drop(path: ClockLines.events)
    URLProtocol.unregisterClass(ClockStreamStub.self)
  }

  func testAReconnectSnapshotCannotReviveAFinishedGame() async throws {
    try await play()
    ClockStreamStub.push(finish, path: ClockLines.events)
    try await wait { self.model.activeGame.status == "finished" }
    ClockStreamStub.push(ClockLines.full(), path: ClockLines.game)
    try await settle()
    XCTAssertTrue(GameState.isOver(model.activeGame.status))
  }

  func testAReplayedStartCannotReopenAFinishedGame() async throws {
    try await play()
    ClockStreamStub.push(finish, path: ClockLines.events)
    try await wait { self.model.activeGame.status == "finished" }
    ClockStreamStub.push(ClockLines.start(), path: ClockLines.events)
    try await settle()
    XCTAssertTrue(GameState.isOver(model.activeGame.status))
  }

  func testASecondLiveGameDoesNotTakeOverTheBoard() async throws {
    try await play()
    ClockStreamStub.push(ClockLines.start(id: "g2"), path: ClockLines.events)
    try await settle()
    XCTAssertEqual(model.activeGame.id, "g1")
  }

  func testStreamsMovesAndRevocationIdentifyTheApp() async throws {
    try await play()
    model.selectBoardSquare(Square("g1"))
    model.selectBoardSquare(Square("f3"))
    try await wait { ClockStreamStub.openCount(self.move) == 1 }
    ClockStreamStub.answer(path: move, status: 200)
    let signOut = Task { await self.model.signOut() }
    try await wait { ClockStreamStub.openCount("/api/token") == 1 }
    ClockStreamStub.answer(path: "/api/token", status: 204)
    await signOut.value
    for path in [ClockLines.events, ClockLines.game, move, "/api/token"] {
      let agent = ClockStreamStub.userAgents[path]?.first ?? ""
      XCTAssertTrue(agent.hasPrefix("LichessBoard/"), "\(path): '\(agent)'")
      XCTAssertFalse(agent.contains("maple_knight"), path)
    }
  }

  /// The documented body of `challengeCreate` is the challenge itself.
  func testADocumentedChallengeReplyIsRecognised() async throws {
    try await play()
    model.returnHome()
    let path = "/api/challenge/mary"
    let sending = Task {
      await self.model.challenge(LichessFollowedPlayer(id: "mary", username: "mary", rapidRating: 1600, online: true, url: ""))
    }
    try await wait { ClockStreamStub.openCount(path) == 1 }
    ClockStreamStub.answer(
      path: path, status: 200, body: #"{"id":"RkKmi9nN","url":"https://lichess.org/RkKmi9nN","status":"created"}"#)
    await sending.value
    XCTAssertEqual(model.pendingDirectChallengeID, "RkKmi9nN")
    XCTAssertFalse(model.events.contains { $0.title == "Challenge failed" })
  }

  func testARateLimitedWriteIsNotResent() async throws {
    ClockStreamStub.reset()
    let client = LichessAPIClient(sleeper: { _ in })
    let path = "/api/board/game/g1/resign"
    let request = LichessBoardAPI(accessToken: ClockStreamStub.token).resignRequest(gameId: "g1")
    let result = Task { try await client.data(for: request) }
    try await wait { ClockStreamStub.openCount(path) == 1 }
    ClockStreamStub.answer(path: path, status: 429)
    try await settle()
    XCTAssertEqual(ClockStreamStub.openCount(path), 1)
    ClockStreamStub.answer(path: path, status: 200)
    _ = await result.result
  }

  func testAStreamLimitDuringAReadsRetryWaitExtendsIt() async throws {
    ClockStreamStub.reset()
    let gate = Sleeper()
    let client = LichessAPIClient(sleeper: { await gate.sleep($0) })
    let path = "/api/account/playing"
    let result = Task {
      try await client.data(for: LichessBoardAPI(accessToken: ClockStreamStub.token).accountPlayingRequest())
    }
    try await wait { ClockStreamStub.openCount(path) == 1 }
    ClockStreamStub.answer(path: path, status: 429)
    try await waitAsync { await gate.count == 1 }
    client.noteRateLimited()
    await gate.release()
    try await settle()
    XCTAssertEqual(ClockStreamStub.openCount(path), 1, "A newer 429 needs its own full minute")
    await gate.release()
    try await wait { ClockStreamStub.openCount(path) == 2 }
    ClockStreamStub.answer(path: path, status: 200)
    _ = try await result.value
  }

  func testAStreamLimitDuringAQueuedWaitExtendsIt() async throws {
    ClockStreamStub.reset()
    let gate = Sleeper()
    let client = LichessAPIClient(sleeper: { await gate.sleep($0) })
    let path = "/api/board/game/g1/abort"
    client.noteRateLimited()
    let result = Task {
      try await client.data(for: LichessBoardAPI(accessToken: ClockStreamStub.token).abortRequest(gameId: "g1"))
    }
    try await waitAsync { await gate.count == 1 }
    client.noteRateLimited()
    await gate.release()
    try await settle()
    XCTAssertEqual(ClockStreamStub.openCount(path), 0)
    await gate.release()
    try await wait { ClockStreamStub.openCount(path) == 1 }
    ClockStreamStub.answer(path: path, status: 200)
    _ = try await result.value
  }

  func testALostMoveReplyIsNotCalledAFailure() async throws {
    try await play()
    model.selectBoardSquare(Square("g1"))
    model.selectBoardSquare(Square("f3"))
    try await wait { ClockStreamStub.openCount(self.move) == 1 }
    ClockStreamStub.drop(path: move)
    try await wait { self.model.events.contains { $0.title == "Move outcome unknown" } }
    try await wait { ClockStreamStub.openCount(ClockLines.game) == 2 }
    XCTAssertFalse(model.events.contains { $0.title == "Move failed" })
    XCTAssertEqual(ClockStreamStub.openCount(move), 1, "Never resent")
  }

  /// A main-actor change queued while the gate runs cannot land before the request is resumed.
  func testNothingRunsBetweenTheGateAndTheHandoff() async throws {
    ClockStreamStub.reset()
    let world = World()
    let client = LichessAPIClient(didSubmit: { _ in world.stillValidAtHandoff.append(world.valid) })
    let path = "/api/board/game/g1/abort"
    let result = Task {
      try await client.data(for: LichessBoardAPI(accessToken: ClockStreamStub.token).abortRequest(gameId: "g1")) {
        Task { @MainActor in world.valid = false }
        return world.valid
      }
    }
    try await wait { ClockStreamStub.openCount(path) == 1 }
    XCTAssertEqual(world.stillValidAtHandoff, [true])
    XCTAssertFalse(world.valid)
    ClockStreamStub.answer(path: path, status: 200)
    _ = try await result.value
  }

  func testCancellingDropsAQueuedRequestAndEndsAResumedOne() async throws {
    ClockStreamStub.reset()
    let client = LichessAPIClient()
    let api = LichessBoardAPI(accessToken: ClockStreamStub.token)
    let abort = "/api/board/game/g1/abort", resign = "/api/board/game/g1/resign"
    let first = Task { try await client.data(for: api.abortRequest(gameId: "g1")) }
    try await wait { ClockStreamStub.openCount(abort) == 1 }
    let second = Task { try await client.data(for: api.resignRequest(gameId: "g1")) }
    try await settle()
    await client.cancelAll()
    for task in [first, second] {
      do {
        _ = try await task.value
        XCTFail("Expected cancellation")
      } catch is CancellationError {}
    }
    try await settle()
    XCTAssertEqual(ClockStreamStub.openCount(resign), 0)
  }

  func testALostReplyToAResignIsNotCalledAFailure() async throws {
    try await play()
    let path = "/api/board/game/g1/resign"
    model.resign()
    try await wait { ClockStreamStub.openCount(path) == 1 }
    ClockStreamStub.drop(path: path)
    try await wait { self.model.events.contains { $0.title == "Resign outcome unknown" } }
    XCTAssertTrue(model.activeGame.status == "started", "No result is invented")
    try await wait { ClockStreamStub.openCount(ClockLines.game) == 2 }
    try await wait { !self.model.isAwaitingState }
    XCTAssertEqual(ClockStreamStub.openCount(path), 1)
  }

  func testAFinishedResultCanStillBeCorrected() async throws {
    try await play()
    ClockStreamStub.push(finish, path: ClockLines.events)
    try await wait { self.model.activeGame.status == "finished" }
    ClockStreamStub.push(ClockLines.state("e2e4 e7e5", status: "resign"), path: ClockLines.game)
    try await wait { self.model.activeGame.status == "resign" }
    ClockStreamStub.push(ClockLines.state("e2e4 e7e5"), path: ClockLines.game)
    try await settle()
    XCTAssertEqual(model.activeGame.status, "resign")
  }

  // MARK: Helpers

  private func play() async throws {
    ClockStreamStub.reset([ClockLines.events: [ClockLines.start()], ClockLines.game: [ClockLines.full()]])
    model = LichessClientModel(restoreSession: false)
    model.accessToken = ClockStreamStub.token
    model.accountUsername = "maple_knight"
    model.refreshMockStream()
    try await wait { self.model.hasLoadedGameState }
  }

  private func settle() async throws { try await Task.sleep(for: .milliseconds(200)) }

  private func wait(_ done: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async throws {
    for _ in 0..<120 where !done() { try await Task.sleep(for: .milliseconds(25)) }
    XCTAssertTrue(done(), "Timed out", file: file, line: line)
  }

  private func waitAsync(_ done: () async -> Bool, file: StaticString = #filePath, line: UInt = #line) async throws {
    for _ in 0..<120 { if await done() { return }; try await Task.sleep(for: .milliseconds(25)) }
    XCTFail("Timed out", file: file, line: line)
  }
}

@MainActor
private final class World {
  var valid = true
  var stillValidAtHandoff: [Bool] = []
}

/// A rate-limit wait that lasts until the test ends it.
private actor Sleeper {
  private(set) var count = 0
  private var waiting: [CheckedContinuation<Void, Never>] = []
  func sleep(_ seconds: TimeInterval) async {
    count += 1
    await withCheckedContinuation { waiting.append($0) }
  }
  func release() {
    if !waiting.isEmpty { waiting.removeFirst().resume() }
  }
}
