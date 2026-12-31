import ChessKit
import XCTest
@testable import Lichess_Board

@MainActor
final class LichessClientModelTests: XCTestCase {
  func testConfirmedLocalMoveUpdatesBoardImmediately() {
    let model = LichessClientModel()
    model.hasLoadedGameState = true
    model.activeGame.myColor = "White"
    model.activeGame.moves = []
    model.activeGame.lastMove = ""
    model.board = Board()

    model.applyConfirmedLocalMoveForTesting("e2e4")

    XCTAssertEqual(model.activeGame.lastMove, "e2e4")
    XCTAssertEqual(model.activeGame.moves, ["e2e4"])
    XCTAssertEqual(model.board.position.piece(at: Square("e4"))?.kind, .pawn)
    XCTAssertNil(model.board.position.piece(at: Square("e2")))
    XCTAssertFalse(model.activeGame.isMyTurn)
  }

  func testSuccessfulScopeUpgradeRetainsOptionalConsentAndCannotLoopOnFurther403() {
    var consent = LichessClientModel.FollowConsent()
    consent.authorized(includePuzzles: true, forUpgrade: false)
    XCTAssertTrue(consent.beginUpgrade())
    XCTAssertTrue(consent.includesPuzzles)
    XCTAssertFalse(consent.beginUpgrade())
    consent.authorized(includePuzzles: true, forUpgrade: true)
    XCTAssertEqual(consent.access, .available)
    XCTAssertFalse(consent.beginUpgrade())
    XCTAssertEqual(consent.access, .needsSignIn)
  }

  func testFollowing403AttemptsCoreConsentOnceWithoutRetryingOrLoggingErrors() async {
    var scopes: [Bool] = []
    let requests = FriendsHTTPTrace()
    let model = fixtureModel(trace: requests, handler: { _ in (403, "") }, authorize: { optionalPuzzles in
      scopes.append(optionalPuzzles)
      throw CancellationError()
    })
    let originalToken = model.accessToken
    let previousEvents = model.events.count

    await model.refreshFollowing()
    await model.refreshFollowing()

    XCTAssertEqual(requests.paths, ["/api/rel/following"])
    XCTAssertEqual(scopes, [false])
    XCTAssertEqual(model.followingAccess, .needsSignIn)
    XCTAssertEqual(model.accessToken, originalToken)
    XCTAssertEqual(model.events.count, previousEvents)
    XCTAssertNil(model.authError)
    XCTAssertFalse(model.isAuthenticating)
  }

  func testScopeUpgradeCannotReplaceSessionWithDifferentPlayer() async {
    let model = fixtureModel(handler: { _ in (403, "") }, authorize: { _ in
      LichessOAuthSession(accessToken: "other-token", username: "other-player")
    })
    let originalToken = model.accessToken
    await model.refreshFollowing()
    XCTAssertEqual(model.accountUsername, "me")
    XCTAssertEqual(model.accessToken, originalToken)
    XCTAssertNotEqual(model.accessToken, "other-token")
    XCTAssertEqual(model.followingAccess, .needsSignIn)
  }

  func testPresence403DoesNotTriggerScopeUpgradeOrDiscardFriends() async {
    let requests = FriendsHTTPTrace()
    let model = fixtureModel(trace: requests, handler: { request in
      let path = request.url!.path
      return path == "/api/rel/following" ? (200, #"{"id":"friend","username":"Friend"}"#) : (403, "")
    }, authorize: { _ in
      XCTFail("The presence endpoint must not trigger consent")
      throw CancellationError()
    })
    await model.refreshFollowing()
    XCTAssertEqual(requests.paths, ["/api/rel/following", "/api/users/status"])
    XCTAssertEqual(model.following.map(\.id), ["friend"])
    XCTAssertEqual(model.followingAccess, .available)
  }

  func testOpenInviteUsesCasualEndpointAndKeepsDistinctLinks() async throws {
    let trace = FriendsHTTPTrace()
    let response = #"{"id":"aBc12345","url":"https://lichess.org/aBc12345","urlWhite":"https://lichess.org/aBc12345?color=white","urlBlack":"https://lichess.org/aBc12345?color=black"}"#
    let model = fixtureModel(trace: trace, handler: { request in
      XCTAssertEqual(request.httpMethod, "POST")
      return (200, response)
    }, authorize: { _ in throw CancellationError() })
    let start = Date()
    await model.prepareOpenInvite(preset: SeekPreset.defaults[0])
    await model.prepareOpenInvite(preset: SeekPreset.defaults[1])
    let invite = try XCTUnwrap(model.openInvite)
    XCTAssertEqual(trace.paths, ["/api/challenge/open"])
    XCTAssertEqual(invite.challenge.id, "aBc12345")
    XCTAssertEqual(invite.challenge.urlWhite.query, "color=white")
    XCTAssertEqual(invite.challenge.urlBlack.query, "color=black")
    XCTAssertGreaterThanOrEqual(invite.expiresAt, start.addingTimeInterval(86_400))
    XCTAssertLessThanOrEqual(invite.expiresAt, Date().addingTimeInterval(86_400))
    model.discardExpiredOpenInvite(at: invite.expiresAt.addingTimeInterval(-1))
    XCTAssertNotNil(model.openInvite)
    model.discardExpiredOpenInvite(at: invite.expiresAt)
    XCTAssertNil(model.openInvite)
    XCTAssertEqual(trace.paths.count, 1, "Expiry is local, not a cancel request")
  }

  func testOpenInviteMissingSideLinksAndExplicitServerCancellation() async throws {
    let trace = FriendsHTTPTrace()
    let model = fixtureModel(trace: trace, handler: { request in
      if request.url?.path == "/api/challenge/open" {
        return (200, #"{"id":"aBc12345","url":"https://lichess.org/aBc12345"}"#)
      }
      XCTAssertEqual(request.httpMethod, "POST")
      return (200, "{}")
    }, authorize: { _ in throw CancellationError() })
    await model.prepareOpenInvite(preset: SeekPreset.defaults[0])
    let challenge = try XCTUnwrap(model.openInvite?.challenge)
    XCTAssertEqual(challenge.urlWhite, challenge.url)
    XCTAssertEqual(challenge.urlBlack, challenge.url)
    await model.cancelOpenInvite()
    await model.cancelOpenInvite()
    XCTAssertNil(model.openInvite)
    XCTAssertNil(model.openInviteError)
    XCTAssertEqual(trace.paths, ["/api/challenge/open", "/api/challenge/aBc12345/cancel"])
  }

  func testFailedCancellationKeepsInviteUntilMatchingGameStarts() async {
    let model = fixtureModel(handler: { request in
      if request.url?.path == "/api/challenge/open" {
        return (200, #"{"id":"aBc12345","url":"https://lichess.org/aBc12345"}"#)
      }
      return (503, "")
    }, authorize: { _ in throw CancellationError() })
    await model.prepareOpenInvite(preset: SeekPreset.defaults[0])
    await model.cancelOpenInvite()
    XCTAssertNotNil(model.openInviteError)
    model.finishOpenInviteIfMatching(gameID: "other123")
    XCTAssertEqual(model.openInvite?.challenge.id, "aBc12345")
    model.finishOpenInviteIfMatching(gameID: "aBc12345")
    XCTAssertNil(model.openInvite)
    XCTAssertNil(model.openInviteError)
  }

  private func fixtureModel(
    trace: FriendsHTTPTrace = FriendsHTTPTrace(),
    handler: @escaping @Sendable (URLRequest) -> (Int, String),
    authorize: @escaping @MainActor (Bool) async throws -> LichessOAuthSession
  ) -> LichessClientModel {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [FriendsURLProtocol.self]
    let token = UUID().uuidString
    FriendsURLProtocol.routes.register(token: token) { request in
      trace.record(request.url?.path ?? "")
      return handler(request)
    }
    addTeardownBlock { FriendsURLProtocol.routes.remove(token: token) }
    let model = LichessClientModel(apiClient: LichessAPIClient(session: URLSession(configuration: config)),
                                  restoreSession: false, authorize: authorize)
    model.accessToken = token
    model.accountUsername = "me"
    return model
  }
}

private final class FriendsHTTPTrace: @unchecked Sendable {
  private let lock = NSLock()
  private var entries: [String] = []
  var paths: [String] {
    lock.lock()
    defer { lock.unlock() }
    return entries
  }
  func record(_ path: String) {
    lock.lock()
    defer { lock.unlock() }
    entries.append(path)
  }
}

private final class FriendsRoutes: @unchecked Sendable {
  typealias Handler = @Sendable (URLRequest) -> (Int, String)
  private let lock = NSLock()
  private var handlers: [String: Handler] = [:]

  func register(token: String, handler: @escaping Handler) {
    lock.lock()
    defer { lock.unlock() }
    handlers["Bearer " + token] = handler
  }

  func remove(token: String) {
    lock.lock()
    defer { lock.unlock() }
    handlers.removeValue(forKey: "Bearer " + token)
  }

  func handler(for request: URLRequest) -> Handler? {
    lock.lock()
    defer { lock.unlock() }
    return handlers[request.value(forHTTPHeaderField: "Authorization") ?? ""]
  }
}

private final class FriendsURLProtocol: URLProtocol {
  static let routes = FriendsRoutes()

  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    guard let handler = Self.routes.handler(for: request), let url = request.url else {
      client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
      return
    }
    let (status, body) = handler(request)
    let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: Data(body.utf8))
    client?.urlProtocolDidFinishLoading(self)
  }

  override func stopLoading() {}
}
