import ChessKit
import Foundation

struct OfflineStudy: Sendable {
  static let maximumPGNBytes = 128 * 1024

  enum PGNError: LocalizedError, Equatable {
    case tooLarge
    case malformed
    case unsupported
    case invalidMove(Int)
    case invalidResult
    case noMoves

    var errorDescription: String? {
      switch self {
      case .tooLarge: "This PGN is too large or has too many nested variations."
      case .malformed: "The PGN contains an incomplete comment, variation, or invalid notation."
      case .unsupported: "Only standard chess is supported. A setup game must include a valid FEN."
      case .invalidMove(let ply): "Half-move \(ply) is invalid. Check the chess notation."
      case .invalidResult: "Use a matching result at the end, or * for an unfinished game."
      case .noMoves: "This study has no moves to export."
      }
    }
  }

  struct Snapshot: Sendable {
    let position: Position
    let san: String?
    let terminalResult: String?
    let isInCheck: Bool

    init(position: Position, san: String?, terminalResult: String?, isInCheck: Bool? = nil) {
      self.position = position
      self.san = san
      self.terminalResult = terminalResult
      self.isInCheck = isInCheck ?? (san?.last == "+" || san?.last == "#")
    }

    static let start = Snapshot(position: .standard, san: nil, terminalResult: nil, isInCheck: false)

    static func setup(_ fen: String) throws -> Snapshot {
      let setup = try StudyFEN.parse(fen)
      let position = setup.position
      let board = Board(position: position)
      let hasMove = position.pieces.contains { piece in
        piece.color == position.sideToMove && !board.legalMoves(forPieceAt: piece.square).isEmpty
      }
      let terminal: String?
      if hasMove {
        terminal = nil
      } else if setup.currentKingInCheck {
        terminal = position.sideToMove == .white ? "0-1" : "1-0"
      } else {
        terminal = "1/2-1/2"
      }
      return Snapshot(position: position, san: nil, terminalResult: terminal, isInCheck: setup.currentKingInCheck)
    }

    func playing(_ uci: String) -> Snapshot? {
      guard terminalResult == nil, uci.utf8.count <= 5 else { return nil }
      var board = Board(position: position)
      guard let move = LichessBoardPositionBuilder.apply(uciMove: uci, to: &board) else { return nil }
      let result: String?
      switch move.checkState {
      case .checkmate: result = position.sideToMove == .white ? "1-0" : "0-1"
      case .stalemate: result = "1/2-1/2"
      default: result = nil
      }
      var updated = board.position
      if case .capture(let captured) = move.result {
        let enPassant = move.piece.kind == .pawn && position.piece(at: move.end) == nil
        let lostRight = StudyFEN.castlingRightLost(by: captured)
        if enPassant || lostRight != nil {
          var fields = updated.fen.split(separator: " ").map(String.init)
          guard fields.count == 6 else { return nil }
          if enPassant {
            fields[3] = "-"
            fields[4] = "0"
          }
          if let lostRight, fields[2].contains(lostRight) {
            fields[2].removeAll { $0 == lostRight }
            if fields[2].isEmpty { fields[2] = "-" }
          }
          guard let normalized = Position(fen: fields.joined(separator: " ")) else { return nil }
          updated = normalized
        }
      }
      return Snapshot(
        position: updated, san: move.san, terminalResult: result,
        isInCheck: move.checkState == .check || move.checkState == .checkmate
      )
    }
  }

  var tree: StudyTree<Snapshot>
  let recordedResult: String?
  let closingComments: [String]
  let hasPGNNavigation: Bool
  var currentPosition: Position { tree.current.position.position }
  var initialFEN: String? {
    guard let start = tree.node(at: 0)?.position.position.fen, start != Position.standard.fen else { return nil }
    return start
  }
  var drawClaims: OfflineDrawClaims { OfflineStudyRules.claimableDraws(in: tree) }

  init() {
    tree = StudyTree(start: .start) { $0.playing($1) }
    recordedResult = nil
    closingComments = []
    hasPGNNavigation = false
  }

  init(recorded: [String]) throws {
    tree = try StudyTree(start: .start, recorded: recorded) { $0.playing($1) }
    recordedResult = nil
    closingComments = []
    hasPGNNavigation = false
  }

  init(fen: String) throws {
    let start = try Snapshot.setup(fen)
    tree = StudyTree(start: start) { $0.playing($1) }
    recordedResult = nil
    closingComments = []
    hasPGNNavigation = false
  }

  init(pgn: String) throws {
    let parsed = try StudyPGN.parse(pgn)
    var imported = try StudyTree(start: parsed.start, recorded: parsed.line.moves.map(\.uci)) { $0.playing($1) }
    try imported.addAnnotations([], parsed.opening, to: 0)
    try StudyPGN.attachVariants(parsed.line, nodes: Array(0...imported.recordedEnd), to: &imported)
    if let navigation = parsed.navigation {
      let nodes = imported.orderedPGNNodes
      guard nodes.indices.contains(navigation.cursor),
            (0...imported.recordedEnd).contains(navigation.recordedPly) else { throw PGNError.malformed }
      var preferences: [Int: Int] = [:]
      for (parent, child) in navigation.preferences {
        guard nodes.indices.contains(parent), nodes.indices.contains(child) else { throw PGNError.malformed }
        preferences[nodes[parent]] = nodes[child]
      }
      do {
        try imported.restorePGNNavigation(
          cursor: nodes[navigation.cursor], end: navigation.recordedPly,
          isFlipped: navigation.flipped, preferences: preferences
        )
      } catch {
        throw PGNError.malformed
      }
      try Self.validateRecordedResult(navigation.recordedResult, in: imported)
      recordedResult = navigation.recordedResult
    } else {
      recordedResult = parsed.result
    }
    tree = imported
    closingComments = parsed.closing
    hasPGNNavigation = parsed.navigation != nil
  }

  init(archive: StudyTreeArchive, recordedResult: String?, closingComments: [String] = [], initialFEN: String? = nil) throws {
    let start = try initialFEN.map(Snapshot.setup) ?? .start
    let restored = try StudyTree(start: start, archive: archive) { $0.playing($1) }
    try Self.validateRecordedResult(recordedResult, in: restored)
    guard closingComments.allSatisfy({ StudyAnnotation.comment($0).isValid }) else { throw PGNError.malformed }
    tree = restored
    self.recordedResult = recordedResult
    self.closingComments = closingComments
    hasPGNNavigation = false
  }

  private static func validateRecordedResult(_ result: String?, in tree: StudyTree<Snapshot>) throws {
    if let result {
      guard tree.recordedEnd != 0, StudyPGN.results.contains(result) else { throw PGNError.invalidResult }
      if let terminal = tree.node(at: tree.recordedEnd)?.position.terminalResult, terminal != result {
        throw PGNError.invalidResult
      }
    }
  }

  func exportFEN() -> String { currentPosition.fen }

  func exportFullPGN() throws -> String {
    try StudyPGN.export(self)
  }

  func exportSelectedLine() throws -> String {
    guard tree.cursor != 0 else { throw PGNError.noMoves }
    let recorded = tree.cursor == tree.recordedEnd ? recordedResult : nil
    let result = tree.current.position.terminalResult ?? recorded ?? "*"
    var text = "[Event \"Local study\"]\n[Site \"?\"]\n[Date \"????.??.??\"]\n[Round \"?\"]\n[White \"?\"]\n[Black \"?\"]\n[Result \"\(result)\"]\n"
      + StudyPGN.setupTags(initialFEN) + "\n"
    var column = 0
    func append(_ token: String) {
      if column + token.count + 1 > 79 {
        text += "\n"
        column = 0
      }
      if column > 0 {
        text += " "
        column += 1
      }
      text += token
      column += token.count
    }
    for (index, id) in tree.path().dropFirst().enumerated() {
      guard let node = tree.node(at: id), let san = node.position.san, let parent = node.parent,
            let before = tree.node(at: parent)?.position.position else { throw PGNError.malformed }
      let black = before.sideToMove == .black
      if !black || index == 0 { append("\(before.clock.fullmoves)" + (black ? "..." : ".")) }
      append(san)
    }
    append(result)
    return text + "\n\n"
  }
}
