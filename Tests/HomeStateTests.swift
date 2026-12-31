import XCTest
@testable import Lichess_Board

/// The rules behind the Home screen: seek choices, challenge wording, problems and last game.
final class HomeStateTests: XCTestCase {
  func testRatedAndColorChoicesReachTheSeekRequest() {
    let api = LichessBoardAPI(accessToken: "fixture")
    for base in SeekPreset.defaults {
      let chosen = HomeState.seekPreset(base, rated: true, color: .black)
      XCTAssertEqual(chosen.time, base.time)
      XCTAssertEqual(chosen.increment, base.increment)
      let body = String(decoding: api.seekRequest(preset: chosen).httpBody ?? Data(), as: UTF8.self)
      XCTAssertTrue(body.contains("rated=true"), body)
      XCTAssertTrue(body.contains("color=black"), body)
    }
    let casual = HomeState.seekPreset(SeekPreset.defaults[2], rated: false, color: .random)
    let body = String(decoding: api.seekRequest(preset: casual).httpBody ?? Data(), as: UTF8.self)
    XCTAssertTrue(body.contains("rated=false"), body)
    XCTAssertFalse(body.contains("color="), body)
  }

  func testTimeKeysMatchByClockAndReadAloud() {
    let changed = HomeState.seekPreset(SeekPreset.defaults[0], rated: true, color: .white)
    XCTAssertTrue(HomeState.isSameClock(changed, SeekPreset.defaults[0]))
    XCTAssertFalse(HomeState.isSameClock(changed, SeekPreset.defaults[1]))
    XCTAssertEqual(
      HomeState.accessibilityLabel(for: SeekPreset.defaults[0]), "Play Rapid, 10 minutes plus 5 seconds")
    XCTAssertEqual(HomeState.elapsed(7), "0:07")
    XCTAssertEqual(HomeState.elapsed(75), "1:15")
  }

  func testOwnTrackedChallengeAndInviteAreNotShownAsIncoming() {
    func challenge(_ id: String, _ status: ChallengeStatus = .pending) -> LichessChallenge {
      LichessChallenge(id: id, opponent: "x", rating: 1500, control: "10+5", rated: false, status: status)
    }
    let shown = HomeState.incomingChallenges(
      [challenge("mine"), challenge("invite"), challenge("old", .declined), challenge("theirs")],
      outgoingID: "mine", inviteID: "invite")
    XCTAssertEqual(shown.map(\.id), ["theirs"])
  }

  func testOwnUsernameIsNeverPresentedAsTheChallenger() {
    var challenge = LichessChallenge.samples[0]
    XCTAssertEqual(HomeState.challengerName(challenge, username: "me"), "bobby")
    challenge.opponent = "Me"
    XCTAssertNil(HomeState.challengerName(challenge, username: "me"))
  }

  func testProblemShowsUntilALaterActionReplacesIt() {
    func event(_ title: String) -> LichessEvent {
      LichessEvent(title: title, detail: "Detail.", systemImage: "info")
    }
    XCTAssertNil(HomeState.problem(in: LichessEvent.samples))
    XCTAssertEqual(HomeState.problem(in: [event("Seek ended")])?.message, "Detail.")
    XCTAssertEqual(
      HomeState.problem(in: [event("Following updated"), event("Challenge response failed")])?.message,
      "Couldn’t answer the challenge. Detail.")
    XCTAssertNil(HomeState.problem(in: [event("Searching rapid"), event("Seek ended")]))
  }

  func testLastGameWording() throws {
    let win = try summary(winner: "black", status: "mate")
    XCTAssertEqual(win.title, "You beat kestrel")
    XCTAssertEqual(win.detail, "15+10 · Rated")
    XCTAssertEqual(try summary(winner: "white", status: "resign").title, "kestrel beat you")
    XCTAssertEqual(try summary(winner: nil, status: "draw").title, "You drew with kestrel")
    XCTAssertEqual(try summary(winner: nil, status: "aborted").title, "Game with kestrel was aborted")
  }

  private func summary(winner: String?, status: String) throws -> HomeLastGame {
    let winnerField = winner.map { #""winner":"\#($0)","# } ?? ""
    let json = #"""
      {"id":"g1","status":"\#(status)",\#(winnerField)"rated":true,"clock":{"initial":900,"increment":10},
       "players":{"white":{"user":{"id":"kestrel","name":"kestrel"}},"black":{"user":{"id":"me","name":"Me"}}}}
      """#
    let game = try JSONDecoder().decode(LichessResponse.RecentGame.self, from: Data(json.utf8))
    return HomeLastGame(game, username: "Me")
  }
}
