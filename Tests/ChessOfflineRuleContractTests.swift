import ChessKit
import XCTest
@testable import Lichess_Board

final class ChessOfflineRuleContractTests: XCTestCase {
  func testRulesLabCastlingVerifiesRookRelocationForBothColorsAndSides() throws {
    let castles = [
      ("w", "e1g1", "f1", "h1"), ("w", "e1c1", "d1", "a1"),
      ("b", "e8g8", "f8", "h8"), ("b", "e8c8", "d8", "a8")
    ]
    for (turn, token, rookEnd, rookStart) in castles {
      let fen = "r3k2r/8/8/8/8/8/8/R3K2R \(turn) KQkq - 0 1"
      let result = LichessBoardPositionBuilder.build(initialFEN: fen, movesString: token)
      XCTAssertEqual(result.moves, [token])
      XCTAssertEqual(result.board.position.piece(at: Square(rookEnd))?.kind, .rook)
      XCTAssertNil(result.board.position.piece(at: Square(rookStart)))
    }
  }

  func testRulesLabBlocksCastlingThroughCheckAndPastAPiece() throws {
    for name in ["Castle Blocked", "Castle Through Check"] {
      let scenario = try XCTUnwrap(ChessRulesScenario.defaults.first { $0.title == name })
      let illegal = LichessBoardPositionBuilder.build(initialFEN: scenario.initialFEN, movesString: "e1g1")
      XCTAssertEqual(illegal.moves, [])
      XCTAssertEqual(illegal.board.position.fen, scenario.position.fen)
      XCTAssertEqual(LichessBoardPositionBuilder.build(initialFEN: scenario.initialFEN, movesString: "e1c1").moves, ["e1c1"])
    }
  }

  func testEnPassantConsumesTheOpposingPawnAndExpiresAfterOtherMoves() throws {
    let fen = try XCTUnwrap(ChessRulesScenario.defaults.first { $0.title == "En Passant" }).initialFEN
    let capture = LichessBoardPositionBuilder.build(initialFEN: fen, movesString: "e5d6")
    XCTAssertEqual(capture.moves, ["e5d6"])
    XCTAssertNil(capture.board.position.piece(at: Square("d5")))
    XCTAssertEqual(capture.board.position.piece(at: Square("d6"))?.color, .white)
    let expired = LichessBoardPositionBuilder.build(initialFEN: fen, movesString: "e1d1 e8d8 e5d6")
    XCTAssertEqual(expired.moves, ["e1d1", "e8d8"])
    let black = LichessBoardPositionBuilder.build(initialFEN: "4k3/8/8/8/3Pp3/8/8/4K3 b - d3 0 1", movesString: "e4d3")
    XCTAssertEqual(black.moves, ["e4d3"])
    XCTAssertNil(black.board.position.piece(at: Square("d4")))
    XCTAssertEqual(black.board.position.piece(at: Square("d3"))?.color, .black)
  }

  func testEnPassantClearsFenTargetAndResetsHalfmoveClockForBothColors() {
    let fixtures = [
      ("4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1", "e5d6", "4k3/8/3P4/8/8/8/8/4K3 b - - 0 1"),
      ("4k3/8/8/8/3Pp3/8/8/4K3 b - d3 0 1", "e4d3", "4k3/8/8/8/8/3p4/8/4K3 w - - 0 2")
    ]
    for (start, move, expected) in fixtures {
      let result = LichessBoardPositionBuilder.build(initialFEN: start, movesString: move)
      XCTAssertEqual(result.moves, [move])
      XCTAssertEqual(result.board.position.fen, expected)
      XCTAssertEqual(result.board.position.clock.halfmoves, 0)
    }
  }

  func testEnPassantKeepsCheckAndCountsFollowingQuietMovesFromZero() {
    let fen = "8/4k3/8/3pP3/8/8/8/4K3 w - d6 0 1"
    let result = LichessBoardPositionBuilder.build(initialFEN: fen, movesString: "e5d6")
    XCTAssertEqual(result.board.state, .check(color: .black))
    XCTAssertEqual(result.board.position.fen, "8/4k3/3P4/8/8/8/8/4K3 b - - 0 1")

    let next = LichessBoardPositionBuilder.build(initialFEN: fen, movesString: "e5d6 e7f7 e1d1")
    XCTAssertEqual(next.moves, ["e5d6", "e7f7", "e1d1"])
    XCTAssertEqual(next.board.position.clock.halfmoves, 2)
    XCTAssertEqual(next.board.position.fen, "8/5k2/3P4/8/8/8/8/3K4 b - - 2 2")
  }

  func testEnPassantCannotExposeAKingToCheck() {
    let fen = "4k3/8/8/r4pPK/8/8/8/8 w - f6 0 1"
    let result = LichessBoardPositionBuilder.build(initialFEN: fen, movesString: "g5f6")
    XCTAssertTrue(result.moves.isEmpty)
    XCTAssertEqual(result.board.position.piece(at: Square("f5"))?.kind, .pawn)
  }

  func testEveryPromotionPieceForBothColorsWithAndWithoutCapture() {
    let pieces: [(String, Piece.Kind)] = [("q", .queen), ("r", .rook), ("b", .bishop), ("n", .knight)]
    let positions: [(String, String, String, Piece.Color)] = [
      ("4k3/P7/8/8/8/8/8/4K3 w - - 0 1", "a7a8", "a8", .white),
      ("1r2k3/P7/8/8/8/8/8/4K3 w - - 0 1", "a7b8", "b8", .white),
      ("4k3/8/8/8/8/8/p7/4K3 b - - 0 1", "a2a1", "a1", .black),
      ("4k3/8/8/8/8/8/p7/1R2K3 b - - 0 1", "a2b1", "b1", .black)
    ]
    for (fen, uci, square, color) in positions {
      for (suffix, kind) in pieces {
        let result = LichessBoardPositionBuilder.build(initialFEN: fen, movesString: uci + suffix)
        XCTAssertEqual(result.moves, [uci + suffix])
        XCTAssertEqual(result.board.position.piece(at: Square(square))?.kind, kind)
        XCTAssertEqual(result.board.position.piece(at: Square(square))?.color, color)
      }
      for suffix in ["", "k", "qq"] {
        let invalid = LichessBoardPositionBuilder.build(initialFEN: fen, movesString: uci + suffix)
        XCTAssertEqual(invalid.moves, [])
      }
    }
  }

  func testChessKitOfflineThreefoldIndicatorIsSeparateFromLiveServerStatus() {
    let cycle = "g1f3 g8f6 f3g1 f6g8"
    let twice = LichessBoardPositionBuilder.build(initialFEN: nil, movesString: cycle)
    let thrice = LichessBoardPositionBuilder.build(initialFEN: nil, movesString: "\(cycle) \(cycle)")
    XCTAssertEqual(twice.board.state, .active)
    XCTAssertEqual(thrice.moves.count, 8)
    XCTAssertEqual(thrice.board.state, .draw(reason: .repetition))
    let extended = LichessBoardPositionBuilder.build(initialFEN: nil, movesString: "\(cycle) \(cycle) e2e4")
    XCTAssertEqual(extended.moves.last, "e2e4")
    XCTAssertEqual(extended.board.state, .active)
  }

  func testOfflineFiftyMoveIndicatorAndPawnClockReset() {
    let fen = "4k3/8/8/8/8/8/1P6/R3K3 w - - 99 1"
    let quiet = LichessBoardPositionBuilder.build(initialFEN: fen, movesString: "a1a2")
    XCTAssertEqual(quiet.moves, ["a1a2"])
    XCTAssertEqual(quiet.board.state, .draw(reason: .fiftyMoves))
    let pawn = LichessBoardPositionBuilder.build(initialFEN: fen, movesString: "b2b3")
    XCTAssertEqual(pawn.moves, ["b2b3"])
    XCTAssertEqual(pawn.board.state, .active)
    XCTAssertEqual(pawn.board.position.fen.split(separator: " ")[4], "0")
  }

  func testCheckmateTakesPrecedenceOverFiftyMoveIndicator() {
    let fen = "7k/5Q2/6K1/8/8/8/8/8 w - - 99 1"
    let result = LichessBoardPositionBuilder.build(initialFEN: fen, movesString: "f7g7")
    XCTAssertEqual(result.moves, ["f7g7"])
    XCTAssertEqual(result.board.state, .checkmate(color: .black))
  }

  func testInsufficientMaterialIncludesSameColorBishopsButNotOppositeColorBishops() throws {
    let cases: [(String, Bool)] = [
      ("4k3/8/8/8/8/8/8/4K3 w - - 0 1", true),
      ("4k3/8/8/8/8/8/8/2N1K3 w - - 0 1", true),
      ("4kb2/8/8/8/8/8/8/2B1K3 w - - 0 1", true),
      ("2b1k3/8/8/8/8/8/8/2B1K3 w - - 0 1", false),
      ("4k3/8/8/8/8/8/8/1NN1K3 w - - 0 1", false),
      ("4k3/8/8/8/8/8/8/R3K3 w - - 0 1", false)
    ]
    for (fen, insufficient) in cases {
      let result = LichessBoardPositionBuilder.build(initialFEN: fen, movesString: "")
      XCTAssertEqual(result.board.position.hasInsufficientMaterial, insufficient, fen)
      if insufficient {
        XCTAssertEqual(result.board.state, .draw(reason: .insufficientMaterial), fen)
      } else {
        XCTAssertNotEqual(result.board.state, .draw(reason: .insufficientMaterial), fen)
      }
    }
  }
}
