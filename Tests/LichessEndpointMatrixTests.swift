import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import Lichess_Board

final class LichessEndpointMatrixTests: XCTestCase {
  private let api = LichessBoardAPI(baseURL: URL(string: "https://board.invalid")!, accessToken: "fixture-token")
  private let game = "game0001"
  private let challenge = "chlg0001"

  func testBoardAndSocialRequestsKeepCredentialsInTheHeader() throws {
    let preset = SeekPreset(title: "Rapid", time: 15, increment: 10, days: nil, rated: true, color: .white)
    let stream = "application/x-ndjson"
    let json = "application/json"
    let path = "/api/board/game/\(game)"
    let actions = "/api/challenge/\(challenge)"
    let cases: [(URLRequest, String, String, String?, Bool)] = [
      (api.eventStreamRequest(), "GET", "/api/stream/event", stream, false),
      (api.gameStreamRequest(gameId: game), "GET", "/api/board/game/stream/\(game)", stream, false),
      (api.moveRequest(gameId: game, move: "g7g8n"), "POST", "\(path)/move/g7g8n?offeringDraw=false", nil, false),
      (api.chatRequest(gameId: game, room: .spectator, text: "Hi"), "POST", "\(path)/chat", json, true),
      (api.abortRequest(gameId: game), "POST", "\(path)/abort", json, false),
      (api.resignRequest(gameId: game), "POST", "\(path)/resign", json, false),
      (api.drawRequest(gameId: game, accept: false), "POST", "\(path)/draw/no", json, false),
      (api.takebackRequest(gameId: game, accept: false), "POST", "\(path)/takeback/no", json, false),
      (api.claimVictoryRequest(gameId: game), "POST", "\(path)/claim-victory", json, false),
      (api.claimDrawRequest(gameId: game), "POST", "\(path)/claim-draw", json, false),
      (api.berserkRequest(gameId: game), "POST", "\(path)/berserk", json, false),
      (api.seekRequest(preset: preset), "POST", "/api/board/seek", stream, true),
      (api.followingRequest(), "GET", "/api/rel/following", stream, false),
      (api.challengesRequest(), "GET", "/api/challenge", json, false),
      (api.challengeRequest(username: "guest_1", preset: preset), "POST", "/api/challenge/guest_1", json, true),
      (api.onlineBotsRequest(), "GET", "/api/bot/online?nb=20", stream, false),
      (api.acceptChallengeRequest(challengeId: challenge), "POST", "\(actions)/accept", json, false),
      (api.declineChallengeRequest(challengeId: challenge), "POST", "\(actions)/decline", json, true),
      (api.cancelChallengeRequest(challengeId: challenge), "POST", "\(actions)/cancel", json, false)
    ]
    for (request, method, route, accept, form) in cases {
      XCTAssertEqual(request.url?.absoluteString, "https://board.invalid\(route)", route)
      XCTAssertEqual(request.httpMethod, method, route)
      XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer fixture-token", route)
      XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), accept, route)
      XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), form ? "application/x-www-form-urlencoded" : nil, route)
      XCTAssertEqual(request.httpBody != nil, form, route)
      XCTAssertFalse(String(decoding: request.httpBody ?? Data(), as: UTF8.self).contains("fixture-token"), route)
    }
  }

  func testCorrespondenceNeverSendsClockFieldsOrRandomColor() throws {
    let preset = SeekPreset(title: "Three days", time: nil, increment: nil, days: 3, rated: false, color: .random)
    for request in [api.seekRequest(preset: preset), api.challengeRequest(username: "guest_1", preset: preset)] {
      XCTAssertEqual(try form(request), ["days": "3", "variant": "standard", "rated": "false"])
    }
  }

  func testAllDeclineReasonsAndDefaultAreExplicit() throws {
    XCTAssertEqual(try form(api.declineChallengeRequest(challengeId: challenge)), ["reason": "generic"])
    for reason in ChallengeDeclineReason.allCases {
      XCTAssertEqual(try form(api.declineChallengeRequest(challengeId: challenge, reason: reason)), ["reason": reason.rawValue])
    }
  }

  func testSpectatorChatPreservesUnicodeAndDelimiters() throws {
    let message = "♟️ & ♙ = 10+5 100% #1? مرحبا"
    let body = try form(api.chatRequest(gameId: game, room: .spectator, text: message))
    XCTAssertEqual(body, ["room": "spectator", "text": message])
  }

  func testGameEndAndRecoveryRecordsDecodeIndependently() throws {
    let decoder = JSONDecoder()
    let finish = Data(#"{"type":"gameFinish","game":{"gameId":"game0001","winner":"white"}}"#.utf8)
    XCTAssertEqual(try decoder.decode(GameFinishEvent.self, from: finish).game.gameId, game)
    XCTAssertThrowsError(try decoder.decode(GameFinishEvent.self, from: Data(#"{"game":{}}"#.utf8)))
    let back = Data(#"{"type":"opponentGone","gone":false}"#.utf8)
    let event = try decoder.decode(OpponentGoneEvent.self, from: back)
    XCTAssertFalse(event.gone)
    XCTAssertNil(event.claimWinInSeconds)
    XCTAssertNil(event.claimDrawInSeconds)
    let state = Data(#"{"type":"gameState","moves":"e2e4 e7e5","status":"draw","winner":null}"#.utf8)
    let result = try decoder.decode(GameStateEvent.self, from: state)
    XCTAssertEqual(result.status, "draw")
    XCTAssertNil(result.wtime)
    XCTAssertNil(result.btime)
    XCTAssertThrowsError(try decoder.decode(GameStateEvent.self, from: Data(#"{"moves":false,"status":"started"}"#.utf8)))
  }

  func testDirectChallengeReadsOnlyTheDocumentedTopLevelId() throws {
    let data = Data(#"{"id":"chlg0001","status":"created","challenge":{"id":"wrong"}}"#.utf8)
    let result = try JSONDecoder().decode(ChallengeCreateResponse.self, from: data)
    XCTAssertEqual(result.id, "chlg0001")
    XCTAssertEqual(api.cancelChallengeRequest(challengeId: result.id).url?.path, "/api/challenge/chlg0001/cancel")
    for bad in [#"{"challenge":{"id":"old"}}"#, #"{"id":""}"#, #"{"id":14}"#] {
      XCTAssertThrowsError(try JSONDecoder().decode(ChallengeCreateResponse.self, from: Data(bad.utf8)))
    }
  }

  func testGameStreamFixtureSeparatesKeepalivesFromMoveEchoes() async throws {
    let session = makeSession()
    defer { session.invalidateAndCancel() }
    let client = LichessAPIClient(session: session)
    let bytes = try await client.data(for: api.gameStreamRequest(gameId: game))
    let rows = String(decoding: bytes, as: UTF8.self).split(whereSeparator: \.isNewline)
    let decoder = JSONDecoder()
    XCTAssertEqual(rows.count, 3)
    let initial = try decoder.decode(GameFullEvent.self, from: Data(rows[0].utf8))
    XCTAssertEqual(initial.id, game)
    XCTAssertEqual(initial.clock?.increment, 5000)
    XCTAssertEqual(initial.state.moves, "")
    let updates = try rows.dropFirst().map { try decoder.decode(GameStateEvent.self, from: Data($0.utf8)) }
    XCTAssertEqual(updates.map(\.moves), ["e2e4", "e2e4 e7e5"])
    XCTAssertEqual(updates.map(\.wtime), [601000, 601000])
  }

  func testPlayerListsAndChallengeDecisionsRoundTripThroughMockTransport() async throws {
    let session = makeSession()
    defer { session.invalidateAndCancel() }
    let client = LichessAPIClient(session: session)
    let records = try await client.data(for: api.followingRequest())
    let lines = records.split(separator: 10)
    XCTAssertEqual(lines.count, 3)
    let players = lines.compactMap { try? LichessPlayerParser.parseFollowedPlayer(from: Data($0)) }
    XCTAssertEqual(players.map(\.id), ["first", "second"])
    XCTAssertEqual(players.map(\.online), [false, true])
    let bots = try await client.data(for: api.onlineBotsRequest())
    let bot = try LichessPlayerParser.parseBotPlayer(from: bots)
    XCTAssertEqual(bot.username, "PracticeBot")
    XCTAssertEqual(bot.rating, 1740)
    let accepted = try await client.data(for: api.acceptChallengeRequest(challengeId: challenge))
    XCTAssertEqual(accepted, Data(#"{"ok":true}"#.utf8))
    let cancelled = try await client.data(for: api.cancelChallengeRequest(challengeId: challenge))
    XCTAssertTrue(cancelled.isEmpty)
  }

  func testRejectedActionsDoNotLoseStatusOrServerMessage() async throws {
    let session = makeSession()
    defer { session.invalidateAndCancel() }
    let client = LichessAPIClient(session: session)
    let cases = [
      (api.moveRequest(gameId: game, move: "e2e5"), 400, "Illegal move"),
      (api.challengesRequest(), 401, "Expired"),
      (api.berserkRequest(gameId: game), 403, "Not allowed"),
      (api.abortRequest(gameId: game), 409, "Finished")
    ]
    for (request, expected, message) in cases {
      do {
        _ = try await client.data(for: request)
        XCTFail("Expected rejection \(expected)")
      } catch let LichessAPIError.http(status, body) {
        XCTAssertEqual(status, expected)
        XCTAssertEqual(body, message)
      }
    }
    let response = try await client.data(for: api.moveRequest(gameId: game, move: "e2e4"))
    XCTAssertEqual(response, Data(#"{"ok":true}"#.utf8))
  }

  func testCancelledMoveNeverSchedulesAndNextMoveCanProceed() async throws {
    let session = makeSession()
    defer { session.invalidateAndCancel() }
    let client = LichessAPIClient(session: session, didSchedule: { request, _ in
      XCTAssertEqual(request.url?.lastPathComponent, "d2d4")
    })
    let intent = LichessRequestIntent()
    intent.cancel()
    do {
      _ = try await client.data(for: api.moveRequest(gameId: game, move: "e2e4"), moveIntent: intent)
      XCTFail("A cancelled move must not be sent")
    } catch is CancellationError {}
    let response = try await client.data(for: api.moveRequest(gameId: game, move: "d2d4"))
    XCTAssertEqual(response, Data(#"{"ok":true}"#.utf8))
  }

  func testDisconnectedTransportDoesNotPoisonTheNextAction() async throws {
    let session = makeSession()
    defer { session.invalidateAndCancel() }
    let client = LichessAPIClient(session: session)
    do {
      _ = try await client.data(for: api.resignRequest(gameId: game))
      XCTFail("A transport failure must not be treated as success")
    } catch let error as URLError {
      XCTAssertEqual(error.code, .networkConnectionLost)
    }
    let response = try await client.data(for: api.acceptChallengeRequest(challengeId: challenge))
    XCTAssertEqual(response, Data(#"{"ok":true}"#.utf8))
  }

  private func makeSession() -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [EndpointMatrixTransport.self]
    return URLSession(configuration: configuration)
  }

  private func form(_ request: URLRequest) throws -> [String: String] {
    let body = String(decoding: try XCTUnwrap(request.httpBody), as: UTF8.self)
    var fields: [String: String] = [:]
    for pair in body.split(separator: "&") {
      let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
      let key = try XCTUnwrap(parts.first?.removingPercentEncoding)
      let value = try XCTUnwrap(parts.dropFirst().first?.replacingOccurrences(of: "+", with: " ").removingPercentEncoding)
      XCTAssertNil(fields.updateValue(value, forKey: key))
    }
    return fields
  }
}

private final class EndpointMatrixTransport: URLProtocol {
  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    guard let url = request.url, url.host == "board.invalid",
          request.value(forHTTPHeaderField: "Authorization") == "Bearer fixture-token" else {
      client?.urlProtocol(self, didFailWithError: URLError(.badURL))
      return
    }
    let status: Int
    let body: String
    switch url.path {
    case "/api/board/game/stream/game0001":
      status = 200
      body = """
      {"type":"gameFull","id":"game0001","initialFen":"startpos","speed":"rapid","white":{"name":"First"},"black":{"name":"Second"},"clock":{"initial":600000,"increment":5000},"state":{"moves":"","status":"started"}}

      {"type":"gameState","moves":"e2e4","wtime":601000,"status":"started"}
      {"type":"gameState","moves":"e2e4 e7e5","wtime":601000,"status":"started"}
      """
    case "/api/rel/following":
      status = 200
      body = "{\"name\":\"First\"}\n\n{}\n{\"name\":\"Second\",\"online\":true}\n"
    case "/api/bot/online":
      status = 200
      body = #"{"id":"practicebot","username":"PracticeBot","perfs":{"rapid":{"rating":1740}}}"#
    case "/api/challenge/chlg0001/accept", "/api/board/game/game0001/move/e2e4", "/api/board/game/game0001/move/d2d4":
      status = 200
      body = #"{"ok":true}"#
    case "/api/challenge/chlg0001/cancel":
      status = 204
      body = ""
    case "/api/board/game/game0001/move/e2e5":
      status = 400
      body = "Illegal move"
    case "/api/challenge":
      status = 401
      body = "Expired"
    case "/api/board/game/game0001/berserk":
      status = 403
      body = "Not allowed"
    case "/api/board/game/game0001/abort":
      status = 409
      body = "Finished"
    case "/api/board/game/game0001/resign":
      client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost))
      return
    default:
      client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
      return
    }
    let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: Data(body.utf8))
    client?.urlProtocolDidFinishLoading(self)
  }

  override func stopLoading() {}
}
