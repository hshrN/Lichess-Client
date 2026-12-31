import ChessKit
import XCTest
@testable import Lichess_Board

/// Adversarial orderings against the real model. `ClockStreamStub` stands in for Lichess and
/// holds every write until the test answers it, so nothing is ever sent anywhere.
@MainActor
final class BoardSafetyTests: XCTestCase {
  private var model: LichessClientModel!
  private let chat = "/api/board/game/g1/chat"
  private let move = "/api/board/game/g1/move/g1f3"

  override func setUp() async throws { URLProtocol.registerClass(ClockStreamStub.self) }

  override func tearDown() async throws {
    model?.accessToken = ""
    model?.returnHome()
    ClockStreamStub.drop(path: ClockLines.game)
    ClockStreamStub.drop(path: ClockLines.events)
    URLProtocol.unregisterClass(ClockStreamStub.self)
  }

  func testAQueuedCommandIsNotSentAfterSignOut() async throws {
    try await play()
    try await occupyTheQueue()
    model.resign()
    try await settle()
    let signOut = Task { await self.model.signOut() }
    try await wait { ClockStreamStub.openCount("/api/token") == 1 }
    ClockStreamStub.answer(path: chat, status: 200)
    try await settle()
    ClockStreamStub.answer(path: "/api/token", status: 204)
    await signOut.value
    XCTAssertEqual(ClockStreamStub.openCount("/api/board/game/g1/resign"), 0)
  }

  func testAQueuedMoveIsNotSentAfterLeavingTheGame() async throws {
    try await play()
    try await occupyTheQueue()
    submitMove()
    try await settle()
    model.returnHome()
    ClockStreamStub.answer(path: chat, status: 200)
    try await settle()
    XCTAssertEqual(ClockStreamStub.openCount(move), 0)
  }

  func testALateAcceptDoesNotBecomeANewOffer() async throws {
    try await play()
    try await occupyTheQueue()
    push(state(#","bdraw":true"#))
    try await settle()
    model.answerOffer(.draw, accept: true)
    try await settle()
    push(state(""))
    try await settle()
    ClockStreamStub.answer(path: chat, status: 200)
    try await settle()
    XCTAssertEqual(ClockStreamStub.openCount("/api/board/game/g1/draw/yes"), 0)
  }

  func testAMovePendingInOneGameDoesNotLockTheNext() async throws {
    try await play()
    submitMove()
    try await wait { ClockStreamStub.openCount(self.move) == 1 }
    model.returnHome()
    ClockStreamStub.setOpening([ClockLines.full(id: "g2")], path: "/api/board/game/stream/g2")
    ClockStreamStub.push(ClockLines.start(id: "g2"), path: ClockLines.events)
    try await wait { self.model.activeGame.id == "g2" && self.model.hasLoadedGameState }
    ClockStreamStub.answer(path: move, status: 200)
    try await settle()
    XCTAssertFalse(model.isSubmittingMove)
    XCTAssertEqual(model.activeGame.moves, ["e2e4", "e7e5"])
  }

  func testALateAcknowledgementDoesNotReplayAMoveTheServerTookBack() async throws {
    try await play()
    submitMove()
    try await wait { ClockStreamStub.openCount(self.move) == 1 }
    push(ClockLines.state("e2e4 e7e5 g1f3"))
    try await wait { self.model.activeGame.moves.count == 3 }
    push(ClockLines.state("e2e4 e7e5"))
    try await wait { self.model.activeGame.moves.count == 2 }
    ClockStreamStub.answer(path: move, status: 200)
    try await settle()
    XCTAssertEqual(model.activeGame.moves, ["e2e4", "e7e5"])
    XCTAssertTrue(model.activeGame.isMyTurn)
  }

  func testAnOlderStateCannotReviveAFinishedGame() async throws {
    try await play()
    ClockStreamStub.push(#"{"type":"gameFinish","game":{"gameId":"g1"}}"#, path: ClockLines.events)
    try await wait { self.model.activeGame.status == "finished" }
    push(ClockLines.state("e2e4 e7e5"))
    try await settle()
    XCTAssertTrue(GameState.isOver(model.activeGame.status))
  }

  func testReopeningTheSameGameDoesNotReviveAQueuedCommand() async throws {
    try await play()
    try await occupyTheQueue()
    submitMove()
    model.resign()
    try await settle()
    model.returnHome()
    ClockStreamStub.push(ClockLines.start(), path: ClockLines.events)
    try await wait { self.model.isInGame && self.model.hasLoadedGameState }
    XCTAssertEqual(model.activeGame.id, "g1")
    XCTAssertEqual(model.activeGame.moves, ["e2e4", "e7e5"], "Same game, same position")
    ClockStreamStub.answer(path: chat, status: 200)
    try await settle()
    XCTAssertEqual(ClockStreamStub.openCount(move), 0)
    XCTAssertEqual(ClockStreamStub.openCount("/api/board/game/g1/resign"), 0)
  }

  /// The event stream sends every ongoing game again each time it opens.
  func testAReplayedGameStartLeavesTheRunningGameAlone() async throws {
    try await play()
    submitMove()
    try await wait { ClockStreamStub.openCount(self.move) == 1 }
    ClockStreamStub.push(ClockLines.start(), path: ClockLines.events)
    try await settle()
    XCTAssertTrue(model.isSubmittingMove, "A second move must not become possible")
    XCTAssertEqual(ClockStreamStub.openCount(ClockLines.game), 1)
  }

  func testACorrespondenceGameCannotTakeOverALiveBoard() async throws {
    try await play()
    ClockStreamStub.push(
      ClockLines.start(id: "c9").replacingOccurrences(of: #""speed":"rapid""#, with: #""speed":"correspondence""#),
      path: ClockLines.events)
    try await settle()
    XCTAssertEqual(model.activeGame.id, "g1")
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

  /// A chat message Lichess has not answered yet, so later writes wait behind it.
  private func occupyTheQueue() async throws {
    model.draftMessage = "hello"
    model.sendChat()
    try await wait { ClockStreamStub.openCount(self.chat) == 1 }
  }

  private func submitMove() {
    model.selectBoardSquare(Square("g1"))
    model.selectBoardSquare(Square("f3"))
  }

  private func state(_ extra: String) -> String {
    String(ClockLines.state("e2e4 e7e5").dropLast()) + extra + "}"
  }

  private func push(_ line: String) { ClockStreamStub.push(line, path: ClockLines.game) }
  private func settle() async throws { try await Task.sleep(for: .milliseconds(200)) }

  private func wait(_ done: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async throws {
    for _ in 0..<120 where !done() { try await Task.sleep(for: .milliseconds(25)) }
    XCTAssertTrue(done(), "Timed out", file: file, line: line)
  }
}
