import ChessKit
import XCTest
@testable import Lichess_Board

@MainActor
final class BoardSquareSpeechTests: XCTestCase {
  func testOccupiedTargetKeepsBothItsPieceAndLegalStatus() {
    let game = ChessPreviewGameModel()
    game.selectBoardSquare(Square("e2"))
    game.selectBoardSquare(Square("e4"))
    game.selectBoardSquare(Square("d7"))
    game.selectBoardSquare(Square("d5"))
    game.selectBoardSquare(Square("e4"))
    let state = game.chessBoardState
    let square = Square("d5")
    XCTAssertEqual(BoardSquareSpeech.label(for: square, piece: state.piece(at: square)).lowercased(),
                   "d5, black pawn")
    XCTAssertEqual(BoardSquareSpeech.value(for: square, state: state),
                   "Legal destination, Last move to here")
    XCTAssertEqual(BoardSquareSpeech.value(for: Square("d7"), state: state), "Last move from here")
  }

  func testQuietEmptySquareHasNoStatusAndCheckCanCoexistWithLastMove() {
    var state = ChessPreviewGameModel().chessBoardState
    let empty = Square("e4")
    XCTAssertEqual(BoardSquareSpeech.label(for: empty, piece: state.piece(at: empty)), "e4, empty")
    XCTAssertEqual(BoardSquareSpeech.value(for: empty, state: state), "")
    state.checkedKingSquare = Square("e1")
    state.lastMove = ChessBoardMoveHighlight(start: Square("f1"), end: Square("e1"))
    XCTAssertEqual(BoardSquareSpeech.value(for: Square("e1"), state: state),
                   "In check, Last move to here")
  }
}
