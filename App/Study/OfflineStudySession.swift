import ChessKit

struct OfflineStudySession {
  struct MoveRow: Identifiable, Equatable {
    let id: Int
    let ply: Int
    let san: String
    let number: Int
    let black: Bool

    var notation: String {
      black ? "\(number)… \(san)" : "\(number). \(san)"
    }
  }

  struct Promotion {
    let start: Square
    let end: Square
    let color: Piece.Color
  }

  private(set) var study = OfflineStudy()
  private(set) var selectedSquare: Square?
  private(set) var pendingPromotion: Promotion?

  var cursor: Int { study.tree.cursor }
  var ply: Int { study.tree.current.ply }
  var hasMoves: Bool { study.tree.count > 1 }
  var hasStudy: Bool { hasMoves || study.initialFEN != nil }
  var canBack: Bool { study.tree.current.parent != nil }
  var canForward: Bool { study.tree.current.preferred != nil }
  var isTerminal: Bool { study.tree.current.position.terminalResult != nil }
  var continuationChoices: [MoveRow] { study.tree.current.children.compactMap(row) }

  var line: [MoveRow] {
    var ids = study.tree.path()
    while let id = ids.last, let next = study.tree.node(at: id)?.preferred {
      ids.append(next)
    }
    return ids.compactMap(row)
  }

  var boardState: ChessBoardState {
    let board = Board(position: study.currentPosition)
    let current = study.tree.current
    let king = current.position.isInCheck ? board.position.pieces.first {
      $0.kind == .king && $0.color == board.position.sideToMove
    }?.square : nil
    let lastMove = current.move.map {
      ChessBoardMoveHighlight(start: Square(String($0.prefix(2))), end: Square(String($0.dropFirst(2).prefix(2))))
    }

    return ChessBoardState(
      board: board,
      selectedSquare: selectedSquare,
      legalTargets: selectedSquare.map { Set(board.legalMoves(forPieceAt: $0)) } ?? [],
      lastMove: lastMove,
      checkedKingSquare: king,
      isFlipped: study.tree.isFlipped
    )
  }

  mutating func replace(withFEN fen: String) throws {
    var replacement = try OfflineStudy(fen: fen)
    replacement.tree.isFlipped = study.tree.isFlipped
    study = replacement
    clearSelection()
  }

  mutating func replace(withPGN pgn: String) throws {
    var replacement = try OfflineStudy(pgn: pgn)
    if !replacement.hasPGNNavigation {
      replacement.tree.isFlipped = study.tree.isFlipped
      replacement.tree.rewind()
    }
    study = replacement
    clearSelection()
  }

  mutating func restore(_ savedStudy: OfflineStudy) {
    study = savedStudy
    clearSelection()
  }

  mutating func reset() {
    let flipped = study.tree.isFlipped
    study = OfflineStudy()
    study.tree.isFlipped = flipped
    clearSelection()
  }

  func exportSelectedLine() throws -> String {
    try study.exportSelectedLine()
  }

  mutating func select(_ square: Square) throws {
    guard pendingPromotion == nil, !isTerminal else { return }
    if selectedSquare == square {
      selectedSquare = nil
      return
    }

    let board = Board(position: study.currentPosition)
    if let selectedSquare, board.legalMoves(forPieceAt: selectedSquare).contains(square) {
      if LichessBoardPositionBuilder.requiresPromotion(from: selectedSquare, to: square, on: board) {
        pendingPromotion = Promotion(start: selectedSquare, end: square, color: board.position.sideToMove)
        return
      }
      try play(from: selectedSquare, to: square)
    } else if board.position.piece(at: square)?.color == board.position.sideToMove {
      selectedSquare = square
    } else {
      selectedSquare = nil
    }
  }

  mutating func choosePromotion(_ option: PromotionPieceOption) throws {
    guard let pendingPromotion else { return }
    let suffix: String
    switch option {
    case .queen: suffix = "q"
    case .rook: suffix = "r"
    case .bishop: suffix = "b"
    case .knight: suffix = "n"
    }
    try play(from: pendingPromotion.start, to: pendingPromotion.end, suffix: suffix)
  }

  mutating func cancelPromotion() {
    pendingPromotion = nil
  }

  mutating func back() {
    guard canBack else { return }
    study.tree.back()
    clearSelection()
  }

  mutating func forward() {
    guard canForward else { return }
    study.tree.forward()
    clearSelection()
  }

  mutating func visit(_ id: Int) {
    guard id != cursor, study.tree.node(at: id) != nil else { return }
    study.tree.visit(id)
    clearSelection()
  }

  mutating func flip() {
    study.tree.isFlipped.toggle()
  }

  private func row(_ id: Int) -> MoveRow? {
    guard let node = study.tree.node(at: id), let san = node.position.san, let parent = node.parent,
          let before = study.tree.node(at: parent)?.position.position else { return nil }
    return MoveRow(id: id, ply: node.ply, san: san, number: before.clock.fullmoves, black: before.sideToMove == .black)
  }

  private mutating func play(from: Square, to: Square, suffix: String = "") throws {
    try study.tree.play("\(from.notation)\(to.notation)\(suffix)")
    clearSelection()
  }

  private mutating func clearSelection() {
    selectedSquare = nil
    pendingPromotion = nil
  }
}
