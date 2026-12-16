struct StudyTreeArchive: Codable, Equatable, Sendable {
  struct Entry: Codable, Equatable, Sendable {
    var parent: Int?
    var move: String?
    var preferred: Int?
  }

  static let maximumNodes = 2048
  static let maximumDepth = 1024

  var entries: [Entry]
  var cursor: Int
  var recordedEnd: Int
  var isFlipped: Bool
}

struct StudyTree<Position> {
  struct Node {
    let position: Position
    let parent: Int?
    let move: String?
    let ply: Int
    fileprivate(set) var children: [Int] = []
    fileprivate(set) var preferred: Int?
  }

  enum StudyError: Error, Equatable {
    case illegalMove(ply: Int)
    case tooManyPositions
    case lineTooLong
    case invalidArchive
  }

  private let advance: @Sendable (Position, String) -> Position?
  private var nodes: [Node]
  private(set) var cursor = 0
  private(set) var recordedEnd = 0
  var isFlipped = false

  init(start: Position, advance: @escaping @Sendable (Position, String) -> Position?) {
    self.advance = advance
    nodes = [Node(position: start, parent: nil, move: nil, ply: 0)]
  }

  init(start: Position, recorded: [String], advance: @escaping @Sendable (Position, String) -> Position?) throws {
    self.init(start: start, advance: advance)
    for move in recorded {
      try play(move)
    }
    recordedEnd = cursor
  }

  init(start: Position, archive: StudyTreeArchive, advance: @escaping @Sendable (Position, String) -> Position?) throws {
    self.init(start: start, advance: advance)
    let indices = archive.entries.indices
    guard archive.entries.count <= StudyTreeArchive.maximumNodes,
          indices.contains(archive.cursor), indices.contains(archive.recordedEnd),
          let root = archive.entries.first, root.parent == nil, root.move == nil else {
      throw StudyError.invalidArchive
    }
    nodes.reserveCapacity(archive.entries.count)
    for id in indices.dropFirst() {
      let entry = archive.entries[id]
      guard let parent = entry.parent, nodes.indices.contains(parent),
            id > archive.recordedEnd || parent == id - 1,
            let move = entry.move,
            nodes[parent].ply < StudyTreeArchive.maximumDepth,
            !nodes[parent].children.contains(where: { nodes[$0].move == move }),
            let position = advance(nodes[parent].position, move) else {
        throw StudyError.invalidArchive
      }
      nodes.append(Node(position: position, parent: parent, move: move, ply: nodes[parent].ply + 1))
      nodes[parent].children.append(id)
    }
    for id in indices {
      let preferred = archive.entries[id].preferred
      if let preferred {
        guard nodes[id].children.contains(preferred) else { throw StudyError.invalidArchive }
      } else if !nodes[id].children.isEmpty {
        throw StudyError.invalidArchive
      }
      nodes[id].preferred = preferred
    }
    cursor = archive.cursor
    recordedEnd = archive.recordedEnd
    isFlipped = archive.isFlipped
  }

  var archive: StudyTreeArchive {
    StudyTreeArchive(
      entries: nodes.map { StudyTreeArchive.Entry(parent: $0.parent, move: $0.move, preferred: $0.preferred) },
      cursor: cursor,
      recordedEnd: recordedEnd,
      isFlipped: isFlipped
    )
  }

  var current: Node { nodes[cursor] }
  var count: Int { nodes.count }
  var isVariation: Bool { cursor > recordedEnd }

  func node(at id: Int) -> Node? {
    nodes.indices.contains(id) ? nodes[id] : nil
  }

  func path(limit: Int = .max) -> [Int] {
    var ids: [Int] = []
    var next: Int? = cursor
    while let id = next, ids.count < limit {
      ids.append(id)
      next = nodes[id].parent
    }
    return ids.reversed()
  }

  var selectedLine: [String] {
    path().compactMap { nodes[$0].move }
  }

  mutating func play(_ move: String) throws {
    let parent = cursor
    if let child = current.children.first(where: { nodes[$0].move == move }) {
      visit(child)
      return
    }
    guard count < StudyTreeArchive.maximumNodes else { throw StudyError.tooManyPositions }
    let ply = current.ply + 1
    guard ply <= StudyTreeArchive.maximumDepth else { throw StudyError.lineTooLong }
    guard let next = advance(current.position, move) else {
      throw StudyError.illegalMove(ply: ply)
    }
    let child = count
    nodes.append(Node(position: next, parent: parent, move: move, ply: ply))
    nodes[parent].children.append(child)
    nodes[parent].preferred = child
    cursor = child
  }

  mutating func appendVariation(_ moves: [String], at start: Int) throws -> [Int] {
    guard nodes.indices.contains(start) else { throw StudyError.invalidArchive }
    let selected = cursor
    defer { cursor = selected }
    cursor = start
    var path = [start]
    for move in moves {
      let parent = cursor
      let previous = current.preferred
      try play(move)
      if let previous { nodes[parent].preferred = previous }
      path.append(cursor)
    }
    return path
  }

  mutating func visit(_ id: Int) {
    guard nodes.indices.contains(id) else { return }
    if nodes[id].parent == cursor {
      nodes[cursor].preferred = id
    }
    cursor = id
  }

  mutating func back() {
    guard let parent = current.parent else { return }
    nodes[parent].preferred = cursor
    cursor = parent
  }

  mutating func forward() {
    if let next = current.preferred { cursor = next }
  }

  mutating func rewind() {
    cursor = 0
  }

  mutating func returnToRecordedEnd() {
    cursor = recordedEnd
  }
}

extension StudyTree.Node: Sendable where Position: Sendable {}
extension StudyTree: Sendable where Position: Sendable {}
