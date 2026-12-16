import ChessKit
import Foundation

struct OfflineStudy: Sendable {
  static let maximumPGNBytes = 128 * 1024

  enum PGNError: Error, Equatable {
    case tooLarge
    case malformed
    case unsupported
    case invalidMove(Int)
    case invalidResult
    case noMoves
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
      return Snapshot(position: board.position, san: move.san, terminalResult: result)
    }
  }

  var tree: StudyTree<Snapshot>
  let recordedResult: String?
  var currentPosition: Position { tree.current.position.position }
  var drawClaims: OfflineDrawClaims { OfflineStudyRules.claimableDraws(in: tree) }

  init() {
    tree = StudyTree(start: .start) { $0.playing($1) }
    recordedResult = nil
  }

  init(recorded: [String]) throws {
    tree = try StudyTree(start: .start, recorded: recorded) { $0.playing($1) }
    recordedResult = nil
  }

  init(pgn: String) throws {
    let parsed = try StudyPGN.parse(pgn)
    tree = try StudyTree(start: .start, recorded: parsed.moves) { $0.playing($1) }
    recordedResult = parsed.result
  }

  init(archive: StudyTreeArchive, recordedResult: String?) throws {
    let restored = try StudyTree(start: Snapshot.start, archive: archive) { $0.playing($1) }
    if let recordedResult {
      guard restored.recordedEnd != 0, StudyPGN.results.contains(recordedResult) else {
        throw PGNError.invalidResult
      }
      if let terminal = restored.node(at: restored.recordedEnd)?.position.terminalResult, terminal != recordedResult {
        throw PGNError.invalidResult
      }
    }
    tree = restored
    self.recordedResult = recordedResult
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

private enum StudyPGN {
  typealias Failure = OfflineStudy.PGNError
  static let results: Set<String> = ["1-0", "0-1", "1/2-1/2", "*"]

  static func parse(_ input: String) throws -> (moves: [String], result: String) {
    guard input.utf8.count <= OfflineStudy.maximumPGNBytes else { throw Failure.tooLarge }
    var header: String?
    var body = ""
    var inComment = false
    var started = false
    let source = input.drop(while: { $0 == "\u{feff}" })
    for line in source.split(whereSeparator: \.isNewline) {
      if line.first == "%" { continue }
      let trimmed = line.trimmingCharacters(in: .whitespaces)
      if !inComment, trimmed.first == "[" {
        guard !started else { throw Failure.malformed }
        try readTag(trimmed, result: &header)
        continue
      }
      for c in line {
        if inComment {
          if c == "}" { inComment = false }
          continue
        }
        if c == ";" { break }
        if c == "{" {
          inComment = true
          body.append(" ")
          continue
        }
        if c == "(" || c == ")" { throw Failure.unsupported }
        guard c.isASCII else { throw Failure.malformed }
        if c == "$" { body.append(" ") }
        if !c.isWhitespace { started = true }
        body.append(c)
      }
      body.append(" ")
    }
    guard !inComment else { throw Failure.malformed }
    var position = OfflineStudy.Snapshot.start
    var moves: [String] = []
    var result: String?
    var numbered = false
    var dots = 0
    for word in body.split(whereSeparator: \.isWhitespace) {
      guard result == nil else { throw Failure.malformed }
      if word.first == "$" {
        guard !moves.isEmpty, !numbered, UInt8(word.dropFirst()) != nil else { throw Failure.malformed }
        continue
      }
      var token = word
      let digits = token.prefix(while: \.isNumber)
      if !digits.isEmpty, digits.count == token.count || token.dropFirst(digits.count).first == "." {
        guard !numbered, Int(digits) == moves.count / 2 + 1 else { throw Failure.malformed }
        numbered = true
        token = token.dropFirst(digits.count)
      }
      if numbered {
        let periods = token.prefix(while: { $0 == "." }).count
        dots += periods
        token = token.dropFirst(periods)
        if token.isEmpty { continue }
        guard dots == 0 || dots == (moves.count.isMultiple(of: 2) ? 1 : 3) else { throw Failure.malformed }
      }
      if results.contains(String(token)) {
        guard !numbered, !moves.isEmpty else { throw Failure.invalidResult }
        result = String(token)
        continue
      }
      guard moves.count < 1024 else { throw Failure.tooLarge }
      guard let (uci, next) = play(token, in: position) else { throw Failure.invalidMove(moves.count + 1) }
      moves.append(uci)
      position = next
      numbered = false
      dots = 0
    }
    guard let result, header == nil || result == header,
          position.terminalResult == nil || result == position.terminalResult else { throw Failure.invalidResult }
    return (moves, result)
  }

  private static func readTag(_ line: String, result: inout String?) throws {
    let pattern = #"^\[([A-Za-z0-9_]+)\s+"(?:[^"\\]|\\.)*"\]$"#
    guard line.range(of: pattern, options: .regularExpression) != nil,
          let quote = line.firstIndex(of: "\"") else { throw Failure.malformed }
    let key = line.dropFirst().prefix(while: { !$0.isWhitespace }).lowercased()
    let value = line[quote...].dropFirst().dropLast(2)
    switch key {
    case "variant":
      guard value.lowercased() == "standard" else { throw Failure.unsupported }
    case "fen":
      throw Failure.unsupported
    case "setup":
      guard value == "0" else { throw Failure.unsupported }
    case "result":
      guard result == nil, results.contains(String(value)) else { throw Failure.invalidResult }
      result = String(value)
    default: break
    }
  }

  private static func play(_ token: Substring, in snapshot: OfflineStudy.Snapshot) -> (String, OfflineStudy.Snapshot)? {
    guard token.utf8.count <= 12 else { return nil }
    var san = token
    while san.last == "!" || san.last == "?" { san.removeLast() }
    let suffix = san.last
    if suffix == "+" || suffix == "#" { san.removeLast() }
    let bare = san == "0-0" ? "O-O" : san == "0-0-0" ? "O-O-O" : String(san)
    guard let move = Move(san: bare, position: snapshot.position),
          let next = snapshot.playing(move.lan), var actual = next.san else { return nil }
    if suffix == "#", actual.last != "#" { return nil }
    if suffix == "+", actual.last != "+", actual.last != "#" { return nil }
    if actual.last == "+" || actual.last == "#" { actual.removeLast() }
    guard bare == actual else { return nil }
    return (move.lan, next)
  }
}
