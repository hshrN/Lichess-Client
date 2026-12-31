import Foundation

/// Stands in for Lichess while a clock test runs: the event and game streams stay open until
/// the test ends them, and a move waits until the test answers it. Nothing reaches the network.
final class ClockStreamStub: URLProtocol, @unchecked Sendable {
  static let token = "clock-fixture-token"
  private static let lock = NSLock()
  nonisolated(unsafe) private static var opening: [String: [String]] = [:]
  nonisolated(unsafe) private static var open: [String: ClockStreamStub] = [:]
  nonisolated(unsafe) private static var opened: [String: Int] = [:]
  nonisolated(unsafe) private static var agents: [String: [String]] = [:]

  /// What each stream sends as soon as it is opened, by request path.
  static func reset(_ lines: [String: [String]] = [:]) {
    lock.withLock {
      opening = lines
      open = [:]
      opened = [:]
      agents = [:]
    }
  }

  static func setOpening(_ lines: [String], path: String) { lock.withLock { opening[path] = lines } }
  /// The `User-Agent` of every request seen, by path.
  static var userAgents: [String: [String]] { lock.withLock { agents } }
  static func openCount(_ path: String) -> Int { lock.withLock { opened[path] ?? 0 } }
  private static func current(_ path: String) -> ClockStreamStub? { lock.withLock { open[path] } }

  static func push(_ line: String, path: String) {
    guard let stream = current(path) else { return }
    stream.client?.urlProtocol(stream, didLoad: Data((line + "\n").utf8))
  }

  static func drop(path: String) {
    guard let stream = current(path) else { return }
    stream.client?.urlProtocol(stream, didFailWithError: URLError(.networkConnectionLost))
  }

  /// Answers the waiting request on this path.
  static func answer(path: String, status: Int, body: String = "{}") {
    guard let request = current(path) else { return }
    request.respond(status)
    request.client?.urlProtocol(request, didLoad: Data(body.utf8))
    request.client?.urlProtocolDidFinishLoading(request)
  }

  override class func canInit(with request: URLRequest) -> Bool {
    request.value(forHTTPHeaderField: "Authorization") == "Bearer \(token)"
  }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func stopLoading() {}

  private func respond(_ status: Int) {
    let response = HTTPURLResponse(
      url: request.url!, statusCode: status, httpVersion: nil,
      headerFields: ["Content-Type": "application/x-ndjson"])!
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
  }

  override func startLoading() {
    let path = request.url?.path ?? ""
    let lines = Self.lock.withLock {
      Self.open[path] = self
      Self.opened[path, default: 0] += 1
      Self.agents[path, default: []].append(request.value(forHTTPHeaderField: "User-Agent") ?? "")
      return Self.opening[path] ?? []
    }
    // Writes, including the token revoke, wait for the test to answer them.
    guard request.httpMethod != "POST", request.httpMethod != "DELETE" else { return }
    respond(200)
    // A blank line first, as Lichess's keep-alive does.
    client?.urlProtocol(self, didLoad: Data(("\n" + lines.map { $0 + "\n" }.joined()).utf8))
  }
}

/// Lichess-shaped stream lines for one made-up game.
enum ClockLines {
  static let events = "/api/stream/event"
  static let game = "/api/board/game/stream/g1"

  static func start(id: String = "g1", color: String = "white") -> String {
    #"{"type":"gameStart","game":{"gameId":"\#(id)","color":"\#(color)","speed":"rapid","isMyTurn":true,"secondsLeft":600,"opponent":{"username":"kestrel","rating":1650}}}"#
  }

  static func state(
    _ moves: String, white: Int? = 600_000, black: Int? = 600_000, status: String = "started"
  ) -> String {
    let w = white.map { #","wtime":\#($0)"# } ?? ""
    let b = black.map { #","btime":\#($0)"# } ?? ""
    return #"{"type":"gameState","moves":"\#(moves)"\#(w)\#(b),"winc":5000,"binc":5000,"status":"\#(status)"}"#
  }

  static func full(
    _ moves: String = "e2e4 e7e5", white: Int? = 600_000, black: Int? = 600_000,
    control: String = #""speed":"rapid","clock":{"initial":600000,"increment":5000}"#,
    fen: String = "startpos", status: String = "started", id: String = "g1",
    blackPlayer: String = #"{"name":"kestrel","rating":1650}"#
  ) -> String {
    #"{"type":"gameFull","id":"\#(id)","initialFen":"\#(fen)",\#(control),"white":{"name":"maple_knight","rating":1702},"black":\#(blackPlayer),"state":\#(state(moves, white: white, black: black, status: status))}"#
  }
}
