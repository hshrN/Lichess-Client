import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest

private let created = #"{"id":"abcd1234","player":"white","turns":0,"rated":false,"status":{"name":"started"},"source":"ai","variant":{"key":"standard"}}"#
private let ok = #"{"ok":true}"#
private let full = #"{"type":"gameFull","id":"abcd1234","black":{"aiLevel":1},"rated":false,"state":{"status":"started","moves":"e2e4"}}"#
private let reply = #"{"type":"gameState","moves":"e2e4 c7c5","status":"started"}"#

private final class Script: MatchTransport {
  var posts = [(201, created), (200, ok), (200, ok)]
  var events = ["", full, #"{"type":"chatLine"}"#, " ", reply]
  var streamCode = 200
  var requests: [URLRequest] = []

  func post(_ request: URLRequest, expected: Int) async throws -> Data {
    requests.append(request)
    guard !posts.isEmpty else { throw MatchFailure.transport }
    let (code, body) = posts.removeFirst()
    try MatchFailure.check(code, expected: expected)
    return Data(body.utf8)
  }

  func waitForReply(_ request: URLRequest, gameID: String) async throws {
    requests.append(request)
    try MatchFailure.check(streamCode, expected: 200)
    var parser = ComputerReply(gameID: gameID)
    for event in events {
      if try parser.consume(event) { return }
    }
    throw MatchFailure.noReply
  }

  func exercise() async throws -> Bool {
    try await ComputerMatch(transport: self).run(enabled: true) { "fixture" }
  }

  func expectFailure(_ failure: MatchFailure, file: StaticString = #filePath, line: UInt = #line) async {
    do {
      _ = try await exercise()
      XCTFail("Expected failure", file: file, line: line)
    } catch {
      XCTAssertEqual(error as? MatchFailure, failure, file: file, line: line)
    }
  }
}

final class ComputerOpponentTests: XCTestCase {
  func testDefaultDoesNotReadKeychainOrSendRequests() async throws {
    let script = Script()
    let ran = try await ComputerMatch(transport: script).run(enabled: false) {
      XCTFail("Unexpected credential lookup")
      return nil
    }
    XCTAssertFalse(ran)
    XCTAssertTrue(script.requests.isEmpty)
  }

  func testMissingBlankOrMalformedCredentialSendsNothing() async throws {
    let script = Script()
    for item: String? in [nil, "", "  ", "abc\ndef"] {
      let ran = try await ComputerMatch(transport: script).run(enabled: true) { item }
      XCTAssertFalse(ran)
    }
    XCTAssertTrue(script.requests.isEmpty)
  }

  func testCreatePlayObserveReplyAndResign() async throws {
    let script = Script()
    let ran = try await script.exercise()
    XCTAssertTrue(ran)
    XCTAssertEqual(script.requests.map { $0.url?.path }, [
      "/api/challenge/ai", "/api/board/game/abcd1234/move/e2e4",
      "/api/board/game/stream/abcd1234", "/api/board/game/abcd1234/resign"
    ])
    XCTAssertEqual(script.requests.map(\.httpMethod), ["POST", "POST", "GET", "POST"])
    XCTAssertTrue(script.requests.allSatisfy {
      $0.url?.host == "lichess.org" && $0.url?.scheme == "https"
        && $0.value(forHTTPHeaderField: "Authorization") == "Bearer fixture"
        && $0.url?.absoluteString.contains("fixture") == false
    })
    let challenge = try XCTUnwrap(script.requests.first)
    XCTAssertEqual(challenge.httpBody, Data("level=1&color=white&variant=standard&clock.limit=600&clock.increment=0".utf8))
    XCTAssertEqual(challenge.value(forHTTPHeaderField: "Content-Type"), "application/x-www-form-urlencoded")
    XCTAssertEqual(script.requests.first(where: { $0.httpMethod == "GET" })?.value(forHTTPHeaderField: "Accept"), "application/x-ndjson")
  }

  func testFastReplyAlreadyInInitialSnapshot() async throws {
    for move in ["e7e5", "g8f6", "b8a6"] {
      let script = Script()
      script.events = [full.replacingOccurrences(of: "e2e4", with: "e2e4 \(move)")]
      let ran = try await script.exercise()
      XCTAssertTrue(ran)
    }
  }

  func testNoMoveOrCleanupOnUnexpectedChallenge() async {
    for (old, new) in [("white", "black"), ("standard", "chess960"), ("ai", "friend"),
                       ("false", "true"), ("started", "mate"), ("abcd1234", "../games"),
                       ("abcd1234", "abcd1234x"), ("0", "2")] {
      let script = Script()
      script.posts[0] = (201, created.replacingOccurrences(of: old, with: new))
      await script.expectFailure(.unexpectedGame)
      XCTAssertEqual(script.requests.count, 1)
    }
  }

  func testMoveRejectedAbortsVerifiedComputerGame() async {
    let script = Script()
    script.posts[1] = (400, "{}")
    await script.expectFailure(.rejected(400))
    XCTAssertEqual(script.requests.last?.url?.path, "/api/board/game/abcd1234/abort")
  }

  func testRateLimitShortCircuitsEvenCleanup() async {
    for stop in 0..<4 {
      let script = Script()
      if stop == 2 { script.streamCode = 429 }
      else { script.posts[min(stop, 2)] = (429, "{}") }
      await script.expectFailure(.rateLimited)
      XCTAssertEqual(script.requests.count, stop + 1)
    }
  }

  func testMissingReplyDoesNotPass() async {
    let script = Script()
    script.events = [full, "", #"{"type":"opponentGone"}"#]
    await script.expectFailure(.noReply)
    XCTAssertEqual(script.requests.last?.url?.path, "/api/board/game/abcd1234/resign")
  }

  func testWrongGameOpponentOrMovesNeverPass() async {
    for events in [[reply], ["{"], [full.replacingOccurrences(of: "abcd1234", with: "badId123")],
                   [full.replacingOccurrences(of: "aiLevel", with: "rating")],
                   [full.replacingOccurrences(of: "false", with: "true")],
                   [full, reply.replacingOccurrences(of: "e2e4", with: "d2d4")],
                   [full, reply.replacingOccurrences(of: "c7c5", with: "a7b5")]] {
      let script = Script()
      script.events = events
      await script.expectFailure(.unexpectedStream)
      XCTAssertEqual(script.requests.count, 4)
    }
  }

  func testCleanupFailureIsReportedWithoutRetry() async {
    let script = Script()
    script.posts[2] = (200, #"{"ok":false}"#)
    await script.expectFailure(.cleanupRequired)
    XCTAssertEqual(script.requests.count, 4)
  }
}
