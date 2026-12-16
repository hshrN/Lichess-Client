import Foundation
import XCTest
@testable import Lichess_Board

final class OfflineStudyArchiveTests: XCTestCase {
  func testRoundTripKeepsAllBranchesSelectedNodePreferredPathsAndResults() throws {
    var original = try OfflineStudy(pgn: "1. f3 e5 2. g4 Nc6 1-0")
    let recorded = original.tree.recordedEnd
    original.tree.back()
    try original.tree.play("d8f6")
    let unfinished = original.tree.cursor
    original.tree.back()
    try original.tree.play("d8h4")
    let checkmate = original.tree.cursor
    original.tree.isFlipped = true
    original.tree.back()
    XCTAssertEqual(original.tree.current.preferred, checkmate)

    let data = try OfflineStudyArchive.encode(original)
    var opened = try OfflineStudyArchive.decode(data)
    XCTAssertEqual(opened.tree.archive, original.tree.archive)
    XCTAssertEqual(opened.recordedResult, "1-0")
    XCTAssertEqual(opened.currentPosition.fen, original.currentPosition.fen)
    XCTAssertEqual(opened.tree.current.children, [recorded, unfinished, checkmate])
    XCTAssertTrue(opened.tree.isFlipped)
    opened.tree.forward()
    XCTAssertTrue(try opened.exportSelectedLine().hasSuffix("1. f3 e5 2. g4 Qh4# 0-1\n\n"))
    opened.tree.visit(unfinished)
    XCTAssertTrue(try opened.exportSelectedLine().hasSuffix("1. f3 e5 2. g4 Qf6 *\n\n"))
    opened.tree.visit(recorded)
    XCTAssertTrue(try opened.exportSelectedLine().hasSuffix("1. f3 e5 2. g4 Nc6 1-0\n\n"))
    XCTAssertEqual(try OfflineStudyArchive.encode(original), data)
  }

  func testArchiveKeepsRootSelectionAndAnnotationsWithoutExposingPlayerMetadata() throws {
    var original = try OfflineStudy(pgn: "[White \"Example Player\"]\n1. d4 {Fixture note} Nf6 *")
    original.tree.rewind()
    let data = try OfflineStudyArchive.encode(original)
    let opened = try OfflineStudyArchive.decode(data)
    XCTAssertEqual(opened.tree.cursor, 0)
    XCTAssertEqual(opened.tree.recordedEnd, 2)
    XCTAssertEqual(opened.tree.count, 3)
    XCTAssertEqual(opened.recordedResult, "*")
    let text = String(decoding: data, as: UTF8.self)
    XCTAssertFalse(text.contains("Example Player"))
    XCTAssertEqual(opened.tree.node(at: 1)?.trailing, [.comment("Fixture note")])
    XCTAssertFalse(text.contains("rnbqkbnr"))
  }

  func testEmptyStudyCanRoundTripWithoutInventingAResult() throws {
    let original = OfflineStudy()
    let opened = try OfflineStudyArchive.decode(OfflineStudyArchive.encode(original))
    XCTAssertEqual(opened.tree.archive, original.tree.archive)
    XCTAssertNil(opened.recordedResult)
    XCTAssertThrowsError(try opened.exportSelectedLine())
  }

  func testTruncatedUnknownMalformedAndOversizedDataAreRejected() throws {
    let data = try OfflineStudyArchive.encode(OfflineStudy())
    for truncated in [Data(), Data(data.prefix(2)), Data(data.dropLast()), Data("{}".utf8), Data([0xff, 0xfe])] {
      XCTAssertThrowsError(try OfflineStudyArchive.decode(truncated)) {
        XCTAssertEqual($0 as? OfflineStudyArchive.Failure, .invalid)
      }
    }
    var future = try JSONDecoder().decode(OfflineStudyArchive.Document.self, from: data)
    future.version = 2
    XCTAssertThrowsError(try OfflineStudyArchive.decode(JSONEncoder().encode(future))) {
      XCTAssertEqual($0 as? OfflineStudyArchive.Failure, .unsupportedVersion)
    }
    XCTAssertThrowsError(try OfflineStudyArchive.decode(Data(repeating: 32, count: OfflineStudyArchive.maximumBytes + 1))) {
      XCTAssertEqual($0 as? OfflineStudyArchive.Failure, .tooLarge)
    }
  }

  func testTreeRejectsCyclesOrphansDuplicateMovesInvalidRoutesAndIllegalMoves() throws {
    var original = try OfflineStudy(pgn: "1. e4 e5 2. Nf3 Nc6 1-0")
    original.tree.visit(1)
    try original.tree.play("c7c5")
    let valid = try document(original)

    try assertInvalid(valid) { $0.tree.entries = [] }
    try assertInvalid(valid) { $0.tree.entries[0].parent = 1 }
    try assertInvalid(valid) { $0.tree.entries[0].move = "d2d4" }
    try assertInvalid(valid) { $0.tree.entries[5].parent = 5 }
    try assertInvalid(valid) { $0.tree.entries[5].parent = 6 }
    try assertInvalid(valid) { $0.tree.entries[5].parent = nil }
    try assertInvalid(valid) { $0.tree.entries[5].parent = -1 }
    try assertInvalid(valid) { $0.tree.entries[5].move = nil }
    try assertInvalid(valid) { $0.tree.entries[5].move = "e7e5" }
    try assertInvalid(valid) { $0.tree.entries[5].move = "e2e4" }
    try assertInvalid(valid) { $0.tree.entries[5].move = "a9a6" }
    try assertInvalid(valid) { $0.tree.entries[1].preferred = 4 }
    try assertInvalid(valid) { $0.tree.entries[1].preferred = -1 }
    try assertInvalid(valid) { $0.tree.entries[1].preferred = nil }
    try assertInvalid(valid) { $0.tree.entries[5].preferred = 5 }
    try assertInvalid(valid) { $0.tree.cursor = -1 }
    try assertInvalid(valid) { $0.tree.cursor = 6 }
    try assertInvalid(valid) { $0.tree.recordedEnd = 5 }
    try assertInvalid(valid) { $0.tree.recordedEnd = Int.max }
    try assertInvalid(valid) { $0.tree.recordedEnd = 0 }
  }

  func testRecordedTerminalResultsCannotBeInventedOrSwapped() throws {
    let original = try OfflineStudy(pgn: "1. f3 e5 2. g4 Qh4# 0-1")
    let valid = try document(original)
    try assertInvalid(valid) { $0.result = .white }
    try assertInvalid(valid) { $0.result = .draw }
    try assertInvalid(valid) { $0.result = .unfinished }
    try assertInvalid(valid) {
      $0.tree.entries[4].preferred = 5
      $0.tree.entries.append(.init(parent: 4, move: "a2a3", preferred: nil))
    }
  }

  func testLargestLegalTreeFitsTheByteLimitAndRestoresEveryPosition() throws {
    var original = OfflineStudy()
    let white = ["g1f3", "f3g1"]
    let black = ["g8f6", "f6g8"]
    for i in 0..<512 {
      try original.tree.play(white[i % 2])
      try original.tree.play(black[i % 2])
    }
    original.tree.rewind()
    let secondLine = ["b1c3", "b8c6", "c3b1", "c6b8"]
    for i in 0..<1023 {
      try original.tree.play(secondLine[i % 4])
    }
    XCTAssertEqual(original.tree.count, 2048)
    let data = try OfflineStudyArchive.encode(original)
    XCTAssertLessThan(data.count, OfflineStudyArchive.maximumBytes)
    let opened = try OfflineStudyArchive.decode(data)
    XCTAssertEqual(opened.tree.archive, original.tree.archive)
    XCTAssertEqual(opened.currentPosition.fen, original.currentPosition.fen)
    for id in 0..<original.tree.count {
      XCTAssertEqual(opened.tree.node(at: id)?.position.position.fen, original.tree.node(at: id)?.position.position.fen)
      XCTAssertEqual(opened.tree.node(at: id)?.position.san, original.tree.node(at: id)?.position.san)
    }

    let valid = try document(original)
    try assertInvalid(valid) { $0.tree.entries.append(.init(parent: 0, move: "e2e4", preferred: nil)) }
    try assertInvalid(valid) {
      $0.tree.entries[1024].preferred = 1025
      $0.tree.entries[1025] = .init(parent: 1024, move: "b1c3", preferred: nil)
    }
  }

  private func document(_ study: OfflineStudy) throws -> OfflineStudyArchive.Document {
    try JSONDecoder().decode(OfflineStudyArchive.Document.self, from: OfflineStudyArchive.encode(study))
  }

  private func assertInvalid(
    _ valid: OfflineStudyArchive.Document,
    change: (inout OfflineStudyArchive.Document) -> Void,
    file: StaticString = #filePath,
    line: UInt = #line
  ) throws {
    var altered = valid
    change(&altered)
    let data = try JSONEncoder().encode(altered)
    XCTAssertThrowsError(try OfflineStudyArchive.decode(data), file: file, line: line) {
      XCTAssertEqual($0 as? OfflineStudyArchive.Failure, .invalid, file: file, line: line)
    }
  }
}
