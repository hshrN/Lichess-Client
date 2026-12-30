import Foundation
import XCTest
@testable import Lichess_Board

final class LichessAPIClientTests: XCTestCase {
  private var configuration: URLSessionConfiguration!

  override func setUp() {
    super.setUp()
    configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [StubURLProtocol.self]
  }

  override func tearDown() {
    StubURLProtocol.handler = nil
    configuration = nil
    super.tearDown()
  }

  func testConcurrentRequestsExecuteSeriallyInSubmissionOrder() async throws {
    let firstStarted = expectation(description: "first request started")
    let secondStarted = expectation(description: "second request started")
    let releaseFirst = DispatchSemaphore(value: 0)
    let lock = NSLock()
    var paths: [String] = []

    StubURLProtocol.handler = { request in
      lock.lock()
      paths.append(request.url?.path ?? "")
      let index = paths.count
      lock.unlock()

      if index == 1 {
        firstStarted.fulfill()
        releaseFirst.wait()
      } else {
        secondStarted.fulfill()
      }

      return (Self.response(for: request, statusCode: 200), Data((request.url?.path ?? "").utf8))
    }

    let client = LichessAPIClient(
      session: URLSession(configuration: configuration),
      cooldown: 0,
      sleeper: { _ in }
    )
    let firstRequest = URLRequest(url: URL(string: "https://example.test/first")!)
    let secondRequest = URLRequest(url: URL(string: "https://example.test/second")!)

    let first = Task { try await client.data(for: firstRequest) }
    await fulfillment(of: [firstStarted], timeout: 2)
    let second = Task { try await client.data(for: secondRequest) }

    try await Task.sleep(for: .milliseconds(50))
    lock.lock()
    XCTAssertEqual(paths, ["/first"])
    lock.unlock()

    releaseFirst.signal()
    await fulfillment(of: [secondStarted], timeout: 2)
    let firstData = try await first.value
    let secondData = try await second.value
    XCTAssertEqual(firstData, Data("/first".utf8))
    XCTAssertEqual(secondData, Data("/second".utf8))

    lock.lock()
    XCTAssertEqual(paths, ["/first", "/second"])
    lock.unlock()
  }

  func test429SleepsAndRetriesOnce() async throws {
    let lock = NSLock()
    var statuses = [429, 200]
    var cooldowns: [TimeInterval] = []

    StubURLProtocol.handler = { request in
      lock.lock()
      let status = statuses.removeFirst()
      lock.unlock()
      return (Self.response(for: request, statusCode: status), Data("ok".utf8))
    }

    let client = LichessAPIClient(
      session: URLSession(configuration: configuration),
      sleeper: { duration in
        lock.lock()
        cooldowns.append(duration)
        lock.unlock()
      }
    )

    let data = try await client.data(for: URLRequest(url: URL(string: "https://example.test/retry")!))

    XCTAssertEqual(data, Data("ok".utf8))
    lock.lock()
    XCTAssertEqual(cooldowns, [60])
    lock.unlock()
  }

  func testFiniteNDJSONReturnsTypedRowsInOrderAndEmptyMeansNoResults() async throws {
    let api = LichessBoardAPI(accessToken: "test")
    let request = try api.recentGamesRequest(username: "me", limit: 3)
    let client = LichessAPIClient(session: URLSession(configuration: configuration))
    let row = #"{"id":"game1","players":{"white":{},"black":{}},"rated":false,"status":"draw"}"#
    StubURLProtocol.handler = { req in
      (Self.response(for: req, statusCode: 200),
       Data((row + "\r\n" + row.replacingOccurrences(of: "game1", with: "game2") + "\n").utf8))
    }
    let games = try await client.decodedLines(LichessResponse.RecentGame.self, for: request)
    XCTAssertEqual(games.map(\.id), ["game1", "game2"])
    StubURLProtocol.handler = { req in (Self.response(for: req, statusCode: 200), Data()) }
    let empty = try await client.decodedLines(LichessResponse.RecentGame.self, for: request)
    XCTAssertTrue(empty.isEmpty)
  }

  func testTwo429ResponsesThrowRateLimited() async throws {
    StubURLProtocol.handler = { request in
      (Self.response(for: request, statusCode: 429), Data())
    }

    let client = LichessAPIClient(
      session: URLSession(configuration: configuration),
      cooldown: 0,
      sleeper: { _ in }
    )

    do {
      _ = try await client.data(for: URLRequest(url: URL(string: "https://example.test/rate-limit")!))
      XCTFail("Expected rateLimited")
    } catch let error as LichessAPIError {
      guard case .rateLimited = error else {
        XCTFail("Expected rateLimited, got \(error)")
        return
      }
    }
  }

  func testNon2xxResponseIncludesStatusAndBody() async throws {
    StubURLProtocol.handler = { request in
      (Self.response(for: request, statusCode: 500), Data("server exploded".utf8))
    }

    let client = LichessAPIClient(
      session: URLSession(configuration: configuration),
      cooldown: 0,
      sleeper: { _ in }
    )

    do {
      _ = try await client.data(for: URLRequest(url: URL(string: "https://example.test/server-error")!))
      XCTFail("Expected HTTP error")
    } catch let error as LichessAPIError {
      guard case let .http(statusCode, body) = error else {
        XCTFail("Expected HTTP error, got \(error)")
        return
      }
      XCTAssertEqual(statusCode, 500)
      XCTAssertEqual(body, "server exploded")
    }
  }

  private static func response(for request: URLRequest, statusCode: Int) -> HTTPURLResponse {
    HTTPURLResponse(
      url: request.url!,
      statusCode: statusCode,
      httpVersion: nil,
      headerFields: nil
    )!
  }
}

private final class StubURLProtocol: URLProtocol {
  static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

  override class func canInit(with request: URLRequest) -> Bool {
    true
  }

  override class func canonicalRequest(for request: URLRequest) -> URLRequest {
    request
  }

  override func startLoading() {
    do {
      guard let handler = Self.handler else {
        throw URLError(.badServerResponse)
      }
      let (response, data) = try handler(request)
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
      client?.urlProtocol(self, didLoad: data)
      client?.urlProtocolDidFinishLoading(self)
    } catch {
      client?.urlProtocol(self, didFailWithError: error)
    }
  }

  override func stopLoading() {}
}
