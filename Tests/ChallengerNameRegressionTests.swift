import XCTest
@testable import Lichess_Board

/// Demonstrates a known data-layer bug with a Lichess-shaped incoming challenge event.
/// The stream is answered locally. Remove `XCTExpectFailure` when the model is fixed.
@MainActor
final class ChallengerNameRegressionTests: XCTestCase {
  func testIncomingChallengeKeepsTheChallengersName() async throws {
    URLProtocol.registerClass(EventStreamStub.self)
    defer { URLProtocol.unregisterClass(EventStreamStub.self) }

    let model = LichessClientModel(restoreSession: false)
    model.accessToken = "fixture-token"
    model.accountUsername = "maple_knight"
    model.refreshMockStream()
    for _ in 0..<100 where !model.challenges.contains(where: { $0.id == "incoming1" }) {
      try await Task.sleep(for: .milliseconds(50))
    }
    // Stops the reconnect loop before it can ask again.
    model.accessToken = ""

    let challenge = try XCTUnwrap(model.challenges.first { $0.id == "incoming1" })
    XCTExpectFailure("The model stores the recipient (us) as the opponent of an incoming challenge.") {
      XCTAssertEqual(challenge.opponent, "kestrel")
    }
  }
}

private final class EventStreamStub: URLProtocol, @unchecked Sendable {
  override class func canInit(with request: URLRequest) -> Bool {
    request.url?.path == "/api/stream/event" && request.value(forHTTPHeaderField: "Authorization") == "Bearer fixture-token"
  }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func stopLoading() {}

  override func startLoading() {
    let line = #"{"type":"challenge","challenge":{"id":"incoming1","rated":false,"challenger":{"name":"kestrel","rating":1650},"destUser":{"name":"maple_knight","rating":1702},"timeControl":{"show":"15+10"}}}"# + "\n"
    let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: Data(line.utf8))
    client?.urlProtocolDidFinishLoading(self)
  }
}
