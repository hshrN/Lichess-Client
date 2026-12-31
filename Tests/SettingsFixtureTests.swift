import SwiftUI
import XCTest
@testable import Lichess_Board

/// Renders Settings and its screens. The signed-in account is made up, with no real token.
extension RapidHomeFixtureTests {
  /// Puts the app's stored choices back exactly as they were, including "never chosen".
  private func keepingStoredChoices(_ body: () async throws -> Void) async throws {
    let keys = ["appearanceMode", "pieceTheme", "boardStyle", "soundEnabled", "autoPromoteToQueen", "devToolsEnabled"]
    let defaults = UserDefaults.standard
    let saved = keys.map { defaults.object(forKey: $0) }
    defer {
      for (key, value) in zip(keys, saved) {
        if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
      }
    }
    keys.forEach { defaults.removeObject(forKey: $0) }
    try await body()
  }

  private func capture(
    _ view: some View, name: String, schemes: [UIUserInterfaceStyle] = [.light, .dark],
    category: UIContentSizeCategory? = nil
  ) async throws {
    for scheme in schemes {
      let window = try mount(NavigationStack { view }, style: scheme, category: category)
      try await Task.sleep(for: .seconds(1))
      try snapshot(window, name: "\(name)-\(scheme.label)")
      window.isHidden = true
    }
  }

  func testSettingsFixtureSignedOutAndSignedIn() async throws {
    try await keepingStoredChoices {
      let signedOut = LichessClientModel(restoreSession: false)
      try await capture(ConnectionSettingsView(model: signedOut), name: "F1-settings-signed-out")

      let fixture = makeFixture()
      try await capture(ConnectionSettingsView(model: fixture.model), name: "F1-settings-mock-signed-in")
      try await capture(
        ConnectionSettingsView(model: fixture.model), name: "F1-settings-mock-AX1", schemes: [.light],
        category: .accessibilityMedium)
      XCTAssertEqual(fixture.model.accessToken, "fixture-token", "Rendering never signs out")
      XCTAssertNil(HomeFixtureProtocol.requests[fixture.host], "Settings asks Lichess for nothing")
      XCTAssertNil(UserDefaults.standard.object(forKey: "boardStyle"), "Opening Settings stores nothing")
      XCTAssertNil(UserDefaults.standard.object(forKey: "pieceTheme"))
    }
  }

  func testSettingsFixtureAppearanceAndAbout() async throws {
    try await keepingStoredChoices {
      try await capture(BoardAppearanceView(), name: "F2-board-default")
      UserDefaults.standard.set("walnut", forKey: "boardStyle")
      UserDefaults.standard.set("staunton", forKey: "pieceTheme")
      try await capture(BoardAppearanceView(), name: "F2-board-walnut-staunton", schemes: [.light])
      XCTAssertEqual(UserDefaults.standard.string(forKey: "boardStyle"), "walnut", "A stored choice survives")
      XCTAssertEqual(UserDefaults.standard.string(forKey: "pieceTheme"), "staunton")

      try await capture(AboutView(), name: "F3-about")
      try await capture(LicenceView(licence: Licences.all[1]), name: "F3-licence-geist", schemes: [.light])
      try await capture(
        DeveloperToolsView(model: LichessClientModel(restoreSession: false)), name: "F4-dev-tools",
        schemes: [.light])
    }
  }
}
