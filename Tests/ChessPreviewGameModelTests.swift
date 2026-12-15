import ChessKit
import XCTest
@testable import Lichess_Board

@MainActor
final class ChessPreviewGameModelTests: XCTestCase {
  func testPreviewGameAllowsMultipleLegalMoves() {
    let model = ChessPreviewGameModel()

    model.selectBoardSquare(Square("e2"))
    model.selectBoardSquare(Square("e4"))
    model.selectBoardSquare(Square("e7"))
    model.selectBoardSquare(Square("e5"))

    XCTAssertEqual(model.moves, ["e2e4", "e7e5"])
    XCTAssertEqual(model.board.position.sideToMove, .white)
    XCTAssertEqual(model.board.position.piece(at: Square("e4"))?.kind, .pawn)
    XCTAssertEqual(model.board.position.piece(at: Square("e5"))?.kind, .pawn)
    XCTAssertNil(model.selectedSquare)
  }

  func testPreviewGameWaitsForPromotionChoiceWhenAutoPromoteDisabled() {
    UserDefaults.standard.set(false, forKey: AppPreferences.autoPromoteToQueenKey)
    defer {
      UserDefaults.standard.removeObject(forKey: AppPreferences.autoPromoteToQueenKey)
    }

    let model = ChessPreviewGameModel()
    model.load(position: Position(fen: "4k3/P7/8/8/8/8/8/4K3 w - - 0 1")!)

    model.selectBoardSquare(Square("a7"))
    model.selectBoardSquare(Square("a8"))

    XCTAssertNotNil(model.pendingPromotion)
    XCTAssertEqual(model.moves, [])

    model.choosePromotion(.knight)

    XCTAssertNil(model.pendingPromotion)
    XCTAssertEqual(model.moves, ["a7a8n"])
    XCTAssertEqual(model.board.position.piece(at: Square("a8"))?.kind, .knight)
  }

  func testCancelPromotionRestoresOnlyThePendingMoveAndRetainsHistory() throws {
    let previous = UserDefaults.standard.object(forKey: AppPreferences.autoPromoteToQueenKey)
    UserDefaults.standard.set(false, forKey: AppPreferences.autoPromoteToQueenKey)
    defer { UserDefaults.standard.set(previous, forKey: AppPreferences.autoPromoteToQueenKey) }
    let model = ChessPreviewGameModel()
    model.load(position: try XCTUnwrap(Position(fen: "4k3/P7/8/8/8/8/8/4K3 w - - 0 1")))
    for square in ["e1", "d1", "e8", "d8"] { model.selectBoardSquare(Square(square)) }
    let originalFEN = model.board.position.fen
    let originalHighlight = try XCTUnwrap(model.lastMove)
    model.flipBoard()
    model.selectBoardSquare(Square("a7"))
    model.selectBoardSquare(Square("a8"))
    XCTAssertNotNil(model.pendingPromotion)
    model.selectBoardSquare(Square("d1"))
    model.cancelPromotion()
    XCTAssertEqual(model.moves, ["e1d1", "e8d8"])
    XCTAssertEqual(model.board.position.fen, originalFEN)
    XCTAssertEqual(model.lastMove, originalHighlight)
    XCTAssertEqual(model.selectedSquare, Square("a7"))
    XCTAssertTrue(model.isBoardFlipped)
    XCTAssertNil(model.pendingPromotion)

    model.selectBoardSquare(Square("a8"))
    model.choosePromotion(.knight)
    model.cancelPromotion()
    XCTAssertEqual(model.moves, ["e1d1", "e8d8", "a7a8n"])
    XCTAssertEqual(model.board.position.piece(at: Square("a8"))?.kind, .knight)
  }

  func testCancelWithoutPendingPromotionIsANoOp() {
    let model = ChessPreviewGameModel()
    model.selectBoardSquare(Square("e2"))
    model.selectBoardSquare(Square("e4"))
    model.cancelPromotion()
    XCTAssertEqual(model.moves, ["e2e4"])
    XCTAssertEqual(model.board.position.piece(at: Square("e4"))?.kind, .pawn)
  }
}
