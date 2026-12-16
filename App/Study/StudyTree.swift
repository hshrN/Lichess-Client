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
  }

  private let advance: (Position, String) -> Position?
  private var nodes: [Node]
  private(set) var cursor = 0
  private(set) var recordedEnd = 0
  var isFlipped = false

  init(start: Position, advance: @escaping (Position, String) -> Position?) {
    self.advance = advance
    nodes = [Node(position: start, parent: nil, move: nil, ply: 0)]
  }

  init(start: Position, recorded: [String], advance: @escaping (Position, String) -> Position?) throws {
    self.init(start: start, advance: advance)
    for move in recorded {
      try play(move)
    }
    recordedEnd = cursor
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
    guard count < 2048 else { throw StudyError.tooManyPositions }
    let ply = current.ply + 1
    guard ply <= 1024 else { throw StudyError.lineTooLong }
    guard let next = advance(current.position, move) else {
      throw StudyError.illegalMove(ply: ply)
    }
    let child = count
    nodes.append(Node(position: next, parent: parent, move: move, ply: ply))
    nodes[parent].children.append(child)
    nodes[parent].preferred = child
    cursor = child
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
