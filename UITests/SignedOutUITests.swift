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

  func testOfflineStudyImportsAndReplaysWhileSignedOut() {
    let app = openHome()
    app.buttons["Offline Study"].tap()
    XCTAssertTrue(app.navigationBars["Offline Study"].waitForExistence(timeout: 5))
    app.buttons["Import PGN"].tap()
    let editor = app.textViews["study-pgn-input"]
    XCTAssertTrue(editor.waitForExistence(timeout: 5))
    editor.tap()
    editor.typeText("1. e4 c5 *")
    app.buttons["Load PGN"].tap()

    let cursor = app.staticTexts["study-cursor"]
    XCTAssertTrue(cursor.waitForExistence(timeout: 5))
    XCTAssertEqual(cursor.label, "Starting position")
    XCTAssertFalse(app.buttons["Previous move"].isEnabled)
    app.buttons["Next move"].tap()
    XCTAssertEqual(cursor.label, "1. e4")
    app.buttons["Next move"].tap()
    XCTAssertEqual(cursor.label, "1… c5")
    XCTAssertTrue(app.buttons["Share selected PGN"].exists)
    XCTAssertFalse(app.buttons["Next move"].isEnabled)

    app.buttons["Done"].tap()
    XCTAssertTrue(app.staticTexts["Sign in to play on Lichess"].waitForExistence(timeout: 5))
    app.buttons["Offline Study"].tap()
    XCTAssertTrue(cursor.waitForExistence(timeout: 5))
    XCTAssertEqual(cursor.label, "1… c5")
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
