import XCTest
@testable import Lichess_Board

final class StudyNavigationTests: XCTestCase {
  private func makeTree(_ recorded: [String] = []) throws -> StudyTree<String> {
    try StudyTree(start: "", recorded: recorded) { _, move in move }
  }

  func testEmptyStudyDoesNotOfferPhantomNavigation() throws {
    var tree = try makeTree()
    let list = tree.moveList { $0 }
    XCTAssertEqual(list.rows, [])
    XCTAssertEqual(list.siblingChoices, [])
    XCTAssertEqual(list.continuationChoices, [])
    XCTAssertTrue(list.isAtStart)
    XCTAssertTrue(list.isAtRecordedEnd)
    XCTAssertFalse(list.canGoBack)
    XCTAssertFalse(list.canGoForward)
    for action in [StudyNavigationAction.start, .previous, .next, .endOfLine, .recordedEnd,
                   .selectMove(0), .selectMove(600), .selectVariation(parentID: 0, moveID: 1)] {
      XCTAssertFalse(tree.navigate(action))
      XCTAssertEqual(tree.cursor, 0)
    }
  }

  func testRewindShowsPreferredContinuationWithStableRowsAndCorrectNumbering() throws {
    var tree = try makeTree(["e4", "e5", "Nf3", "Nc6"])
    let original = tree.moveList { $0 }
    XCTAssertEqual(original.rows.map(\.label), ["1. e4", "1... e5", "2. Nf3", "2... Nc6"])
    XCTAssertEqual(original.rows.map(\.side), [.white, .black, .white, .black])
    XCTAssertTrue(original.rows.allSatisfy(\.isRecorded))
    XCTAssertEqual(original.rows.filter(\.isSelected).map(\.id), [4])
    XCTAssertTrue(tree.navigate(.start))
    let rewound = tree.moveList { $0 }
    XCTAssertEqual(rewound.rows.map(\.id), original.rows.map(\.id))
    XCTAssertTrue(rewound.rows.filter(\.isSelected).isEmpty)
    XCTAssertEqual(rewound.preferredContinuationID, 1)
    XCTAssertTrue(rewound.canGoForward)
    XCTAssertTrue(tree.navigate(.selectMove(2)))
    XCTAssertEqual(tree.moveList { $0 }.rows.filter(\.isSelected).map(\.id), [2])
    XCTAssertFalse(tree.navigate(.selectMove(0)))
    XCTAssertTrue(tree.navigate(.endOfLine))
    XCTAssertEqual(tree.cursor, 4)
  }

  func testSiblingSelectionKeepsBothBranchHistoriesAndTheirPreferredContinuation() throws {
    var tree = try makeTree(["e4", "e5", "Nf3", "Nc6"])
    XCTAssertTrue(tree.navigate(.selectMove(2)))
    try tree.play("Bc4")
    let bishop = tree.cursor
    try tree.play("Nf6")
    let variationEnd = tree.cursor
    XCTAssertTrue(tree.navigate(.previous))
    let branch = tree.moveList { $0 }
    XCTAssertEqual(branch.siblingChoices.map(\.id), [3, bishop])
    XCTAssertEqual(branch.siblingChoices.map(\.isSelected), [false, true])
    XCTAssertEqual(branch.siblingChoices.map(\.isRecorded), [true, false])
    XCTAssertEqual(branch.continuationChoices.map(\.id), [variationEnd])
    XCTAssertTrue(tree.navigate(.selectVariation(parentID: 2, moveID: 3)))
    XCTAssertEqual(tree.moveList { $0 }.rows.map(\.id), [1, 2, 3, 4])
    XCTAssertTrue(tree.navigate(.selectVariation(parentID: 2, moveID: bishop)))
    XCTAssertEqual(tree.moveList { $0 }.rows.map(\.id), [1, 2, bishop, variationEnd])
    XCTAssertTrue(tree.navigate(.next))
    XCTAssertEqual(tree.cursor, variationEnd)
    XCTAssertTrue(tree.navigate(.recordedEnd))
    XCTAssertTrue(tree.moveList { $0 }.isAtRecordedEnd)
    XCTAssertEqual(tree.selectedLine, ["e4", "e5", "Nf3", "Nc6"])
    XCTAssertEqual(tree.count, 7)
  }

  func testStaleSiblingAndHiddenRowCannotMutatePreferredPath() throws {
    var tree = try makeTree(["e4", "e5", "Nf3"])
    XCTAssertTrue(tree.navigate(.start))
    try tree.play("d4")
    let alternateRoot = tree.cursor
    try tree.play("d5")
    XCTAssertTrue(tree.navigate(.recordedEnd))
    let before = tree.moveList { $0 }
    XCTAssertFalse(tree.navigate(.selectMove(alternateRoot)))
    XCTAssertFalse(tree.navigate(.selectVariation(parentID: 0, moveID: alternateRoot)))
    XCTAssertFalse(tree.navigate(.selectVariation(parentID: 2, moveID: alternateRoot)))
    XCTAssertFalse(tree.navigate(.selectVariation(parentID: 2, moveID: -1)))
    XCTAssertEqual(tree.moveList { $0 }.rows, before.rows)
    XCTAssertEqual(tree.cursor, before.selectedID)
  }

  func testBranchChoiceAtRootIsRememberedAsPreferred() throws {
    var tree = try makeTree(["e4", "e5"])
    XCTAssertTrue(tree.navigate(.start))
    try tree.play("d4")
    let d4 = tree.cursor
    try tree.play("d5")
    let d5 = tree.cursor
    XCTAssertTrue(tree.navigate(.recordedEnd))
    XCTAssertTrue(tree.navigate(.start))
    XCTAssertEqual(tree.moveList { $0 }.continuationChoices.map(\.id), [1, d4])
    XCTAssertTrue(tree.navigate(.selectVariation(parentID: 0, moveID: d4)))
    XCTAssertTrue(tree.navigate(.start))
    XCTAssertEqual(tree.moveList { $0 }.preferredContinuationID, d4)
    XCTAssertTrue(tree.navigate(.endOfLine))
    XCTAssertEqual(tree.cursor, d5)
    XCTAssertEqual(tree.selectedLine, ["d4", "d5"])
    XCTAssertEqual(tree.moveList { $0 }.rows.map(\.isRecorded), [false, false])
  }

  func testMoveListHandlesMaximumLineWithoutRecursing() throws {
    var tree = try makeTree((1...1024).map { "m\($0)" })
    XCTAssertTrue(tree.navigate(.start))
    XCTAssertEqual(tree.moveList { $0 }.rows.count, 1024)
    XCTAssertTrue(tree.navigate(.selectMove(537)))
    XCTAssertEqual(tree.cursor, 537)
    XCTAssertEqual(tree.moveList { _ in nil }.rows[536].label, "269. m537")
    XCTAssertTrue(tree.navigate(.endOfLine))
    XCTAssertEqual(tree.cursor, 1024)
    XCTAssertFalse(tree.navigate(.next))
  }

  func testSANProjectionAndRecordedResultFollowRealOfflineStudy() throws {
    var study = try OfflineStudy(pgn: "1. f3 e5 2. g4 Nc6 1-0")
    XCTAssertEqual(study.moveList.rows.map(\.label), ["1. f3", "1... e5", "2. g4", "2... Nc6"])
    XCTAssertTrue(study.navigate(.previous))
    try study.tree.play("d8h4")
    XCTAssertEqual(study.moveList.rows.last?.label, "2... Qh4#")
    XCTAssertEqual(study.moveList.rows.last?.uci, "d8h4")
    XCTAssertEqual(study.moveList.rows.last?.isRecorded, false)
    XCTAssertTrue(try study.exportSelectedLine().hasSuffix("Qh4# 0-1\n\n"))
    XCTAssertTrue(study.navigate(.recordedEnd))
    XCTAssertTrue(try study.exportSelectedLine().hasSuffix("Nc6 1-0\n\n"))
  }
}
