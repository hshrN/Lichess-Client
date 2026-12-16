import Foundation
import XCTest
@testable import Lichess_Board

final class FullStudyPGNTests: XCTestCase {
  func testAllTwentyHistoricalGamesRetainFullTreeAndFinalPositions() throws {
    XCTAssertEqual(PGN1886Games.games.count, 20)
    for (index, score) in PGN1886Games.games.enumerated() {
      let original = try OfflineStudy(pgn: score)
      let reopened = try checkRoundTrip(original, label: "1886 match game \(index + 1)")
      XCTAssertEqual(reopened.currentPosition.fen, PGN1886Games.finalPositions[index])
      XCTAssertEqual(try reopened.exportSelectedLine(), try original.exportSelectedLine())
    }
  }

  func testFiveAnnotatedGamesRetainFourLevelsOfVariations() throws {
    XCTAssertEqual(annotatedGames.count, 5)
    for (index, score) in annotatedGames.enumerated() {
      let original = try OfflineStudy(pgn: score)
      let label = "Annotated opening \(index + 1)"
      XCTAssertGreaterThanOrEqual(try branchingDepth(original), 4, label)
      XCTAssertFalse(original.tree.node(at: 0)?.trailing.isEmpty ?? true, label)
      let reopened = try checkRoundTrip(original, label: label)
      let saved = try OfflineStudyArchive.decode(OfflineStudyArchive.encode(reopened))
      XCTAssertEqual(try fingerprint(saved), try fingerprint(original), label)
      let selected = try original.exportSelectedLine()
      XCTAssertFalse(selected.contains("{"), label)
      XCTAssertFalse(selected.contains("$"), label)
      XCTAssertFalse(selected.contains("("), label)
    }
  }

  func testCommentPositionsAndSymbolsSurviveCanonicalExport() throws {
    let source = """
      {Study begins — chess commentary}
      1. {Before White} e4! {First note} $14 {Second note} ?!
      1... e5 ; semicolon comment has } and a (variation marker)
      (1... {Before the Sicilian} c5?? 2. Nf3 $255)
      2. Nf3 Nc6 * {After result}
      """
    let study = try OfflineStudy(pgn: source)
    XCTAssertEqual(study.tree.node(at: 0)?.trailing, [.comment("Study begins — chess commentary")])
    XCTAssertEqual(study.tree.node(at: 1)?.leading, [.comment("Before White")])
    XCTAssertEqual(study.tree.node(at: 1)?.trailing, [
      .nag(1), .comment("First note"), .nag(14), .comment("Second note"), .nag(6)
    ])
    XCTAssertEqual(study.tree.node(at: 2)?.trailing, [.comment(" semicolon comment has } and a (variation marker)")])
    let choice = try XCTUnwrap(study.tree.node(at: 1)?.children.last)
    XCTAssertEqual(study.tree.node(at: choice)?.leading, [.comment("Before the Sicilian")])
    XCTAssertEqual(study.tree.node(at: choice)?.trailing, [.nag(4)])
    XCTAssertEqual(study.closingComments, ["After result"])

    let text = try study.exportFullPGN()
    XCTAssertTrue(text.contains("e4 $1"))
    XCTAssertTrue(text.contains("c5 $4"))
    XCTAssertTrue(text.contains("$255"))
    XCTAssertTrue(text.contains(";\u{20}semicolon comment has }"))
    _ = try checkRoundTrip(study, label: "annotation order and placement")
  }

  func testWholePGNPreservesCursorFlipPreferencesAndRecordedResultOnFileReopen() throws {
    var study = try OfflineStudy(pgn: "1. f3 e5 2. g4 *")
    try study.tree.play("d8h4")
    study.tree.back()
    try study.tree.play("b8c6")
    study.tree.isFlipped = true
    let text = try study.exportFullPGN()
    XCTAssertTrue(text.contains("[Result \"0-1\"]"))
    XCTAssertTrue(text.contains("[LichessStudyChoices1"))
    let file = try OfflineStudyFiles.decode(Data(text.utf8), format: .selectedPGN)
    XCTAssertEqual(file.format, .fullPGN)
    let imported = file.applying(to: OfflineStudy())
    XCTAssertEqual(try fingerprint(imported), try fingerprint(study))
    XCTAssertEqual(imported.recordedResult, "*")
    XCTAssertEqual(imported.tree.current.move, "b8c6")
    XCTAssertTrue(imported.tree.isFlipped)

    var pasted = OfflineStudySession()
    try pasted.replace(withPGN: text)
    XCTAssertEqual(try fingerprint(pasted.study), try fingerprint(study))
    XCTAssertEqual(try OfflineStudyFiles.export(imported, format: .fullPGN), Data(text.utf8))
  }

  func testMalformedFullPGNReportsClearErrorAndKeepsActiveStudy() throws {
    var session = OfflineStudySession()
    try session.replace(withPGN: "1. d4 {Existing study} d5 *")
    let before = try fingerprint(session.study)
    let broken = [
      "1. e4 {Unclosed annotation e5 *",
      "1. e4 (1. d4! d5",
      "1. e4 $256 e5 *",
      "[LichessStudyState \"1 999 0 1 *\"]\n1. e4 e5 *",
      "[LichessStudyState \"1 2 0 2 *\"]\n[LichessStudyChoices1 \"0:2\"]\n1. e4 e5 *",
      "[LichessStudyState \"1 2 0 2 *\"]\n[LichessStudyChoices2 \"0:1\"]\n1. e4 e5 *"
    ]
    for score in broken {
      XCTAssertThrowsError(try session.replace(withPGN: score)) {
        XCTAssertEqual($0 as? OfflineStudy.PGNError, .malformed, score)
        XCTAssertTrue($0.localizedDescription.hasPrefix("The PGN"), score)
      }
      XCTAssertEqual(try fingerprint(session.study), before)
    }
  }

  func testOrdinaryPGNStillIgnoresImportedPlayerHeaders() throws {
    let study = try OfflineStudy(pgn: "[White \"Not a stored tag\"]\n1. e4 {Visible comment} e5 *")
    let full = try study.exportFullPGN()
    XCTAssertTrue(full.contains("{Visible comment}"))
    XCTAssertFalse(full.contains("Not a stored tag"))
    let file = try OfflineStudyFiles.decode(Data("1. e4 {Visible comment} e5 *".utf8), format: .selectedPGN)
    XCTAssertEqual(file.study.tree.cursor, 0)
    XCTAssertEqual(file.study.tree.node(at: 1)?.trailing, [.comment("Visible comment")])
  }

  private func checkRoundTrip(_ study: OfflineStudy, label: String) throws -> OfflineStudy {
    let export = try study.exportFullPGN()
    let reopened = try OfflineStudy(pgn: export)
    XCTAssertEqual(try fingerprint(reopened), try fingerprint(study), label)
    XCTAssertEqual(try reopened.exportFullPGN(), export, label)
    return reopened
  }

  private func branchingDepth(_ study: OfflineStudy) throws -> Int {
    func count(_ node: Int, depth: Int) throws -> Int {
      let children = try XCTUnwrap(study.tree.node(at: node)).children
      var deepest = depth
      for (index, child) in children.enumerated() {
        deepest = max(deepest, try count(child, depth: depth + (index == 0 ? 0 : 1)))
      }
      return deepest
    }
    return try count(0, depth: 0)
  }

  private struct Shape: Equatable {
    struct Node: Equatable {
      let move: String?
      let fen: String
      let links: [Int]
      let preferred: Int?
      let leading: [StudyAnnotation]
      let trailing: [StudyAnnotation]
    }

    let nodes: [Node]
    let cursor: Int
    let recordedEnd: Int
    let recordedResult: String?
    let flipped: Bool
    let closing: [String]
  }

  private func fingerprint(_ study: OfflineStudy) throws -> Shape {
    let tree = study.tree
    let order = tree.orderedPGNNodes
    let ordinal = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($0.element, $0.offset) })
    let nodes = try order.map { id -> Shape.Node in
      let item = try XCTUnwrap(tree.node(at: id))
      return try Shape.Node(
        move: item.move, fen: item.position.position.fen,
        links: item.children.map { try XCTUnwrap(ordinal[$0]) },
        preferred: item.preferred.flatMap { ordinal[$0] }, leading: item.leading, trailing: item.trailing
      )
    }
    return try Shape(
      nodes: nodes, cursor: XCTUnwrap(ordinal[tree.cursor]), recordedEnd: XCTUnwrap(ordinal[tree.recordedEnd]),
      recordedResult: study.recordedResult, flipped: tree.isFlipped, closing: study.closingComments
    )
  }

  private let annotatedGames = [
    """
    {King pawn: first choice}
    1. e4 e5 (1... {The Sicilian} c5! 2. Nf3 d6
      (2... Nc6? 3. d4 cxd4
        (3... e6!? 4. Nc3 Nf6 (4... d5?! 5. exd5 {Open centre} exd5) 5. Bb5)
        4. Nxd4) 3. d4) 2. Nf3 Nc6 {Development} * {End of example}
    """,
    """
    {Queen pawn: accepting the gambit}
    1. d4 d5 2. c4 e6 (2... dxc4!? 3. Nf3 Nf6
      (3... a6 4. e3 b5
        (4... c5! 5. Bxc4 Nc6 (5... e6 $146 6. O-O {King is safe}) 6. Nc3) 5. a4) 4. e3)
    3. Nc3 Nf6 *
    """,
    """
    {English: counters in the centre}
    1. c4 e5 (1... c5 $13 2. Nc3 Nc6
      (2... Nf6 3. g3 g6 (3... d5? 4. cxd5 Nxd5
        (4... e6?! 5. Bg2 {Fianchetto first} exd5) 5. Bg2) 4. Bg2) 3. g3)
    2. Nc3 Nf6 *
    """,
    """
    {Réti: quiet development}
    1. Nf3 d5 2. g3 Nf6 (2... c5 3. Bg2 Nc6
      (3... Nf6 4. O-O g6 (4... e6 5. d3 Be7
        (5... Bd6 6. e4 {White takes space} O-O!) 6. e4) 5. d3) 4. O-O)
    3. Bg2 g6 *
    """,
    """
    {Caro-Kann: an early pin}
    1. e4 c6 2. d4 d5 3. Nc3 dxe4 (3... e6 4. Nf3 Bb4
      (4... Nf6 5. e5 Nfd7 (5... Ne4 6. Bd3 Nxc3
        (6... Be7 7. O-O $220 {Keep developing}) 7. bxc3) 6. Bd3) 5. Bd3)
    4. Nxe4 Bf5 *
    """
  ]
}
