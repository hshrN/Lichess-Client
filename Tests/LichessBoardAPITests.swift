import Foundation
import XCTest
@testable import Lichess_Board

final class LichessBoardAPITests: XCTestCase {
  var api: LichessBoardAPI!

  override func setUp() {
    super.setUp()
    api = LichessBoardAPI(accessToken: "test-token")
  }

  override func tearDown() {
    api = nil
    super.tearDown()
  }

  func testEventStreamRequestUsesBoardStreamHeaders() throws {
    let request = api.eventStreamRequest()

    XCTAssertEqual(request.url?.absoluteString, "https://lichess.org/api/stream/event")
    XCTAssertEqual(request.httpMethod, "GET")
    XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "application/x-ndjson")
    XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-token")
  }

  func testGameStreamRequestUsesGameId() throws {
    let request = api.gameStreamRequest(gameId: "abc123")

    XCTAssertEqual(request.url?.absoluteString, "https://lichess.org/api/board/game/stream/abc123")
    XCTAssertEqual(request.httpMethod, "GET")
    XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "application/x-ndjson")
  }

  func testRapidSeekRequestOmitsRandomColor() throws {
    let preset = SeekPreset(title: "Rapid 10+5", time: 10, increment: 5, days: nil, rated: false, color: .random)
    let request = api.seekRequest(preset: preset)
    let body = try formBody(from: request)

    XCTAssertEqual(request.url?.absoluteString, "https://lichess.org/api/board/seek")
    XCTAssertEqual(request.httpMethod, "POST")
    XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/x-www-form-urlencoded")
    XCTAssertEqual(body["rated"], "false")
    XCTAssertEqual(body["variant"], "standard")
    XCTAssertEqual(body["time"], "10")
    XCTAssertEqual(body["increment"], "5")
    XCTAssertNil(body["color"])
  }

  func testRapidSeekRequestIncludesExplicitColor() throws {
    let preset = SeekPreset(title: "Rapid 15+10", time: 15, increment: 10, days: nil, rated: true, color: .white)
    let request = api.seekRequest(preset: preset)
    let body = try formBody(from: request)

    XCTAssertEqual(body["rated"], "true")
    XCTAssertEqual(body["time"], "15")
    XCTAssertEqual(body["increment"], "10")
    XCTAssertEqual(body["color"], "white")
  }

  func testDirectChallengeUsesChallengeClockFields() throws {
    let preset = SeekPreset(title: "Rapid 10+5", time: 10, increment: 5, days: nil, rated: false, color: .black)
    let request = api.challengeRequest(username: "maia5", preset: preset)
    let body = try formBody(from: request)

    XCTAssertEqual(request.url?.absoluteString, "https://lichess.org/api/challenge/maia5")
    XCTAssertEqual(request.httpMethod, "POST")
    XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "application/json")
    XCTAssertEqual(body["clock.limit"], "600")
    XCTAssertEqual(body["clock.increment"], "5")
    XCTAssertEqual(body["color"], "black")
    XCTAssertNil(body["time"])
    XCTAssertNil(body["increment"])
  }

  func testMoveRequestAddsOfferingDrawQuery() throws {
    let request = api.moveRequest(gameId: "abc123", move: "e2e4", offeringDraw: true)
    let components = try XCTUnwrap(URLComponents(url: try XCTUnwrap(request.url), resolvingAgainstBaseURL: false))

    XCTAssertEqual(components.path, "/api/board/game/abc123/move/e2e4")
    XCTAssertEqual(request.httpMethod, "POST")
    XCTAssertEqual(components.queryItems?.first(where: { $0.name == "offeringDraw" })?.value, "true")
  }

  func testChatRequestEncodesRoomAndText() throws {
    let request = api.chatRequest(gameId: "abc123", room: .player, text: "Good game")
    let body = try formBody(from: request)

    XCTAssertEqual(request.url?.absoluteString, "https://lichess.org/api/board/game/abc123/chat")
    XCTAssertEqual(request.httpMethod, "POST")
    XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/x-www-form-urlencoded")
    XCTAssertEqual(body["room"], "player")
    XCTAssertEqual(body["text"], "Good game")
  }

  func testGameActionRequestsArePosts() throws {
    let abort = api.abortRequest(gameId: "abc123")
    let resign = api.resignRequest(gameId: "abc123")
    let claimVictory = api.claimVictoryRequest(gameId: "abc123")
    let claimDraw = api.claimDrawRequest(gameId: "abc123")
    let berserk = api.berserkRequest(gameId: "abc123")

    XCTAssertEqual(abort.url?.absoluteString, "https://lichess.org/api/board/game/abc123/abort")
    XCTAssertEqual(abort.httpMethod, "POST")
    XCTAssertEqual(abort.value(forHTTPHeaderField: "Accept"), "application/json")
    XCTAssertEqual(resign.url?.absoluteString, "https://lichess.org/api/board/game/abc123/resign")
    XCTAssertEqual(resign.httpMethod, "POST")
    XCTAssertEqual(claimVictory.url?.absoluteString, "https://lichess.org/api/board/game/abc123/claim-victory")
    XCTAssertEqual(claimVictory.httpMethod, "POST")
    XCTAssertEqual(claimDraw.url?.absoluteString, "https://lichess.org/api/board/game/abc123/claim-draw")
    XCTAssertEqual(claimDraw.httpMethod, "POST")
    XCTAssertEqual(berserk.url?.absoluteString, "https://lichess.org/api/board/game/abc123/berserk")
    XCTAssertEqual(berserk.httpMethod, "POST")
  }

  func testOfferActionRequestsUseYesNoPathValues() throws {
    let drawYes = api.drawRequest(gameId: "abc123", accept: true)
    let drawNo = api.drawRequest(gameId: "abc123", accept: false)
    let takebackYes = api.takebackRequest(gameId: "abc123", accept: true)
    let takebackNo = api.takebackRequest(gameId: "abc123", accept: false)

    XCTAssertEqual(drawYes.url?.absoluteString, "https://lichess.org/api/board/game/abc123/draw/yes")
    XCTAssertEqual(drawYes.httpMethod, "POST")
    XCTAssertEqual(drawNo.url?.absoluteString, "https://lichess.org/api/board/game/abc123/draw/no")
    XCTAssertEqual(takebackYes.url?.absoluteString, "https://lichess.org/api/board/game/abc123/takeback/yes")
    XCTAssertEqual(takebackYes.httpMethod, "POST")
    XCTAssertEqual(takebackNo.url?.absoluteString, "https://lichess.org/api/board/game/abc123/takeback/no")
  }

  func testBotOnlineRequestUsesNdjsonLimit() throws {
    let request = api.onlineBotsRequest(limit: 7)
    let components = try XCTUnwrap(URLComponents(url: try XCTUnwrap(request.url), resolvingAgainstBaseURL: false))

    XCTAssertEqual(components.path, "/api/bot/online")
    XCTAssertEqual(components.queryItems?.first(where: { $0.name == "nb" })?.value, "7")
    XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "application/x-ndjson")
  }

  func testChallengeDecisionRequests() throws {
    let accept = api.acceptChallengeRequest(challengeId: "challenge-id")
    let decline = api.declineChallengeRequest(challengeId: "challenge-id", reason: .tooFast)
    let cancel = api.cancelChallengeRequest(challengeId: "challenge-id")
    let declineBody = try formBody(from: decline)

    XCTAssertEqual(accept.url?.absoluteString, "https://lichess.org/api/challenge/challenge-id/accept")
    XCTAssertEqual(accept.httpMethod, "POST")
    XCTAssertEqual(decline.url?.absoluteString, "https://lichess.org/api/challenge/challenge-id/decline")
    XCTAssertEqual(decline.httpMethod, "POST")
    XCTAssertEqual(declineBody["reason"], "tooFast")
    XCTAssertEqual(cancel.url?.absoluteString, "https://lichess.org/api/challenge/challenge-id/cancel")
    XCTAssertEqual(cancel.httpMethod, "POST")
    XCTAssertEqual(cancel.value(forHTTPHeaderField: "Authorization"), "Bearer test-token")
  }

  func testCoreAndPhaseTwoAuthorization() throws {
    for phaseTwo in [false, true] {
      let url = try LichessOAuth.authorizeURL(codeChallenge: "challenge", state: "nonce", includePuzzleScope: phaseTwo)
      let query = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
      let values = Dictionary(uniqueKeysWithValues: query.map { ($0.name, $0.value ?? "") })
      let core = ["board:play", "challenge:read", "challenge:write", "follow:read", "follow:write"]
      XCTAssertEqual(values["scope"]?.components(separatedBy: " "), phaseTwo ? core + ["puzzle:read"] : core)
      XCTAssertEqual(values["state"], "nonce")
      XCTAssertEqual(values["code_challenge_method"], "S256")
      XCTAssertEqual(values["code_challenge"], "challenge")
    }
  }

  func testFiniteGETRequestsUseExpectedRoutesAndHeaders() throws {
    let requests: [(URLRequest, String, String)] = [
      (api.followingRequest(), "/api/rel/following", "application/x-ndjson"),
      (try api.usersStatusRequest(ids: ["friend-1", "friend_2"]), "/api/users/status", "application/json"),
      (api.accountPlayingRequest(), "/api/account/playing", "application/json"),
      (try api.recentGamesRequest(username: "me"), "/api/games/user/me", "application/x-ndjson"),
      (try api.crosstableRequest(first: "me", second: "friend"), "/api/crosstable/me/friend", "application/json"),
      (api.dailyPuzzleRequest(), "/api/puzzle/daily", "application/json"),
      (try api.puzzleDashboardRequest(days: 30), "/api/puzzle/dashboard/30", "application/json")
    ]
    for (request, path, accept) in requests {
      XCTAssertEqual(request.url?.path, path)
      XCTAssertEqual(request.httpMethod, "GET")
      XCTAssertEqual(request.url?.host, "lichess.org")
      XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), accept)
      XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-token")
      XCTAssertNil(request.httpBody)
    }
    func query(_ request: URLRequest) throws -> [String: String] {
      let url = try XCTUnwrap(request.url)
      let items = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
      return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
    }
    XCTAssertEqual(try query(api.usersStatusRequest(ids: ["friend-1", "friend_2"])),
                   ["ids": "friend-1,friend_2", "withGameIds": "true"])
    XCTAssertThrowsError(try api.usersStatusRequest(ids: Array(repeating: "someone", count: 101)))
    XCTAssertThrowsError(try api.crosstableRequest(first: "me", second: "../someone"))
    XCTAssertThrowsError(try api.puzzleDashboardRequest(days: 0))
    let recent = try query(api.recentGamesRequest(username: "me", opponent: "friend", limit: 3))
    XCTAssertEqual(recent, ["max": "3", "vs": "friend", "moves": "false", "ongoing": "false"])
    XCTAssertEqual(try query(api.recentGamesRequest(username: "me"))["max"], "1")
    XCTAssertEqual(try query(api.recentGamesRequest(username: "me", limit: 1000))["max"], "100")
  }

  func testSocialAndChallengeWritesAreFiniteAuthenticatedPosts() throws {
    let preset = SeekPreset(title: "Rapid", time: 15, increment: 10, days: nil, rated: true, color: .black)
    let invite = try api.openChallengeRequest(preset: preset, name: "A+B & C")
    let ai = try api.aiChallengeRequest(level: 3, preset: preset)
    let posts = [(try api.followRequest(username: "friend"), "/api/rel/follow/friend"),
                 (try api.unfollowRequest(username: "friend"), "/api/rel/unfollow/friend"),
                 (invite, "/api/challenge/open"), (ai, "/api/challenge/ai")]
    for (request, path) in posts {
      XCTAssertEqual(request.httpMethod, "POST")
      XCTAssertEqual(request.url?.path, path)
      XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "application/json")
      XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-token")
    }
    XCTAssertEqual(try formBody(from: invite),
                   ["clock.limit": "900", "clock.increment": "10", "rated": "false", "name": "A+B & C"])
    XCTAssertTrue(String(decoding: try XCTUnwrap(invite.httpBody), as: UTF8.self).contains("%2B"))
    XCTAssertEqual(try formBody(from: ai),
                   ["level": "3", "color": "black", "clock.limit": "900", "clock.increment": "10"])
    XCTAssertEqual(invite.value(forHTTPHeaderField: "Content-Type"), "application/x-www-form-urlencoded")
    XCTAssertThrowsError(try api.aiChallengeRequest(level: 9, preset: preset))
  }

  private func formBody(from request: URLRequest) throws -> [String: String] {
    let data = try XCTUnwrap(request.httpBody)
    let query = String(decoding: data, as: UTF8.self)
    var components = URLComponents()
    components.percentEncodedQuery = query
    let items = components.queryItems ?? []
    return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
  }
}
