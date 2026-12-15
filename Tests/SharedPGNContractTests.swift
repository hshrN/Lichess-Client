import Foundation
import XCTest
@testable import Lichess_Board

final class SharedPGNContractTests: XCTestCase {
  private struct Contract: Decodable {
    let cases: [Fixture]
    let branch: Branch
  }

  private struct Fixture: Decodable {
    let id: String
    let pgn: String
    let swift: Bool
    let rust: Bool
    let body: String
    let uci: [String]
    let placement: String
  }

  private struct Branch: Decodable {
    struct Choice: Decodable {
      let uci: String
      let body: String
    }

    let id: String
    let before: String
    let alternate: Choice
    let terminal: Choice
  }

  private func corpus() throws -> Contract {
    try JSONDecoder().decode(Contract.self, from: Data(SharedPGNFixtureData.json.utf8))
  }

  private func assertExport(_ text: String, body: String, id: String) {
    let sections = text.components(separatedBy: "\n\n")
    XCTAssertGreaterThanOrEqual(sections.count, 2, id)
    XCTAssertEqual(sections.dropFirst().first?.split(whereSeparator: \.isWhitespace).joined(separator: " "), body, id)
    if let result = body.split(separator: " ").last {
      XCTAssertEqual(sections.first, """
      [Event "Local study"]
      [Site "?"]
      [Date "????.??.??"]
      [Round "?"]
      [White "?"]
      [Black "?"]
      [Result "\(result)"]
      """, id)
    }
    XCTAssertTrue(text.split(whereSeparator: \.isNewline).allSatisfy { $0.utf8.count <= 79 }, id)
  }

  private func assertRoundTrip(_ fixture: Fixture) throws {
    let study = try OfflineStudy(pgn: fixture.pgn)
    XCTAssertEqual(study.tree.selectedLine, fixture.uci, fixture.id)
    XCTAssertEqual(study.currentPosition.fen.split(separator: " ").first.map(String.init), fixture.placement, fixture.id)
    let exported = try study.exportSelectedLine()
    assertExport(exported, body: fixture.body, id: fixture.id)
    let reopened = try OfflineStudy(pgn: exported)
    XCTAssertEqual(reopened.tree.selectedLine, fixture.uci, fixture.id)
    XCTAssertEqual(reopened.currentPosition.fen.split(separator: " ").first.map(String.init), fixture.placement, fixture.id)
    XCTAssertEqual(try reopened.exportSelectedLine(), exported, fixture.id)
  }

  func testCommonGamesShareCanonicalSelectedLineAndPosition() throws {
    let fixtures = try corpus().cases.filter { $0.swift && $0.rust }
    XCTAssertEqual(fixtures.count, 12)
    let metadata = try XCTUnwrap(fixtures.first { $0.id == "kingside-metadata" })
    XCTAssertEqual(Array(metadata.pgn.utf8.prefix(3)), [0xef, 0xbb, 0xbf])
    XCTAssertTrue(metadata.pgn.contains("\r\n"))
    for fixture in fixtures { try assertRoundTrip(fixture) }
  }

  func testBothClientsRejectUnsupportedOrInvalidInputs() throws {
    let fixtures = try corpus().cases.filter { !$0.swift && !$0.rust }
    XCTAssertEqual(fixtures.count, 15)
    for fixture in fixtures {
      XCTAssertThrowsError(try OfflineStudy(pgn: fixture.pgn), fixture.id)
    }
  }

  func testThreeResolvedParserDifferencesAreRejectedExplicitly() throws {
    let fixtures = try corpus().cases
    for id in ["reject-zero-castle", "reject-percent-directive", "reject-undotted-number"] {
      let fixture = try XCTUnwrap(fixtures.first { $0.id == id })
      XCTAssertFalse(fixture.swift, id)
      XCTAssertFalse(fixture.rust, id)
      XCTAssertThrowsError(try OfflineStudy(pgn: fixture.pgn), id)
    }
  }

  func testExplicitSelectedVariationsKeepOnlyTheirOwnResult() throws {
    let corpus = try corpus()
    let branch = corpus.branch
    let archive = try XCTUnwrap(corpus.cases.first { $0.id == branch.id })
    var study = try OfflineStudy(pgn: archive.pgn)
    let main = try study.exportSelectedLine()

    study.tree.back()
    assertExport(try study.exportSelectedLine(), body: branch.before, id: branch.id)
    try study.tree.play(branch.alternate.uci)
    let alternate = try study.exportSelectedLine()
    assertExport(alternate, body: branch.alternate.body, id: branch.id)
    XCTAssertThrowsError(try OfflineStudy(pgn: alternate))

    study.tree.back()
    try study.tree.play(branch.terminal.uci)
    let mate = try study.exportSelectedLine()
    assertExport(mate, body: branch.terminal.body, id: branch.id)
    XCTAssertEqual(try OfflineStudy(pgn: mate).tree.selectedLine.last, branch.terminal.uci)

    study.tree.returnToRecordedEnd()
    XCTAssertEqual(try study.exportSelectedLine(), main)
  }

  func testSizeAndPlyBoundaries() throws {
    let long = String(repeating: "Nf3 Nf6 Ng1 Ng8 ", count: 256)
    let study = try OfflineStudy(pgn: long + "1/2-1/2")
    XCTAssertEqual(study.tree.selectedLine.count, 1024)
    XCTAssertTrue(try study.exportSelectedLine().split(whereSeparator: \.isNewline).allSatisfy { $0.utf8.count <= 79 })
    XCTAssertThrowsError(try OfflineStudy(pgn: long + "Nf3 1/2-1/2"))
    let short = "1. e4 e5 1-0"
    let exactly = short + String(repeating: " ", count: 131072 - short.utf8.count)
    XCTAssertEqual(try OfflineStudy(pgn: exactly).tree.selectedLine.count, 2)
    XCTAssertThrowsError(try OfflineStudy(pgn: exactly + " "))
  }
}
