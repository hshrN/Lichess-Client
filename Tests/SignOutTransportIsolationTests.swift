import ChessKit
import Foundation
import XCTest
@testable import Lichess_Board

@MainActor
final class SignOutTransportIsolationTests: XCTestCase {
  func testSignOutIgnoresHandedOffMoveWhileRevocationIsPending() async throws {
    for status in [200, 400] {
      try await replaySignOut(moveStatus: status)
    }
  }

  func testLateChallengeRepliesCannotRestorePendingStateAfterSignOut() async throws {
    for status in [200, 400] {
      let arrived = expectation(description: "Challenge reached local transport")
      HeldSignOutMove.prepare(arrived)
      let configuration = URLSessionConfiguration.ephemeral
      configuration.protocolClasses = [HeldSignOutMove.self]
      let session = URLSession(configuration: configuration)
      defer {
        session.invalidateAndCancel()
        HeldSignOutMove.prepare(nil)
      }
      let model = LichessClientModel(restoreSession: false, session: session,
                                     accountSession: .init(store: MemorySessionStore(), revoke: { _ in }))
      model.accessToken = "offline"
      let task = Task { await model.challenge(LichessFollowedPlayer.samples[0]) }
      await fulfillment(of: [arrived], timeout: 5)
      let wire = try XCTUnwrap(HeldSignOutMove.capture)
      await model.signOut()
      let eventIDs = model.events.map(\.id)
      wire.respond(status: status, body: #"{"challenge":{"id":"obsolete"}}"#)
      await task.value
      XCTAssertFalse(model.isSendingDirectChallenge)
      XCTAssertNil(model.pendingDirectChallengeID)
      XCTAssertTrue(model.challenges.isEmpty)
      XCTAssertEqual(model.events.map(\.id), eventIDs)
    }
  }

  func testOldChallengeCancellationCannotClearNewChallengeAgainstSamePlayer() async throws {
    let arrived = expectation(description: "Cancellation reached local transport")
    HeldSignOutMove.prepare(arrived)
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [HeldSignOutMove.self]
    let session = URLSession(configuration: configuration)
    defer {
      session.invalidateAndCancel()
      HeldSignOutMove.prepare(nil)
    }
    let model = LichessClientModel(restoreSession: false, session: session)
    model.accessToken = "offline"
    model.isSendingDirectChallenge = true
    model.pendingDirectChallengeID = "first"
    model.pendingDirectChallengeOpponent = "Guest"
    let task = Task { await model.cancelPendingDirectChallenge() }
    await fulfillment(of: [arrived], timeout: 5)
    let wire = try XCTUnwrap(HeldSignOutMove.capture)
    let canceled = Data(#"{"type":"challengeCanceled","challenge":{"id":"first","rated":false,"challenger":{"name":"Me"},"destUser":{"name":"Guest"}}}"#.utf8)
    model.handleEventStreamLine(canceled)
    XCTAssertFalse(model.isCancellingDirectChallenge)
    model.isSendingDirectChallenge = true
    model.pendingDirectChallengeID = "second"
    model.pendingDirectChallengeOpponent = "Guest"
    model.handleEventStreamLine(canceled)
    XCTAssertEqual(model.pendingDirectChallengeID, "second")
    let eventIDs = model.events.map(\.id)
    wire.respond(status: 200)
    await task.value
    XCTAssertTrue(model.isSendingDirectChallenge)
    XCTAssertEqual(model.pendingDirectChallengeID, "second")
    XCTAssertEqual(model.events.map(\.id), eventIDs)
  }

  func testFollowingAndBotsIgnoreResponsesFromDepartedSession() async throws {
    for path in ["/api/rel/following", "/api/bot/online"] {
      for status in [200, 503] {
        for nextToken in [nil, "second-fixture", "first-fixture"] as [String?] {
          try await replaySocialRefresh(path: path, status: status, nextToken: nextToken)
        }
      }
    }
  }

  private func replaySocialRefresh(path: String, status: Int, nextToken: String?) async throws {
    let arrived = expectation(description: "Social refresh reached local transport")
    HeldSignOutMove.prepare(arrived)
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [HeldSignOutMove.self]
    let session = URLSession(configuration: configuration)
    defer {
      session.invalidateAndCancel()
      HeldSignOutMove.prepare(nil)
    }
    let model = LichessClientModel(restoreSession: false, session: session,
                                   accountSession: .init(store: MemorySessionStore(), revoke: { _ in }))
    model.accessToken = "first-fixture"
    model.following = LichessFollowedPlayer.samples
    model.onlineBots = LichessBotPlayer.samples
    model.playerSearchText = "First account search"
    let refresh = Task {
      if path == "/api/rel/following" {
        await model.refreshFollowing()
      } else {
        await model.refreshOnlineBots()
      }
    }
    await fulfillment(of: [arrived], timeout: 5)
    let wire = try XCTUnwrap(HeldSignOutMove.capture)
    XCTAssertEqual(wire.request.url?.path, path)
    XCTAssertEqual(wire.request.value(forHTTPHeaderField: "Authorization"), "Bearer first-fixture")

    await model.signOut()
    XCTAssertTrue(model.following.isEmpty)
    XCTAssertTrue(model.onlineBots.isEmpty)
    XCTAssertTrue(model.playerSearchText.isEmpty)

    if let nextToken {
      model.accessToken = nextToken
      model.following = [LichessFollowedPlayer.samples[1]]
      model.onlineBots = [LichessBotPlayer.samples[1]]
      model.playerSearchText = "Current search"
    }
    let following = model.following.map(\.id)
    let bots = model.onlineBots.map(\.id)
    let search = model.playerSearchText
    let events = model.events.map(\.id)
    wire.respond(status: status, body: #"{"id":"departed"}"#)
    await refresh.value
    XCTAssertEqual(model.following.map(\.id), following)
    XCTAssertEqual(model.onlineBots.map(\.id), bots)
    XCTAssertEqual(model.playerSearchText, search)
    XCTAssertEqual(model.events.map(\.id), events)
  }

  private func replaySignOut(moveStatus: Int) async throws {
    let token = "synthetic-offline-fixture"
    let store = MemorySessionStore()
    store.saveSession(accessToken: token, username: "Fixture")
    let arrived = expectation(description: "move POST reached the local protocol")
    HeldSignOutMove.prepare(arrived)
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [HeldSignOutMove.self]
    configuration.urlCredentialStorage = nil
    configuration.httpCookieStorage = nil
    let session = URLSession(configuration: configuration)

    let revoking = expectation(description: "fake revoker received departing credential")
    let (gate, release) = AsyncStream<Void>.makeStream()
    var revocations = 0
    var sounds = 0
    let model = LichessClientModel(restoreSession: false, session: session, accountSession: .init(
      store: store,
      revoke: { supplied in
        XCTAssertTrue(supplied == token, "Revocation received the wrong fixture credential")
        revocations += 1
        revoking.fulfill()
        for await _ in gate {}
      }
    )) { _ in sounds += 1 }
    defer {
      release.finish()
      session.invalidateAndCancel()
      HeldSignOutMove.prepare(nil)
    }

    model.accessToken = token
    model.accountUsername = "Fixture"
    model.streamState = .connected
    model.isInGame = true
    model.activeGame.id = "offlineGame"
    model.handleGameStreamLine(Data("""
      {"type":"gameFull","id":"offlineGame","initialFen":"startpos","speed":"rapid",
       "white":{"name":"Fixture"},"black":{"name":"Opponent"},
       "state":{"moves":"","wtime":40000,"btime":40000,"status":"started"}}
      """.utf8))
    let origin = model.board.position.fen
    model.selectBoardSquare(Square("e2"))
    model.selectBoardSquare(Square("e4"))
    let oldMove = try XCTUnwrap(model.pendingMoveResponse)
    await fulfillment(of: [arrived], timeout: 5)
    let wire = try XCTUnwrap(HeldSignOutMove.capture)
    XCTAssertEqual(wire.request.httpMethod, "POST")
    XCTAssertEqual(wire.request.url?.path, "/api/board/game/offlineGame/move/e2e4")
    XCTAssertFalse(oldMove.isCancelled)

    let signedOut = expectation(description: "signOut returned")
    var signOutReturned = false
    Task {
      await model.signOut()
      signOutReturned = true
      signedOut.fulfill()
    }
    await fulfillment(of: [revoking], timeout: 5)
    XCTAssertFalse(signOutReturned)
    XCTAssertTrue(model.accessToken.isEmpty)
    XCTAssertTrue(model.accountUsername.isEmpty)
    XCTAssertNil(store.session)
    XCTAssertEqual(store.clearCount, 1)
    XCTAssertEqual(model.streamState, .disconnected)
    XCTAssertFalse(model.isInGame)
    XCTAssertFalse(model.hasLoadedGameState)
    XCTAssertNil(model.pendingMoveResponse)
    XCTAssertTrue(oldMove.isCancelled)
    XCTAssertEqual(model.events.first?.title, "Signed out")
    let eventIDs = model.events.map(\.id)

    // Keep revocation suspended until the actual owner of the move has drained.
    wire.respond(status: moveStatus)
    let drained = expectation(description: "abandoned move owner finished")
    Task { await oldMove.value; drained.fulfill() }
    await fulfillment(of: [drained], timeout: 5)
    XCTAssertFalse(signOutReturned)
    XCTAssertEqual(model.board.position.fen, origin)
    XCTAssertTrue(model.activeGame.moves.isEmpty)
    XCTAssertEqual(model.events.map(\.id), eventIDs, "An obsolete response added a feed event")
    XCTAssertFalse(model.events.contains { $0.title == "Move failed" })
    XCTAssertEqual(sounds, 0)

    release.finish()
    await fulfillment(of: [signedOut], timeout: 5)
    XCTAssertEqual(revocations, 1)
    XCTAssertNil(model.authError)
  }
}

private final class MemorySessionStore: AuthTokenStoring {
  private(set) var session: LichessAccountSession?
  private(set) var clearCount = 0
  func loadSession() -> LichessAccountSession? { session }
  func saveSession(accessToken: String, username: String) {
    session = .init(accessToken: accessToken, username: username)
  }
  func clearSession() { session = nil; clearCount += 1 }
}

/// Captures exactly one transfer per replay. Unexpected requests also stay in-process.
private final class HeldSignOutMove: URLProtocol {
  private static let lock = NSLock()
  private static var arrival: XCTestExpectation?
  private static var held: HeldSignOutMove?
  static var capture: HeldSignOutMove? { lock.withLock { held } }

  static func prepare(_ expectation: XCTestExpectation?) {
    lock.withLock { held = nil; arrival = expectation }
  }
  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func startLoading() {
    let signal = Self.lock.withLock { () -> XCTestExpectation? in
      guard let arrival = Self.arrival else { return nil }
      Self.held = self
      Self.arrival = nil
      return arrival
    }
    guard let signal else {
      XCTFail("Unexpected extra transport request")
      client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
      return
    }
    signal.fulfill()
  }
  override func stopLoading() {}
  func respond(status: Int, body: String = "") {
    let http = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
    client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
    if !body.isEmpty { client?.urlProtocol(self, didLoad: Data(body.utf8)) }
    client?.urlProtocolDidFinishLoading(self)
  }
}
