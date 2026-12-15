import XCTest

@MainActor
final class SignedOutUITests: XCTestCase {
  private func openHome() -> XCUIApplication {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    app.launch()
    XCTAssertTrue(app.staticTexts["Sign in to play on Lichess"].waitForExistence(timeout: 12))
    return app
  }

  private func checkAccountAndDismiss(_ app: XCUIApplication) {
    XCTAssertTrue(app.staticTexts["Not signed in"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Sign In with Lichess"].exists)
    XCTAssertFalse(app.buttons["Sign Out"].exists)
    XCTAssertFalse(app.buttons["Check Stream"].exists)
    XCTAssertFalse(app.buttons["Bot Match Test"].exists)
    XCTAssertFalse(app.buttons["Rules Lab"].exists)
    app.buttons["Done"].tap()
    XCTAssertTrue(app.staticTexts["Sign in to play on Lichess"].waitForExistence(timeout: 5))
  }

  func testPlayRoutesToAccountAndPreservesRapidPreset() {
    let app = openHome()
    app.segmentedControls.buttons["25+10"].tap()
    let play = app.buttons["Play 25+10"]
    XCTAssertTrue(play.waitForExistence(timeout: 5))
    play.tap()
    checkAccountAndDismiss(app)
    XCTAssertTrue(play.exists)
    XCTAssertFalse(app.buttons["Searching…"].exists)
    XCTAssertFalse(app.buttons["Cancel"].exists)
  }

  func testAccountAndSettingsShowSignedOutStateAfterRefresh() {
    let app = openHome()
    app.buttons["Refresh stream"].tap()
    app.buttons["Sign in"].tap()
    checkAccountAndDismiss(app)
    app.buttons["Settings"].tap()
    checkAccountAndDismiss(app)
  }
}
