import ChessKit

/// Spoken equivalents of the board's visible square, move, and check markings.
/// Consume the same model state as the drawn board; do not infer or rank moves.
enum BoardSquareSpeech {
  static func label(for square: Square, piece: Piece?) -> String {
    guard let piece else { return "\(square.notation), empty" }
    return "\(square.notation), \(piece.color.description) \(piece.kind.description)"
  }

  static func value(for square: Square, state: ChessBoardState) -> String {
    var values: [String] = []
    if state.checkedKingSquare == square { values.append("In check") }
    if state.legalTargets.contains(square) { values.append("Legal destination") }
    if state.lastMove?.start == square { values.append("Last move from here") }
    if state.lastMove?.end == square { values.append("Last move to here") }
    return values.joined(separator: ", ")
  }
}
