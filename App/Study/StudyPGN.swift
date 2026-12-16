import ChessKit
import Foundation

enum StudyPGN {
  typealias Failure = OfflineStudy.PGNError
  typealias Tree = StudyTree<OfflineStudy.Snapshot>
  static let results: Set<String> = ["1-0", "0-1", "1/2-1/2", "*"]
  static let maximumVariationDepth = 32
  private static let glyphs = ["!", "?", "!!", "??", "!?", "?!"]

  struct AnnotatedMove {
    let uci: String
    var leading: [StudyAnnotation]
    var trailing: [StudyAnnotation]
  }

  struct Line {
    var moves: [AnnotatedMove] = []
    var variations: [Variation] = []
  }

  struct Variation {
    let offset: Int
    let line: Line
  }

  struct Navigation {
    let cursor: Int
    let flipped: Bool
    let recordedPly: Int
    let recordedResult: String?
    let preferences: [Int: Int]
  }

  struct Parsed {
    let start: OfflineStudy.Snapshot
    let line: Line
    let result: String
    let opening: [StudyAnnotation]
    let closing: [String]
    let navigation: Navigation?
  }

  private enum Token {
    case word(String)
    case comment(String)
    case beginVariation
    case endVariation
  }

  private struct Tags {
    var result: String?
    var setup: String?
    var fen: String?
    var state: String?
    var choices: [Int: String] = [:]

    func startingSnapshot() throws -> OfflineStudy.Snapshot {
      switch (setup, fen) {
      case (nil, nil), ("0", nil): return .start
      case ("1", let fen?): return try OfflineStudy.Snapshot.setup(fen)
      default: throw Failure.unsupported
      }
    }

    func navigation() throws -> Navigation? {
      guard let state else {
        guard choices.isEmpty else { throw Failure.malformed }
        return nil
      }
      let parts = state.split(separator: " ")
      guard parts.count == 5, parts[0] == "1",
            let cursor = Int(parts[1]), cursor >= 0,
            parts[2] == "0" || parts[2] == "1",
            let recordedPly = Int(parts[3]), recordedPly >= 0,
            parts[4] == "-" || StudyPGN.results.contains(String(parts[4])) else {
        throw Failure.malformed
      }
      var preferences: [Int: Int] = [:]
      for slot in 1..<(choices.count + 1) {
        guard let group = choices[slot], !group.isEmpty else { throw Failure.malformed }
        for pair in group.split(separator: " ") {
          let ids = pair.split(separator: ":", omittingEmptySubsequences: false)
          guard ids.count == 2, let parent = Int(ids[0]), parent >= 0, let child = Int(ids[1]), child >= 0,
                preferences.updateValue(child, forKey: parent) == nil else { throw Failure.malformed }
        }
      }
      return Navigation(
        cursor: cursor, flipped: parts[2] == "1", recordedPly: recordedPly,
        recordedResult: parts[4] == "-" ? nil : String(parts[4]), preferences: preferences
      )
    }
  }

  static func attachVariants(_ line: Line, nodes: [Int], to tree: inout Tree) throws {
    guard nodes.count == line.moves.count + 1 else { throw Failure.malformed }
    for (index, move) in line.moves.enumerated() {
      try tree.addAnnotations(move.leading, move.trailing, to: nodes[index + 1])
    }
    for variation in line.variations {
      guard nodes.indices.contains(variation.offset) else { throw Failure.malformed }
      let branch = try tree.appendVariation(variation.line.moves.map(\.uci), at: nodes[variation.offset])
      try attachVariants(variation.line, nodes: branch, to: &tree)
    }
  }

  static func parse(_ input: String) throws -> Parsed {
    guard input.utf8.count <= OfflineStudy.maximumPGNBytes else { throw Failure.tooLarge }
    guard !input.utf8.contains(0) else { throw Failure.malformed }
    let (tokens, tags) = try lex(input)
    let start = try tags.startingSnapshot()
    var index = 0
    var budget = StudyTreeArchive.maximumNodes - 1
    var opening: [StudyAnnotation] = []
    var closing: [String] = []
    let parsed = try readLine(
      tokens, index: &index, start: start, startingPly: 0,
      depth: 0, budget: &budget, opening: &opening, closing: &closing
    )
    guard let result = parsed.result, tags.result == nil || result == tags.result,
          parsed.end.terminalResult == nil || result == parsed.end.terminalResult else { throw Failure.invalidResult }
    return Parsed(
      start: start, line: parsed.line, result: result, opening: opening, closing: closing, navigation: try tags.navigation()
    )
  }

  private static func lex(_ input: String) throws -> ([Token], Tags) {
    let source = input.drop(while: { $0 == "\u{feff}" })
    var tokens: [Token] = []
    var tags = Tags()
    var word = ""
    var index = source.startIndex
    var lineStart = true
    var started = false

    func flush() {
      if !word.isEmpty {
        tokens.append(.word(word))
        word = ""
      }
    }

    func takeLine() -> Substring {
      let start = index
      while index < source.endIndex, !source[index].isNewline { source.formIndex(after: &index) }
      return source[start..<index]
    }

    while index < source.endIndex {
      let character = source[index]
      if character == "%", lineStart {
        flush()
        _ = takeLine()
        continue
      }
      if character == "[" {
        guard !started else { throw Failure.malformed }
        try readTag(takeLine().trimmingCharacters(in: .whitespaces), tags: &tags)
        lineStart = false
        continue
      }

      source.formIndex(after: &index)
      lineStart = character.isNewline

      switch character {
      case "{":
        flush()
        let start = index
        while index < source.endIndex, source[index] != "}" { source.formIndex(after: &index) }
        guard index < source.endIndex else { throw Failure.malformed }
        tokens.append(.comment(String(source[start..<index])))
        source.formIndex(after: &index)
      case ";":
        flush()
        tokens.append(.comment(String(takeLine())))
      case "(":
        flush()
        tokens.append(.beginVariation)
        started = true
      case ")":
        flush()
        tokens.append(.endVariation)
        started = true
      case let space where space.isWhitespace:
        flush()
      default:
        guard character.isASCII, character != "}" else { throw Failure.malformed }
        if character == "$" { flush() }
        started = true
        word.append(character)
      }
    }
    flush()
    return (tokens, tags)
  }

  private static func readLine(
    _ tokens: [Token], index: inout Int, start: OfflineStudy.Snapshot, startingPly: Int,
    depth: Int, budget: inout Int, opening: inout [StudyAnnotation], closing: inout [String]
  ) throws -> (line: Line, end: OfflineStudy.Snapshot, result: String?) {
    guard depth <= maximumVariationDepth else { throw Failure.tooLarge }
    var position = start
    var previous: OfflineStudy.Snapshot?
    var line = Line()
    var result: String?
    var numbered = false
    var dots = 0
    var pending: [StudyAnnotation] = []

    while index < tokens.count {
      let item = tokens[index]
      index += 1
      let ply = startingPly + line.moves.count

      switch item {
      case .comment(let text):
        let annotation = StudyAnnotation.comment(text)
        guard annotation.isValid else { throw Failure.malformed }
        if result != nil {
          closing.append(text)
        } else if numbered || (depth > 0 && line.moves.isEmpty) {
          pending.append(annotation)
        } else if line.moves.isEmpty {
          opening.append(annotation)
        } else {
          line.moves[line.moves.count - 1].trailing.append(annotation)
        }
        continue

      case .endVariation:
        guard result == nil, depth > 0, !numbered, !line.moves.isEmpty else { throw Failure.malformed }
        return (line, position, nil)

      case .beginVariation:
        guard result == nil, !numbered, let previous, !line.moves.isEmpty else { throw Failure.malformed }
        let alternate = try readLine(
          tokens, index: &index, start: previous, startingPly: ply - 1,
          depth: depth + 1, budget: &budget, opening: &opening, closing: &closing
        )
        line.variations.append(Variation(offset: line.moves.count - 1, line: alternate.line))
        continue

      case .word(let word):
        guard result == nil else { throw Failure.malformed }
        if word.first == "$" || glyphs.contains(word) {
          let value: UInt8?
          if let glyph = glyphs.firstIndex(of: word) {
            value = UInt8(glyph + 1)
          } else {
            let digits = word.dropFirst()
            value = digits.allSatisfy { $0.isASCII && $0.isNumber } ? UInt8(digits) : nil
          }
          guard !line.moves.isEmpty, !numbered, let value else { throw Failure.malformed }
          line.moves[line.moves.count - 1].trailing.append(.nag(value))
          continue
        }

        var token = word[...]
        let digits = token.prefix(while: \.isNumber)
        if !digits.isEmpty, digits.count == token.count || token.dropFirst(digits.count).first == "." {
          guard !numbered, Int(digits) == position.position.clock.fullmoves else { throw Failure.malformed }
          numbered = true
          token = token.dropFirst(digits.count)
        }
        if numbered {
          let periods = token.prefix(while: { $0 == "." }).count
          dots += periods
          token = token.dropFirst(periods)
          if token.isEmpty { continue }
          guard dots == 0 || dots == (position.position.sideToMove == .white ? 1 : 3) else { throw Failure.malformed }
        }
        if results.contains(String(token)) {
          guard depth == 0, !numbered, !line.moves.isEmpty else { throw Failure.invalidResult }
          result = String(token)
          continue
        }

        guard ply < StudyTreeArchive.maximumDepth, budget > 0 else { throw Failure.tooLarge }
        var glyph = ""
        while token.last == "!" || token.last == "?" {
          glyph.insert(token.removeLast(), at: glyph.startIndex)
          guard glyph.count <= 2 else { throw Failure.malformed }
        }
        guard let (uci, next) = play(token, in: position) else { throw Failure.invalidMove(ply + 1) }
        let annotations = glyphs.firstIndex(of: glyph).map { [StudyAnnotation.nag(UInt8($0 + 1))] } ?? []
        budget -= 1
        line.moves.append(AnnotatedMove(uci: uci, leading: pending, trailing: annotations))
        pending = []
        previous = position
        position = next
        numbered = false
        dots = 0
      }
    }
    guard depth == 0, !numbered else { throw Failure.malformed }
    return (line, position, result)
  }

  private static func readTag(_ line: String, tags: inout Tags) throws {
    let pattern = #"^\[([A-Za-z0-9_]+)\s+"(?:[^"\\]|\\.)*"\]$"#
    guard line.range(of: pattern, options: .regularExpression) != nil,
          let quote = line.firstIndex(of: "\"") else { throw Failure.malformed }
    let key = line.dropFirst().prefix(while: { !$0.isWhitespace })
    let value = String(line[quote...].dropFirst().dropLast(2))
    let choicePrefix = "lichessstudychoices"

    switch key.lowercased() {
    case "variant":
      guard value.lowercased() == "standard" else { throw Failure.unsupported }
    case "fen":
      guard tags.fen == nil else { throw Failure.malformed }
      tags.fen = value
    case "setup":
      guard tags.setup == nil, value == "0" || value == "1" else { throw Failure.unsupported }
      tags.setup = value
    case "result":
      guard tags.result == nil, results.contains(value) else { throw Failure.invalidResult }
      tags.result = value
    case "lichessstudystate":
      guard tags.state == nil else { throw Failure.malformed }
      tags.state = value
    case let lower where lower.hasPrefix(choicePrefix):
      let suffix = lower.dropFirst(choicePrefix.count)
      guard let slot = Int(suffix), slot > 0, slot <= StudyTreeArchive.maximumNodes,
            String(slot) == suffix, !value.isEmpty, tags.choices.updateValue(value, forKey: slot) == nil else {
        throw Failure.malformed
      }
    default: break
    }
  }

  static func setupTags(_ fen: String?) -> String {
    guard let fen else { return "" }
    return "[SetUp \"1\"]\n[FEN \"\(fen)\"]\n"
  }

  static func export(_ study: OfflineStudy) throws -> String {
    let tree = study.tree
    guard var end = tree.node(at: 0)?.children.first, let recorded = tree.node(at: tree.recordedEnd) else {
      throw Failure.noMoves
    }
    while let next = tree.node(at: end)?.children.first { end = next }
    let result = tree.node(at: end)?.position.terminalResult ?? (end == tree.recordedEnd ? study.recordedResult : nil) ?? "*"
    let ordered = tree.orderedPGNNodes
    let ordinal = Dictionary(uniqueKeysWithValues: ordered.enumerated().map { ($0.element, $0.offset) })
    guard let cursor = ordinal[tree.cursor] else { throw Failure.malformed }
    let state = "1 \(cursor) \(tree.isFlipped ? 1 : 0) \(recorded.ply) \(study.recordedResult ?? "-")"
    let choices = ordered.enumerated().compactMap { order, id -> String? in
      guard let node = tree.node(at: id), let preferred = node.preferred,
            preferred != node.children.first, let choice = ordinal[preferred] else { return nil }
      return "\(order):\(choice)"
    }
    var writer = Writer(
      text: "[Event \"Local study\"]\n[Site \"?\"]\n[Date \"????.??.??\"]\n[Round \"?\"]\n"
        + "[White \"?\"]\n[Black \"?\"]\n[Result \"\(result)\"]\n"
        + setupTags(study.initialFEN) + "[LichessStudyState \"\(state)\"]\n"
    )
    for start in stride(from: 0, to: choices.count, by: 24) {
      let group = choices[start..<min(start + 24, choices.count)].joined(separator: " ")
      writer.text += "[LichessStudyChoices\(start / 24 + 1) \"\(group)\"]\n"
    }
    writer.text += "\n"
    guard let root = tree.node(at: 0), let first = root.children.first else { throw Failure.malformed }
    try writer.annotations(root.trailing)
    try writer.line(tree, parent: 0, first: first, depth: 0, includeFirstSiblings: true)
    writer.token(result)
    try writer.annotations(study.closingComments.map(StudyAnnotation.comment))
    writer.newline()
    writer.text += "\n"
    guard writer.text.utf8.count <= OfflineStudy.maximumPGNBytes else { throw Failure.tooLarge }
    return writer.text
  }

  private struct Writer {
    var text: String
    private var column = 0

    init(text: String) { self.text = text }

    mutating func line(_ tree: Tree, parent: Int, first: Int, depth: Int, includeFirstSiblings: Bool) throws {
      guard depth <= StudyPGN.maximumVariationDepth else { throw Failure.tooLarge }
      var parentID = parent
      var next: Int? = first
      var includeSiblings = includeFirstSiblings
      var followsPlainWhiteMove = false
      while let id = next {
        guard let parent = tree.node(at: parentID), let node = tree.node(at: id), let san = node.position.san else {
          throw Failure.malformed
        }
        let before = parent.position.position
        let black = before.sideToMove == .black
        if !black || !followsPlainWhiteMove || !node.leading.isEmpty {
          token("\(before.clock.fullmoves)" + (black ? "..." : "."))
        }
        try annotations(node.leading)
        token(san)
        try annotations(node.trailing)
        let hasAlternatives = includeSiblings && parent.children.count > 1
        if hasAlternatives {
          for alternate in parent.children where alternate != id {
            token("(")
            try line(tree, parent: parentID, first: alternate, depth: depth + 1, includeFirstSiblings: false)
            token(")")
          }
        }
        followsPlainWhiteMove = !black && node.trailing.isEmpty && !hasAlternatives
        includeSiblings = true
        parentID = id
        next = node.children.first
      }
    }

    mutating func annotations(_ values: some Sequence<StudyAnnotation>) throws {
      for annotation in values {
        guard annotation.isValid else { throw Failure.malformed }
        switch annotation {
        case .comment(let comment) where comment.contains("}"):
          newline()
          text += ";\(comment)\n"
        case .comment(let comment):
          token("{\(comment)}")
        case .nag(let code):
          token("$\(code)")
        }
      }
    }

    mutating func token(_ token: String) {
      if column > 0, column + 1 + token.count > 79 { newline() }
      if column > 0 {
        text += " "
        column += 1
      }
      text += token
      if let lastBreak = token.lastIndex(where: \.isNewline) {
        column = token[token.index(after: lastBreak)...].count
      } else {
        column += token.count
      }
    }

    mutating func newline() {
      if !text.hasSuffix("\n") { text += "\n" }
      column = 0
    }
  }
  private static func play(_ token: Substring, in snapshot: OfflineStudy.Snapshot) -> (String, OfflineStudy.Snapshot)? {
    guard token.utf8.count <= 12 else { return nil }
    var san = token
    while san.last == "!" || san.last == "?" { san.removeLast() }
    let suffix = san.last
    if suffix == "+" || suffix == "#" { san.removeLast() }
    let bare = san == "0-0" ? "O-O" : san == "0-0-0" ? "O-O-O" : String(san)
    guard let uci = moveCoordinates(for: bare, in: snapshot.position),
          let next = snapshot.playing(uci), var actual = next.san else { return nil }
    if suffix == "#", actual.last != "#" { return nil }
    if suffix == "+", actual.last != "+", actual.last != "#" { return nil }
    if actual.last == "+" || actual.last == "#" { actual.removeLast() }
    guard bare == actual else { return nil }
    return (uci, next)
  }

  private static func moveCoordinates(for san: String, in position: Position) -> String? {
    let qualifiedCapture = #"^[KQRBN]([a-h][1-8]|[a-h]|[1-8])x[a-h][1-8]$"#
    guard san.range(of: qualifiedCapture, options: .regularExpression) != nil else {
      return Move(san: san, position: position)?.lan
    }
    guard let first = san.first, let kind = Piece.Kind(rawValue: String(first)) else { return nil }
    let target = Square(String(san.suffix(2)))
    let origin = String(san.dropFirst().dropLast(3))
    let board = Board(position: position)
    let candidates = position.pieces.filter { piece in
      guard piece.kind == kind, piece.color == position.sideToMove else { return false }
      let square = piece.square
      guard origin == square.file.rawValue || origin == String(square.rank.value) || origin == square.notation else { return false }
      return board.canMove(pieceAt: square, to: target)
    }
    guard candidates.count == 1, let piece = candidates.first else { return nil }
    return piece.square.notation + target.notation
  }

}
