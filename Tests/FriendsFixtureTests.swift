import SwiftUI
import XCTest
@testable import Lichess_Board

/// Renders the friend, challenge and invite screens from local sample data.
/// "Sending" here only ever reaches `HomeFixtureProtocol`.
extension RapidHomeFixtureTests {
  private var mary: LichessFollowedPlayer {
    LichessFollowedPlayer(id: "mary", username: "mary", rapidRating: 1600, online: true, url: "https://lichess.org/@/mary")
  }

  private func loadedFixture(friends: Bool = true) async -> Fixture {
    let fixture = makeFixture(friends: friends)
    HomeFixtureProtocol.responses[fixture.host]?.merge([
      "/api/crosstable/maple_knight/mary": #"{"users":{"maple_knight":4,"mary":3},"nbGames":7}"#,
      "/api/games/user/maple_knight": [
        #"{"id":"g1","status":"resign","winner":"white","rated":false,"clock":{"initial":900,"increment":10},"players":{"white":{"user":{"id":"maple_knight","name":"maple_knight"}},"black":{"user":{"id":"mary","name":"mary"}}}}"#,
        #"{"id":"g2","status":"mate","winner":"white","rated":true,"clock":{"initial":600,"increment":5},"players":{"white":{"user":{"id":"mary","name":"mary"}},"black":{"user":{"id":"maple_knight","name":"maple_knight"}}}}"#,
      ].joined(separator: "\n"),
      "/api/challenge/mary": #"{"challenge":{"id":"fixture1"}}"#,
      "/api/challenge/fixture1/cancel": #"{"ok":true}"#,
      "/api/challenge/open": #"{"id":"FIXTURE1","url":"https://lichess.org/FIXTURE1","urlWhite":"https://lichess.org/FIXTURE1?color=white","urlBlack":"https://lichess.org/FIXTURE1?color=black"}"#,
      "/api/challenge/FIXTURE1/cancel": #"{"ok":true}"#,
    ]) { $1 }
    if friends { await fixture.model.refreshFollowing() }
    return fixture
  }

  private func paths(_ fixture: Fixture) -> [String] {
    (HomeFixtureProtocol.requests[fixture.host] ?? []).map { $0.url!.path }
  }

  private func show(
    _ name: String, schemes: [UIUserInterfaceStyle] = [.light, .dark],
    category: UIContentSizeCategory? = nil, view: () -> some View
  ) async throws {
    for scheme in schemes {
      let window = try mount(view(), style: scheme, category: category)
      try await Task.sleep(for: .seconds(2))
      try snapshot(window, name: "\(name)-\(scheme.label)")
      window.rootViewController = nil
      window.isHidden = true
    }
  }

  private func sheet(_ model: LichessClientModel) -> some View {
    FriendsView(model: model, showInvite: {})
      .sheet(isPresented: .constant(true)) { FriendChallengeSheet(model: model, player: self.mary) }
  }

  func testFriendsListSearchAndEmptyScreens() async throws {
    let fixture = await loadedFixture()
    try await show("C1-friends") { FriendsView(model: fixture.model, showInvite: {}) }
    try await show("C1-friends-AX1", schemes: [.light], category: .accessibilityMedium) {
      FriendsView(model: fixture.model, showInvite: {})
    }
    fixture.model.playerSearchText = "ar"
    try await show("C3-search") { FriendsView(model: fixture.model, showInvite: {}) }
    fixture.model.playerSearchText = "zzz"
    try await show("C3-search-no-match", schemes: [.light]) { FriendsView(model: fixture.model, showInvite: {}) }

    let empty = await loadedFixture(friends: false)
    try await show("C2-empty") { FriendsView(model: empty.model, showInvite: {}) }
    XCTAssertFalse(paths(empty).contains { $0.contains("challenge") })
    XCTAssertFalse(paths(fixture).contains { $0.contains("challenge") })
  }

  func testFriendDetailAndSetupNeverSendByThemselves() async throws {
    let fixture = await loadedFixture()
    try await show("C4-friend") {
      NavigationStack { FriendDetailView(model: fixture.model, player: self.mary) }
    }
    try await show("C5-setup") { self.sheet(fixture.model) }
    XCTAssertTrue(paths(fixture).contains("/api/crosstable/maple_knight/mary"))
    XCTAssertFalse(paths(fixture).contains { $0.contains("challenge") || $0.contains("follow/") })
    XCTAssertNil(fixture.model.pendingDirectChallengeOpponent)
  }

  func testPendingDeclinedAndCancelWithTheChosenPreset() async throws {
    let fixture = await loadedFixture()
    let draft = FriendChallengeDraft(timeControl: SeekPreset.defaults[1], rated: false, color: .black)
    await fixture.model.challenge(mary, preset: draft.preset)
    XCTAssertEqual(fixture.model.pendingDirectChallengeID, "fixture1")
    XCTAssertEqual(paths(fixture).filter { $0 == "/api/challenge/mary" }.count, 1)
    try await show("C6-waiting") { self.sheet(fixture.model) }

    await fixture.model.cancelPendingDirectChallenge()
    XCTAssertNil(fixture.model.pendingDirectChallengeOpponent)
    XCTAssertEqual(paths(fixture).last, "/api/challenge/fixture1/cancel")

    for scheme in [UIUserInterfaceStyle.light, .dark] {
      await fixture.model.challenge(mary, preset: draft.preset)
      let window = try mount(sheet(fixture.model), style: scheme)
      try await Task.sleep(for: .seconds(1.5))
      // What a challengeDeclined event leaves behind in the model.
      fixture.model.challenges[0].status = .declined
      fixture.model.pendingDirectChallengeID = nil
      fixture.model.pendingDirectChallengeOpponent = nil
      fixture.model.pendingDirectChallengeLabel = nil
      fixture.model.isSendingDirectChallenge = false
      try await Task.sleep(for: .seconds(1.5))
      try snapshot(window, name: "C8-declined-\(scheme.label)")
      window.rootViewController = nil
      window.isHidden = true
    }
  }

  func testInviteCreationLinksAndExplicitCancel() async throws {
    let fixture = await loadedFixture()
    try await show("C7-create") { OpenChallengeInviteView(model: fixture.model) }
    XCTAssertFalse(paths(fixture).contains("/api/challenge/open"))

    await fixture.model.prepareOpenInvite(preset: SeekPreset.defaults[1])
    let invite = try XCTUnwrap(fixture.model.openInvite)
    XCTAssertEqual(invite.challenge.urlWhite.query, "color=white")
    try await show("C7-invite") { OpenChallengeInviteView(model: fixture.model) }
    try await show("C7-invite-AX1", schemes: [.light], category: .accessibilityMedium) {
      OpenChallengeInviteView(model: fixture.model)
    }
    XCTAssertNotNil(fixture.model.openInvite, "Looking at the invite must not cancel it")
    await fixture.model.cancelOpenInvite()
    XCTAssertNil(fixture.model.openInvite)
  }
}
