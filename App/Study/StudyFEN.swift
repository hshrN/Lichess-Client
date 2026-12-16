import ChessKit
import Foundation

enum StudyFEN {
  static let maximumBytes = 1024

  enum Failure: LocalizedError, Equatable {
    case malformed
    case kingCount
    case pawnOnBackRank
    case sideNotToMoveInCheck
    case castlingRights
    case enPassantRights
    case invalidClocks
    case tooManyPieces

    var errorDescription: String? {
      switch self {
      case .malformed: "Enter one complete FEN with eight ranks and six fields."
      case .kingCount: "A position needs exactly one white king and one black king."
      case .pawnOnBackRank: "Pawns cannot be on the first or eighth rank."
      case .sideNotToMoveInCheck: "The side that just moved cannot be in check. Check the position and whose turn it is."
      case .castlingRights: "Castling rights require the matching king and rook on their starting squares."
      case .enPassantRights: "The en passant square must be empty and match the last two-square pawn move."
      case .invalidClocks: "The halfmove clock must be zero or more, and the fullmove number must be at least one."
      case .tooManyPieces: "Each side can have at most 16 pieces, including at most eight pawns."
      }
    }
  }

  struct Validated {
    let position: Position
    let currentKingInCheck: Bool
  }

  private static let pieceCodes = Set("PNBRQKpnbrqk".utf8)
  private static let rights = "KQkq"
  private static let maximumClock = Int.max - StudyTreeArchive.maximumDepth - 1

  static func parse(_ text: String) throws -> Validated {
    guard text.utf8.count <= maximumBytes else { throw Failure.malformed }
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard trimmed.utf8.allSatisfy({ $0 == 9 || (32...126).contains($0) }) else { throw Failure.malformed }
    let fields = trimmed.split(whereSeparator: { $0 == " " || $0 == "\t" })
    guard fields.count == 6, fields[1] == "w" || fields[1] == "b" else { throw Failure.malformed }
    let board = try placement(fields[0])
    guard board.filter({ $0 == UInt8(ascii: "K") }).count == 1,
          board.filter({ $0 == UInt8(ascii: "k") }).count == 1,
          let whiteKing = board.firstIndex(of: UInt8(ascii: "K")),
          let blackKing = board.firstIndex(of: UInt8(ascii: "k")) else { throw Failure.kingCount }

    let pawns = [UInt8(ascii: "P"), UInt8(ascii: "p")]
    guard !(board.prefix(8) + board.suffix(8)).contains(where: pawns.contains) else { throw Failure.pawnOnBackRank }
    guard board.filter(isWhite).count <= 16,
          board.filter({ $0 != 0 && !isWhite($0) }).count <= 16,
          pawns.allSatisfy({ pawn in board.filter { $0 == pawn }.count <= 8 }) else { throw Failure.tooManyPieces }

    let whiteToMove = fields[1] == "w"
    let currentKing = whiteToMove ? whiteKing : blackKing
    let lastKing = whiteToMove ? blackKing : whiteKing
    guard !attacked(lastKing, byWhite: whiteToMove, on: board) else { throw Failure.sideNotToMoveInCheck }
    try checkCastling(fields[2], board: board)

    guard let halfmoves = clock(fields[4]), let fullmoves = clock(fields[5]),
          halfmoves >= 0, fullmoves > 0 else { throw Failure.invalidClocks }
    try checkEnPassant(fields[3], halfmoves: halfmoves, whiteToMove: whiteToMove, currentKing: currentKing, board: board)
    guard let position = Position(fen: fields.joined(separator: " ")) else { throw Failure.malformed }
    return Validated(position: position, currentKingInCheck: attacked(currentKing, byWhite: !whiteToMove, on: board))
  }

  private static func placement(_ value: Substring) throws -> [UInt8] {
    let rows = value.split(separator: "/", omittingEmptySubsequences: false)
    guard rows.count == 8 else { throw Failure.malformed }
    var board = [UInt8](repeating: 0, count: 64)
    for (row, pieces) in rows.enumerated() {
      var file = 0
      var lastWasGap = false
      for code in pieces.utf8 {
        if (49...56).contains(code) {
          guard !lastWasGap else { throw Failure.malformed }
          file += Int(code - 48)
          lastWasGap = true
        } else {
          guard file < 8, pieceCodes.contains(code) else { throw Failure.malformed }
          board[(7 - row) * 8 + file] = code
          file += 1
          lastWasGap = false
        }
        guard file <= 8 else { throw Failure.malformed }
      }
      guard file == 8 else { throw Failure.malformed }
    }
    return board
  }

  private static func checkCastling(_ value: Substring, board: [UInt8]) throws {
    guard value != "-" else { return }
    guard value == rights.filter({ value.contains($0) }) else { throw Failure.castlingRights }
    for right in value {
      let white = right.isUppercase
      let rank = white ? 0 : 7
      let kingSide = right == "K" || right == "k"
      guard board[rank * 8 + 4] == UInt8(ascii: white ? "K" : "k"),
            board[rank * 8 + (kingSide ? 7 : 0)] == UInt8(ascii: white ? "R" : "r") else {
        throw Failure.castlingRights
      }
    }
  }

  private static func checkEnPassant(
    _ value: Substring, halfmoves: Int, whiteToMove: Bool, currentKing: Int, board: [UInt8]
  ) throws {
    guard value != "-" else { return }
    let bytes = Array(value.utf8)
    guard bytes.count == 2, (97...104).contains(bytes[0]),
          bytes[1] == UInt8(ascii: whiteToMove ? "6" : "3"), halfmoves == 0 else { throw Failure.enPassantRights }
    let file = Int(bytes[0] - 97)
    let target = (whiteToMove ? 5 : 2) * 8 + file
    let arrival = (whiteToMove ? 4 : 3) * 8 + file
    let origin = (whiteToMove ? 6 : 1) * 8 + file
    let pawn = UInt8(ascii: whiteToMove ? "p" : "P")
    guard board[target] == 0, board[arrival] == pawn, board[origin] == 0 else { throw Failure.enPassantRights }
    var prior = board
    prior[arrival] = 0
    prior[origin] = pawn
    guard !attacked(currentKing, byWhite: !whiteToMove, on: prior) else { throw Failure.enPassantRights }
  }

  private static func clock(_ value: Substring) -> Int? {
    guard value.utf8.allSatisfy({ (48...57).contains($0) }),
          let parsed = Int(value), parsed <= maximumClock else { return nil }
    return parsed
  }

  private static func isWhite(_ code: UInt8) -> Bool {
    (65...90).contains(code)
  }

  private static func attacked(_ target: Int, byWhite: Bool, on board: [UInt8]) -> Bool {
    board.indices.contains { origin in
      let code = board[origin]
      guard code != 0, isWhite(code) == byWhite else { return false }
      let df = target % 8 - origin % 8
      let dr = target / 8 - origin / 8
      let f = abs(df)
      let r = abs(dr)
      let diagonal = f == r && f > 0
      let straight = (f == 0) != (r == 0)
      switch code | 32 {
      case UInt8(ascii: "k"): return max(f, r) == 1
      case UInt8(ascii: "n"): return f * r == 2
      case UInt8(ascii: "p"): return f == 1 && dr == (byWhite ? 1 : -1)
      case UInt8(ascii: "b") where diagonal,
           UInt8(ascii: "r") where straight,
           UInt8(ascii: "q") where diagonal || straight:
        let step = df.signum() + 8 * dr.signum()
        var square = origin + step
        while square != target {
          guard board[square] == 0 else { return false }
          square += step
        }
        return true
      default: return false
      }
    }
  }

  static func castlingRightLost(by capture: Piece) -> Character? {
    guard capture.kind == .rook else { return nil }
    switch (capture.color, capture.square.notation) {
    case (.white, "a1"): return "Q"
    case (.white, "h1"): return "K"
    case (.black, "a8"): return "q"
    case (.black, "h8"): return "k"
    default: return nil
    }
  }
}
