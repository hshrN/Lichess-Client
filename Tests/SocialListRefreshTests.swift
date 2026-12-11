import Foundation
import XCTest
@testable import Lichess_Board

@MainActor
final class SocialListRefreshTests: XCTestCase {
  func testEmptySuccessClearsLastGoodLists() async {
    await check([.http(200, "")], expected: [])
  }

  func testWhitespaceKeepalivesAreAnEmptySnapshot() async {
    await check([.http(200, " \n\t\r\n")], expected: [])
  }

  func testNoContentAfterRateLimitClearsLastGoodLists() async {
    await check([.http(429, ""), .http(204, "")], expected: [])
  }

  func testFailedHTTPRefreshKeepsLastGoodLists() async {
    let error = LichessAPIError.http(statusCode: 503, body: "unavailable")
    await check([.http(503, "unavailable")], expected: ["before"], failure: error.localizedDescription)
  }

  func testTransportFailureKeepsLastGoodLists() async {
    await check([.offline], expected: ["before"], failure: URLError(.notConnectedToInternet).localizedDescription)
  }

  func testNonblankBodyWithoutAnyPlayersIsNotAnEmptySnapshot() async {
    await check([.http(200, "{\n{}\n[]\n")], expected: ["before"],
                failure: LichessAPIError.invalidResponse.localizedDescription)
  }

  func testValidPlayersStillReplaceListWhenOtherRecordsAreMalformed() async {
    await check([.http(200, "{\n{\"id\":\"after\"}\n{}\n")], expected: ["after"])
  }

  private func check(_ replies: [SocialListReply], expected: [String], failure: String? = nil,
                     file: StaticString = #filePath, line: UInt = #line) async {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [SocialListWire.self]
    config.urlCache = nil
    let session = URLSession(configuration: config)
    let client = LichessAPIClient(session: session, cooldown: 0, sleeper: { _ in })
    let model = LichessClientModel(restoreSession: false, session: session, apiClient: client)
    let token = SocialListWire.register([.http(200, #"{"id":"before"}"#)] + replies)
    model.accessToken = token
    defer {
      SocialListWire.remove(token)
      session.invalidateAndCancel()
    }

    await model.refreshFollowing()
    await model.refreshOnlineBots()
    XCTAssertEqual(model.following.map(\.id), ["before"], file: file, line: line)
    XCTAssertEqual(model.onlineBots.map(\.id), ["before"], file: file, line: line)

    await model.refreshFollowing()
    XCTAssertEqual(model.following.map(\.id), expected, file: file, line: line)
    XCTAssertEqual(model.events.first?.title, failure == nil ? "Following updated" : "Following refresh failed", file: file, line: line)
    XCTAssertEqual(model.events.first?.detail, failure ?? "\(expected.count) players", file: file, line: line)

    await model.refreshOnlineBots()
    XCTAssertEqual(model.onlineBots.map(\.id), expected, file: file, line: line)
    XCTAssertEqual(model.events.first?.title, failure == nil ? "Online bots updated" : "Bot list refresh failed", file: file, line: line)
    XCTAssertEqual(model.events.first?.detail, failure ?? "\(expected.count) bots", file: file, line: line)
  }
}

private enum SocialListReply {
  case http(Int, String)
  case offline
}

// Every request is intercepted. Separate synthetic tokens keep simultaneous test replays independent.
private final class SocialListWire: URLProtocol {
  private static let lock = NSLock()
  private static var scripts: [String: [String: [SocialListReply]]] = [:]

  static func register(_ replies: [SocialListReply]) -> String {
    let token = "fixture-\(UUID().uuidString)"
    lock.withLock {
      scripts["Bearer \(token)"] = ["/api/rel/following": replies, "/api/bot/online": replies]
    }
    return token
  }

  static func remove(_ token: String) {
    lock.withLock { scripts["Bearer \(token)"] = nil }
  }

  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    guard let url = request.url, let key = request.value(forHTTPHeaderField: "Authorization"),
          let reply = Self.lock.withLock({ () -> SocialListReply? in
            guard Self.scripts[key]?[url.path]?.isEmpty == false else { return nil }
            return Self.scripts[key]?[url.path]?.removeFirst()
          }) else {
      client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
      return
    }

    switch reply {
    case let .http(status, body):
      let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil,
                                     headerFields: ["Content-Type": "application/x-ndjson"])!
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
      if !body.isEmpty { client?.urlProtocol(self, didLoad: Data(body.utf8)) }
      client?.urlProtocolDidFinishLoading(self)
    case .offline:
      client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
    }
  }

  override func stopLoading() {}
}
