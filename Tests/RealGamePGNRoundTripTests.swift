import Foundation
import XCTest
@testable import Lichess_Board

final class RealGamePGNRoundTripTests: XCTestCase {
  func testAllTwenty1886MatchScoresAndAnnotatedAlternativesRoundTrip() throws {
    XCTAssertEqual(PGN1886Games.games.count, 20, PGN1886Games.source)
    for (index, score) in PGN1886Games.games.enumerated() {
      let round = index + 1
      let rawMovetext = try XCTUnwrap(score.components(separatedBy: "\n\n").last)
      let reference = movesAndResult(rawMovetext)
      var recorded: OfflineStudy
      do {
        recorded = try OfflineStudy(pgn: annotated(score, round: round))
      } catch OfflineStudy.PGNError.invalidMove(let ply) {
        let token = reference.indices.contains(ply - 1) ? reference[ply - 1] : "unknown"
        XCTFail("Game \(round), ply \(ply), move \(token) failed to import")
        continue
      } catch {
        XCTFail("Game \(round) failed to import: \(error)")
        continue
      }
      let export = try recorded.exportSelectedLine()
      let normal = try XCTUnwrap(export.components(separatedBy: "\n\n").dropFirst().first)
      let message = "1886 World Championship game \(round)"
      XCTAssertEqual(movesAndResult(normal), reference, message)
      XCTAssertEqual(recorded.tree.current.ply, reference.count - 1, message)
      XCTAssertEqual(recorded.recordedResult, reference.last, message)
      XCTAssertEqual(recorded.currentPosition.fen, PGN1886Games.finalPositions[index], message)
      XCTAssertFalse(export.contains("Fixture annotation"), message)

      if round == 13 {
        XCTAssertEqual(recorded.tree.selectedLine.dropFirst(60).first, "f3d4", message)
      }

      let reopened = try OfflineStudy(pgn: export)
      XCTAssertEqual(reopened.tree.selectedLine, recorded.tree.selectedLine, message)
      XCTAssertEqual(reopened.currentPosition.fen, recorded.currentPosition.fen, message)
      XCTAssertEqual(try reopened.exportSelectedLine(), export, message)

      if round <= 2 {
        XCTAssertGreaterThan(recorded.tree.count, recorded.tree.recordedEnd + 1, message)
        let archive = try OfflineStudyArchive.decode(OfflineStudyArchive.encode(recorded))
        XCTAssertEqual(archive.tree.archive, recorded.tree.archive, message)

        recorded.tree.visit(round == 1 ? 0 : 1)
        let expected = round == 1 ? "g1f3" : "c7c5"
        let alternative = try XCTUnwrap(recorded.tree.current.children.first { recorded.tree.node(at: $0)?.move == expected })
        let preferred = try XCTUnwrap(recorded.tree.current.preferred)
        XCTAssertNotEqual(preferred, alternative, message)
        recorded.tree.visit(alternative)
        let altExport = try recorded.exportSelectedLine()
        let altReplay = try OfflineStudy(pgn: altExport)
        XCTAssertEqual(altReplay.tree.selectedLine, recorded.tree.selectedLine, message)
        XCTAssertEqual(altReplay.recordedResult, "*", message)

        if round == 1 {
          let replies = recorded.tree.current.children.compactMap { recorded.tree.node(at: $0)?.move }
          XCTAssertEqual(replies, ["d7d5", "g8f6"], message)
        }
      }
    }
  }

  func testMalformedOrExcessivelyNestedVariationsNeverReplaceTheActiveStudy() throws {
    var session = OfflineStudySession()
    try session.replace(withPGN: "1. d4 d5 *")
    session.forward()
    let before = session.study.tree.archive
    let badScores = [
      "1. e4 (1. d4 e5 *",
      "1. e4 (1. d5) e5 *",
      "1. e4 () e5 *",
      "1. e4 (1. d4 1-0) e5 *",
      "(1. d4) 1. e4 e5 *",
      "1. e4" + String(repeating: " (1. d4", count: 33) + String(repeating: ")", count: 33) + " e5 *"
    ]
    for bad in badScores {
      XCTAssertThrowsError(try session.replace(withPGN: bad))
      XCTAssertEqual(session.study.tree.archive, before)
    }
  }

  private func annotated(_ score: String, round: Int) -> String {
    switch round {
    case 1:
      score.replacingOccurrences(of: "1.d4 d5", with: "1.d4 {Fixture annotation} (1. Nf3 d5 (1... Nf6)) d5")
    case 2:
      score.replacingOccurrences(of: "1.e4 e5", with: "1.e4 e5 {Fixture annotation} (1... c5 2. Nf3 $1)")
    default:
      score
    }
  }

  private func movesAndResult(_ text: String) -> [String] {
    text.replacingOccurrences(of: #"[0-9]+\.+"#, with: " ", options: .regularExpression)
      .split(whereSeparator: \.isWhitespace)
      .map { String($0).replacingOccurrences(of: "+", with: "").replacingOccurrences(of: "#", with: "") }
  }
}
