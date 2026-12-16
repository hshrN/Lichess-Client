import ChessKit
import Foundation
import XCTest
@testable import Lichess_Board

final class StudyFENTests: XCTestCase {
  func testAtLeastFifteenIndependentLegalPositionsRoundTripEveryField() throws {
    let fixtures = PGN1886Games.finalPositions + [
      Position.standard.fen,
      "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1",
      "r3k2r/8/8/8/8/8/8/R3K2R b Kq - 12 28",
      "4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 23",
      "4k3/8/8/8/3Pp3/8/8/4K3 b - d3 0 23",
      "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq e3 0 1",
      "rnbqkbnr/pppp1ppp/8/4p3/8/5N2/PPPPPPPP/RNBQKB1R w KQkq e6 0 2",
      "k3r3/8/8/3pP3/8/8/8/4K3 w - d6 0 42",
      "4k3/8/8/8/8/8/4r3/4K3 w - - 5 23",
      "7k/6Q1/5K2/8/8/8/8/8 b - - 0 54",
      "7k/5K2/6Q1/8/8/8/8/8 b - - 0 54"
    ]
    XCTAssertEqual(Set(fixtures).count, 31)
    for fen in fixtures {
      let fromText = try OfflineStudy(fen: " \t" + fen + "\n")
      XCTAssertEqual(fromText.exportFEN(), fen)
      let bytes = try OfflineStudyFiles.export(fromText, format: .fen)
      XCTAssertEqual(bytes, Data((fen + "\n").utf8))
      let fromFile = try OfflineStudyFiles.decode(bytes, format: .fen)
      XCTAssertEqual(fromFile.study.exportFEN(), fen)
      let reopened = try OfflineStudyArchive.decode(OfflineStudyArchive.encode(fromFile.study))
      XCTAssertEqual(reopened.exportFEN(), fen)
    }
  }

  func testRefusesWrongKingCountsAndPawnsOnEitherBackRankWithClearMessages() {
    for fen in [
      "8/8/8/8/8/8/8/4K3 w - - 0 1",
      "4k3/8/8/8/8/8/8/4KK2 w - - 0 1",
      "3kk3/8/8/8/8/8/8/4K3 b - - 0 1",
      "4k3/8/8/8/8/8/8/8 b - - 0 1"
    ] {
      expect(.kingCount, text: "exactly one white king and one black king", fen)
    }
    for fen in [
      "P3k3/8/8/8/8/8/8/4K3 w - - 0 1",
      "4k3/8/8/8/8/8/8/4K2P b - - 0 1",
      "p3k3/8/8/8/8/8/8/4K3 b - - 0 1",
      "4k3/8/8/8/8/8/8/4K2p w - - 0 1"
    ] {
      expect(.pawnOnBackRank, text: "first or eighth rank", fen)
    }
  }

  func testRefusesEitherInactiveKingInCheckAndAdjacentKings() {
    for fen in [
      "4k3/4R3/8/8/8/8/8/4K3 w - - 0 1",
      "4k3/8/8/8/8/8/4r3/4K3 b - - 0 1",
      "4k3/2N5/8/8/8/8/8/4K3 w - - 0 1",
      "6k1/7P/8/8/8/8/8/4K3 w - - 0 1",
      "4k3/8/2B5/8/8/8/8/4K3 w - - 0 1",
      "8/8/8/8/8/8/4k3/4K3 w - - 0 1"
    ] {
      expect(.sideNotToMoveInCheck, text: "side that just moved", fen)
    }
  }

  func testRefusesImpossibleCastlingRights() {
    for fen in [
      "4k3/8/8/8/8/8/8/4K3 w K - 0 1",
      "4k3/8/8/8/8/8/8/R4K2 w Q - 0 1",
      "4k2R/8/8/8/8/8/8/4K3 b k - 0 1",
      "4k2r/8/8/8/8/8/8/4K2R b KK - 0 1",
      "4k2r/8/8/8/8/8/8/4K2R b Kx - 0 1"
    ] {
      expect(.castlingRights, text: "matching king and rook", fen)
    }
  }

  func testRefusesImpossibleEnPassantRightsButDoesNotDemandACapture() throws {
    for fen in [
      "4k3/8/8/3pP3/8/8/8/4K3 w - d3 0 10",
      "4k3/8/8/4P3/8/8/8/4K3 w - d6 0 10",
      "4k3/8/8/3PP3/8/8/8/4K3 w - d6 0 10",
      "4k3/8/3n4/3pP3/8/8/8/4K3 w - d6 0 10",
      "4k3/3n4/8/3pP3/8/8/8/4K3 w - d6 0 10",
      "4k3/8/8/3pP3/8/8/8/4K3 w - d6 1 10",
      "4k3/8/8/3pP3/8/8/8/4K3 w - i6 0 10",
      "7k/8/4K3/3p4/8/8/8/8 w - d6 0 2"
    ] {
      expect(.enPassantRights, text: "two-square pawn move", fen)
    }

    var atRest = OfflineStudySession()
    try atRest.replace(withFEN: "4k3/8/8/3p4/8/8/8/4K3 w - d6 0 23")
    XCTAssertTrue(atRest.study.exportFEN().hasSuffix("w - d6 0 23"))
    try atRest.replace(withFEN: "k3r3/8/8/3pP3/8/8/8/4K3 w - d6 0 42")
    try atRest.select(Square("e5"))
    XCTAssertFalse(atRest.boardState.legalTargets.contains(Square("d6")))
  }

  func testMalformedAndClockOverflowRefuseWithoutReplacingCurrentBoard() throws {
    var session = OfflineStudySession()
    try session.replace(withFEN: "4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 23")
    try session.select(Square("e5"))
    let before = session.study.tree.archive
    let fen = session.study.exportFEN()
    for text in [
      "", "8/8/8/8/8/8/8/4K2k w - - 0", "8/8/8/8/8/8/8/5K2k w - - 0 1",
      "8/8/8/8/8/8/8/4K2x w - - 0 1", "4k3/8/8/8/8/8/8/4K3 x - - 0 1",
      "4k3/8/8/8/8/8/8/4K3 w - - -1 1", "4k3/8/8/8/8/8/8/4K3 w - - 0 0",
      "4k3/8/8/8/8/8/8/4K3 w - - \(Int.max) 1",
      "4k3/8/8/8/8/8/8/4K3 w - - 0 \(Int.max)"
    ] {
      XCTAssertThrowsError(try session.replace(withFEN: text), text)
      XCTAssertEqual(session.study.tree.archive, before)
      XCTAssertEqual(session.study.exportFEN(), fen)
      XCTAssertEqual(session.selectedSquare, Square("e5"))
    }
  }

  func testBlackSetupPlaysOnlyLegalMovesAndSurvivesBothPGNAndSavedStudies() throws {
    let start = "4k3/8/8/8/3Pp3/8/8/4K3 b - d3 0 23"
    var session = OfflineStudySession()
    try session.replace(withFEN: start)
    XCTAssertTrue(session.hasStudy)
    XCTAssertFalse(session.hasMoves)
    try session.select(Square("d4"))
    XCTAssertNil(session.selectedSquare)
    try session.select(Square("e4"))
    XCTAssertEqual(session.boardState.legalTargets, [Square("e3"), Square("d3")])
    try session.select(Square("e2"))
    XCTAssertEqual(session.study.exportFEN(), start)
    try session.select(Square("e4"))
    try session.select(Square("d3"))
    XCTAssertEqual(session.line.map(\.notation), ["23… exd3"])
    let finalFEN = "4k3/8/8/8/8/3p4/8/4K3 w - - 0 24"
    XCTAssertEqual(session.study.exportFEN(), finalFEN)

    for pgn in [try session.exportSelectedLine(), try session.study.exportFullPGN()] {
      XCTAssertTrue(pgn.contains("[SetUp \"1\"]\n[FEN \"\(start)\"]"))
      XCTAssertTrue(pgn.contains("23... exd3"))
      var reopened = try OfflineStudy(pgn: pgn)
      XCTAssertEqual(reopened.exportFEN(), finalFEN)
      reopened.tree.rewind()
      XCTAssertEqual(reopened.exportFEN(), start)
    }

    let saved = try OfflineStudyArchive.encode(session.study)
    let opened = try OfflineStudyArchive.decode(saved)
    XCTAssertEqual(opened.exportFEN(), finalFEN)
    XCTAssertEqual(opened.initialFEN, start)
    XCTAssertEqual(opened.tree.archive, session.study.tree.archive)
    let black = "[SetUp \"1\"]\n[FEN \"\(start)\"]\n\n23... exd3 {Capture} (23... e3 24. Kd1) 24. Kf2 *"
    let annotated = try OfflineStudy(pgn: black)
    let restored = try OfflineStudy(pgn: annotated.exportFullPGN())
    XCTAssertEqual(restored.tree.archive, annotated.tree.archive)
    XCTAssertThrowsError(try OfflineStudy(pgn: black.replacingOccurrences(of: "23... exd3", with: "23. exd3")))
    XCTAssertThrowsError(try OfflineStudy(pgn: black.replacingOccurrences(of: "23... exd3", with: "1... exd3")))
  }

  func testRootCheckAndTerminalStatesAreNotConfused() throws {
    var session = OfflineStudySession()
    try session.replace(withFEN: "4k3/8/8/8/8/8/4r3/4K3 w - - 5 23")
    XCTAssertEqual(session.boardState.checkedKingSquare, Square("e1"))
    XCTAssertFalse(session.isTerminal)
    try session.select(Square("e1"))
    XCTAssertTrue(session.boardState.legalTargets.contains(Square("e2")))
    try session.select(Square("e2"))
    XCTAssertEqual(session.study.tree.current.move, "e1e2")
    try session.replace(withFEN: "7k/6Q1/5K2/8/8/8/8/8 b - - 0 54")
    XCTAssertEqual(session.boardState.checkedKingSquare, Square("h8"))
    XCTAssertTrue(session.isTerminal)
    XCTAssertEqual(session.study.tree.current.position.terminalResult, "1-0")
    try session.replace(withFEN: "7k/5K2/6Q1/8/8/8/8/8 b - - 0 54")
    XCTAssertNil(session.boardState.checkedKingSquare)
    XCTAssertTrue(session.isTerminal)
    XCTAssertEqual(session.study.tree.current.position.terminalResult, "1/2-1/2")
  }

  func testVersionTwoArchiveRequiresAValidatedSetupPosition() throws {
    let start = "4k3/8/8/8/3Pp3/8/8/4K3 b - d3 0 23"
    let saved = try OfflineStudyArchive.encode(OfflineStudy(fen: start))
    var document = try JSONDecoder().decode(OfflineStudyArchive.Document.self, from: saved)
    XCTAssertEqual(document.version, 2)
    XCTAssertEqual(document.initialFEN, start)
    document.initialFEN = "4k3/8/8/8/8/8/8/4K3 w K - 0 1"
    XCTAssertThrowsError(try OfflineStudyArchive.decode(JSONEncoder().encode(document))) {
      XCTAssertEqual($0 as? OfflineStudyArchive.Failure, .invalid)
    }
    document.initialFEN = nil
    XCTAssertThrowsError(try OfflineStudyArchive.decode(JSONEncoder().encode(document))) {
      XCTAssertEqual($0 as? OfflineStudyArchive.Failure, .unsupportedVersion)
    }

    expect(.tooManyPieces, text: "eight pawns", "4k3/8/8/8/P7/8/PPPPPPPP/4K3 w - - 0 1")
  }

  func testCapturingHomeRookRemovesOnlyItsCastlingRightFromExport() throws {
    var study = try OfflineStudy(fen: "4k3/8/8/8/4b3/8/8/R3K2R b KQ - 0 30")
    try study.tree.play("e4h1")
    let exported = study.exportFEN()
    XCTAssertEqual(exported, "4k3/8/8/8/8/8/8/R3K2b w Q - 0 31")
    XCTAssertEqual(try OfflineStudy(fen: exported).exportFEN(), exported)
  }

  private func expect(
    _ failure: StudyFEN.Failure, text: String, _ fen: String, file: StaticString = #filePath, line: UInt = #line
  ) {
    XCTAssertThrowsError(try OfflineStudy(fen: fen), fen, file: file, line: line) {
      XCTAssertEqual($0 as? StudyFEN.Failure, failure, fen, file: file, line: line)
      XCTAssertTrue($0.localizedDescription.contains(text), fen, file: file, line: line)
    }
  }
}
