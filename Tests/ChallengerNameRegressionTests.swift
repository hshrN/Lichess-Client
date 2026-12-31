import XCTest
@testable import Lichess_Board

/// Which side of a challenge this account is on, driven by Lichess-shaped event lines.
/// Every request is answered locally; nothing reaches the network.
@MainActor
final class ChallengerNameRegressionTests: XCTestCase {
  private let me = "maple_knight"

  override func setUp() {
    super.setUp()
    ChallengeStub.reset()
    URLProtocol.registerClass(ChallengeStub.self)
  }

  override func tearDown() {
    URLProtocol.unregisterClass(ChallengeStub.self)
    super.tearDown()
  }

  func testIncomingChallengeKeepsTheChallengersNameAndRating() async throws {
    let model = try await model(after: [
      line("plain", from: ("kestrel", 1650), to: ("maple_knight", 1702)),
      line("cased", from: ("wren", 1500), to: ("Maple_Knight", 1702)),
      line("marked", from: ("finch", 1400), to: ("maple_knight", 1702), direction: "in"),
      line("unrated", from: ("robin", nil), to: ("maple_knight", 1702), direction: "in"),
    ])

    XCTAssertEqual(try challenge("plain", in: model).opponent, "kestrel")
    XCTAssertEqual(try challenge("plain", in: model).rating, 1650)
    XCTAssertEqual(try challenge("cased", in: model).opponent, "wren")
    XCTAssertEqual(try challenge("marked", in: model).opponent, "finch")
    XCTAssertNil(try challenge("unrated", in: model).rating as Int?)
    XCTAssertEqual(Set(shownAsIncoming(model)), ["plain", "cased", "marked", "unrated"])
    XCTAssertEqual(activity("Challenge received", in: model), ["robin", "finch", "wren", "kestrel"])
  }

  func testOwnOutgoingChallengeIsNeverOfferedAsIncoming() async throws {
    let model = try await model(after: [
      line("marked", from: ("maple_knight", 1702), to: ("mary", 1600), direction: "out"),
      line("cased", from: ("MAPLE_KNIGHT", 1702), to: ("aaron", 797)),
      line("link", from: ("maple_knight", 1702), to: nil),
    ])

    XCTAssertEqual(try challenge("marked", in: model).opponent, "mary")
    XCTAssertEqual(try challenge("marked", in: model).rating, 1600)
    XCTAssertEqual(try challenge("cased", in: model).opponent, "aaron")
    XCTAssertFalse(model.challenges.contains { $0.id == "link" }, "An open link has no opponent yet")
    XCTAssertEqual(shownAsIncoming(model), [])
    XCTAssertEqual(activity("Challenge received", in: model), [])

    model.accept(try challenge("marked", in: model))
    model.decline(try challenge("cased", in: model))
    try await Task.sleep(for: .milliseconds(300))
    XCTAssertEqual(ChallengeStub.writes, [])
  }

  func testAmbiguousEventsAreNotTreatedAsIncoming() async throws {
    let model = try await model(after: [
      line("strangers", from: ("kestrel", 1650), to: ("wren", 1500)),
      line("self", from: ("maple_knight", 1702), to: ("maple_knight", 1702)),
      line("open", from: ("kestrel", 1650), to: nil),
      line("conflictIn", from: ("maple_knight", 1702), to: ("mary", 1600), direction: "in"),
      line("conflictOut", from: ("kestrel", 1650), to: ("maple_knight", 1702), direction: "out"),
      line("elsewhere", from: ("kestrel", 1650), to: ("wren", 1500), direction: "in"),
      line("newValue", from: ("kestrel", 1650), to: ("maple_knight", 1702), direction: "sideways"),
    ])

    XCTAssertEqual(model.challenges.map(\.id), ["sentinel"])
    XCTAssertEqual(shownAsIncoming(model), [])
    XCTAssertEqual(activity("Challenge received", in: model), [])
  }

  func testUnknownAccountNameReliesOnTheDocumentedDirection() async throws {
    let model = try await model(username: "", after: [
      line("unmarked", from: ("kestrel", 1650), to: ("maple_knight", 1702)),
      line("marked", from: ("wren", 1500), to: ("maple_knight", 1702), direction: "in"),
    ])

    XCTAssertEqual(Set(model.challenges.map(\.id)), ["marked", "sentinel"])
  }

  func testCancelAndDeclineKeepIDsNamesAndOnlyClearTheMatchingSentChallenge() async throws {
    let model = makeModel()
    model.pendingDirectChallengeID = "sent1"
    model.pendingDirectChallengeOpponent = "kestrel"
    try await feed(model, [
      line("theirs", from: ("kestrel", 1650), to: ("maple_knight", 1702), direction: "in"),
      line("theirs", type: "challengeCanceled", from: ("kestrel", 1650), to: ("maple_knight", 1702), direction: "in"),
    ])
    XCTAssertEqual(try challenge("theirs", in: model).status, .canceled)
    XCTAssertEqual(activity("Challenge canceled", in: model), ["kestrel"])
    XCTAssertEqual(model.pendingDirectChallengeID, "sent1", "Their challenge is not the one we sent")

    try await feed(model, [
      line("sent1", type: "challengeDeclined", from: ("maple_knight", 1702), to: ("kestrel", 1650), direction: "out")
    ])
    XCTAssertEqual(activity("Challenge declined", in: model), ["kestrel"])
    XCTAssertNil(model.pendingDirectChallengeID)
    XCTAssertNil(model.pendingDirectChallengeOpponent)
  }

  func testSentChallengeStaysOutgoingThroughItsStreamEchoAndGameStart() async throws {
    let model = makeModel()
    await model.challenge(LichessFollowedPlayer(id: "mary", username: "mary", rapidRating: 1600, online: true, url: ""))
    XCTAssertEqual(model.pendingDirectChallengeID, "sent1")

    try await feed(model, [
      line("sent1", from: ("maple_knight", 1702), to: ("Mary", 1601), direction: "out"),
      line("sent1", from: ("kestrel", 1650), to: ("wren", 1500)),
    ])
    XCTAssertEqual(try challenge("sent1", in: model).opponent, "Mary", "An ambiguous event changes nothing")
    XCTAssertEqual(try challenge("sent1", in: model).rating, 1601)
    XCTAssertEqual(shownAsIncoming(model), [])

    try await feed(model, [
      #"{"type":"gameStart","game":{"gameId":"g1","color":"white","speed":"rapid","isMyTurn":true,"opponent":{"username":"Mary","rating":1601}}}"#
    ])
    XCTAssertEqual(try challenge("sent1", in: model).status, .accepted)
    XCTAssertNil(model.pendingDirectChallengeID)
    XCTAssertEqual(model.activeGame.id, "g1")
    XCTAssertEqual(ChallengeStub.writes, ["/api/challenge/mary"])
  }

  func testAcceptAndDeclineStillSendTheIncomingChallengesID() async throws {
    let model = try await model(after: [
      line("a1", from: ("kestrel", 1650), to: ("maple_knight", 1702)),
      line("d1", from: ("wren", 1500), to: ("maple_knight", 1702)),
    ])
    model.accessToken = "fixture-token"
    model.accept(try challenge("a1", in: model))
    for _ in 0..<100 where model.isSubmittingChallengeAction { try await Task.sleep(for: .milliseconds(50)) }
    model.decline(try challenge("d1", in: model))
    for _ in 0..<100 where ChallengeStub.writes.count < 2 { try await Task.sleep(for: .milliseconds(50)) }
    model.accessToken = ""
    XCTAssertEqual(ChallengeStub.writes, ["/api/challenge/a1/accept", "/api/challenge/d1/decline"])
  }

  // MARK: Helpers

  private func makeModel(username: String? = nil) -> LichessClientModel {
    let model = LichessClientModel(restoreSession: false)
    model.accessToken = "fixture-token"
    model.accountUsername = username ?? me
    return model
  }

  private func model(username: String? = nil, after lines: [String]) async throws -> LichessClientModel {
    let model = makeModel(username: username)
    try await feed(model, lines)
    return model
  }

  /// Streams the lines followed by a known incoming challenge, and waits for that marker.
  private func feed(_ model: LichessClientModel, _ lines: [String]) async throws {
    model.challenges.removeAll { $0.id == "sentinel" }
    ChallengeStub.lines = lines + [line("sentinel", from: ("marker", 1500), to: (me, 1500), direction: "in")]
    model.accessToken = "fixture-token"
    model.refreshMockStream()
    for _ in 0..<100 where !model.challenges.contains(where: { $0.id == "sentinel" }) {
      try await Task.sleep(for: .milliseconds(50))
    }
    XCTAssertTrue(model.challenges.contains { $0.id == "sentinel" })
    // Stops the reconnect loop before it can ask again.
    model.accessToken = ""
    // The marker's own activity entry is not part of any expectation.
    model.events.removeAll { $0.detail == "marker" }
  }

  private func line(
    _ id: String, type: String = "challenge", from: (String, Int?), to: (String, Int?)?,
    direction: String? = nil
  ) -> String {
    func user(_ value: (String, Int?)) -> String {
      let rating = value.1.map { #","rating":\#($0)"# } ?? ""
      return #"{"name":"\#(value.0)"\#(rating)}"#
    }
    let side = direction.map { #","direction":"\#($0)""# } ?? ""
    return #"{"type":"\#(type)","challenge":{"id":"\#(id)","rated":false,"challenger":\#(user(from)),"destUser":\#(to.map(user) ?? "null")\#(side),"timeControl":{"show":"15+10"}}}"#
  }

  private func challenge(_ id: String, in model: LichessClientModel) throws -> LichessChallenge {
    try XCTUnwrap(model.challenges.first { $0.id == id }, "No challenge \(id)")
  }

  private func shownAsIncoming(_ model: LichessClientModel) -> [String] {
    HomeState.incomingChallenges(model.challenges, outgoingID: nil, inviteID: nil)
      .map(\.id).filter { $0 != "sentinel" }
  }

  private func activity(_ title: String, in model: LichessClientModel) -> [String] {
    model.events.filter { $0.title == title }.map(\.detail)
  }
}

private final class ChallengeStub: URLProtocol, @unchecked Sendable {
  nonisolated(unsafe) static var lines: [String] = []
  nonisolated(unsafe) static var writes: [String] = []

  static func reset() {
    lines = []
    writes = []
  }

  override class func canInit(with request: URLRequest) -> Bool {
    request.value(forHTTPHeaderField: "Authorization") == "Bearer fixture-token"
  }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func stopLoading() {}

  override func startLoading() {
    let path = request.url?.path ?? ""
    var body = ""
    if path == "/api/stream/event" {
      body = Self.lines.joined(separator: "\n") + "\n"
    } else if request.httpMethod == "POST" {
      Self.writes.append(path)
      body = #"{"challenge":{"id":"sent1"}}"#
    }
    let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: Data(body.utf8))
    client?.urlProtocolDidFinishLoading(self)
  }
}
