struct StudyMoveList {
  enum Side: Equatable {
    case white
    case black
  }

  struct Row: Identifiable, Equatable {
    let id: Int
    let parentID: Int
    let ply: Int
    let moveNumber: Int
    let side: Side
    let uci: String
    let san: String
    let isRecorded: Bool
    let isSelected: Bool

    var label: String {
      "\(moveNumber)\(side == .white ? "." : "...") \(san)"
    }
  }

  let rows: [Row]
  let selectedID: Int
  let recordedEndID: Int
  let siblingChoices: [Row]
  let continuationChoices: [Row]
  let preferredContinuationID: Int?

  var isAtStart: Bool { selectedID == 0 }
  var isAtRecordedEnd: Bool { selectedID == recordedEndID }
  var canGoBack: Bool { !isAtStart }
  var canGoForward: Bool { preferredContinuationID != nil }
}

enum StudyNavigationAction {
  case start
  case previous
  case next
  case endOfLine
  case recordedEnd
  case selectMove(Int)
  case selectVariation(parentID: Int, moveID: Int)
}

extension StudyTree {
  func moveList(notation: (Position) -> String?) -> StudyMoveList {
    let recordedIDs = Set(route(endingAt: recordedEnd))

    func row(_ id: Int) -> StudyMoveList.Row? {
      guard let node = node(at: id), let parentID = node.parent, let move = node.move else { return nil }
      return StudyMoveList.Row(
        id: id,
        parentID: parentID,
        ply: node.ply,
        moveNumber: (node.ply + 1) / 2,
        side: node.ply.isMultiple(of: 2) ? .black : .white,
        uci: move,
        san: notation(node.position) ?? move,
        isRecorded: recordedIDs.contains(id),
        isSelected: id == cursor
      )
    }

    let siblings = current.parent.flatMap { node(at: $0)?.children } ?? []
    return StudyMoveList(
      rows: visibleRoute().compactMap(row),
      selectedID: cursor,
      recordedEndID: recordedEnd,
      siblingChoices: siblings.compactMap(row),
      continuationChoices: current.children.compactMap(row),
      preferredContinuationID: current.preferred
    )
  }

  @discardableResult
  mutating func navigate(_ action: StudyNavigationAction) -> Bool {
    let target: Int
    switch action {
    case .start:
      guard cursor != 0 else { return false }
      let selected = cursor
      selectRoute(endingAt: selected)
      rewind()
      return true
    case .previous:
      guard current.parent != nil else { return false }
      back()
      return true
    case .next:
      guard let preferred = current.preferred else { return false }
      forward()
      return cursor == preferred
    case .endOfLine:
      guard let last = visibleRoute().last else { return false }
      target = last
    case .recordedEnd:
      target = recordedEnd
    case let .selectMove(id):
      guard id > 0, visibleRoute().contains(id) else { return false }
      target = id
    case let .selectVariation(parentID, moveID):
      guard parentID == cursor || parentID == current.parent,
            node(at: parentID)?.children.contains(moveID) == true else { return false }
      target = moveID
    }
    guard target != cursor else { return false }
    selectRoute(endingAt: target)
    return cursor == target
  }

  private func route(endingAt id: Int) -> [Int] {
    var route: [Int] = []
    var next: Int? = id
    while let current = next, let node = node(at: current) {
      route.append(current)
      next = node.parent
    }
    return route.reversed()
  }

  private func visibleRoute() -> [Int] {
    var route = path()
    var next = current.preferred
    while let id = next, let node = node(at: id) {
      route.append(id)
      next = node.preferred
    }
    return route
  }

  private mutating func selectRoute(endingAt id: Int) {
    let path = route(endingAt: id)
    guard path.first == 0 else { return }
    rewind()
    for id in path.dropFirst() { visit(id) }
  }
}

extension OfflineStudy {
  var moveList: StudyMoveList { tree.moveList { $0.san } }

  @discardableResult
  mutating func navigate(_ action: StudyNavigationAction) -> Bool {
    tree.navigate(action)
  }
}
