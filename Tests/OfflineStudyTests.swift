import ChessKit
import XCTest
@testable import Lichess_Board

final class OfflineStudyTests: XCTestCase {
  func testMainLinesMatchSANAndIndependentBoardPlacements() throws {
    let lines = [
      ("1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 4. Ba4 Nf6 5. O-O 1-0", "r1bqkb1r/1ppp1ppp/p1n2n2/4p3/B3P3/5N2/PPPP1PPP/RNBQ1RK1"),
      ("1. d4 d5 2. Nc3 Nc6 3. Bf4 Bf5 4. Qd2 Qd7 5. O-O-O O-O-O 1/2-1/2", "2kr1bnr/pppqpppp/2n5/3p1b2/3P1B2/2N5/PPPQPPPP/2KR1BNR"),
      ("1. a4 h5 2. a5 h4 3. a6 h3 4. axb7 hxg2 5. bxa8=N 1-0", "Nnbqkbnr/p1ppppp1/8/8/8/8/1PPPPPpP/RNBQKBNR"),
      ("1. e4 a6 2. e5 d5 3. exd6 1/2-1/2", "rnbqkbnr/1pp1pppp/p2P4/8/8/8/PPPP1PPP/RNBQKBNR"),
      ("1. Nf3 d5 2. d4 Nf6 3. Nbd2 1-0", "rnbqkb1r/ppp1pppp/5n2/3p4/3P4/5N2/PPPNPPPP/R1BQKB1R"),
      ("1. e4 d5 2. Bb5+ c6 1-0", "rnbqkbnr/pp2pppp/2p5/1B1p4/4P3/8/PPPP1PPP/RNBQK1NR"),
      ("1. f3 e5 2. g4 Qh4# 0-1", "rnb1kbnr/pppp1ppp/8/4p3/6Pq/5P2/PPPPP2P/RNBQKBNR"),
      ("1. a3 e5 2. a4 e4 3. d4 exd3 4. cxd3 1-0", "rnbqkbnr/pppp1ppp/8/8/P7/3P4/1P2PPPP/RNBQKBNR"),
      ("1. e3 a5 2. Qh5 Ra6 3. Qxa5 h5 4. Qxc7 Rah6 5. h4 f6 6. Qxd7+ Kf7 7. Qxb7 Qd3 8. Qxb8 Qh7 9. Qxc8 Kg6 10. Qe6 1/2-1/2", "5bnr/4p1pq/4Qpkr/7p/7P/4P3/PPPP1PP1/RNB1KBNR")
    ]
    for (line, placement) in lines {
      let study = try OfflineStudy(pgn: "[White \"Example Player\"]\n\n{Fixture note} \(line)")
      let exported = try study.exportSelectedLine()
      XCTAssertFalse(exported.contains("Example Player"))
      XCTAssertFalse(exported.contains("Fixture note"))
      let body = exported.components(separatedBy: "\n\n")[1]
      XCTAssertEqual(body.split(whereSeparator: \.isWhitespace).joined(separator: " "), line)
      let fen = study.currentPosition.fen
      XCTAssertEqual(String(fen.prefix(while: { $0 != " " })), placement)
      let restored = try OfflineStudy(pgn: exported)
      XCTAssertEqual(restored.currentPosition.fen, fen)
      XCTAssertEqual(restored.tree.selectedLine, study.tree.selectedLine)
    }
  }

  func testTranspositionsAndExtensionsDoNotInheritImportedResult() throws {
    for score in ["1-0", "0-1", "1/2-1/2"] {
      var study = try OfflineStudy(pgn: "1. Nf3 Nf6 2. Nc3 Nc6 \(score)")
      let original = try study.exportSelectedLine()
      let originalFEN = study.currentPosition.fen
      study.tree.rewind()
      for move in ["b1c3", "b8c6", "g1f3", "g8f6"] { try study.tree.play(move) }
      XCTAssertEqual(study.currentPosition.fen, originalFEN)
      XCTAssertTrue(try study.exportSelectedLine().hasSuffix("1. Nc3 Nc6 2. Nf3 Nf6 *\n\n"))
      study.tree.back()
      study.tree.forward()
      XCTAssertTrue(try study.exportSelectedLine().hasSuffix("*\n\n"))
      study.tree.returnToRecordedEnd()
      XCTAssertEqual(try study.exportSelectedLine(), original)
      try study.tree.play("e2e4")
      XCTAssertTrue(try study.exportSelectedLine().hasSuffix("3. e4 *\n\n"))
      study.tree.back()
      XCTAssertEqual(try study.exportSelectedLine(), original)
    }
  }

  func testIllegalUCILeavesSnapshotUntouched() throws {
    var study = try OfflineStudy(recorded: ["e2e4", "e7e5"])
    let original = study.currentPosition.fen
    for bad in ["e7e5", "e1g1", "g1f3q", "i2e4", "e2e2", "a1a9", "0000"] {
      XCTAssertThrowsError(try study.tree.play(bad))
      XCTAssertEqual(study.currentPosition.fen, original)
      XCTAssertEqual(study.tree.count, 3)
    }
  }

  func testSelectedVariationResultIsNotInherited() throws {
    var study = try OfflineStudy(pgn: "1. f3 e5 2. g4 Nc6 1-0")
    study.tree.back()
    try study.tree.play("d8f6")
    let unfinished = try study.exportSelectedLine()
    XCTAssertTrue(unfinished.contains("1. f3 e5 2. g4 Qf6 *"))
    let reopened = try OfflineStudy(pgn: unfinished)
    XCTAssertEqual(reopened.recordedResult, "*")
    XCTAssertEqual(reopened.currentPosition.fen, study.currentPosition.fen)
    XCTAssertEqual(try reopened.exportSelectedLine(), unfinished)
    study.tree.back()
    try study.tree.play("d8h4")
    XCTAssertTrue(try study.exportSelectedLine().contains("1. f3 e5 2. g4 Qh4# 0-1"))
    XCTAssertThrowsError(try study.tree.play("a2a3"))
    study.tree.returnToRecordedEnd()
    XCTAssertTrue(try study.exportSelectedLine().contains("1. f3 e5 2. g4 Nc6 1-0"))
    study.tree.rewind()
    XCTAssertThrowsError(try study.exportSelectedLine())
  }

  func testAnnotationsAndNumbersNormalizeWithoutCopyingMetadata() throws {
    let pgn = "\u{feff}%discard this line\r\n[Event \"Chess ♔\"]\r\n[Result \"1-0\"]\r\n1.e4!$1 { [%clk 0:04:58] } 1...e5 ; comment\n2.Nf3 Nc6 3.Bb5 a6 4.Ba4 Nf6 5.0-0!? 1-0"
    let study = try OfflineStudy(pgn: pgn)
    XCTAssertEqual(study.tree.selectedLine.joined(separator: " "), "e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1")
    let text = try study.exportSelectedLine()
    XCTAssertTrue(text.hasSuffix("1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 4. Ba4 Nf6 5. O-O 1-0\n\n"))
    XCTAssertFalse(text.contains("clk"))
    XCTAssertFalse(text.contains("♔"))
    for line in ["1 .e4 1 ...e5 2 . Nf3 2 ... Nc6", "1 e4 1 e5 2 Nf3 2 Nc6", "1 . e4 1. . . e5 2.Nf3 2\n...Nc6"] {
      XCTAssertTrue(try OfflineStudy(pgn: line + " 1-0").exportSelectedLine().contains("1. e4 e5 2. Nf3 Nc6 1-0"))
    }
  }

  func testUnsupportedOrInvalidInputDoesNotCreateStudy() {
    let bad = [
      "", "1.e5 1-0", "1.e4oops 1-0", "1.e4# 1-0", "1.e4+ 1-0", "1.e4 ♞ 0-1",
      "1.e4 (1.d4) 1-0", "[Variant \"Atomic\"]\n1.e4 1-0", "[FEN \"x\"]\n1.e4 1-0",
      "[SetUp \"1\"]\n1.e4 1-0", "[Event \"x\" \"y\"]\n1.e4 1-0", "1.e4 {bad 1-0",
      "2.e4 1-0", "1.e4 1... 1-0", "1.e4$300 1-0", "1.e4 1...e4 1-0", "1-0",
      "1.f3 e5 2.g4 Qh4# 1-0", "[Result \"1-0\"]\n1.e4 0-1", "1.e4", "*", "[Result \"*\"]\n1.e4 1-0", "[Result \"1-0\"]\n1.e4 *",
      "1.f3 e5 2.g4 Qh4# *", "1.e4 * 1...e5",
      "1.e4 1-0 1.d4 0-1", "1.e4 1-0\n[Event \"Second\"]", "1.Nf3 d5 2.d4 Nf6 3.Nd2 1-0",
      "1.0-0 1-0", "1.e4 e5 2.Nf3 Nc6 3.Bb5 a6 4.Ba4 Nf6 5.0-0+ 1-0"
    ]
    for text in bad {
      XCTAssertThrowsError(try OfflineStudy(pgn: text), text)
    }
  }

  func testUnfinishedStudyCanContinueAfterExportAndImport() throws {
    var study = try OfflineStudy(recorded: ["d2d4", "g8f6", "c2c4"])
    let firstExport = try study.exportSelectedLine()
    XCTAssertTrue(firstExport.contains("[Result \"*\"]"))
    XCTAssertTrue(firstExport.hasSuffix("1. d4 Nf6 2. c4 *\n\n"))
    var restored = try OfflineStudy(pgn: firstExport)
    XCTAssertEqual(restored.tree.selectedLine, study.tree.selectedLine)
    XCTAssertEqual(restored.currentPosition.fen, study.currentPosition.fen)
    XCTAssertEqual(try restored.exportSelectedLine(), firstExport)
    try restored.tree.play("e7e6")
    try study.tree.play("e7e6")
    XCTAssertEqual(restored.currentPosition.fen, study.currentPosition.fen)
    XCTAssertEqual(try restored.exportSelectedLine(), try study.exportSelectedLine())
  }

  func testBoundedInputAndLineWrapping() throws {
    XCTAssertThrowsError(try OfflineStudy(pgn: String(repeating: " ", count: 131073))) {
      XCTAssertEqual($0 as? OfflineStudy.PGNError, .tooLarge)
    }
    let moves = String(repeating: "Nf3 Nf6 Ng1 Ng8 ", count: 256)
    let long = try OfflineStudy(pgn: moves + "1/2-1/2")
    XCTAssertEqual(long.tree.current.ply, 1024)
    XCTAssertTrue(try long.exportSelectedLine().split(separator: "\n").allSatisfy { $0.count <= 79 })
    XCTAssertThrowsError(try OfflineStudy(pgn: moves + "Nf3 1/2-1/2")) {
      XCTAssertEqual($0 as? OfflineStudy.PGNError, .tooLarge)
    }
  }

  func testBothSidesPromoteAndKeepCorrectUCI() throws {
    for white in ["Q", "R", "B", "N"] {
      for black in ["Q", "R", "B", "N"] {
        let input = "1.a4 h5 2.a5 h4 3.a6 h3 4.axb7 hxg2 5.bxa8=\(white) gxh1=\(black) 1/2-1/2"
        let study = try OfflineStudy(pgn: input)
        XCTAssertEqual(Array(study.tree.selectedLine.suffix(2)), ["b7a8\(white.lowercased())", "g2h1\(black.lowercased())"])
        let restored = try OfflineStudy(pgn: study.exportSelectedLine())
        XCTAssertEqual(restored.currentPosition.fen, study.currentPosition.fen)
      }
    }
  }
}
