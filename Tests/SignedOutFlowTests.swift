import ChessKit
import Foundation
import XCTest
@testable import Lichess_Board

@MainActor
final class SignedOutFlowTests: XCTestCase {
  private var store: EmptyAccountStore!
  private var session: URLSession!
  private var model: LichessClientModel!

  override func setUp() async throws {
    try await super.setUp()
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [RejectSignedOutTraffic.self]
    config.urlCredentialStorage = nil
    config.httpCookieStorage = nil
    session = URLSession(configuration: config)
    store = EmptyAccountStore()
    model = LichessClientModel(session: session, accountSession: .init(
      store: store,
      revoke: { _ in XCTFail("No token to revoke") }
    )) { _ in XCTFail("Unexpected server move") }
  }

  override func tearDown() async throws {
    session.invalidateAndCancel()
    model = nil
    session = nil
    store = nil
    try await super.tearDown()
  }

  func testColdStartWithNoStoredSessionStaysDisconnected() async {
    XCTAssertEqual(store.reads, 1)
    XCTAssertFalse(model.isConfigured)
    XCTAssertEqual(model.accountLabel, "Not signed in")
    XCTAssertEqual(model.streamState, .disconnected)
    XCTAssertFalse(model.isInGame)
    XCTAssertFalse(model.isAuthenticating)
    XCTAssertNil(model.authError)
    model.refreshMockStream()
    XCTAssertEqual(model.streamState, .preview)
    XCTAssertFalse(model.isConfigured)
  }

  func testSignedOutSeekAndRefreshRequireSignIn() async {
    let preset = SeekPreset.defaults[0]
    model.selectSeekPreset(preset)
    await model.seek(preset)
    XCTAssertEqual(model.events.first?.title, "Sign-in required")
    XCTAssertFalse(model.isSearching)
    XCTAssertEqual(model.streamState, .disconnected)
    await model.refreshFollowing()
    XCTAssertEqual(model.events.first?.detail, "Sign in with Lichess to load following.")
    XCTAssertTrue(model.following.isEmpty)
    await model.refreshOnlineBots()
    XCTAssertEqual(model.events.first?.detail, "Sign in with Lichess to load online bots.")
    XCTAssertTrue(model.onlineBots.isEmpty)
  }

  func testSignedOutChallengesNeverBecomePending() async {
    let player = LichessFollowedPlayer.samples[0]
    let bot = LichessBotPlayer.samples[0]
    await model.challenge(player)
    XCTAssertTrue(model.events.first?.detail.contains(player.username) == true)
    await model.challengeBot(bot)
    XCTAssertTrue(model.events.first?.detail.contains(bot.username) == true)
    XCTAssertFalse(model.isSendingDirectChallenge)
    XCTAssertNil(model.pendingDirectChallengeID)
    XCTAssertNil(model.pendingDirectChallengeOpponent)
    let invitation = LichessChallenge.samples[0]
    model.challenges = [invitation]
    for respond in [model.accept, model.decline] {
      let previous = model.events.first?.id
      respond(invitation)
      XCTAssertNotEqual(model.events.first?.id, previous)
      XCTAssertEqual(model.events.first?.title, "Sign-in required")
      XCTAssertEqual(model.challenges.first?.status, .pending)
      XCTAssertFalse(model.isSubmittingChallengeAction)
    }
  }

  func testPreviewDoesNotSendMovesChatOrGameActionsWithoutAnAccount() async {
    model.openPreviewGame()
    let fen = model.board.position.fen
    model.selectBoardSquare(Square("e2"))
    XCTAssertNotNil(model.selectedSquare)
    model.selectBoardSquare(Square("e4"))
    XCTAssertNil(model.pendingMoveResponse)
    XCTAssertEqual(model.board.position.fen, fen)
    model.draftMessage = "Keep my draft"
    model.sendChat()
    XCTAssertFalse(model.isSendingChat)
    XCTAssertEqual(model.draftMessage, "Keep my draft")
    model.resign()
    model.offerDraw()
    XCTAssertFalse(model.isSubmittingGameAction)
    model.flipBoard()
    XCTAssertTrue(model.isBoardFlipped)
    model.returnHome()
    XCTAssertFalse(model.isInGame)
    XCTAssertFalse(model.hasLoadedGameState)
    XCTAssertFalse(model.isBoardFlipped)
    XCTAssertNil(model.selectedSquare)
  }

  func testSignOutWhenAlreadySignedOutNeverRevokesAndLeavesHomeIdle() async {
    model.openPreviewGame()
    model.refreshMockStream()
    await model.signOut()
    XCTAssertEqual(store.clears, 1)
    XCTAssertEqual(model.streamState, .disconnected)
    XCTAssertFalse(model.isInGame)
    XCTAssertFalse(model.isConfigured)
    XCTAssertEqual(model.accountLabel, "Not signed in")
    XCTAssertNil(model.authError)
  }
}

private final class EmptyAccountStore: AuthTokenStoring {
  var reads = 0
  var clears = 0
  func loadSession() -> LichessAccountSession? {
    reads += 1
    return nil
  }
  func saveSession(accessToken: String, username: String) {
    XCTFail("Unexpected session write")
  }
  func clearSession() { clears += 1 }
}

private final class RejectSignedOutTraffic: URLProtocol {
  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func startLoading() {
    XCTFail("Signed-out action tried to use the network")
    client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
  }
  override func stopLoading() {}
}
