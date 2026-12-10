import ChessKit
import Foundation
import XCTest
@testable import Lichess_Board

/// Replays HTTP acknowledgements and board-stream messages in both orders.
/// Every request is answered, or left open, by a local stub.
@MainActor
final class MoveAcknowledgementTests: XCTestCase {
  private var session: URLSession!
  private var model: LichessClientModel!
  private var sounds: [String] = []

  override func setUp() async throws {
    try await super.setUp()
    MoveStubURLProtocol.reset()
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [MoveStubURLProtocol.self]
    session = URLSession(configuration: configuration)
    sounds = []
    model = LichessClientModel(restoreSession: false, session: session) { [unowned self] move in
      sounds.append("\(move.start.notation)\(move.end.notation)")
    }
    model.isInGame = true
    model.activeGame.id = "oldGame"
    model.activeGame.myColor = "White"
    model.handleGameStreamLine(try full("oldGame"))
  }

  override func tearDown() async throws {
    model.returnHome()
    session.invalidateAndCancel()
    model = nil
    session = nil
    try await super.tearDown()
  }

  func testAcknowledgementThenEchoAppliesMoveAndSoundsOnce() async throws {
    let request = try await submit("e2", "e4")
    try await acknowledge(request)
    XCTAssertEqual(model.activeGame.moves, ["e2e4"])
    XCTAssertEqual(sounds, ["e2e4"])

    model.handleGameStreamLine(try state("e2e4"))
    XCTAssertEqual(model.activeGame.moves, ["e2e4"])
    XCTAssertEqual(sounds, ["e2e4"])
  }

  func testEchoThenAcknowledgementAppliesMoveAndSoundsOnce() async throws {
    let request = try await submit("e2", "e4")
    model.handleGameStreamLine(try state("e2e4"))
    try await acknowledge(request)
    XCTAssertEqual(model.activeGame.moves, ["e2e4"])
    XCTAssertFalse(model.activeGame.isMyTurn)
    XCTAssertEqual(sounds, ["e2e4"])
  }

  func testOpponentReplyInTheEchoStillSounds() async throws {
    try await acknowledge(try await submit("e2", "e4"))
    model.handleGameStreamLine(try state("e2e4 e7e5"))
    XCTAssertEqual(model.activeGame.moves, ["e2e4", "e7e5"])
    XCTAssertEqual(sounds, ["e2e4", "e7e5"])
  }

  func testOlderSnapshotBetweenAcknowledgementAndEchoDoesNotRepeatSound() async throws {
    try await acknowledge(try await submit("e2", "e4"))
    model.handleGameStreamLine(try state(""))
    model.handleGameStreamLine(try state("e2e4"))
    XCTAssertEqual(model.activeGame.moves, ["e2e4"])
    XCTAssertEqual(sounds, ["e2e4"])
  }

  func testLateAcknowledgementDoesNotRestoreTakenBackMove() async throws {
    let request = try await submit("e2", "e4")
    model.handleGameStreamLine(try state("e2e4"))
    model.handleGameStreamLine(try state(""))
    try await acknowledge(request)
    XCTAssertEqual(model.activeGame.moves, [])
    XCTAssertTrue(model.activeGame.isMyTurn)
    XCTAssertEqual(sounds, ["e2e4"])
  }

  func testFailedMoveLeavesBoardSilentAndAllowsRetry() async throws {
    let request = try await submit("e2", "e4")
    request.respond(status: 400)
    try await waitUntil { !self.model.isSubmittingMove }
    XCTAssertEqual(model.activeGame.moves, [])
    XCTAssertEqual(sounds, [])
    XCTAssertEqual(model.events.first?.title, "Move failed")
    _ = try await submit("e2", "e4", expectedRequests: 2)
  }

  func testOldAcknowledgementCannotChangeNewGame() async throws {
    let oldRequest = try await submit("e2", "e4")
    try switchGame()
    XCTAssertFalse(model.isSubmittingMove)

    // Queued behind the old request, so its arrival shows the old one finished.
    playMove("d2", "d4")
    oldRequest.respond(status: 200)
    try await waitUntil { MoveStubURLProtocol.moveRequests.count == 2 }
    XCTAssertEqual(model.activeGame.moves, [])
    XCTAssertTrue(model.isSubmittingMove)
    XCTAssertEqual(sounds, [])

    try await acknowledge(MoveStubURLProtocol.moveRequests[1])
    XCTAssertEqual(model.activeGame.moves, ["d2d4"])
    XCTAssertEqual(sounds, ["d2d4"])
  }

  func testOldFailureDoesNotUnlockNewGameSubmission() async throws {
    let oldRequest = try await submit("e2", "e4")
    try switchGame()
    playMove("d2", "d4")
    oldRequest.respond(status: 400)
    try await waitUntil { MoveStubURLProtocol.moveRequests.count == 2 }
    XCTAssertTrue(model.isSubmittingMove)
    XCTAssertEqual(model.activeGame.moves, [])
  }

  func testGameSwitchBeforeRequestStartsStillPostsToOriginalGame() async throws {
    playMove("e2", "e4")
    try switchGame()
    try await waitUntil { MoveStubURLProtocol.moveRequests.count == 1 }
    XCTAssertEqual(
      MoveStubURLProtocol.moveRequests[0].request.url?.path,
      "/api/board/game/oldGame/move/e2e4"
    )
  }

  func testAcknowledgementAfterLeavingGameIsIgnored() async throws {
    let request = try await submit("e2", "e4")
    model.returnHome()
    XCTAssertFalse(model.isSubmittingMove)
    request.respond(status: 200)
    // There is no state change to wait for when the response is ignored.
    try await Task.sleep(for: .milliseconds(200))
    XCTAssertEqual(model.activeGame.moves, [])
    XCTAssertEqual(sounds, [])
  }

  private func playMove(_ start: String, _ end: String) {
    model.selectBoardSquare(Square(start))
    model.selectBoardSquare(Square(end))
  }

  private func submit(_ start: String, _ end: String, expectedRequests: Int = 1) async throws -> MoveStubURLProtocol {
    playMove(start, end)
    XCTAssertTrue(model.isSubmittingMove)
    try await waitUntil { MoveStubURLProtocol.moveRequests.count == expectedRequests }
    return MoveStubURLProtocol.moveRequests[expectedRequests - 1]
  }

  private func acknowledge(_ request: MoveStubURLProtocol) async throws {
    request.respond(status: 200)
    try await waitUntil { !self.model.isSubmittingMove }
  }

  private func waitUntil(_ condition: () -> Bool) async throws {
    for _ in 0..<500 {
      if condition() { return }
      try await Task.sleep(for: .milliseconds(10))
    }
    XCTFail("Timed out")
    throw CancellationError()
  }

  /// A "created" status keeps the new game's stream loop from opening, so the
  /// board snapshot below is the only thing that updates it.
  private func switchGame() throws {
    model.handleEventStreamLine(try json(["type": "gameStart", "game": [
      "gameId": "newGame", "color": "white", "speed": "rapid", "status": ["name": "created"],
      "opponent": ["username": "Black"], "isMyTurn": true
    ]]))
    model.handleGameStreamLine(try full("newGame"))
  }

  private func json(_ object: [String: Any]) throws -> Data {
    try JSONSerialization.data(withJSONObject: object)
  }

  private func state(_ moves: String) throws -> Data {
    try json(["type": "gameState", "moves": moves, "wtime": 30000, "btime": 30000, "status": "started"])
  }

  private func full(_ id: String) throws -> Data {
    try json(["type": "gameFull", "id": id, "initialFen": "startpos", "speed": "rapid",
              "white": ["name": "White"], "black": ["name": "Black"],
              "state": ["moves": "", "wtime": 40000, "btime": 40000, "status": "started"]])
  }
}

/// Holds each request until the test responds, so no request leaves the process.
private final class MoveStubURLProtocol: URLProtocol {
  private static let lock = NSLock()
  private static var held: [MoveStubURLProtocol] = []

  static var moveRequests: [MoveStubURLProtocol] {
    lock.lock()
    defer { lock.unlock() }
    return held.filter { $0.request.url?.path.contains("/move/") == true }
  }

  static func reset() {
    lock.lock()
    defer { lock.unlock() }
    held = []
  }

  override class func canInit(with request: URLRequest) -> Bool {
    true
  }

  override class func canonicalRequest(for request: URLRequest) -> URLRequest {
    request
  }

  override func startLoading() {
    Self.lock.lock()
    defer { Self.lock.unlock() }
    Self.held.append(self)
  }

  override func stopLoading() {}

  func respond(status: Int) {
    let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    client?.urlProtocolDidFinishLoading(self)
  }
}
