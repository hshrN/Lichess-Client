import ChessKit
import XCTest
@testable import Lichess_Board

final class OfflineStudySessionTests: XCTestCase {
  func testNewStudyCanPlayExportAndResumeWithoutAnAccount() throws {
    var session = OfflineStudySession()
    XCTAssertFalse(session.hasMoves)
    XCTAssertFalse(session.canBack)
    XCTAssertFalse(session.canForward)
    XCTAssertThrowsError(try session.exportSelectedLine())
    try session.select(Square("e2"))
    XCTAssertEqual(session.boardState.legalTargets, [Square("e3"), Square("e4")])
    try session.select(Square("e4"))
    try session.select(Square("c7"))
    try session.select(Square("c5"))
    XCTAssertEqual(session.line.map(\.notation), ["1. e4", "1… c5"])
    XCTAssertEqual(session.boardState.lastMove?.end, Square("c5"))
    XCTAssertNil(session.selectedSquare)
    let pgn = try session.exportSelectedLine()
    try session.replace(withPGN: pgn)
    XCTAssertEqual(session.ply, 0)
    XCTAssertEqual(session.line.map(\.san), ["e4", "c5"])
    session.forward()
    session.forward()
    XCTAssertEqual(try session.exportSelectedLine(), pgn)
  }

  func testChangingVariationsLeavesOriginalLineIntact() throws {
    var session = OfflineStudySession()
    try session.replace(withPGN: "1. e4 e5 2. Nf3 Nc6 1-0")
    session.forward()
    try session.select(Square("c7"))
    try session.select(Square("c5"))
    XCTAssertEqual(session.line.map(\.san), ["e4", "c5"])
    XCTAssertTrue(try session.exportSelectedLine().hasSuffix("1. e4 c5 *\n\n"))
    session.back()
    let choices = session.continuationChoices
    XCTAssertEqual(choices.map(\.san), ["e5", "c5"])
    session.visit(try XCTUnwrap(choices.first?.id))
    XCTAssertEqual(session.line.map(\.san), ["e4", "e5", "Nf3", "Nc6"])
    session.visit(try XCTUnwrap(session.line.last?.id))
    XCTAssertTrue(try session.exportSelectedLine().hasSuffix("1. e4 e5 2. Nf3 Nc6 1-0\n\n"))
  }

  func testInvalidReplacementAndVisitKeepTheSamePositionAndSelection() throws {
    var session = OfflineStudySession()
    try session.replace(withPGN: "1. d4 d5 *")
    session.forward()
    session.flip()
    try session.select(Square("d7"))
    let position = session.study.currentPosition.fen
    XCTAssertThrowsError(try session.replace(withPGN: "1. e5 *"))
    session.visit(-1)
    session.visit(Int.max)
    XCTAssertEqual(session.study.currentPosition.fen, position)
    XCTAssertEqual(session.selectedSquare, Square("d7"))
    XCTAssertTrue(session.boardState.isFlipped)
    try session.replace(withPGN: "1. c4 *")
    XCTAssertTrue(session.boardState.isFlipped)
    XCTAssertNil(session.selectedSquare)
    session.reset()
    XCTAssertTrue(session.boardState.isFlipped)
    XCTAssertFalse(session.hasMoves)
  }

  func testPromotionCancelAndRepeatedConfirmationNeverApplyTwice() throws {
    var session = OfflineStudySession()
    try session.replace(withPGN: "1. a4 h5 2. a5 h4 3. a6 h3 4. axb7 hxg2 *")
    session.visit(try XCTUnwrap(session.line.last?.id))
    let before = session.study.currentPosition.fen
    try session.select(Square("b7"))
    try session.select(Square("a8"))
    XCTAssertEqual(session.pendingPromotion?.color, .white)
    XCTAssertEqual(session.study.currentPosition.fen, before)
    session.cancelPromotion()
    XCTAssertEqual(session.selectedSquare, Square("b7"))
    XCTAssertEqual(session.study.currentPosition.fen, before)
    try session.select(Square("a8"))
    try session.choosePromotion(.knight)
    try session.choosePromotion(.queen)
    XCTAssertNil(session.pendingPromotion)
    XCTAssertEqual(session.study.tree.selectedLine.last, "b7a8n")
    XCTAssertEqual(session.study.currentPosition.piece(at: Square("a8"))?.kind, .knight)
  }

  func testNavigationCancelsAStalePromotion() throws {
    var session = OfflineStudySession()
    try session.replace(withPGN: "1. a4 h5 2. a5 h4 3. a6 h3 4. axb7 hxg2 *")
    session.visit(try XCTUnwrap(session.line.last?.id))
    try session.select(Square("b7"))
    try session.select(Square("a8"))
    session.back()
    let position = session.study.currentPosition.fen
    try session.choosePromotion(.queen)
    XCTAssertNil(session.pendingPromotion)
    XCTAssertEqual(session.study.currentPosition.fen, position)
    XCTAssertEqual(session.ply, 7)
  }

  func testTerminalPositionBlocksEditsUntilNavigation() throws {
    var session = OfflineStudySession()
    try session.replace(withPGN: "1. f3 e5 2. g4 Qh4# 0-1")
    session.visit(try XCTUnwrap(session.line.last?.id))
    XCTAssertTrue(session.isTerminal)
    XCTAssertEqual(session.boardState.checkedKingSquare, Square("e1"))
    try session.select(Square("e1"))
    XCTAssertNil(session.selectedSquare)
    session.back()
    XCTAssertFalse(session.isTerminal)
    try session.select(Square("b8"))
    try session.select(Square("c6"))
    XCTAssertTrue(try session.exportSelectedLine().hasSuffix("1. f3 e5 2. g4 Nc6 *\n\n"))
  }
}
