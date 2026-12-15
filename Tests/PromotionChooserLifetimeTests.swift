import ChessKit
import Foundation
import XCTest
@testable import Lichess_Board

@MainActor
final class PromotionChooserLifetimeTests: XCTestCase {
  private enum Update {
    case none, clockOnly, duplicateFull, differentGame, accountFinish, terminalDelta, terminalFull
    case replacedWithRook, differentLegalPosition, differentHistory, wrongGameFull, gameIDAtTap, turnAtTap
  }

  func testChoosingKnightNormallySendsExactlyOneUnderpromotion() async { await check(.none, sends: true) }
  func testClockOnlyDeltaKeepsChooser() async { await check(.clockOnly, sends: true) }
  func testDuplicateFullKeepsChooser() async { await check(.duplicateFull, sends: true) }
  func testUnrelatedFullDoesNotDismissChooser() async { await check(.wrongGameFull, sends: true) }
  func testSwitchingGamesDismissesChooser() async { await check(.differentGame, sends: false) }
  func testMatchingAccountFinishDismissesChooser() async { await check(.accountFinish, sends: false) }
  func testTerminalDeltaDismissesChooser() async { await check(.terminalDelta, sends: false) }
  func testTerminalFullDismissesChooser() async { await check(.terminalFull, sends: false) }
  func testRookOnFormerPawnSquareCannotBeMovedByStalePicker() async { await check(.replacedWithRook, sends: false) }
  func testDifferentFENStillAllowingTheSamePromotionDismissesChooser() async { await check(.differentLegalPosition, sends: false) }
  func testDifferentMoveHistoryReachingTheSameFENDismissesChooser() async { await check(.differentHistory, sends: false) }

  func testButtonRechecksGameIdentityBeforeSending() async { await check(.gameIDAtTap, sends: false, openBeforeTap: true) }
  func testButtonRechecksTurnBeforeSending() async { await check(.turnAtTap, sends: false, openBeforeTap: true) }

  private func check(_ update: Update, sends: Bool, openBeforeTap: Bool? = nil,
                     file: StaticString = #filePath, line: UInt = #line) async {
    let cfg = URLSessionConfiguration.ephemeral
    cfg.protocolClasses = [PromotionWire.self]
    cfg.urlCache = nil
    let session = URLSession(configuration: cfg)
    let model = LichessClientModel(restoreSession: false, session: session, playMoveSound: { _ in })
    let token = "fixture-\(UUID().uuidString)"
    model.accessToken = token
    model.isInGame = true
    model.activeGame.id = "promotionFixture"
    model.activeGame.myColor = "White"
    defer {
      model.returnHome()
      session.invalidateAndCancel()
      PromotionWire.clear(token)
    }

    // A different four-ply history below reaches this exact FEN, including both counters.
    let pawn = "4k3/P7/8/8/8/8/8/4K3 w - - 4 3"
    func full(_ fen: String, id: String = "promotionFixture", status: String = "started", moves: String = "") -> Data {
      let state: [String: Any] = ["moves": moves, "status": status, "wtime": 40000, "btime": 40000]
      return try! JSONSerialization.data(withJSONObject: ["type": "gameFull", "id": id, "initialFen": fen,
        "speed": "rapid", "white": ["name": "White"], "black": ["name": "Black"], "state": state])
    }
    func delta(_ status: String) -> Data {
      Data(#"{"type":"gameState","moves":"","status":"\#(status)","wtime":30000,"btime":30000}"#.utf8)
    }

    model.handleGameStreamLine(full(pawn))
    openChooser(model)
    XCTAssertNotNil(model.pendingPromotion, file: file, line: line)
    let originalFEN = model.board.position.fen
    switch update {
    case .none: break
    // Exercise the last line of defense without running normal stream cleanup first.
    case .gameIDAtTap: model.activeGame.id = "another"
    case .turnAtTap: model.activeGame.isMyTurn = false
    case .clockOnly: model.handleGameStreamLine(delta("started"))
    case .duplicateFull: model.handleGameStreamLine(full(pawn))
    case .wrongGameFull: model.handleGameStreamLine(full(pawn, id: "unrelated", status: "resign"))
    case .differentGame:
      model.handleEventStreamLine(Data(#"{"type":"gameStart","game":{"gameId":"another","color":"white","speed":"rapid","opponent":{"username":"Other"},"isMyTurn":true}}"#.utf8))
    case .accountFinish:
      model.handleEventStreamLine(Data(#"{"type":"gameFinish","game":{"gameId":"promotionFixture"}}"#.utf8))
    case .terminalDelta: model.handleGameStreamLine(delta("resign"))
    case .terminalFull: model.handleGameStreamLine(full(pawn, status: "resign"))
    case .replacedWithRook: model.handleGameStreamLine(full("4k3/R7/8/8/8/8/8/4K3 w - - 4 3"))
    case .differentLegalPosition: model.handleGameStreamLine(full("6k1/P7/8/8/8/8/8/4K3 w - - 4 3"))
    case .differentHistory:
      model.handleGameStreamLine(full("4k3/P7/8/8/8/8/8/4K3 w - - 0 1", moves: "e1d1 e8d8 d1e1 d8e8"))
      XCTAssertEqual(model.board.position.fen, originalFEN, file: file, line: line)
      XCTAssertEqual(model.activeGame.moves.count, 4, file: file, line: line)
    }

    XCTAssertEqual(model.pendingPromotion != nil, openBeforeTap ?? sends, file: file, line: line)
    model.choosePromotion(.knight)
    model.choosePromotion(.queen) // A duplicate button action must never send a second move.
    if let response = model.pendingMoveResponse { await response.value }
    XCTAssertNil(model.pendingPromotion, file: file, line: line)
    XCTAssertEqual(PromotionWire.moves(token), sends ? ["/api/board/game/promotionFixture/move/a7a8n"] : [],
                   file: file, line: line)
  }

  private func openChooser(_ model: LichessClientModel) {
    // Override only this process, and restore before allowing another task to run.
    let defaults = UserDefaults.standard, name = UserDefaults.argumentDomain
    let old = defaults.volatileDomain(forName: name)
    var test = old
    test[AppPreferences.autoPromoteToQueenKey] = false
    defaults.setVolatileDomain(test, forName: name)
    defer { defaults.setVolatileDomain(old, forName: name) }
    model.playMove(to: BoardSquare(file: 0, rank: 6))
    model.playMove(to: BoardSquare(file: 0, rank: 7))
  }
}

private final class PromotionWire: URLProtocol {
  private static let lock = NSLock()
  private static var posts: [String: [String]] = [:]

  static func moves(_ token: String) -> [String] { lock.withLock { posts["Bearer \(token)"] ?? [] } }
  static func clear(_ token: String) { lock.withLock { posts["Bearer \(token)"] = nil } }
  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    if request.httpMethod == "POST", let key = request.value(forHTTPHeaderField: "Authorization"),
       let path = request.url?.path {
      Self.lock.withLock { Self.posts[key, default: []].append(path) }
    }
    client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
  }
  override func stopLoading() {}
}
