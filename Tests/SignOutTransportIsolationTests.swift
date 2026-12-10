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
  func respond(status: Int) {
    let http = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
    client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
    client?.urlProtocolDidFinishLoading(self)
  }
}
