import ChessKit
import Foundation

struct LichessBoardPositionResult {
  var board: Board
  var moves: [String]
  var lastMove: String
  var lastAppliedMove: Move?
}

struct LichessReplayCache {
  private var snapshot: (gameID: String, fen: String?, result: LichessBoardPositionResult)?

  mutating func resolve(gameID: String, initialFEN: String?, movesString: String) -> LichessBoardPositionResult {
    let tokens = movesString.split(separator: " ")
    let result: LichessBoardPositionResult
    if let snapshot, snapshot.gameID == gameID, snapshot.fen == initialFEN,
       tokens.count >= snapshot.result.moves.count,
       zip(tokens, snapshot.result.moves).allSatisfy({ $0.0 == $0.1[...] }) {
      let suffix = tokens.dropFirst(snapshot.result.moves.count)
      if suffix.isEmpty { return snapshot.result }
      result = LichessBoardPositionBuilder.replay(suffix, from: snapshot.result)
    } else {
      result = LichessBoardPositionBuilder.start(initialFEN: initialFEN, tokens: tokens)
    }
    snapshot = (gameID, initialFEN, result)
    return result
  }
}

enum LichessBoardPositionBuilder {
  static func build(initialFEN: String?, movesString: String) -> LichessBoardPositionResult {
    start(initialFEN: initialFEN, tokens: movesString.split(separator: " "))
  }

  fileprivate static func start(initialFEN: String?, tokens: [Substring]) -> LichessBoardPositionResult {
    let startingPosition: Position
    if let initialFEN, initialFEN != "startpos", let position = Position(fen: initialFEN) {
      startingPosition = position
    } else {
      startingPosition = .standard
    }

    let initial = LichessBoardPositionResult(
      board: Board(position: startingPosition), moves: [], lastMove: "", lastAppliedMove: nil
    )
    return replay(tokens[...], from: initial)
  }

  fileprivate static func replay(_ tokens: ArraySlice<Substring>, from initial: LichessBoardPositionResult) -> LichessBoardPositionResult {
    var result = initial
    for token in tokens {
      let uci = String(token)
      guard let move = apply(uciMove: uci, to: &result.board) else { break }
      result.moves.append(uci)
      result.lastAppliedMove = move
      result.lastMove = uci
    }
    return result
  }

  static func apply(uciMove: String, to board: inout Board) -> Move? {
    let chars = Array(uciMove)
    guard chars.count == 4 || chars.count == 5 else { return nil }
    // ChessKit's Square(String) supplies defaults for malformed coordinates.
    guard "abcdefgh".contains(chars[0]), "12345678".contains(chars[1]),
          "abcdefgh".contains(chars[2]), "12345678".contains(chars[3]) else { return nil }

    let start = Square(String(chars[0...1]))
    let end = Square(String(chars[2...3]))
    guard let piece = board.position.piece(at: start),
          piece.color == board.position.sideToMove else { return nil }

    // Validate the suffix before mutating the board, including the required
    // suffix on a pawn's final rank. Never invent a promotion for the server.
    let promotionRank = piece.color == .white ? 8 : 1
    let isPromotion = piece.kind == .pawn && end.rank.value == promotionRank
    let promotionKind: Piece.Kind?
    if isPromotion {
      guard chars.count == 5 else { return nil }
      switch chars[4] {
      case "q": promotionKind = .queen
      case "r": promotionKind = .rook
      case "b": promotionKind = .bishop
      case "n": promotionKind = .knight
      default: return nil
      }
    } else {
      guard chars.count == 4 else { return nil }
      promotionKind = nil
    }

    guard let move = board.move(pieceAt: start, to: end) else { return nil }
    if let promotionKind {
      return board.completePromotion(of: move, to: promotionKind)
    }
    return move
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
