import ChessKit
import XCTest
@testable import Lichess_Board

final class LichessBoardReplayIntegrityTests: XCTestCase {
  func testMalformedOrOutOfTurnUciDoesNotChangePosition() {
    for uci in ["z2a4", "a2z4", "e2e4q", "e2e4xx", "e2é4", "e7e5"] {
      var board = Board()
      let before = board.position.fen
      XCTAssertNil(LichessBoardPositionBuilder.apply(uciMove: uci, to: &board), uci)
      XCTAssertEqual(board.position.fen, before, uci)
    }
  }

  func testRejectedPromotionLeavesPawnReadyForServerUnderpromotion() throws {
    let fen = "4k3/P7/8/8/8/8/8/4K3 w - - 0 1"
    for malformed in ["a7a8", "a7a8x", "a7a8queen"] {
      var board = Board(position: try XCTUnwrap(Position(fen: fen)))
      let before = board.position.fen
      XCTAssertNil(LichessBoardPositionBuilder.apply(uciMove: malformed, to: &board), malformed)
      XCTAssertEqual(board.position.fen, before, malformed)
      XCTAssertNotNil(LichessBoardPositionBuilder.apply(uciMove: "a7a8n", to: &board))
      XCTAssertEqual(board.position.piece(at: Square("a8"))?.kind, .knight)
    }
  }

  func testReplayStopsBeforeMalformedPlyAndFreshSnapshotRecovers() {
    let truncated = LichessBoardPositionBuilder.build(initialFEN: nil, movesString: "e2e4 e7e8 e7e5")
    XCTAssertEqual(truncated.moves, ["e2e4"])
    XCTAssertEqual(truncated.lastMove, "e2e4")
    XCTAssertEqual(truncated.lastAppliedMove?.end, Square("e4"))
    XCTAssertEqual(truncated.board.position.sideToMove, .black)
    XCTAssertEqual(truncated.board.position.piece(at: Square("e7"))?.kind, .pawn)
    XCTAssertNil(truncated.board.position.piece(at: Square("e5")))

    let recovered = LichessBoardPositionBuilder.build(initialFEN: nil, movesString: "e2e4 e7e5")
    XCTAssertEqual(recovered.moves, ["e2e4", "e7e5"])
    XCTAssertEqual(recovered.lastMove, "e7e5")
    XCTAssertEqual(recovered.board.position.piece(at: Square("e5"))?.color, .black)
  }
}
