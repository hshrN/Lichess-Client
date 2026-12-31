import XCTest
@testable import Lichess_Board

/// Challenge choices, sheet phases and friend wording.
final class FriendStateTests: XCTestCase {
  func testDraftSendsExactlyTheChosenClockModeAndColor() throws {
    let api = LichessBoardAPI(accessToken: "test-only")
    for control in SeekPreset.defaults {
      for rated in [false, true] {
        for color in SeekColor.allCases {
          let draft = FriendChallengeDraft(timeControl: control, rated: rated, color: color)
          // Same request builder as challenge(_:preset:), without sending it.
          let request = api.challengeRequest(username: "friend", preset: draft.preset)
          var form = URLComponents()
          form.percentEncodedQuery = String(decoding: try XCTUnwrap(request.httpBody), as: UTF8.self)
          let fields = try XCTUnwrap(form.queryItems)
          func value(_ key: String) -> String? { fields.first { $0.name == key }?.value }
          XCTAssertEqual(value("clock.limit"), String(try XCTUnwrap(control.time) * 60))
          XCTAssertEqual(value("clock.increment"), String(try XCTUnwrap(control.increment)))
          XCTAssertEqual(value("rated"), rated ? "true" : "false")
          XCTAssertEqual(value("color"), color == .random ? nil : color.rawValue)
        }
      }
    }
  }

  func testNewDraftStartsCasualAndDoesNotInheritADiscardedOne() {
    var discarded = FriendChallengeDraft()
    discarded.timeControl = SeekPreset.defaults[2]
    discarded.color = .black
    let next = FriendChallengeDraft()
    XCTAssertNotEqual(next, discarded)
    XCTAssertEqual(next.summary, "10+5 · Casual · random colour")
  }

  func testSheetPhaseFollowsTheModelsChallengeList() {
    func challenge(_ status: ChallengeStatus) -> [LichessChallenge] {
      [LichessChallenge(id: "c1", direction: .outgoing, opponent: "mary", rating: 1600, control: "Rapid 10+5", rated: false, status: status)]
    }
    func phase(_ pending: String?, _ sent: String?, _ list: [LichessChallenge]) -> FriendChallengePhase {
      .current(player: "mary", sentID: sent, pendingOpponent: pending, challenges: list)
    }
    XCTAssertEqual(phase(nil, nil, []), .setup)
    XCTAssertEqual(phase("Mary", "c1", challenge(.pending)), .waiting)
    XCTAssertEqual(phase("zara", nil, []), .setup)
    XCTAssertEqual(phase(nil, "c1", challenge(.declined)), .declined)
    XCTAssertEqual(phase(nil, "c1", challenge(.canceled)), .unanswered)
    XCTAssertEqual(phase(nil, nil, challenge(.declined)), .setup, "An old answer is not replayed")
  }

  func testScoresSortingAndGameWording() throws {
    let table = LichessResponse.Crosstable(users: ["me": 3.5, "friend": 0.5], nbGames: 4)
    let score = try XCTUnwrap(FriendState.score(table, me: "Me", friend: "Friend"))
    XCTAssertEqual(score.mine, "3½")
    XCTAssertEqual(score.theirs, "½")
    XCTAssertNil(FriendState.score(.init(users: [:], nbGames: 0), me: "me", friend: "friend"))

    var friends = LichessFollowedPlayer.samples
    friends.reverse()
    XCTAssertEqual(FriendState.sorted(friends).map(\.username), ["bobby", "mary", "aaron"])
    XCTAssertEqual(FriendState.sorted(friends, matching: " AR ").map(\.username), ["mary", "aaron"])
    XCTAssertEqual(FriendState.ending("outoftime"), "On time")
  }
}
