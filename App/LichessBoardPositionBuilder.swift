import ChessKit
import Foundation

struct LichessBoardPositionResult {
  var board: Board
  var moves: [String]
  var lastMove: String
  var lastAppliedMove: Move?
  /// Every move was replayed from the starting position Lichess named.
  var isComplete: Bool
}

enum LichessBoardPositionBuilder {
  static func build(initialFEN: String?, movesString: String) -> LichessBoardPositionResult {
    let startingPosition: Position
    var isComplete = true
    if let initialFEN, initialFEN != "startpos", let position = Position(fen: initialFEN) {
      startingPosition = position
    } else {
      startingPosition = .standard
      isComplete = initialFEN == nil || initialFEN == "startpos"
    }

    var board = Board(position: startingPosition)
    let moves = movesString.split(separator: " ").map(String.init)
    var lastAppliedMove: Move?

    for move in moves {
      if let applied = apply(uciMove: move, to: &board) {
        lastAppliedMove = applied
      } else {
        isComplete = false
      }
    }

    return LichessBoardPositionResult(
      board: board,
      moves: moves,
      lastMove: moves.last ?? "",
      lastAppliedMove: lastAppliedMove,
      isComplete: isComplete
    )
  }

  static func apply(uciMove: String, to board: inout Board) -> Move? {
    guard uciMove.count >= 4 else { return nil }

    let start = String(uciMove.prefix(2))
    let end = String(uciMove.dropFirst(2).prefix(2))
    let move = board.move(pieceAt: Square(start), to: Square(end))

    guard
      uciMove.count == 5,
      let move,
      case .promotion = board.state
    else {
      return move
    }

    let promotionCode = uciMove.suffix(1)
    let kind: Piece.Kind
    switch promotionCode {
    case "q": kind = .queen
    case "r": kind = .rook
    case "b": kind = .bishop
    case "n": kind = .knight
    default: kind = .queen
    }
    return board.completePromotion(of: move, to: kind)
  }

  static func outgoingMoveUCI(from start: Square, to end: Square, on board: Board) -> String? {
    outgoingMoveUCI(from: start, to: end, on: board, promotion: .queen)
  }

  static func outgoingMoveUCI(from start: Square, to end: Square, on board: Board, promotion: Piece.Kind) -> String? {
    var board = board
    let base = "\(start.notation)\(end.notation)"

    guard let move = board.move(pieceAt: start, to: end) else {
      return nil
    }

    guard case .promotion = board.state else {
      return base
    }

    _ = board.completePromotion(of: move, to: promotion)
    return "\(base)\(promotionCode(for: promotion))"
  }

  static func requiresPromotion(from start: Square, to end: Square, on board: Board) -> Bool {
    var board = board
    guard board.move(pieceAt: start, to: end) != nil else {
      return false
    }
    if case .promotion = board.state {
      return true
    }
    return false
  }

  private static func promotionCode(for kind: Piece.Kind) -> String {
    switch kind {
    case .queen: "q"
    case .rook: "r"
    case .bishop: "b"
    case .knight: "n"
    default: "q"
    }
  }
}
