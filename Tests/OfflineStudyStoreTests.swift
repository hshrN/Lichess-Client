import ChessKit
import Foundation
import XCTest
@testable import Lichess_Board

final class OfflineStudyStoreTests: XCTestCase {
  func testRealDiskSaveReopensCompleteStudyAndCanUpdateTheSlot() throws {
    try withStore { store in
      var original = try OfflineStudy(pgn: "1. e4 e5 2. Nf3 Nc6 1-0")
      original.tree.visit(1)
      try original.tree.play("c7c5")
      original.tree.isFlipped = true
      try store.save(original)
      var session = OfflineStudySession()
      session.restore(try OfflineStudyStore(directory: store.directory).load())
      XCTAssertEqual(session.study.tree.archive, original.tree.archive)
      XCTAssertEqual(session.study.currentPosition.fen, original.currentPosition.fen)
      XCTAssertTrue(try session.exportSelectedLine().hasSuffix("1. e4 c5 *\n\n"))

      session.back()
      let main = try XCTUnwrap(session.continuationChoices.first?.id)
      session.visit(main)
      session.forward()
      session.forward()
      try store.save(session.study)
      let updated = try store.load()
      XCTAssertNotEqual(updated.tree.cursor, original.tree.cursor)
      XCTAssertEqual(updated.tree.count, original.tree.count)
      XCTAssertTrue(try updated.exportSelectedLine().hasSuffix("1. e4 e5 2. Nf3 Nc6 1-0\n\n"))
      XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: store.directory.path), ["study.json"])
    }
  }

  func testFailedAtomicWriterLeavesPreviousSaveAndActiveStudyUnchanged() throws {
    enum DiskError: Error { case noSpace }
    try withStore { store in
      let old = try OfflineStudy(pgn: "1. d4 d5 *")
      try store.save(old)
      let bytesBefore = try Data(contentsOf: store.file)
      let unavailable = OfflineStudyStore(directory: store.directory) { _, _ in throw DiskError.noSpace }
      var session = OfflineStudySession()
      try session.replace(withPGN: "1. e4 e5 *")
      session.forward()
      let activeBefore = session.study.tree.archive
      XCTAssertThrowsError(try unavailable.save(session.study)) {
        XCTAssertEqual($0 as? DiskError, .noSpace)
      }
      XCTAssertEqual(try Data(contentsOf: store.file), bytesBefore)
      XCTAssertEqual(try store.load().tree.archive, old.tree.archive)
      XCTAssertEqual(session.study.tree.archive, activeBefore)
    }
  }

  func testUnwritableStoreDoesNotTruncateItsExistingArchive() throws {
    try withStore { store in
      let old = try OfflineStudy(pgn: "1. c4 e5 *")
      try store.save(old)
      let bytesBefore = try Data(contentsOf: store.file)
      let manager = FileManager.default
      try manager.setAttributes([.posixPermissions: 0o500], ofItemAtPath: store.directory.path)
      defer { try? manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: store.directory.path) }
      if manager.isWritableFile(atPath: store.directory.path) {
        throw XCTSkip("This test process can bypass directory permissions.")
      }
      let replacement = try OfflineStudy(pgn: "1. d4 d5 *")
      XCTAssertThrowsError(try store.save(replacement))
      XCTAssertEqual(try Data(contentsOf: store.file), bytesBefore)
      XCTAssertEqual(try store.load().tree.archive, old.tree.archive)
    }
  }

  func testCorruptOrTruncatedSaveNeverReplacesTheOpenStudyOrItsSelection() throws {
    try withStore { store in
      var session = OfflineStudySession()
      try session.replace(withPGN: "1. e4 e5 *")
      session.forward()
      try session.select(Square("e7"))
      let initial = session.study.tree.archive
      let position = session.study.currentPosition.fen
      let data = try OfflineStudyArchive.encode(try OfflineStudy(pgn: "1. c4 e5 *"))
      for broken in [Data(data.dropLast()), Data("{}".utf8), Data(repeating: 42, count: OfflineStudyArchive.maximumBytes + 1)] {
        try broken.write(to: store.file, options: .atomic)
        XCTAssertThrowsError(try session.restore(store.load()))
        XCTAssertEqual(session.study.tree.archive, initial)
        XCTAssertEqual(session.study.currentPosition.fen, position)
        XCTAssertEqual(session.selectedSquare, Square("e7"))
        XCTAssertEqual(try Data(contentsOf: store.file), broken)
      }
    }
  }

  func testMissingDirectoryFileAndSymlinkDoNotDecodeAsEmptyStudies() throws {
    try withStore { store in
      XCTAssertThrowsError(try store.load()) {
        XCTAssertEqual($0 as? OfflineStudyStore.Failure, .notFound)
      }
      try FileManager.default.createDirectory(at: store.file, withIntermediateDirectories: false)
      XCTAssertThrowsError(try store.load()) {
        XCTAssertEqual($0 as? OfflineStudyStore.Failure, .notRegularFile)
      }
      XCTAssertThrowsError(try store.save(OfflineStudy()))
      try FileManager.default.removeItem(at: store.file)
      let other = store.directory.appendingPathComponent("other.json")
      try OfflineStudyArchive.encode(OfflineStudy()).write(to: other)
      try FileManager.default.createSymbolicLink(at: store.file, withDestinationURL: other)
      XCTAssertThrowsError(try store.load()) {
        XCTAssertEqual($0 as? OfflineStudyStore.Failure, .notRegularFile)
      }
    }
  }

  func testSuccessfulRestoreClearsStalePromotionButRetainsTheSavedCursor() throws {
    try withStore { store in
      let saved = try OfflineStudy(pgn: "1. Nf3 d5 *")
      try store.save(saved)
      var session = OfflineStudySession()
      try session.replace(withPGN: "1. a4 h5 2. a5 h4 3. a6 h3 4. axb7 hxg2 *")
      session.visit(try XCTUnwrap(session.line.last?.id))
      try session.select(Square("b7"))
      try session.select(Square("a8"))
      XCTAssertNotNil(session.pendingPromotion)
      session.restore(try store.load())
      try session.choosePromotion(.queen)
      XCTAssertNil(session.pendingPromotion)
      XCTAssertNil(session.selectedSquare)
      XCTAssertEqual(session.cursor, saved.tree.cursor)
      XCTAssertEqual(session.study.tree.archive, saved.tree.archive)
    }
  }

  func testStorageCanRunOffTheMainActor() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = OfflineStudyStore(directory: directory)
    let original = try OfflineStudy(pgn: "1. c4 e5 *")
    try await Task.detached { try store.save(original) }.value
    let reopened = try await Task.detached { try store.load() }.value
    XCTAssertEqual(reopened.tree.archive, original.tree.archive)
  }

  private func withStore(_ check: (OfflineStudyStore) throws -> Void) throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    try check(OfflineStudyStore(directory: directory))
  }
}
