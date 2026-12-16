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
      case .unsupported: "Only games from the standard starting position can be imported."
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

    static let start = Snapshot(position: .standard, san: nil, terminalResult: nil)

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
      if case .capture = move.result, move.piece.kind == .pawn, position.piece(at: move.end) == nil {
        var fields = updated.fen.split(separator: " ").map(String.init)
        guard fields.count == 6 else { return nil }
        fields[3] = "-"
        fields[4] = "0"
        guard let normalized = Position(fen: fields.joined(separator: " ")) else { return nil }
        updated = normalized
      }
      return Snapshot(position: updated, san: move.san, terminalResult: result)
    }
  }

  var tree: StudyTree<Snapshot>
  let recordedResult: String?
  let closingComments: [String]
  let hasPGNNavigation: Bool
  var currentPosition: Position { tree.current.position.position }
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

  init(pgn: String) throws {
    let parsed = try StudyPGN.parse(pgn)
    var imported = try StudyTree(start: Snapshot.start, recorded: parsed.line.moves.map(\.uci)) { $0.playing($1) }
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

  init(archive: StudyTreeArchive, recordedResult: String?, closingComments: [String] = []) throws {
    let restored = try StudyTree(start: Snapshot.start, archive: archive) { $0.playing($1) }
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

  func exportFullPGN() throws -> String {
    try StudyPGN.export(self)
  }

  func exportSelectedLine() throws -> String {
    guard tree.cursor != 0 else { throw PGNError.noMoves }
    let recorded = tree.cursor == tree.recordedEnd ? recordedResult : nil
    let result = tree.current.position.terminalResult ?? recorded ?? "*"
    var text = "[Event \"Local study\"]\n[Site \"?\"]\n[Date \"????.??.??\"]\n[Round \"?\"]\n[White \"?\"]\n[Black \"?\"]\n[Result \"\(result)\"]\n\n"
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
    for id in tree.path().dropFirst() {
      guard let node = tree.node(at: id), let san = node.position.san else { throw PGNError.malformed }
      if node.ply % 2 == 1 { append("\((node.ply + 1) / 2).") }
      append(san)
    }
    append(result)
    return text + "\n\n"
  }
}
