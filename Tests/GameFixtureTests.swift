import ChessKit
import SwiftUI
import XCTest
@testable import Lichess_Board

/// Renders of the real game views over made-up positions. No game was played; the model has
/// no token, so nothing can be sent.
extension RapidHomeFixtureTests {
  private func game(
    _ moves: String = "e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1 f8e7",
    fen: String? = nil, color: String = "White", mine: String = "12:08", theirs: String = "12:41",
    status: String = "started"
  ) -> LichessClientModel {
    let model = LichessClientModel(restoreSession: false)
    let position = LichessBoardPositionBuilder.build(initialFEN: fen, movesString: moves)
    let isWhite = color == "White"
    model.accountUsername = "maple_knight"
    model.board = position.board
    model.activeGame.opponent = "kestrel"
    model.activeGame.myColor = color
    model.activeGame.speed = "Rapid 10+5"
    model.activeGame.status = status
    model.activeGame.moves = position.moves
    model.activeGame.lastMove = position.lastMove
    model.activeGame.whiteTime = isWhite ? mine : theirs
    model.activeGame.blackTime = isWhite ? theirs : mine
    model.activeGame.isMyTurn = position.board.position.sideToMove == (isWhite ? .white : .black)
    model.activeGame.chat = []
    model.isBoardFlipped = !isWhite
    model.isInGame = true
    model.hasLoadedGameState = true
    model.events = []
    return model
  }

  func testGameFixtureTurns() async throws {
    let mine = game()
    mine.selectedSquare = BoardSquare(file: 5, rank: 2)
    XCTAssertTrue(mine.activeGame.isMyTurn)
    try await render(mine, name: "D1-your-move", wait: 1)
    try await render(game("e2e4"), name: "D2-their-move", wait: 1)
  }

  func testGameFixtureClocks() async throws {
    try await render(game(mine: "00:52", theirs: "03:05"), name: "D3-low-time", wait: 1)
    try await render(
      game("e2e4 f7f6 d1h5", color: "Black", mine: "00:19", theirs: "04:12"), name: "D3b-critical-check", wait: 1)
  }

  func testGameFixturePromotion() async throws {
    let model = game("", fen: "8/1P2k3/8/8/8/5K2/7P/8 w - - 0 1", mine: "02:31", theirs: "01:48")
    model.pendingPromotion = .init(start: Square("b7"), end: Square("b8"), color: .white)
    try await render(model, name: "D4-promotion", wait: 1)
    XCTAssertEqual(model.pendingPromotion?.end, Square("b8"), "Rendering chooses nothing")
    model.cancelPromotion()
    XCTAssertNil(model.pendingPromotion)
  }

  func testGameFixtureConnectionStates() async throws {
    let reconnecting = game()
    reconnecting.events = [LichessEvent(title: "Game stream reconnecting", detail: "", systemImage: "wifi.slash")]
    try await render(reconnecting, name: "D9-reconnecting", wait: 1)

    let left = game()
    left.opponentPresenceMessage = "Win can be claimed. Draw can be claimed."
    left.canClaimVictory = true
    left.canClaimDraw = true
    try await render(left, name: "D10-opponent-left", wait: 1)

    let syncing = game()
    syncing.hasLoadedGameState = false
    try await render(syncing, name: "syncing", schemes: [.light], wait: 1)
  }

  func testGameFixtureResults() async throws {
    try await render(
      game("f2f3 e7e5 g2g4 d8h4", color: "Black", status: "mate"), name: "D11-won-checkmate", wait: 1)
    try await render(game(status: "resign"), name: "D12-over-resign", wait: 1)
    try await render(game(status: "draw"), name: "draw-result", schemes: [.light], wait: 1)
  }

  func testGameFixtureLargeTextAndLandscape() async throws {
    try await render(game(), name: "D1-AX1", schemes: [.light], category: .accessibilityMedium, wait: 1)
    let window = try mount(ContentView(model: game()), style: .light)
    window.frame = CGRect(x: 0, y: 0, width: window.bounds.height, height: window.bounds.width)
    try await Task.sleep(for: .seconds(1))
    try snapshot(window, name: "D1-landscape-window")
    window.isHidden = true
  }

  func testGameFixtureSheets() async throws {
    let model = game()
    model.activeGame.chat = [
      ChatLine(user: "maple_knight", text: "You too", room: .player),
      ChatLine(user: "kestrel", text: "Good luck!", room: .player),
    ]
    let sheets: [(String, AnyView)] = [
      ("D6-more", AnyView(GameMoreSheet(model: model, askToConfirm: { _ in }, openSettings: {}, close: {}))),
      ("D7-resign", AnyView(GameConfirmSheet(confirmation: .resign, opponent: "kestrel", cancel: {}, confirm: {}))),
      ("D5-draw-confirm", AnyView(GameConfirmSheet(confirmation: .draw, opponent: "kestrel", cancel: {}, confirm: {}))),
      ("D8-chat", AnyView(GameChatSheet(model: model, close: {}))),
    ]
    for (name, view) in sheets {
      for scheme in [UIUserInterfaceStyle.light, .dark] {
        let window = try mount(view, style: scheme)
        try await Task.sleep(for: .seconds(1))
        try snapshot(window, name: "\(name)-content-\(scheme.label)")
        window.isHidden = true
      }
    }
  }
}
