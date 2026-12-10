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
    await acknowledge(request)
    XCTAssertEqual(model.activeGame.moves, ["e2e4"])
    XCTAssertEqual(sounds, ["e2e4"])

    model.handleGameStreamLine(try state("e2e4"))
    XCTAssertEqual(model.activeGame.moves, ["e2e4"])
    XCTAssertEqual(sounds, ["e2e4"])
  }

  func testEchoThenAcknowledgementAppliesMoveAndSoundsOnce() async throws {
    let request = try await submit("e2", "e4")
    model.handleGameStreamLine(try state("e2e4"))
    await acknowledge(request)
    XCTAssertEqual(model.activeGame.moves, ["e2e4"])
    XCTAssertFalse(model.activeGame.isMyTurn)
    XCTAssertEqual(sounds, ["e2e4"])
  }

  func testOpponentReplyInTheEchoStillSounds() async throws {
    await acknowledge(try await submit("e2", "e4"))
    model.handleGameStreamLine(try state("e2e4 e7e5"))
    XCTAssertEqual(model.activeGame.moves, ["e2e4", "e7e5"])
    XCTAssertEqual(sounds, ["e2e4", "e7e5"])
  }

  func testOlderSnapshotBetweenAcknowledgementAndEchoDoesNotRepeatSound() async throws {
    await acknowledge(try await submit("e2", "e4"))
    model.handleGameStreamLine(try state(""))
    model.handleGameStreamLine(try state("e2e4"))
    XCTAssertEqual(model.activeGame.moves, ["e2e4"])
    XCTAssertEqual(sounds, ["e2e4"])
  }

  func testLateAcknowledgementDoesNotRestoreTakenBackMove() async throws {
    let request = try await submit("e2", "e4")
    model.handleGameStreamLine(try state("e2e4"))
    model.handleGameStreamLine(try state(""))
    await acknowledge(request)
    XCTAssertEqual(model.activeGame.moves, [])
    XCTAssertTrue(model.activeGame.isMyTurn)
    XCTAssertEqual(sounds, ["e2e4"])
  }

  func testTwoPlyTakebackBeforeEchoIgnoresStillLegalMove() async throws {
    model.handleGameStreamLine(try state("g1f3 g8f6"))
    XCTAssertEqual(model.activeGame.moves, ["g1f3", "g8f6"])
    sounds.removeAll()
    let request = try await submit("e2", "e4")

    model.handleGameStreamLine(try state(""))
    let rewoundFEN = model.board.position.fen
    XCTAssertTrue(model.board.legalMoves(forPieceAt: Square("e2")).contains(Square("e4")))
    await acknowledge(request)

    XCTAssertEqual(model.activeGame.moves, [])
    XCTAssertEqual(model.activeGame.lastMove, "")
    XCTAssertEqual(model.board.position.fen, rewoundFEN)
    XCTAssertTrue(model.activeGame.isMyTurn)
    XCTAssertFalse(model.isSubmittingMove)
    XCTAssertEqual(sounds, [])
  }

  func testSamePlyRewriteInvalidatesResponseEvenWhenOriginalLineReturns() async throws {
    let origin = "g1f3 g8f6 b1c3 b8c6"
    model.handleGameStreamLine(try state(origin))
    let originFEN = model.board.position.fen
    sounds.removeAll()
    let request = try await submit("e2", "e4")

    // Different history, but even the FEN (including move counters) is the same.
    let transposition = "b1c3 b8c6 g1f3 g8f6"
    model.handleGameStreamLine(try state(transposition))
    XCTAssertEqual(model.activeGame.moves.joined(separator: " "), transposition)
    XCTAssertEqual(model.board.position.fen, originFEN)
    model.handleGameStreamLine(try state(origin))
    await acknowledge(request)

    XCTAssertEqual(model.activeGame.moves.joined(separator: " "), origin)
    XCTAssertEqual(model.board.position.fen, originFEN)
    XCTAssertEqual(sounds, [])
  }

  func testReplacementStartingPositionInvalidatesResponseWithSameHistory() async throws {
    let request = try await submit("e2", "e4")
    let fen = "4k3/8/8/8/8/8/4P3/4K3 w - - 0 1"
    model.handleGameStreamLine(try full("oldGame", fen: fen))
    XCTAssertTrue(model.board.legalMoves(forPieceAt: Square("e2")).contains(Square("e4")))
    await acknowledge(request)
    XCTAssertEqual(model.activeGame.moves, [])
    XCTAssertEqual(model.board.position.fen, fen)
    XCTAssertEqual(sounds, [])
  }

  func testRepeatedOriginSnapshotDoesNotSupersedeResponse() async throws {
    let request = try await submit("e2", "e4")
    model.handleGameStreamLine(try state(""))
    await acknowledge(request)
    XCTAssertEqual(model.activeGame.moves, ["e2e4"])
    XCTAssertEqual(sounds, ["e2e4"])
  }

  func testSameMoveAtSamePlyOnAnotherLineIsNotTheOwnEcho() async throws {
    model.handleGameStreamLine(try state("g1f3 g8f6"))
    sounds.removeAll()
    await acknowledge(try await submit("e2", "e4"))
    model.handleGameStreamLine(try state("b1c3 b8c6"))
    model.handleGameStreamLine(try state("b1c3 b8c6 e2e4"))
    XCTAssertEqual(model.activeGame.moves, ["b1c3", "b8c6", "e2e4"])
    XCTAssertEqual(sounds, ["e2e4", "e2e4"])
  }

  func testFailureAfterEchoDoesNotReportPlayedMoveAsFailed() async throws {
    let request = try await submit("e2", "e4")
    model.handleGameStreamLine(try state("e2e4"))
    await acknowledge(request, status: 400)
    XCTAssertEqual(model.activeGame.moves, ["e2e4"])
    XCTAssertEqual(sounds, ["e2e4"])
    XCTAssertFalse(model.isSubmittingMove)
    XCTAssertFalse(hasMoveFailure)
  }

  func testRejectedRequestAfterTakebackDoesNotReportFailureOnNewBoard() async throws {
    model.handleGameStreamLine(try state("g1f3 g8f6"))
    sounds.removeAll()
    let request = try await submit("e2", "e4")
    model.handleGameStreamLine(try state(""))
    await acknowledge(request, status: 400)
    XCTAssertEqual(model.activeGame.moves, [])
    XCTAssertEqual(sounds, [])
    XCTAssertFalse(model.isSubmittingMove)
    XCTAssertFalse(hasMoveFailure)
  }

  func testAccountFinishBeforeAcknowledgementKeepsLastBoard() async throws {
    let request = try await submit("e2", "e4")
    model.handleEventStreamLine(try json(["type": "gameFinish", "game": ["gameId": "oldGame"]]))
    await acknowledge(request)
    XCTAssertEqual(model.activeGame.status, "finished")
    XCTAssertEqual(model.activeGame.moves, [])
    XCTAssertFalse(model.isSubmittingMove)
    XCTAssertEqual(sounds, [])
  }

  func testFailedMoveLeavesBoardSilentAndAllowsRetry() async throws {
    let request = try await submit("e2", "e4")
    await acknowledge(request, status: 400)
    XCTAssertEqual(model.activeGame.moves, [])
    XCTAssertEqual(sounds, [])
    XCTAssertFalse(model.isSubmittingMove)
    XCTAssertTrue(hasMoveFailure)
    await acknowledge(try await submit("e2", "e4", number: 2))
    XCTAssertEqual(model.activeGame.moves, ["e2e4"])
  }

  func testOldAcknowledgementCannotChangeNewGame() async throws {
    let oldRequest = try await submit("e2", "e4")
    try switchGame()
    XCTAssertFalse(model.isSubmittingMove)

    playMove("d2", "d4")
    await acknowledge(oldRequest)
    XCTAssertEqual(model.activeGame.moves, [])
    XCTAssertTrue(model.isSubmittingMove)
    XCTAssertEqual(sounds, [])

    await acknowledge(try await heldMove(2, response: XCTUnwrap(model.pendingMoveResponse)))
    XCTAssertEqual(model.activeGame.moves, ["d2d4"])
    XCTAssertEqual(sounds, ["d2d4"])
  }

  func testOldFailureDoesNotUnlockNewGameSubmissionOrLogFailure() async throws {
    let oldRequest = try await submit("e2", "e4")
    try switchGame()
    playMove("d2", "d4")
    await acknowledge(oldRequest, status: 400)
    XCTAssertTrue(model.isSubmittingMove)
    XCTAssertEqual(model.activeGame.moves, [])
    XCTAssertFalse(hasMoveFailure)
    await acknowledge(try await heldMove(2, response: XCTUnwrap(model.pendingMoveResponse)))
  }

  func testGameSwitchBeforeRequestStartsStillPostsToOriginalGame() async throws {
    playMove("e2", "e4")
    let response = try XCTUnwrap(model.pendingMoveResponse)
    try switchGame()
    let oldRequest = try await heldMove(1, response: response)
    XCTAssertEqual(oldRequest.stub.request.url?.path, "/api/board/game/oldGame/move/e2e4")
    await acknowledge(oldRequest)
  }

  func testAcknowledgementAfterLeavingGameIsIgnored() async throws {
    let request = try await submit("e2", "e4")
    model.returnHome()
    XCTAssertFalse(model.isSubmittingMove)
    await acknowledge(request)
    XCTAssertEqual(model.activeGame.moves, [])
    XCTAssertEqual(sounds, [])
  }

  private var hasMoveFailure: Bool { model.events.contains { $0.title == "Move failed" } }

  private func playMove(_ start: String, _ end: String) {
    model.selectBoardSquare(Square(start))
    model.selectBoardSquare(Square(end))
  }

  private struct HeldMove {
    let stub: MoveStubURLProtocol
    let response: Task<Void, Never>
  }

  private func submit(_ start: String, _ end: String, number: Int = 1) async throws -> HeldMove {
    playMove(start, end)
    XCTAssertTrue(model.isSubmittingMove)
    return try await heldMove(number, response: XCTUnwrap(model.pendingMoveResponse))
  }

  private func heldMove(_ number: Int, response: Task<Void, Never>) async throws -> HeldMove {
    let arrived = expectation(description: "move request \(number) arrived")
    MoveStubURLProtocol.notifyOnRequest(number, expectation: arrived)
    await fulfillment(of: [arrived], timeout: 5)
    return HeldMove(stub: try XCTUnwrap(MoveStubURLProtocol.moveRequest(number)), response: response)
  }

  private func acknowledge(_ request: HeldMove, status: Int = 200) async {
    let processed = expectation(description: "model finished handling the move response")
    Task {
      await request.response.value
      processed.fulfill()
    }
    request.stub.respond(status: status)
    await fulfillment(of: [processed], timeout: 5)
  }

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

  private func full(_ id: String, fen: String = "startpos") throws -> Data {
    try json(["type": "gameFull", "id": id, "initialFen": fen, "speed": "rapid",
              "white": ["name": "White"], "black": ["name": "Black"],
              "state": ["moves": "", "wtime": 40000, "btime": 40000, "status": "started"]])
  }
}

/// Holds each request until the test responds, so no request leaves the process.
private final class MoveStubURLProtocol: URLProtocol {
  private static let lock = NSLock()
  private static var held: [MoveStubURLProtocol] = []
  private static var arrivals: [Int: XCTestExpectation] = [:]

  static func moveRequest(_ number: Int) -> MoveStubURLProtocol? {
    lock.lock()
    defer { lock.unlock() }
    return held.indices.contains(number - 1) ? held[number - 1] : nil
  }

  static func notifyOnRequest(_ number: Int, expectation: XCTestExpectation) {
    lock.lock()
    let alreadyArrived = held.count >= number
    if !alreadyArrived { arrivals[number] = expectation }
    lock.unlock()
    if alreadyArrived { expectation.fulfill() }
  }

  static func reset() {
    lock.lock()
    defer { lock.unlock() }
    held = []
    arrivals = [:]
  }

  override class func canInit(with request: URLRequest) -> Bool {
    true
  }

  override class func canonicalRequest(for request: URLRequest) -> URLRequest {
    request
  }

  override func startLoading() {
    // A game switch can also open a board stream; keep it local and pending.
    guard request.url?.path.contains("/move/") == true else { return }
    Self.lock.lock()
    Self.held.append(self)
    let arrived = Self.arrivals.removeValue(forKey: Self.held.count)
    Self.lock.unlock()
    arrived?.fulfill()
  }

  override func stopLoading() {}

  func respond(status: Int) {
    let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    client?.urlProtocolDidFinishLoading(self)
  }
}
