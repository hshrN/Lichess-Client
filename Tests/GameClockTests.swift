import ChessKit
import XCTest
@testable import Lichess_Board

/// The on-screen clock estimate, with time moved by hand and Lichess replaced by
/// `ClockStreamStub`. No test sleeps to make a clock run.
@MainActor
final class GameClockTests: XCTestCase {
  private final class Time { var now = ContinuousClock.now }
  private let time = Time()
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

  func testRunningSideCountsDownInWholeSecondsAndTheOtherWaits() async throws {
    try await play(ClockLines.full(white: 65_500, black: 42_000))
    XCTAssertEqual(reading(.white), ClockReading(seconds: 65, isRunning: true, isHeld: false))
    XCTAssertEqual(model.clockDelayUntilNextChange(for: .white), .milliseconds(510))
    XCTAssertNil(model.clockDelayUntilNextChange(for: .black))

    advance(.milliseconds(500))
    XCTAssertEqual(reading(.white).seconds, 65)
    advance(.milliseconds(1))
    XCTAssertEqual(reading(.white).seconds, 64)
    XCTAssertEqual(GameState.clockText(64), "1:04")
    advance(.seconds(5))
    XCTAssertEqual(reading(.white).seconds, 59)
    XCTAssertEqual(reading(.black), ClockReading(seconds: 42, isRunning: false, isHeld: false))

    // Only the screen's estimate moved; what Lichess said, and the board, did not.
    XCTAssertEqual(model.activeGame.whiteTime, "01:05")
    XCTAssertEqual(model.activeGame.blackTime, "00:42")
    XCTAssertEqual(model.activeGame.moves, ["e2e4", "e7e5"])
  }

  func testZeroIsClampedAndNoResultIsInvented() async throws {
    try await play(ClockLines.full(white: 1_500, black: 30_000))
    advance(.milliseconds(1_500))
    XCTAssertEqual(reading(.white).seconds, 0)
    advance(.seconds(600))
    XCTAssertEqual(reading(.white).seconds, 0)
    XCTAssertEqual(reading(.black).seconds, 30)
    XCTAssertNil(model.clockDelayUntilNextChange(for: .white), "Nothing left to redraw")
    XCTAssertEqual(model.activeGame.status, "started")
    XCTAssertFalse(GameState.isOver(model.activeGame.status))
    XCTAssertTrue(model.activeGame.isMyTurn)
  }

  func testClockStartsOnceBothSidesHaveMovedThenFollowsEachTurn() async throws {
    try await play(ClockLines.full(""))
    for moves in ["", "e2e4"] {
      if !moves.isEmpty { try await send(ClockLines.state(moves)) }
      advance(.seconds(20))
      XCTAssertEqual(reading(.white), ClockReading(seconds: 600, isRunning: false, isHeld: false), moves)
      XCTAssertEqual(reading(.black), ClockReading(seconds: 600, isRunning: false, isHeld: false), moves)
    }

    try await send(ClockLines.state("e2e4 e7e5"))
    advance(.seconds(10))
    XCTAssertEqual(reading(.white).seconds, 590)
    XCTAssertEqual(reading(.black).seconds, 600)

    // White moved and was given the increment; the server's numbers replace the estimate.
    try await send(ClockLines.state("e2e4 e7e5 g1f3", white: 594_200))
    XCTAssertEqual(reading(.white), ClockReading(seconds: 594, isRunning: false, isHeld: false))
    XCTAssertTrue(reading(.black).isRunning)
    advance(.seconds(7))
    XCTAssertEqual(reading(.white).seconds, 594)
    XCTAssertEqual(reading(.black).seconds, 593)
  }

  func testStartedStatusIsRequired() async throws {
    try await play(ClockLines.full(status: "created"))
    advance(.seconds(20))
    XCTAssertEqual(reading(.white), ClockReading(seconds: 600, isRunning: false, isHeld: false))
  }

  func testCustomStartingPositionCountsFromItsOwnFirstMove() async throws {
    try await play(
      ClockLines.full("e7e5 e2e4", fen: "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR b KQkq - 0 1"),
      color: "black")
    advance(.seconds(3))
    XCTAssertEqual(reading(.black).seconds, 597)
    XCTAssertEqual(reading(.white).seconds, 600)
  }

  func testAPositionThatCannotBeReplayedShowsTimesWithoutCounting() async throws {
    try await play(ClockLines.full("e2e4 e7e5 a1a8"))
    advance(.seconds(20))
    XCTAssertEqual(reading(.white), ClockReading(seconds: 600, isRunning: false, isHeld: false))
    XCTAssertFalse(reading(.black).isRunning)

    XCTAssertFalse(LichessBoardPositionBuilder.build(initialFEN: "nonsense", movesString: "").isComplete)
    XCTAssertTrue(LichessBoardPositionBuilder.build(initialFEN: nil, movesString: "e2e4").isComplete)
  }

  func testARepeatedStateReanchorsTheEstimate() async throws {
    try await play(ClockLines.full())
    advance(.seconds(30))
    XCTAssertEqual(reading(.white).seconds, 570)
    try await send(ClockLines.state("e2e4 e7e5"))
    XCTAssertEqual(reading(.white).seconds, 600)
    advance(.seconds(2))
    XCTAssertEqual(reading(.white).seconds, 598)
  }

  func testADroppedStreamFreezesUntilFreshStateArrives() async throws {
    try await play(ClockLines.full())
    advance(.seconds(10))
    ClockStreamStub.setOpening([ClockLines.full(white: 480_000, black: 510_000)], path: ClockLines.game)
    ClockStreamStub.drop(path: ClockLines.game)
    try await wait { self.reading(.white).isHeld }
    XCTAssertTrue(GameState.isReconnecting(model.events))
    XCTAssertEqual(reading(.white), ClockReading(seconds: 590, isRunning: false, isHeld: true))
    XCTAssertNil(model.clockDelayUntilNextChange(for: .white))
    advance(.seconds(100))
    XCTAssertEqual(reading(.white).seconds, 590)

    // The real loop reconnects after its one second back-off.
    try await wait { !self.reading(.white).isHeld }
    XCTAssertEqual(ClockStreamStub.openCount(ClockLines.game), 2)
    XCTAssertFalse(GameState.isReconnecting(model.events))
    XCTAssertEqual(reading(.white), ClockReading(seconds: 480, isRunning: true, isHeld: false))
    XCTAssertEqual(reading(.black).seconds, 510)
  }

  func testMissingOrImpossibleTimesAreUnknownNotZero() async throws {
    try await play(ClockLines.full(white: nil, black: nil))
    let unknown = ClockReading(seconds: nil, isRunning: false, isHeld: false)
    XCTAssertEqual(reading(.white), unknown, "The initial time is not a substitute")
    XCTAssertEqual(reading(.black), unknown)

    for (white, black) in [(-1, 600_000), (Int(Int32.max), 600_000), (600_000, nil as Int?)] {
      try await send(ClockLines.state("e2e4 e7e5", white: white, black: black))
      advance(.seconds(5))
      XCTAssertEqual(reading(.white).seconds, white == 600_000 ? 600 : nil)
      XCTAssertFalse(reading(.white).isRunning)
      XCTAssertFalse(reading(.black).isRunning)
    }
    try await send(ClockLines.state("e2e4 e7e5", white: 0))
    XCTAssertEqual(reading(.white).seconds, 0, "A real zero is shown")
  }

  func testCorrespondenceAndUntimedGamesNeverCountDown() async throws {
    try await play(
      ClockLines.full(
        white: 259_200_000, black: 86_400_000, control: #""speed":"correspondence","daysPerTurn":3"#))
    advance(.seconds(3_600))
    XCTAssertEqual(reading(.white), ClockReading(seconds: 259_200, isRunning: false, isHeld: false))
    XCTAssertEqual(GameState.clockText(259_200), "3 days")
    try await send(ClockLines.state("e2e4 e7e5 g1f3", white: 172_800_000, black: 86_400_000))
    XCTAssertFalse(reading(.black).isRunning)

    ClockStreamStub.push(
      ClockLines.full(white: Int(Int32.max), black: Int(Int32.max), control: #""speed":"correspondence""#),
      path: ClockLines.game)
    try await wait { self.reading(.white).seconds == nil }
    XCTAssertEqual(reading(.black), ClockReading(seconds: nil, isRunning: false, isHeld: false))
  }

  func testAFinishedGameShowsTheServersLastTimes() async throws {
    try await play(ClockLines.full())
    advance(.seconds(9))
    try await send(ClockLines.state("e2e4 e7e5", white: 588_000, status: "resign"))
    advance(.seconds(60))
    XCTAssertEqual(reading(.white), ClockReading(seconds: 588, isRunning: false, isHeld: false))
    XCTAssertEqual(reading(.black).seconds, 600)
  }

  func testTheFinishEventStopsTheEstimate() async throws {
    try await play(ClockLines.full())
    advance(.seconds(9))
    ClockStreamStub.push(#"{"type":"gameFinish","game":{"gameId":"g1"}}"#, path: ClockLines.events)
    try await wait { self.model.activeGame.status == "finished" }
    advance(.seconds(60))
    XCTAssertEqual(reading(.white), ClockReading(seconds: 591, isRunning: false, isHeld: true))
  }

  func testSwitchingOrLeavingAGameDropsItsClocks() async throws {
    try await play(ClockLines.full())
    ClockStreamStub.setOpening([], path: "/api/board/game/stream/g2")
    ClockStreamStub.push(ClockLines.start(id: "g2"), path: ClockLines.events)
    try await wait { self.model.otherGame?.gameId == "g2" }
    XCTAssertEqual(model.activeGame.id, "g1", "A live board is not taken over")
    model.openOtherGame()
    XCTAssertNil(model.clockReading(for: .white), "Nothing carries into the next game")

    try await wait { ClockStreamStub.openCount("/api/board/game/stream/g2") == 1 }
    ClockStreamStub.push(ClockLines.full(white: 300_000, id: "g2"), path: "/api/board/game/stream/g2")
    try await wait { self.model.clockReading(for: .white)?.seconds == 300 }
    model.returnHome()
    XCTAssertNil(model.clockReading(for: .white))
    model.openPreviewGame()
    XCTAssertNil(model.clockReading(for: .white), "The local preview has no server clock")
    XCTAssertNil(model.clockDelayUntilNextChange(for: .white))
  }

  func testSigningOutDropsTheClocks() async throws {
    try await play(ClockLines.full())
    model.accessToken = ""
    await model.signOut()
    XCTAssertNil(model.clockReading(for: .white))
  }

  func testAMoveBeingSentDoesNotSwitchClocksUntilLichessSays() async throws {
    try await play(ClockLines.full())
    let path = "/api/board/game/g1/move/g1f3"
    send(move: "g1", "f3")
    try await wait { ClockStreamStub.openCount(path) == 1 }
    XCTAssertTrue(model.isSubmittingMove)
    advance(.seconds(4))
    XCTAssertEqual(reading(.white), ClockReading(seconds: 596, isRunning: true, isHeld: false))

    ClockStreamStub.answer(path: path, status: 200)
    try await wait { !self.model.isSubmittingMove }
    XCTAssertEqual(model.activeGame.lastMove, "g1f3")
    XCTAssertTrue(reading(.white).isRunning, "Accepted, but no new state yet")
    XCTAssertFalse(reading(.black).isRunning)

    try await send(ClockLines.state("e2e4 e7e5 g1f3", white: 600_500))
    XCTAssertEqual(reading(.white), ClockReading(seconds: 600, isRunning: false, isHeld: false))
    XCTAssertTrue(reading(.black).isRunning)
  }

  func testARejectedMoveLeavesTheClockRunning() async throws {
    try await play(ClockLines.full())
    let path = "/api/board/game/g1/move/g1f3"
    send(move: "g1", "f3")
    try await wait { ClockStreamStub.openCount(path) == 1 }
    advance(.seconds(2))
    ClockStreamStub.answer(path: path, status: 400)
    try await wait { !self.model.isSubmittingMove }
    XCTAssertEqual(reading(.white), ClockReading(seconds: 598, isRunning: true, isHeld: false))
    XCTAssertEqual(model.activeGame.lastMove, "e7e5")
  }

  func testSpokenValueSaysWhenItIsAnEstimateOrStale() {
    let spoken = GameState.spokenClock(42)
    XCTAssertEqual(
      GameState.clockValue(seconds: 42, isRunning: true, isStale: false, isToMove: true, urgency: .low),
      "About \(spoken), estimated, running, low")
    XCTAssertEqual(
      GameState.clockValue(seconds: 42, isRunning: false, isStale: true, isToMove: false, urgency: .normal),
      "\(spoken) at the last update, stopped updating")
    XCTAssertEqual(
      GameState.clockValue(seconds: 42, isRunning: false, isStale: false, isToMove: true, urgency: .normal),
      "\(spoken) at the last update, not counting down")
    XCTAssertEqual(
      GameState.clockValue(seconds: 42, isRunning: false, isStale: false, isToMove: false, urgency: .normal),
      "\(spoken) at the last update, waiting")
    XCTAssertEqual(
      GameState.clockValue(seconds: nil, isRunning: false, isStale: false, isToMove: true, urgency: .normal),
      "Not available")
  }

  // MARK: Helpers

  /// Starts game `g1` through the event stream and waits for its `gameFull`.
  private func play(_ full: String, color: String = "white") async throws {
    ClockStreamStub.reset([
      ClockLines.events: [ClockLines.start(color: color)], ClockLines.game: [full],
    ])
    let time = time
    model = LichessClientModel(restoreSession: false, monotonicNow: { time.now })
    model.accessToken = ClockStreamStub.token
    model.accountUsername = "maple_knight"
    model.refreshMockStream()
    try await wait { self.model.hasLoadedGameState }
  }

  /// Delivers a game stream message at the current time and waits for it to be applied.
  private func send(_ line: String) async throws {
    advance(.milliseconds(1))
    ClockStreamStub.push(line, path: ClockLines.game)
    try await wait { self.model.clockSnapshot?.receivedAt == self.time.now }
  }

  private func send(move from: String, _ to: String) {
    model.selectBoardSquare(Square(from))
    model.selectBoardSquare(Square(to))
  }

  private func advance(_ duration: Duration) { time.now = time.now.advanced(by: duration) }

  private func reading(_ color: Piece.Color) -> ClockReading {
    model.clockReading(for: color) ?? ClockReading(seconds: -1, isRunning: false, isHeld: false)
  }

  private func wait(_ done: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async throws {
    for _ in 0..<200 where !done() { try await Task.sleep(for: .milliseconds(25)) }
    XCTAssertTrue(done(), "Timed out", file: file, line: line)
  }
}
