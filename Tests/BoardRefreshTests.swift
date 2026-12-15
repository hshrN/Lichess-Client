import ChessKit
import Foundation
import XCTest
@testable import Lichess_Board

@MainActor
final class BoardRefreshTests: XCTestCase {
  private var session: URLSession!
  private var model: LichessClientModel!
  private var sounds = 0
  private let boardPath = "/api/board/game/stream/refreshGame"
  private let gameFinish = Data(#"{"type":"gameFinish","game":{"gameId":"refreshGame"}}"#.utf8)
  private let gameStart = Data(#"{"type":"gameStart","game":{"gameId":"refreshGame","color":"white","speed":"rapid","opponent":{"username":"Fixture"},"isMyTurn":true}}"#.utf8)

  override func setUp() async throws {
    try await super.setUp()
    RefreshWire.reset()
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [RefreshWire.self]
    config.urlCredentialStorage = nil
    config.httpCookieStorage = nil
    config.urlCache = nil
    session = URLSession(configuration: config)
    sounds = 0
    model = LichessClientModel(restoreSession: false, session: session, accountSession: .init(
      store: EmptyRefreshStore(), revoke: { _ in }
    )) { [weak self] _ in self?.sounds += 1 }
    model.accessToken = "offline-board-refresh"
  }

  override func tearDown() async throws {
    model.accessToken = ""
    model.returnHome()
    session.invalidateAndCancel()
    model = nil
    session = nil
    RefreshWire.reset()
    try await super.tearDown()
  }

  private func openGame() async throws -> RefreshWire {
    model.handleEventStreamLine(gameStart)
    let first = try await eventually("Initial board stream never opened") { RefreshWire.all(boardPath).first }
    first.openBoard(whiteMillis: 40000)
    _ = try await eventually("Initial snapshot never reached the board") { self.model.hasLoadedGameState ? true : nil }
    XCTAssertEqual(model.activeGame.moves, ["e2e4", "e7e5"])
    return first
  }

  func testExplicitRefreshReplacesTheLiveStreamWithoutResettingTheBoardOrMove() async throws {
    let first = try await openGame()
    let fen = model.board.position.fen

    model.selectBoardSquare(Square("g1"))
    model.selectBoardSquare(Square("f3"))
    let move = try XCTUnwrap(model.pendingMoveResponse)
    let movePath = "/api/board/game/refreshGame/move/g1f3"
    let post = try await eventually("Move was not handed off") { RefreshWire.all(movePath).first }

    model.refreshMockStream() // Same entry point as the toolbar.
    XCTAssertEqual(model.board.position.fen, fen)
    XCTAssertTrue(model.hasLoadedGameState)
    let replacement = try await eventually("Refresh never opened a second board stream") {
      RefreshWire.all(boardPath).dropFirst().first
    }
    _ = try await eventually("Account stream did not refresh") { RefreshWire.all("/api/stream/event").first }
    _ = try await eventually("Previous board stream was not stopped") { first.wasStopped ? true : nil }
    XCTAssertEqual([first, replacement].map { $0.request.httpMethod }, ["GET", "GET"])
    XCTAssertTrue(model.isSubmittingMove)
    XCTAssertFalse(move.isCancelled)
    XCTAssertEqual(model.board.position.fen, fen)

    // The replacement, not a duplicate gameStart, supplies a fresh clock.
    model.handleEventStreamLine(gameStart)
    replacement.openBoard(whiteMillis: 31000)
    _ = try await eventually("Replacement snapshot never reached the board") { self.model.activeGame.whiteTime == "00:31" ? true : nil }
    XCTAssertEqual(model.board.position.fen, fen)
    XCTAssertTrue(model.isSubmittingMove)
    XCTAssertFalse(move.isCancelled)
    XCTAssertEqual(sounds, 0)

    post.finishSuccessfully()
    let applied = expectation(description: "original move owner finished")
    Task { await move.value; applied.fulfill() }
    await fulfillment(of: [applied], timeout: 4)
    XCTAssertEqual(model.activeGame.moves, ["e2e4", "e7e5", "g1f3"])
    XCTAssertEqual(sounds, 1)
    XCTAssertEqual(RefreshWire.all(boardPath).count, 2)
    XCTAssertEqual(RefreshWire.all(movePath).count, 1)
  }

  func testRefreshAfterAccountFinishKeepsTheBoardStreamForTheFinalResult() async throws {
    let first = try await openGame()
    model.handleEventStreamLine(gameFinish)
    XCTAssertEqual(model.activeGame.status, "finished")

    model.refreshMockStream()
    _ = try await eventually("Account stream did not refresh") { RefreshWire.all("/api/stream/event").first }
    let live = try XCTUnwrap(first.wasStopped ? nil : first, "Refresh cancelled the final board update")
    live.sendLine(#"{"type":"gameState","moves":"e2e4 e7e5","wtime":29000,"btime":40000,"status":"resign"}"#)
    _ = try await eventually("Original board stream could not deliver the exact result") { self.model.activeGame.status == "resign" ? true : nil }
    XCTAssertEqual(RefreshWire.all(boardPath).count, 1)
  }

  func testAccountFinishBetweenRefreshAndReplacementStillReceivesTheExactResult() async throws {
    let first = try await openGame()
    model.refreshMockStream()
    // No await: the new reader has been scheduled but cannot enter on this actor yet.
    model.handleEventStreamLine(gameFinish)
    XCTAssertEqual(model.activeGame.status, "finished")
    let replacement = try await eventually("No final snapshot reader took over when gameFinish won the handoff") {
      RefreshWire.all(boardPath).dropFirst().first
    }
    _ = try await eventually("Prior stream was not retired") { first.wasStopped ? true : nil }
    replacement.openBoard(whiteMillis: 31000, status: "resign", followedBy: contradictoryMate)
    try await assertClosedWithFirstResult(replacement)
    XCTAssertEqual(model.activeGame.moves, ["e2e4", "e7e5"])
    XCTAssertEqual(RefreshWire.all(boardPath).count, 2)
  }

  func testFinishAfterReplacementGETBeforeFirstLineKeepsTheFirstExactResult() async throws {
    let old = try await openGame()
    model.refreshMockStream()
    let replacement = try await eventually("Replacement GET never opened") {
      RefreshWire.all(boardPath).dropFirst().first
    }
    _ = try await eventually("Previous reader not retired") { old.wasStopped ? true : nil }
    // Headers are in; the board has not received any bytes on this GET.
    replacement.openHTTP(status: 200)
    model.handleEventStreamLine(gameFinish)
    XCTAssertEqual(model.activeGame.status, "finished")
    replacement.sendBoard(whiteMillis: 31000, status: "resign", followedBy: contradictoryMate)
    try await assertClosedWithFirstResult(replacement)
  }

  func testExactFirstSnapshotBeforeAccountFinishAlsoEndsTheHandoff() async throws {
    _ = try await openGame()
    model.refreshMockStream()
    let replacement = try await eventually("Replacement GET never opened") {
      RefreshWire.all(boardPath).dropFirst().first
    }
    replacement.openHTTP(status: 200)
    // A full snapshot for another game must not complete this handoff.
    replacement.sendBoard(whiteMillis: 10000, status: "started", gameID: "otherGame")
    replacement.sendBoard(whiteMillis: 31000, status: "resign", followedBy: contradictoryMate)
    try await assertClosedWithFirstResult(replacement)
    model.handleEventStreamLine(gameFinish)
    XCTAssertEqual(model.activeGame.status, "resign")
  }

  func testUnrefreshedBoardCanStillReceiveLaterFinalClockUpdates() async throws {
    let original = try await openGame()
    try await assertOrdinaryFinalUpdates(on: original)
  }

  func testHealthyRefreshSnapshotRestoresOrdinaryFinalUpdates() async throws {
    _ = try await openGame()
    model.refreshMockStream()
    let replacement = try await eventually("Replacement GET never opened") {
      RefreshWire.all(boardPath).dropFirst().first
    }
    replacement.openBoard(whiteMillis: 31000)
    _ = try await eventually("Replacement did not receive its live full snapshot") {
      self.model.activeGame.whiteTime == "00:31" ? true : nil
    }
    try await assertOrdinaryFinalUpdates(on: replacement)
  }

  private func assertOrdinaryFinalUpdates(on reader: RefreshWire, file: StaticString = #filePath,
                                          line: UInt = #line) async throws {
    model.handleEventStreamLine(gameFinish)
    reader.sendLine(#"{"type":"gameState","moves":"e2e4 e7e5","wtime":28000,"btime":40000,"status":"resign"}"#)
    reader.sendLine(#"{"type":"gameState","moves":"e2e4 e7e5","wtime":23000,"btime":40000,"status":"resign"}"#)
    _ = try await eventually("Normal reader lost its later clock update", file: file, line: line) {
      self.model.activeGame.whiteTime == "00:23" ? true : nil
    }
    XCTAssertEqual(model.activeGame.status, "resign", file: file, line: line)
    XCTAssertFalse(reader.wasStopped, file: file, line: line)
  }

  private var contradictoryMate: String {
    #"{"type":"gameState","moves":"e2e4 e7e5","wtime":20000,"btime":40000,"status":"mate"}"#
  }

  private func assertClosedWithFirstResult(_ reader: RefreshWire, file: StaticString = #filePath,
                                           line: UInt = #line) async throws {
    // Wait for closure or for the contradictory line to be applied, not a
    // momentary observation of "resign" between two buffered lines.
    _ = try await eventually("Reader neither closed nor processed the buffered terminal", file: file, line: line) {
      reader.wasStopped || self.model.activeGame.status == "mate" ? true : nil
    }
    XCTAssertEqual(model.activeGame.status, "resign", file: file, line: line)
    XCTAssertEqual(model.activeGame.whiteTime, "00:31", file: file, line: line)
    XCTAssertTrue(reader.wasStopped, "Refresh kept reading after the exact result", file: file, line: line)
  }

  func testFailedFinalHandoffDoesNotStartTheNormalRetryLoop() async throws {
    _ = try await openGame()
    model.refreshMockStream()
    model.handleEventStreamLine(gameFinish)
    let final = try await eventually("No final handoff") { RefreshWire.all(boardPath).dropFirst().first }
    final.openHTTP(status: 503)
    final.sendLine("unavailable")
    _ = try await eventually("Failed final connection was not released") { final.wasStopped ? true : nil }
    // The active-game control below takes its first retry after this backoff.
    var backoff = ReconnectBackoff()
    try await Task.sleep(for: .seconds(backoff.nextDelay() + 0.3))
    XCTAssertEqual(RefreshWire.all(boardPath).count, 2)
    XCTAssertFalse(model.events.contains { $0.title == "Game stream reconnecting" })
    XCTAssertEqual(model.activeGame.status, "finished")
  }

  func testFinalHandoffIsCancelledBySignOut() async throws {
    _ = try await openGame()
    model.refreshMockStream()
    model.handleEventStreamLine(gameFinish)
    let final = try await eventually("No final handoff") { RefreshWire.all(boardPath).dropFirst().first }
    await model.signOut() // Fixture store and revoker only.
    _ = try await eventually("Signed-out final reader stayed open") { final.wasStopped ? true : nil }
    XCTAssertFalse(model.isInGame)
    XCTAssertTrue(model.accessToken.isEmpty)
  }

  func testSwitchingGamesInvalidatesTheQueuedFinalHandoff() async throws {
    let first = try await openGame()
    model.refreshMockStream()
    model.handleEventStreamLine(gameFinish)
    let next = Data(#"{"type":"gameStart","game":{"gameId":"otherGame","color":"white","speed":"rapid","opponent":{"username":"Other"},"isMyTurn":true}}"#.utf8)
    model.handleEventStreamLine(next)
    let other = try await eventually("New game stream did not open") { RefreshWire.all("/api/board/game/stream/otherGame").first }
    other.openBoard(whiteMillis: 27000, gameID: "otherGame")
    _ = try await eventually("New game did not receive its snapshot") { self.model.activeGame.whiteTime == "00:27" ? true : nil }
    _ = try await eventually("Original reader was not stopped") { first.wasStopped ? true : nil }
    XCTAssertEqual(model.activeGame.id, "otherGame")
    XCTAssertEqual(RefreshWire.all(boardPath).count, 1, "Obsolete final reader opened after the game switched")
  }

  func testActiveBoardStillReconnectsAutomaticallyAfterEndOfStream() async throws {
    let first = try await openGame()
    let fen = model.board.position.fen
    first.endStream()
    let retry = try await eventually("Active board did not reconnect after the stream ended") {
      RefreshWire.all(boardPath).dropFirst().first
    }
    retry.openBoard(whiteMillis: 30000)
    _ = try await eventually("Automatic retry did not process its snapshot") { self.model.activeGame.whiteTime == "00:30" ? true : nil }
    XCTAssertEqual(model.board.position.fen, fen)
    XCTAssertTrue(RefreshWire.all("/api/stream/event").isEmpty)
  }

  private func eventually<T>(_ message: String, file: StaticString = #filePath, line: UInt = #line,
                             _ read: () -> T?) async throws -> T {
    let clock = ContinuousClock()
    let deadline = clock.now + .seconds(4)
    while clock.now < deadline {
      if let result = read() { return result }
      try await Task.sleep(for: .milliseconds(5))
    }
    return try XCTUnwrap(read(), message, file: file, line: line)
  }
}

/// Intercepts every request. A board stream stays open after its first NDJSON line.
private final class RefreshWire: URLProtocol {
  private static let lock = NSLock()
  private static var held: [RefreshWire] = []
  private var stopped = false

  static func all(_ path: String) -> [RefreshWire] {
    lock.withLock { held.filter { $0.request.url?.path == path } }
  }
  static func reset() { lock.withLock { held.removeAll() } }
  var wasStopped: Bool { Self.lock.withLock { stopped } }
  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func startLoading() { Self.lock.withLock { Self.held.append(self) } }
  override func stopLoading() { Self.lock.withLock { stopped = true } }

  func openBoard(whiteMillis: Int, status: String = "started", gameID: String = "refreshGame", followedBy: String? = nil) {
    openHTTP(status: 200)
    sendBoard(whiteMillis: whiteMillis, status: status, gameID: gameID, followedBy: followedBy)
  }

  func sendBoard(whiteMillis: Int, status: String, gameID: String = "refreshGame", followedBy: String? = nil) {
    let line = #"{"type":"gameFull","id":"\#(gameID)","initialFen":"startpos","speed":"rapid","white":{"name":"White"},"black":{"name":"Black"},"state":{"moves":"e2e4 e7e5","wtime":\#(whiteMillis),"btime":40000,"status":"\#(status)"}}"#
    sendLine([line, followedBy].compactMap { $0 }.joined(separator: "\n"))
  }

  func openHTTP(status: Int) {
    let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1",
                                   headerFields: ["Content-Type": "application/x-ndjson"])!
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
  }

  func sendLine(_ line: String) {
    client?.urlProtocol(self, didLoad: Data((line + "\n").utf8))
  }

  func finishSuccessfully() {
    openHTTP(status: 200)
    endStream()
  }

  func endStream() { client?.urlProtocolDidFinishLoading(self) }
}

private struct EmptyRefreshStore: AuthTokenStoring {
  func loadSession() -> LichessAccountSession? { nil }
  func saveSession(accessToken: String, username: String) { }
  func clearSession() { }
}
