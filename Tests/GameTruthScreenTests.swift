import SwiftUI
import XCTest
@testable import Lichess_Board

/// Captures of the live screen for offers and results that arrive on a stand-in stream.
extension RapidHomeFixtureTests {
  func testGameTruthScreens() async throws {
    let resigned = #"{"type":"gameState","moves":"e2e4 e7e5","wtime":600000,"btime":600000,"status":"resign","winner":"white"}"#
    let offers = #"{"type":"gameState","moves":"e2e4 e7e5","wtime":600000,"btime":600000,"status":"started","bdraw":true}"#
    let takeback = #"{"type":"gameState","moves":"e2e4 e7e5","wtime":600000,"btime":600000,"status":"started","btakeback":true,"wdraw":true}"#
    URLProtocol.registerClass(ClockStreamStub.self)
    ClockStreamStub.reset([ClockLines.events: [ClockLines.start()], ClockLines.game: [ClockLines.full()]])
    let model = LichessClientModel(restoreSession: false)
    model.accessToken = ClockStreamStub.token
    model.accountUsername = "maple_knight"
    defer {
      model.accessToken = ""
      model.returnHome()
      ClockStreamStub.drop(path: ClockLines.game)
      ClockStreamStub.drop(path: ClockLines.events)
      URLProtocol.unregisterClass(ClockStreamStub.self)
    }
    model.refreshMockStream()
    for _ in 0..<100 where !model.hasLoadedGameState { try await Task.sleep(for: .milliseconds(50)) }

    for scheme in [UIUserInterfaceStyle.light, .dark] {
      let window = try mount(ContentView(model: model), style: scheme)
      defer { window.isHidden = true }
      for (name, line) in [("draw-offer", offers), ("takeback-offer", takeback), ("resign-won", resigned)] {
        ClockStreamStub.push(line, path: ClockLines.game)
        try await Task.sleep(for: .seconds(1))
        try snapshot(window, name: "truth-\(name)-\(scheme.label)")
      }
    }

    ClockStreamStub.push(offers, path: ClockLines.game)
    let large = try mount(ContentView(model: model), style: .light, category: .accessibilityMedium)
    defer { large.isHidden = true }
    try await Task.sleep(for: .seconds(1))
    try snapshot(large, name: "truth-draw-offer-AX1-light")
    large.isHidden = true

    // Signing out mid-game goes straight to the welcome screen, before the revoke is answered.
    let window = try mount(ContentView(model: model), style: .light)
    defer { window.isHidden = true }
    try await Task.sleep(for: .seconds(1))
    let signOut = Task { await model.signOut() }
    try await Task.sleep(for: .seconds(1))
    XCTAssertFalse(model.isInGame)
    try snapshot(window, name: "truth-signed-out-from-game-light")
    ClockStreamStub.answer(path: "/api/token", status: 204)
    await signOut.value
  }
}
