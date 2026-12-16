import ChessKit
import Foundation
import XCTest
@testable import Lichess_Board

final class OfflineStudyFileTests: XCTestCase {
  func testSelectedPGNFileRoundTripsJustTheVisibleBranch() throws {
    var original = try OfflineStudy(pgn: "[White \"Example Player\"]\n1. e4 e5 2. Nf3 Nc6 1-0")
    original.tree.visit(1)
    try original.tree.play("c7c5")
    original.tree.isFlipped = true
    let bytes = try OfflineStudyFiles.export(original, format: .selectedPGN)
    try withFolder { folder in
      let file = folder.appendingPathComponent("Example.PGN")
      try bytes.write(to: file)
      let incoming = try OfflineStudyFiles.load(file)
      var opened = incoming.applying(to: original)
      XCTAssertEqual(opened.tree.cursor, 0)
      XCTAssertTrue(opened.tree.isFlipped)
      XCTAssertEqual(opened.tree.count, 3)
      XCTAssertEqual(opened.recordedResult, "*")
      opened.tree.returnToRecordedEnd()
      XCTAssertTrue(try opened.exportSelectedLine().hasSuffix("1. e4 c5 *\n\n"))
      XCTAssertFalse(String(decoding: bytes, as: UTF8.self).contains("Example Player"))
    }
  }

  func testFullStudyFileRestoresBranchesCursorFlipAndResult() throws {
    var original = try OfflineStudy(pgn: "1. f3 e5 2. g4 Nc6 1-0")
    original.tree.back()
    try original.tree.play("d8h4")
    original.tree.isFlipped = true
    let bytes = try OfflineStudyFiles.export(original, format: .fullStudy)
    try withFolder { folder in
      let file = folder.appendingPathComponent("Study.json")
      try bytes.write(to: file)
      let incoming = try OfflineStudyFiles.load(file)
      let reopened = incoming.applying(to: OfflineStudy())
      XCTAssertEqual(reopened.tree.archive, original.tree.archive)
      XCTAssertEqual(reopened.recordedResult, "1-0")
      XCTAssertTrue(try reopened.exportSelectedLine().hasSuffix("2. g4 Qh4# 0-1\n\n"))
      XCTAssertEqual(try OfflineStudyFiles.export(reopened, format: .fullStudy), bytes)
    }
  }

  func testCommonTextEncodingsAndLineEndingsLoadEquivalently() throws {
    let pgn = "[Event \"Échecs\"]\r\n[Result \"*\"]\r\n1. d4 Nf6 *\r\n"
    let little = try XCTUnwrap(pgn.data(using: .utf16LittleEndian))
    let big = try XCTUnwrap(pgn.data(using: .utf16BigEndian))
    let samples = [Data(pgn.utf8), Data("\u{feff}".utf8) + Data(pgn.utf8), Data([0xff, 0xfe]) + little, Data([0xfe, 0xff]) + big]
    for sample in samples {
      let imported = try OfflineStudyFiles.decode(sample, format: .selectedPGN)
      XCTAssertEqual(imported.study.tree.cursor, 0)
      XCTAssertEqual(imported.study.tree.node(at: 2)?.move, "g8f6")
      XCTAssertEqual(imported.study.recordedResult, "*")
    }
  }

  func testInvalidEncodingAndMismatchedFormatsAreRejected() throws {
    for bytes in [
      Data([0xff, 0x00, 0x01]),
      Data("1. e4 {marker\u{0}} *".utf8)
    ] {
      XCTAssertThrowsError(try OfflineStudyFiles.decode(bytes, format: .selectedPGN)) {
        XCTAssertEqual($0 as? OfflineStudyFiles.Failure, .invalidText)
      }
    }
    let pgn = Data("1. e4 e5 *".utf8)
    let archive = try OfflineStudyFiles.export(OfflineStudy(), format: .fullStudy)
    XCTAssertThrowsError(try OfflineStudyFiles.decode(pgn, format: .fullStudy))
    XCTAssertThrowsError(try OfflineStudyFiles.decode(archive, format: .selectedPGN))
    XCTAssertThrowsError(try OfflineStudyFiles.export(OfflineStudy(), format: .selectedPGN))
  }

  func testRejectsNonFilesWrongExtensionsAndOverLimitReads() throws {
    try withFolder { folder in
      let target = folder.appendingPathComponent("Game.txt")
      try Data("1. d4 Nf6 *".utf8).write(to: target)
      XCTAssertEqual(try OfflineStudyFiles.load(target).study.recordedResult, "*")

      let unsupported = folder.appendingPathComponent("Game.bin")
      try Data().write(to: unsupported)
      XCTAssertThrowsError(try OfflineStudyFiles.load(unsupported)) {
        XCTAssertEqual($0 as? OfflineStudyFiles.Failure, .unsupportedType)
      }
      let alias = folder.appendingPathComponent("Alias.pgn")
      try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: target)
      XCTAssertThrowsError(try OfflineStudyFiles.load(alias)) {
        XCTAssertEqual($0 as? OfflineStudyFiles.Failure, .notRegularFile)
      }
      let directory = folder.appendingPathComponent("Folder.pgn", isDirectory: true)
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
      XCTAssertThrowsError(try OfflineStudyFiles.load(directory)) {
        XCTAssertEqual($0 as? OfflineStudyFiles.Failure, .notRegularFile)
      }
      let oversized = folder.appendingPathComponent("Too Large.json")
      try Data(repeating: 32, count: OfflineStudyArchive.maximumBytes + 1).write(to: oversized)
      XCTAssertThrowsError(try OfflineStudyFiles.load(oversized)) {
        XCTAssertEqual($0 as? OfflineStudyFiles.Failure, .tooLarge)
      }
      let overPGNLimit = Data(repeating: 32, count: OfflineStudy.maximumPGNBytes + 1)
      XCTAssertThrowsError(try OfflineStudyFiles.decode(overPGNLimit, format: .selectedPGN)) {
        XCTAssertEqual($0 as? OfflineStudy.PGNError, .tooLarge)
      }
    }
  }

  func testCoordinatedTemporaryNameStillUsesSelectedFileFormat() throws {
    try withFolder { folder in
      let coordinated = folder.appendingPathComponent("Provider Temporary File")
      try Data("1. e4 e5 *".utf8).write(to: coordinated)
      XCTAssertThrowsError(try OfflineStudyFiles.load(coordinated))
      let pgn = try OfflineStudyFiles.load(coordinated, expectedFormat: .selectedPGN)
      XCTAssertEqual(pgn.study.tree.node(at: 2)?.move, "e7e5")
      XCTAssertThrowsError(try OfflineStudyFiles.load(coordinated, expectedFormat: .fullStudy))
    }
  }

  func testDamagedExternalFilesLeaveBothOpenAndInternalSavedStudiesUnchanged() throws {
    try withFolder { folder in
      let store = OfflineStudyStore(directory: folder.appendingPathComponent("Saved", isDirectory: true))
      let saved = try OfflineStudy(pgn: "1. d4 d5 *")
      try store.save(saved)
      let previous = try Data(contentsOf: store.file)
      var session = OfflineStudySession()
      try session.replace(withPGN: "1. e4 e5 *")
      session.forward()
      try session.select(Square("e7"))
      let active = session.study.tree.archive

      let damagedArchive = folder.appendingPathComponent("Damaged.json")
      try Data(previous.dropLast()).write(to: damagedArchive)
      let invalidPGN = folder.appendingPathComponent("Damaged.pgn")
      try Data("1. e5 *".utf8).write(to: invalidPGN)
      for file in [damagedArchive, invalidPGN] {
        XCTAssertThrowsError(try apply(file, to: &session))
        XCTAssertEqual(session.study.tree.archive, active)
        XCTAssertEqual(session.selectedSquare, Square("e7"))
        XCTAssertEqual(try Data(contentsOf: store.file), previous)
      }

      let valid = folder.appendingPathComponent("Different.pgn")
      try Data("1. f3 e5 *".utf8).write(to: valid)
      XCTAssertNoThrow(try apply(valid, to: &session))
      XCTAssertEqual(session.study.tree.cursor, 0)
      XCTAssertEqual(session.study.tree.node(at: 1)?.move, "f2f3")
      XCTAssertEqual(try Data(contentsOf: store.file), previous)
    }
  }

  private func apply(_ file: URL, to session: inout OfflineStudySession) throws {
    let incoming = try OfflineStudyFiles.load(file)
    session.restore(incoming.applying(to: session.study))
  }

  private func withFolder(_ check: (URL) throws -> Void) throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    try check(directory)
  }
}
