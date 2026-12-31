import SwiftUI
import XCTest
@testable import Lichess_Board

/// Mounts the real `ContentView` with a model holding local sample data and renders each
/// Home state. Every request is answered here; nothing reaches the network.
/// Set `TEST_RUNNER_HOME_SNAPSHOT_DIR` to also write the renders as PNG files.
@MainActor
final class RapidHomeFixtureTests: XCTestCase {
  func testEmptyHome() async throws {
    let fixture = makeFixture(friends: false, games: false)
    try await render(fixture.model, name: "A3-empty")
    try assertOnlyReads(fixture)
  }

  func testPopulatedHome() async throws {
    let fixture = makeFixture()
    try await render(fixture.model, name: "B1-populated")
    XCTAssertEqual(fixture.model.following.count, 5)
    XCTAssertEqual(fixture.model.following.filter(\.online).count, 3)
    try await render(fixture.model, name: "B1-populated-AX1", schemes: [.light], category: .accessibilityMedium)
    try assertOnlyReads(fixture)
  }

  func testIncomingChallengeBannerThenSlot() async throws {
    for scheme in [UIUserInterfaceStyle.light, .dark] {
      let fixture = makeFixture()
      let window = try mount(ContentView(model: fixture.model), style: scheme)
      try await Task.sleep(for: .seconds(2))
      // The event stream stores the recipient's name for an incoming challenge.
      fixture.model.challenges = [LichessChallenge(
        id: "fixture1", opponent: "maple_knight", rating: 1650, control: "15+10", rated: false, status: .pending)]
      try await Task.sleep(for: .seconds(1))
      try snapshot(window, name: "E3-banner-\(scheme.label)")
      try await Task.sleep(for: .seconds(6))
      try snapshot(window, name: "B2-incoming-\(scheme.label)")
      window.isHidden = true
      try assertOnlyReads(fixture)
    }
  }

  func testSeekingHome() async throws {
    let fixture = makeFixture()
    fixture.model.selectedSeekPreset = SeekPreset.defaults[0]
    fixture.model.isSearching = true
    try await render(fixture.model, name: "B4-seeking", wait: 7.3)
    XCTAssertTrue(fixture.model.isSearching)
    try assertOnlyReads(fixture)
  }

  func testOfflineHome() async throws {
    let fixture = makeFixture()
    fixture.model.streamState = .reconnecting
    try await render(fixture.model, name: "B8-offline")
    try assertOnlyReads(fixture)
  }

  func testOutgoingChallengeAndSeekProblem() async throws {
    let fixture = makeFixture()
    fixture.model.isSendingDirectChallenge = true
    fixture.model.pendingDirectChallengeID = "fixture2"
    fixture.model.pendingDirectChallengeOpponent = "zara"
    fixture.model.pendingDirectChallengeLabel = "zara • Rapid 10+5"
    fixture.model.events = [LichessEvent(
      title: "Seek ended", detail: "No match found after 90 seconds.", systemImage: "info")]
    try await render(fixture.model, name: "held-outgoing")
    try assertOnlyReads(fixture)
  }

  func testFriendsList() async throws {
    let fixture = makeFixture()
    await fixture.model.refreshFollowing()
    for scheme in [UIUserInterfaceStyle.light, .dark] {
      let window = try mount(FriendsView(model: fixture.model, showInvite: {}), style: scheme)
      try await Task.sleep(for: .seconds(1.5))
      try snapshot(window, name: "friends-\(scheme.label)")
      window.isHidden = true
    }
    try assertOnlyReads(fixture)
  }

  // MARK: Fixture

  private struct Fixture {
    let model: LichessClientModel
    let host: String
  }

  private func makeFixture(friends: Bool = true, games: Bool = true) -> Fixture {
    let id = UUID().uuidString
    let names = ["mary", "zara", "danny_k", "theo", "priya"]
    let following = friends
      ? names.map { #"{"id":"\#($0)","username":"\#($0)","perfs":{"rapid":{"rating":1600}}}"# }.joined(separator: "\n")
      : ""
    let statuses = "[" + names.map {
      #"{"id":"\#($0)","name":"\#($0)","online":\#(["mary", "zara", "danny_k"].contains($0))}"#
    }.joined(separator: ",") + "]"
    let recent = games
      ? #"{"id":"g1","status":"mate","winner":"white","rated":true,"clock":{"initial":900,"increment":10},"players":{"white":{"user":{"id":"maple_knight","name":"maple_knight"}},"black":{"user":{"id":"kestrel","name":"kestrel"}}}}"#
      : ""
    HomeFixtureProtocol.responses[id] = [
      "/api/rel/following": following,
      "/api/users/status": statuses,
      "/api/games/user/maple_knight": recent,
    ]

    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [HomeFixtureProtocol.self]
    configuration.httpAdditionalHeaders = ["X-Fixture": id]
    let model = LichessClientModel(
      apiClient: LichessAPIClient(session: URLSession(configuration: configuration)),
      restoreSession: false,
      authorize: { _ in
        XCTFail("A fixture must never start sign-in")
        throw CancellationError()
      })
    model.accessToken = "fixture-token"
    model.accountUsername = "maple_knight"
    model.streamState = .connected
    model.events = []
    return Fixture(model: model, host: id)
  }

  private func assertOnlyReads(_ fixture: Fixture) throws {
    let requests = HomeFixtureProtocol.requests[fixture.host] ?? []
    XCTAssertFalse(requests.isEmpty)
    let allowed = Set(HomeFixtureProtocol.responses[fixture.host]!.keys)
    for request in requests {
      XCTAssertTrue(allowed.contains(request.url!.path), "Unexpected \(request.url!.path)")
      XCTAssertFalse(request.url!.path.contains("seek"))
      XCTAssertFalse(request.url!.path.contains("challenge"))
    }
  }

  // MARK: Rendering

  private func render(
    _ model: LichessClientModel, name: String, schemes: [UIUserInterfaceStyle] = [.light, .dark],
    category: UIContentSizeCategory? = nil, wait: Double = 2
  ) async throws {
    for scheme in schemes {
      let window = try mount(ContentView(model: model), style: scheme, category: category)
      try await Task.sleep(for: .seconds(wait))
      try snapshot(window, name: "\(name)-\(scheme.label)")
      window.isHidden = true
    }
  }

  private func mount(
    _ view: some View, style: UIUserInterfaceStyle, category: UIContentSizeCategory? = nil
  ) throws -> UIWindow {
    let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene)
    window.overrideUserInterfaceStyle = style
    if let category { window.traitOverrides.preferredContentSizeCategory = category }
    window.windowLevel = .alert
    window.rootViewController = UIHostingController(rootView: view)
    window.makeKeyAndVisible()
    return window
  }

  private func snapshot(_ window: UIWindow, name: String) throws {
    let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
      window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
    }
    let attachment = XCTAttachment(image: image)
    attachment.name = "fixture-\(name)"
    attachment.lifetime = .keepAlways
    add(attachment)
    if let folder = ProcessInfo.processInfo.environment["HOME_SNAPSHOT_DIR"] {
      try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: "\(folder)/fixture-\(name).png"))
    }
  }
}

private extension UIUserInterfaceStyle {
  var label: String { self == .dark ? "dark" : "light" }
}

/// Answers each fixture session from its own table and records what was asked.
private final class HomeFixtureProtocol: URLProtocol, @unchecked Sendable {
  nonisolated(unsafe) static var responses: [String: [String: String]] = [:]
  nonisolated(unsafe) static var requests: [String: [URLRequest]] = [:]
  private static let lock = NSLock()

  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func stopLoading() {}

  override func startLoading() {
    let id = request.value(forHTTPHeaderField: "X-Fixture") ?? ""
    Self.lock.lock()
    Self.requests[id, default: []].append(request)
    let body = Self.responses[id]?[request.url!.path]
    Self.lock.unlock()
    let response = HTTPURLResponse(
      url: request.url!, statusCode: body == nil ? 404 : 200, httpVersion: nil, headerFields: nil)!
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: Data((body ?? "").utf8))
    client?.urlProtocolDidFinishLoading(self)
  }
}
