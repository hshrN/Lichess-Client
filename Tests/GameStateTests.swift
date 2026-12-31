import ChessKit
import XCTest
@testable import Lichess_Board

final class GameStateTests: XCTestCase {
  func testClocksComeOnlyFromTheModelsStrings() {
    XCTAssertEqual(GameState.seconds(in: "12:08"), 728)
    XCTAssertEqual(GameState.seconds(in: "75:00"), 4500)
    XCTAssertNil(GameState.seconds(in: ""))
    XCTAssertNil(GameState.seconds(in: "soon"))
    XCTAssertEqual(GameState.clockText(728), "12:08")
    XCTAssertEqual(GameState.clockText(9), "0:09")
    XCTAssertEqual(GameState.clockText(4500), "1:15:00")
    XCTAssertEqual(GameState.clockText(259_200), "3 days")
  }

  func testLowAndCriticalThresholds() {
    XCTAssertEqual(GameState.urgency(seconds: 61, speed: "Rapid 10+5"), .normal)
    XCTAssertEqual(GameState.urgency(seconds: 60, speed: "Rapid 10+5"), .low)
    XCTAssertEqual(GameState.urgency(seconds: 21, speed: "Rapid 10+5"), .low)
    XCTAssertEqual(GameState.urgency(seconds: 20, speed: "Rapid 10+5"), .critical)
    XCTAssertEqual(GameState.urgency(seconds: 5, speed: "Correspondence 3d"), .normal)
  }

  func testReconnectingLastsUntilTheFullStateReturns() {
    func events(_ titles: String...) -> [LichessEvent] {
      titles.map { LichessEvent(title: $0, detail: "", systemImage: "info") }
    }
    XCTAssertFalse(GameState.isReconnecting([]))
    XCTAssertTrue(GameState.isReconnecting(events("Presence update", "Game stream reconnecting", "Board ready")))
    XCTAssertFalse(GameState.isReconnecting(events("Board ready", "Game stream reconnecting")))
    XCTAssertFalse(GameState.isReconnecting(events("Game started", "Game stream reconnecting")))
  }

  func testOnlyFinishedStatusesEndTheGame() {
    XCTAssertFalse(GameState.isOver("started"))
    XCTAssertFalse(GameState.isOver("created"))
    for status in ["mate", "resign", "draw", "aborted", "finished"] {
      XCTAssertTrue(GameState.isOver(status), status)
    }
  }

  func testAWinnerIsNamedOnlyWhenThePositionShowsCheckmate() {
    let mated = LichessBoardPositionBuilder.build(initialFEN: nil, movesString: "f2f3 e7e5 g2g4 d8h4").board
    XCTAssertEqual(
      GameState.result(status: "mate", boardState: mated.state, myColor: .black, opponent: "kestrel").title, "You won")
    XCTAssertEqual(
      GameState.result(status: "mate", boardState: mated.state, myColor: .white, opponent: "kestrel").title,
      "kestrel won")
    for status in ["resign", "outoftime", "timeout"] {
      XCTAssertEqual(
        GameState.result(status: status, boardState: mated.state, myColor: .white, opponent: "kestrel").title,
        "Game over", status)
    }
  }

  func testMoveHistoryUsesNotationOnlyWhenItReproducesTheBoard() {
    let played = LichessBoardPositionBuilder.build(initialFEN: nil, movesString: "e2e4 e7e5 g1f3")
    let history = GameState.history(moves: played.moves, board: played.board)
    XCTAssertEqual(history.map(\.text), ["e4", "e5", "Nf3"])
    XCTAssertEqual(history.map(\.number), ["1.", nil, "2."])
    XCTAssertEqual(GameState.spokenMove("g1f3", board: played.board), "Knight to f3")

    let custom = LichessBoardPositionBuilder.build(
      initialFEN: "4k3/8/8/8/8/8/4P3/4K3 w - - 0 1", movesString: "e2e4")
    XCTAssertEqual(GameState.history(moves: custom.moves, board: custom.board).map(\.text), ["e2e4"])
  }

  func testDrawConfirmationSaysItCanAcceptAnOffer() {
    XCTAssertTrue(GameConfirmation.draw.message(opponent: "mary").contains("accepts it"))
    XCTAssertEqual(GameConfirmation.allCases.filter(\.isDestructive), [.resign, .abort])
  }
}
