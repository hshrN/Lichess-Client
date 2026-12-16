import ChessKit

struct OfflineDrawClaims: Equatable {
  var threefold = false
  var fiftyMove = false
}

enum OfflineStudyRules {
  static func claimableDraws(in tree: StudyTree<OfflineStudy.Snapshot>) -> OfflineDrawClaims {
    let current = tree.current.position
    guard current.terminalResult == nil else { return OfflineDrawClaims() }
    let clock = max(0, current.position.clock.halfmoves)
    let scope = min(clock, StudyTreeArchive.maximumDepth) + 1
    guard scope >= 9, tree.current.ply >= 8 else {
      return OfflineDrawClaims(fiftyMove: clock >= 100)
    }
    let key = repetitionKey(for: current.position)
    var repetitions = 0
    for id in tree.path(limit: scope) {
      if let position = tree.node(at: id)?.position.position, repetitionKey(for: position) == key {
        repetitions += 1
        if repetitions == 3 { break }
      }
    }
    return OfflineDrawClaims(threefold: repetitions >= 3, fiftyMove: clock >= 100)
  }

  static func repetitionKey(for position: Position) -> String {
    let fields = position.fen.split(separator: " ")
    guard fields.count >= 4 else { return position.fen }
    let base = fields.prefix(3).joined(separator: " ")
    guard fields[3] != "-" else { return base + " -" }
    let square = Square(String(fields[3]))
    guard position.piece(at: square) == nil else { return base + " -" }
    let board = Board(position: position)
    let available = position.pieces.contains { piece in
      guard piece.kind == .pawn, piece.color == position.sideToMove else { return false }
      return piece.square.file != square.file && board.legalMoves(forPieceAt: piece.square).contains(square)
    }
    return base + (available ? " \(square.notation)" : " -")
  }
}
