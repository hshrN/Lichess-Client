import XCTest
@testable import Lichess_Board

final class StudyTreeTests: XCTestCase {
  private typealias Tree = StudyTree<Int>
  private let moves = ["e2e4", "e7e5", "g1f3", "b8c6"]

  private func study() throws -> Tree {
    let positions = [
      0: ["e2e4": 1, "g1f3": 7],
      1: ["e7e5": 2, "c7c5": 5],
      2: ["g1f3": 3],
      3: ["b8c6": 4, "g8f6": 9],
      5: ["g1f3": 6],
      7: ["e7e5": 8],
      8: ["e2e4": 3]
    ]
    return try Tree(start: 0, recorded: moves) { positions[$0]?[$1] }
  }

  func testRecordedLineAndBoundedHistory() throws {
    var tree = try study()
    XCTAssertEqual(tree.selectedLine, moves)
    XCTAssertEqual(tree.current.position, 4)
    XCTAssertEqual(tree.path(limit: 3), [2, 3, 4])
    XCTAssertEqual(tree.path(limit: 0), [])
    tree.forward()
    XCTAssertEqual(tree.cursor, 4)
    tree.rewind()
    tree.back()
    XCTAssertEqual(tree.path(), [0])
    XCTAssertEqual(tree.selectedLine, [])
    XCTAssertNil(tree.current.parent)
    XCTAssertNil(tree.current.move)
  }

  func testBackAndForwardPreserveVariationWithoutOverwritingRecordedLine() throws {
    var tree = try study()
    tree.visit(1)
    try tree.play("c7c5")
    try tree.play("g1f3")
    XCTAssertTrue(tree.isVariation)
    XCTAssertEqual(tree.selectedLine, ["e2e4", "c7c5", "g1f3"])
    tree.back()
    tree.back()
    XCTAssertEqual(tree.current.children, [2, 5])
    tree.forward()
    tree.forward()
    XCTAssertEqual(tree.current.position, 6)
    tree.returnToRecordedEnd()
    XCTAssertFalse(tree.isVariation)
    XCTAssertEqual(tree.selectedLine, moves)
    tree.back()
    tree.back()
    tree.back()
    tree.forward()
    XCTAssertEqual(tree.cursor, 2)
  }

  func testExistingEdgeIsReusedAndDirectSelectionUpdatesPreference() throws {
    var tree = try study()
    tree.visit(1)
    try tree.play("c7c5")
    tree.back()
    tree.visit(2)
    XCTAssertEqual(tree.node(at: 1)?.preferred, 2)
    tree.visit(1)
    try tree.play("c7c5")
    XCTAssertEqual(tree.count, 6)
    XCTAssertEqual(tree.cursor, 5)
    XCTAssertEqual(tree.node(at: 1)?.preferred, 5)
  }

  func testTransposedPositionsDoNotStealRecordedBranches() throws {
    var tree = try study()
    tree.rewind()
    for move in ["g1f3", "e7e5", "e2e4"] { try tree.play(move) }
    XCTAssertEqual(tree.current.position, tree.node(at: 3)?.position)
    XCTAssertTrue(tree.isVariation)
    XCTAssertEqual(tree.current.children, [])
    try tree.play("b8c6")
    XCTAssertEqual(tree.current.position, tree.node(at: tree.recordedEnd)?.position)
    XCTAssertNotEqual(tree.cursor, tree.recordedEnd)
    XCTAssertEqual(tree.selectedLine, ["g1f3", "e7e5", "e2e4", "b8c6"])
  }

  func testRejectedMovesAndInvalidVisitsAreAtomic() throws {
    var tree = try study()
    tree.visit(1)
    tree.isFlipped = true
    tree.visit(-1)
    tree.visit(Int.max)
    XCTAssertNil(tree.node(at: -1))
    XCTAssertNil(tree.node(at: tree.count))
    XCTAssertThrowsError(try tree.play("e7e4")) {
      XCTAssertEqual($0 as? Tree.StudyError, .illegalMove(ply: 2))
    }
    XCTAssertEqual(tree.count, 5)
    XCTAssertEqual(tree.cursor, 1)
    XCTAssertEqual(tree.current.preferred, 2)
    tree.forward()
    XCTAssertTrue(tree.isFlipped)
    XCTAssertEqual(tree.cursor, 2)
  }

  func testInvalidRecordingRejectsWholeReplayAtFirstBadPly() {
    XCTAssertThrowsError(try Tree(start: 0, recorded: ["e2e4", "e7e4", "g1f3"]) { state, move in
      move == "e2e4" ? state + 1 : nil
    }) {
      XCTAssertEqual($0 as? Tree.StudyError, .illegalMove(ply: 2))
    }
  }

  func testEachPromotionSuffixKeepsItsOwnContinuation() throws {
    let choices = ["a7a8q", "a7a8r", "a7a8b", "a7a8n"]
    var tree = try Tree(start: -1) { _, move in choices.firstIndex(of: move) }
    for move in choices {
      try tree.play(move)
      tree.back()
    }
    XCTAssertEqual(tree.current.children.count, 4)
    tree.forward()
    XCTAssertEqual(tree.current.position, 3)
    tree.rewind()
    try tree.play("a7a8q")
    XCTAssertEqual(tree.current.position, 0)
    XCTAssertEqual(tree.count, 5)
  }

  func testFullTreeStillAllowsNavigationAndEdgeReuse() throws {
    var tree = try Tree(start: 0) { state, _ in state + 1 }
    for _ in 0..<1024 { try tree.play("a") }
    XCTAssertThrowsError(try tree.play("a")) {
      XCTAssertEqual($0 as? Tree.StudyError, .lineTooLong)
    }
    tree.rewind()
    for _ in 0..<1023 { try tree.play("b") }
    XCTAssertEqual(tree.count, 2048)
    XCTAssertThrowsError(try tree.play("b")) {
      XCTAssertEqual($0 as? Tree.StudyError, .tooManyPositions)
    }
    tree.rewind()
    try tree.play("a")
    XCTAssertEqual(tree.cursor, 1)
    XCTAssertEqual(tree.count, 2048)
  }
}
