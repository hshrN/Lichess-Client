import ChessKit
import XCTest
@testable import Lichess_Board

final class OfflineRulesContractTests: XCTestCase {
  func testBothSidesCanCastleWhenSafeButNeverThroughOrOutOfCheck() throws {
    let cases: [(String, String)] = [
      ("4kr2/8/8/8/8/8/8/4K2R w K - 0 1", "e1g1"),
      ("4r1k1/8/8/8/8/8/8/4K2R w K - 0 1", "e1g1"),
      ("3rk3/8/8/8/8/8/8/R3K3 w Q - 0 1", "e1c1"),
      ("4k2r/8/8/8/8/8/8/4KR2 b k - 0 1", "e8g8"),
      ("4k2r/8/8/8/8/8/8/4R1K1 b k - 0 1", "e8g8"),
      ("r3k3/8/8/8/8/8/8/3RK3 b q - 0 1", "e8c8")
    ]
    for (fen, uci) in cases {
      var board = Board(position: try XCTUnwrap(Position(fen: fen)))
      let before = board.position.fen
      XCTAssertNil(LichessBoardPositionBuilder.apply(uciMove: uci, to: &board), fen)
      XCTAssertEqual(board.position.fen, before, fen)
    }
    for (fen, uci, king, rook) in [
      ("4k3/8/8/8/8/8/8/4K2R w K - 0 1", "e1g1", "g1", "f1"),
      ("r3k3/8/8/8/8/8/8/4K3 b q - 0 1", "e8c8", "c8", "d8")
    ] {
      var board = Board(position: try XCTUnwrap(Position(fen: fen)))
      XCTAssertNotNil(LichessBoardPositionBuilder.apply(uciMove: uci, to: &board))
      XCTAssertEqual(board.position.piece(at: Square(king))?.kind, .king)
      XCTAssertEqual(board.position.piece(at: Square(rook))?.kind, .rook)
    }
  }

  func testEnPassantExpiresAfterPassingTheImmediateReply() throws {
    let opening = ["e2e4", "a7a6", "e4e5", "d7d5"]
    var immediate = try OfflineStudy(recorded: opening)
    try immediate.tree.play("e5d6")
    XCTAssertEqual(immediate.currentPosition.piece(at: Square("d6"))?.kind, .pawn)
    XCTAssertNil(immediate.currentPosition.piece(at: Square("d5")))
    XCTAssertEqual(immediate.currentPosition.clock.halfmoves, 0)
    XCTAssertEqual(immediate.currentPosition.fen.split(separator: " ")[3], "-")

    let quiet = ["g8f6", "g1f3", "f6g8", "f3g1"]
    for index in 0..<99 { try immediate.tree.play(quiet[index % quiet.count]) }
    XCTAssertFalse(immediate.drawClaims.fiftyMove)
    try immediate.tree.play(quiet[3])
    XCTAssertTrue(immediate.drawClaims.fiftyMove)

    var declined = try OfflineStudy(recorded: opening + ["g1f3", "a6a5"])
    let before = declined.currentPosition.fen
    XCTAssertThrowsError(try declined.tree.play("e5d6"))
    XCTAssertEqual(declined.currentPosition.fen, before)
    XCTAssertEqual(declined.currentPosition.piece(at: Square("d5"))?.color, .black)
  }

  func testAllPromotionsForBothColorsRequireAnExplicitValidPiece() throws {
    let options: [(String, Piece.Kind)] = [("q", .queen), ("r", .rook), ("b", .bishop), ("n", .knight)]
    for (fen, move, end, color) in [
      ("4k3/P7/8/8/8/8/8/4K3 w - - 0 1", "a7a8", "a8", Piece.Color.white),
      ("4k3/8/8/8/8/8/p7/4K3 b - - 0 1", "a2a1", "a1", Piece.Color.black)
    ] {
      let starting = try XCTUnwrap(Position(fen: fen))
      for (suffix, kind) in options {
        var board = Board(position: starting)
        XCTAssertNil(LichessBoardPositionBuilder.apply(uciMove: move, to: &board))
        XCTAssertNil(LichessBoardPositionBuilder.apply(uciMove: move + "k", to: &board))
        XCTAssertEqual(board.position.fen, starting.fen)
        XCTAssertNotNil(LichessBoardPositionBuilder.apply(uciMove: move + suffix, to: &board))
        XCTAssertEqual(board.position.piece(at: Square(end))?.kind, kind)
        XCTAssertEqual(board.position.piece(at: Square(end))?.color, color)
      }
    }
  }

  func testThreefoldCountsTheInitialPositionButNeverASiblingBranch() throws {
    let cycle = ["g1f3", "g8f6", "f3g1", "f6g8"]
    var study = try OfflineStudy(recorded: cycle)
    XCTAssertFalse(study.drawClaims.threefold)
    for move in cycle.dropLast() { try study.tree.play(move) }
    XCTAssertFalse(study.drawClaims.threefold)
    try study.tree.play("f6g8")
    XCTAssertTrue(study.drawClaims.threefold)
    XCTAssertNil(study.tree.current.position.terminalResult)
    study.tree.back()
    XCTAssertFalse(study.drawClaims.threefold)
    study.tree.forward()
    XCTAssertTrue(study.drawClaims.threefold)

    study.tree.rewind()
    for move in ["b1c3", "b8c6", "c3b1", "c6b8"] { try study.tree.play(move) }
    XCTAssertFalse(study.drawClaims.threefold)
    study.tree.visit(8)
    XCTAssertTrue(study.drawClaims.threefold)
  }

  func testRepetitionOnlySeparatesLegallyCapturableEnPassantAndCastlingRights() throws {
    func key(_ fen: String) throws -> String {
      OfflineStudyRules.repetitionKey(for: try XCTUnwrap(Position(fen: fen)))
    }
    XCTAssertNotEqual(
      try key("4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 6"),
      try key("4k3/8/8/3pP3/8/8/8/4K3 w - - 0 6")
    )
    XCTAssertEqual(
      try key("k3r3/8/8/3pP3/8/8/8/4K3 w - d6 0 6"),
      try key("k3r3/8/8/3pP3/8/8/8/4K3 w - - 9 10")
    )
    XCTAssertNotEqual(
      try key("4k3/8/8/8/8/8/8/4K2R w K - 0 1"),
      try key("4k3/8/8/8/8/8/8/4K2R w - - 0 1")
    )
  }

  func testCaptureResetsFiftyMoveClockAndCheckmateTakesPrecedence() throws {
    let near = try XCTUnwrap(Position(fen: "4k3/8/8/8/8/8/4p3/4R1K1 w - - 99 201"))
    var capture = StudyTree(start: OfflineStudy.Snapshot(position: near, san: nil, terminalResult: nil)) { $0.playing($1) }
    try capture.play("e1d1")
    XCTAssertTrue(OfflineStudyRules.claimableDraws(in: capture).fiftyMove)
    capture.back()
    try capture.play("e1e2")
    XCTAssertEqual(capture.current.position.position.clock.halfmoves, 0)
    XCTAssertFalse(OfflineStudyRules.claimableDraws(in: capture).fiftyMove)

    let position = try OfflineStudy(recorded: ["f2f3", "e7e5", "g2g4"]).currentPosition
    var fields = position.fen.split(separator: " ").map(String.init)
    fields[4] = "99"
    let nearMate = try XCTUnwrap(Position(fen: fields.joined(separator: " ")))
    var mate = StudyTree(start: OfflineStudy.Snapshot(position: nearMate, san: nil, terminalResult: nil)) { $0.playing($1) }
    try mate.play("d8h4")
    XCTAssertEqual(mate.current.position.position.clock.halfmoves, 100)
    XCTAssertEqual(mate.current.position.terminalResult, "0-1")
    XCTAssertEqual(OfflineStudyRules.claimableDraws(in: mate), OfflineDrawClaims())
  }

  func testFiftyMoveClaimStartsAtOneHundredHalfMovesAndResetsAfterPawnMove() throws {
    var study = OfflineStudy()
    let cycle = ["g1f3", "g8f6", "f3g1", "f6g8"]
    for index in 0..<99 { try study.tree.play(cycle[index % cycle.count]) }
    XCTAssertEqual(study.currentPosition.clock.halfmoves, 99)
    XCTAssertFalse(study.drawClaims.fiftyMove)
    try study.tree.play(cycle[3])
    XCTAssertEqual(study.currentPosition.clock.halfmoves, 100)
    XCTAssertTrue(study.drawClaims.fiftyMove)
    XCTAssertNil(study.tree.current.position.terminalResult)
    try study.tree.play("e2e4")
    XCTAssertEqual(study.currentPosition.clock.halfmoves, 0)
    XCTAssertEqual(study.drawClaims, OfflineDrawClaims())
  }
}
