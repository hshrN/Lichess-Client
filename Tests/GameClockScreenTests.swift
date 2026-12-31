import SwiftUI
import XCTest
@testable import Lichess_Board

/// The live screen fed by a stand-in game stream, so the clocks on it are the ones a real
/// message would produce. Nothing is sent to Lichess.
extension RapidHomeFixtureTests {
  /// Only the server's message and the passage of real time: the screen must not stay frozen.
  func testLiveGameClockCountsDownBetweenServerMessages() async throws {
    ClockStreamStub.reset([
      ClockLines.events: [ClockLines.start()],
      ClockLines.game: [ClockLines.full(white: 612_000, black: 598_000)],
    ])
    URLProtocol.registerClass(ClockStreamStub.self)
    let model = LichessClientModel(restoreSession: false)
    model.accessToken = ClockStreamStub.token
    model.accountUsername = "maple_knight"
    defer {
      model.accessToken = ""
      model.returnHome()
      ClockStreamStub.drop(path: ClockLines.events)
      URLProtocol.unregisterClass(ClockStreamStub.self)
    }
    model.refreshMockStream()
    for _ in 0..<100 where !model.hasLoadedGameState { try await Task.sleep(for: .milliseconds(50)) }
    XCTAssertTrue(model.hasLoadedGameState)
    model.events = []

    let window = try mount(ContentView(model: model), style: .light)
    defer { window.isHidden = true }
    try await Task.sleep(for: .seconds(1))
    let first = picture(window)
    try snapshot(window, name: "clock-countdown-first")
    try await Task.sleep(for: .seconds(3))
    try snapshot(window, name: "clock-countdown-3s-later")
    XCTAssertNotEqual(picture(window), first, "The running clock did not change in three seconds")

    // The same screen crossing the one-minute warning, then losing its stream.
    ClockStreamStub.push(
      ClockLines.state("e2e4 e7e5", white: 61_500, black: 598_000), path: ClockLines.game)
    try await Task.sleep(for: .seconds(3))
    try snapshot(window, name: "clock-countdown-low")
    XCTAssertEqual(model.clockReading(for: .white)?.isRunning, true)
    XCTAssertLessThanOrEqual(try XCTUnwrap(model.clockReading(for: .white)?.seconds), 59)

    ClockStreamStub.setOpening([], path: ClockLines.game)
    ClockStreamStub.drop(path: ClockLines.game)
    try await Task.sleep(for: .milliseconds(500))
    let paused = picture(window)
    try snapshot(window, name: "clock-paused-reconnecting")
    try await Task.sleep(for: .seconds(2))
    XCTAssertEqual(picture(window), paused, "A dropped stream must freeze the clock")
  }

  private func picture(_ window: UIWindow) -> Data? {
    UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
      window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
    }.pngData()
  }
}
