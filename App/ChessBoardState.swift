import ChessKit
import Foundation

struct ChessBoardMoveHighlight: Equatable {
  var start: Square
  var end: Square
}

struct ChessBoardState {
  var board: Board
  var selectedSquare: Square?
  var legalTargets: Set<Square>
  var lastMove: ChessBoardMoveHighlight?
  var checkedKingSquare: Square?
  var isFlipped: Bool

  var orderedSquares: [Square] {
    isFlipped ? Self.blackSquares : Self.whiteSquares
  }

  private static let blackSquares = Array(whiteSquares.reversed())
  private static let whiteSquares: [Square] = (1...8).reversed().flatMap { rank in
    (1...8).map { file in
      Square("\(Square.File(file).rawValue)\(rank)")
    }
  }

  func piece(at square: Square) -> Piece? {
    board.position.piece(at: square)
  }
}
