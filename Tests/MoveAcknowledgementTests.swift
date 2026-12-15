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
    try installModel()
  }

  private func installModel(apiClient: LichessAPIClient? = nil) throws {
    model = LichessClientModel(restoreSession: false, session: session, apiClient: apiClient) { [unowned self] move in
      sounds.append("\(move.start.notation)\(move.end.notation)")
    }
    model.accessToken = "synthetic-move-fixture"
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

  func testRepeatedEchoBeforeAndAfterAcknowledgementIsIdempotent() async throws {
    let request = try await submit("e2", "e4")
    let echo = try state("e2e4")
    model.handleGameStreamLine(echo)
    model.handleGameStreamLine(echo)
    await acknowledge(request)
    model.handleGameStreamLine(echo)
    XCTAssertEqual(model.activeGame.moves, ["e2e4"])
    XCTAssertEqual(sounds, ["e2e4"])
    XCTAssertTrue(model.activeGame.lastMove == "e2e4")
    XCTAssertEqual(MoveStubURLProtocol.paths, ["/api/board/game/oldGame/move/e2e4"])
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

  func testRepeatedOriginAfterHTTPDoesNotReopenInputUntilOpponentReply() async throws {
    await acknowledge(try await submit("e2", "e4"))
    let confirmedFEN = model.board.position.fen
    for _ in 0..<2 {
      model.handleGameStreamLine(try state(""))
      XCTAssertEqual(model.board.position.fen, confirmedFEN)
      XCTAssertEqual(model.activeGame.moves, ["e2e4"])
      XCTAssertFalse(model.activeGame.isMyTurn)
      playMove("d2", "d4")
      XCTAssertNil(model.pendingMoveResponse)
    }
    model.handleGameStreamLine(try state("e2e4"))
    XCTAssertEqual(sounds, ["e2e4"])
    XCTAssertEqual(MoveStubURLProtocol.paths, ["/api/board/game/oldGame/move/e2e4"])
    model.handleGameStreamLine(try state("e2e4 e7e5"))
    XCTAssertTrue(model.activeGame.isMyTurn)
    XCTAssertEqual(sounds, ["e2e4", "e7e5"])
  }

  func testRewindPastOriginAfterHTTPIsAuthoritative() async throws {
    model.handleGameStreamLine(try state("g1f3 g8f6"))
    await acknowledge(try await submit("e2", "e4"))
    model.handleGameStreamLine(try state(""))
    XCTAssertEqual(model.activeGame.moves, [])
    XCTAssertTrue(model.activeGame.isMyTurn)
    await acknowledge(try await submit("d2", "d4", number: 2))
    XCTAssertEqual(model.activeGame.moves, ["d2d4"])
  }

  func testReconnectAndTakebackAfterEchoBothRestoreOrigin() async throws {
    await acknowledge(try await submit("e2", "e4"))
    model.handleGameStreamLine(try full("oldGame"))
    XCTAssertEqual(model.activeGame.moves, [])
    XCTAssertTrue(model.activeGame.isMyTurn)
    await acknowledge(try await submit("d2", "d4", number: 2))
    model.handleGameStreamLine(try state("d2d4"))
    model.handleGameStreamLine(try state(""))
    XCTAssertEqual(model.activeGame.moves, [])
    XCTAssertTrue(model.activeGame.isMyTurn)
    XCTAssertEqual(sounds, ["e2e4", "d2d4"])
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

  func testGameSwitchBeforeRequestStartsNeverSendsOldMove() async throws {
    playMove("e2", "e4")
    let oldResponse = try XCTUnwrap(model.pendingMoveResponse)
    try switchGame()
    await waitForResponse(oldResponse)

    let newRequest = try await submit("d2", "d4")
    XCTAssertEqual(newRequest.stub.request.url?.path, "/api/board/game/newGame/move/d2d4")
    await acknowledge(newRequest)
    XCTAssertEqual(MoveStubURLProtocol.paths, ["/api/board/game/newGame/move/d2d4"])
  }

  func testTwoPlyTakebackRemovesMoveQueuedBehindAnotherRequest() async throws {
    let queued = expectation(description: "move is waiting behind blocker")
    let api = LichessAPIClient(session: session, didSchedule: { request, sentImmediately in
      if request.url?.path.contains("/move/") == true {
        XCTAssertFalse(sentImmediately)
        queued.fulfill()
      }
    })
    try installModel(apiClient: api)
    let blocker = probe("blocker", api: api)
    let first = try await wireRequest(1)
    model.handleGameStreamLine(try state("g1f3 g8f6"))
    sounds.removeAll()
    playMove("e2", "e4")
    let oldResponse = try XCTUnwrap(model.pendingMoveResponse)
    await fulfillment(of: [queued], timeout: 5)

    model.handleGameStreamLine(try state(""))
    XCTAssertTrue(model.board.legalMoves(forPieceAt: Square("e2")).contains(Square("e4")))
    await waitForResponse(oldResponse) // Cancellation completes with the blocker still held.

    let next = probe("next", api: api)
    first.respond(status: 200)
    let second = try await wireRequest(2)
    XCTAssertEqual(second.request.url?.path, "/offline/next")
    second.respond(status: 200)
    await waitForResponse(blocker)
    await waitForResponse(next)
    XCTAssertEqual(MoveStubURLProtocol.paths, ["/offline/blocker", "/offline/next"])
    XCTAssertEqual(model.activeGame.moves, [])
    XCTAssertEqual(sounds, [])
    XCTAssertFalse(hasMoveFailure)
  }

  func testGameSwitchDuring429DropsRetryWithoutLiftingSharedCooldown() async throws {
    let entered = expectation(description: "server imposed cooldown")
    let nextQueued = expectation(description: "unrelated request was not handed off")
    let gate = HeldCooldown(entered)
    let api = LichessAPIClient(session: session, didSchedule: { request, sentImmediately in
      if request.url?.path == "/offline/next" {
        XCTAssertFalse(sentImmediately)
        nextQueued.fulfill()
      }
    }, sleeper: { await gate.wait($0) })
    defer { Task { await gate.open() } }
    try installModel(apiClient: api)
    let old = try await submit("e2", "e4")
    old.stub.respond(status: 429)
    await fulfillment(of: [entered], timeout: 5)

    try switchGame()
    await waitForResponse(old.response)
    let next = probe("next", api: api)
    await fulfillment(of: [nextQueued], timeout: 5)
    XCTAssertEqual(MoveStubURLProtocol.paths, ["/api/board/game/oldGame/move/e2e4"])

    await gate.open()
    let second = try await wireRequest(2)
    XCTAssertEqual(second.request.url?.path, "/offline/next")
    second.respond(status: 200)
    await waitForResponse(next)
    XCTAssertEqual(MoveStubURLProtocol.paths, ["/api/board/game/oldGame/move/e2e4", "/offline/next"])
    XCTAssertEqual(model.activeGame.moves, [])
    XCTAssertFalse(hasMoveFailure)
  }

  func testCurrentMoveStillRetriesAfter429AndAppliesOnce() async throws {
    let entered = expectation(description: "current move is cooling down")
    let gate = HeldCooldown(entered)
    defer { Task { await gate.open() } }
    try installModel(apiClient: LichessAPIClient(session: session, sleeper: { await gate.wait($0) }))
    let current = try await submit("e2", "e4")
    current.stub.respond(status: 429)
    await fulfillment(of: [entered], timeout: 5)
    model.handleGameStreamLine(try state("")) // Clock snapshot, not a change of position.
    XCTAssertTrue(model.isSubmittingMove)
    await gate.open()
    let retry = try await heldMove(2, response: current.response)
    XCTAssertEqual(retry.stub.request.url?.path, current.stub.request.url?.path)
    await acknowledge(retry)
    XCTAssertEqual(model.activeGame.moves, ["e2e4"])
    XCTAssertEqual(sounds, ["e2e4"])
    XCTAssertFalse(hasMoveFailure)
  }

  func testSecond429KeepsUnrelatedRequestsQueuedAfterMoveHasFailed() async throws {
    let firstDelay = expectation(description: "first 60-second cooldown")
    let secondDelay = expectation(description: "distinct second 60-second cooldown")
    let waitingQueued = expectation(description: "unrelated request behind the original move")
    let laterQueued = expectation(description: "another request during the second cooldown")
    let firstGate = HeldCooldown(firstDelay)
    let secondGate = HeldCooldown(secondDelay)
    let clock = CooldownScript([firstGate, secondGate])
    defer { Task { await firstGate.open(); await secondGate.open() } }
    let api = LichessAPIClient(session: session, didSchedule: { request, sentImmediately in
      switch request.url?.path {
      case "/offline/waiting":
        XCTAssertFalse(sentImmediately)
        waitingQueued.fulfill()
      case "/offline/later":
        XCTAssertFalse(sentImmediately)
        laterQueued.fulfill()
      default: break
      }
    }, sleeper: { await clock.wait($0) })
    try installModel(apiClient: api)

    let move = try await submit("e2", "e4")
    let path = "/api/board/game/oldGame/move/e2e4"
    let waiting = probe("waiting", api: api)
    await fulfillment(of: [waitingQueued], timeout: 5)
    move.stub.respond(status: 429)
    await fulfillment(of: [firstDelay], timeout: 5)
    XCTAssertEqual(MoveStubURLProtocol.paths, [path])

    await firstGate.open()
    let retry = try await wireRequest(2)
    XCTAssertEqual(retry.request.url?.path, path)
    retry.respond(status: 429)
    await fulfillment(of: [secondDelay], timeout: 5)
    await waitForResponse(move.response)
    XCTAssertEqual(model.events.filter { $0.title == "Move failed" }.map(\.detail),
                   [LichessAPIError.rateLimited.localizedDescription])
    XCTAssertFalse(model.isSubmittingMove)
    XCTAssertEqual(model.activeGame.moves, [])
    XCTAssertEqual(sounds, [])

    let later = probe("later", api: api)
    await fulfillment(of: [laterQueued], timeout: 5)
    // A prematurely resumed request might not have reached URLProtocol yet.
    // Both probes remain unanswered, so allTasks also sees any early handoff.
    let outstanding = await session.allTasks
    XCTAssertFalse(outstanding.contains { $0.originalRequest?.url?.path.hasPrefix("/offline/") == true })
    XCTAssertEqual(MoveStubURLProtocol.paths, [path, path])

    await secondGate.open()
    let next = try await wireRequest(3)
    XCTAssertEqual(next.request.url?.path, "/offline/waiting")
    next.respond(status: 200)
    await waitForResponse(waiting)
    let last = try await wireRequest(4)
    XCTAssertEqual(last.request.url?.path, "/offline/later")
    last.respond(status: 200)
    await waitForResponse(later)
    XCTAssertEqual(MoveStubURLProtocol.paths, [path, path, "/offline/waiting", "/offline/later"])
  }

  func test429FromAlreadySentAbandonedMoveStillThrottlesNextCaller() async throws {
    let entered = expectation(description: "drained 429 was honored")
    let nextQueued = expectation(description: "next request stayed in the FIFO")
    let gate = HeldCooldown(entered)
    defer { Task { await gate.open() } }
    let api = LichessAPIClient(session: session, didSchedule: { request, sentImmediately in
      if request.url?.path == "/offline/next" {
        XCTAssertFalse(sentImmediately)
        nextQueued.fulfill()
      }
    }, sleeper: { await gate.wait($0) })
    try installModel(apiClient: api)
    let old = try await submit("e2", "e4")
    model.returnHome()
    old.stub.respond(status: 429)
    await fulfillment(of: [entered], timeout: 5)
    await waitForResponse(old.response)
    let next = probe("next", api: api)
    await fulfillment(of: [nextQueued], timeout: 5)
    await gate.open()
    let second = try await wireRequest(2)
    XCTAssertEqual(second.request.url?.path, "/offline/next")
    second.respond(status: 200)
    await waitForResponse(next)
    XCTAssertEqual(MoveStubURLProtocol.paths, ["/api/board/game/oldGame/move/e2e4", "/offline/next"])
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
    HeldMove(stub: try await wireRequest(number), response: response)
  }

  private func wireRequest(_ number: Int) async throws -> MoveStubURLProtocol {
    let arrived = expectation(description: "short request \(number) reached URLProtocol")
    MoveStubURLProtocol.notifyOnRequest(number, expectation: arrived)
    await fulfillment(of: [arrived], timeout: 5)
    return try XCTUnwrap(MoveStubURLProtocol.wireRequest(number))
  }

  private func probe(_ name: String, api: LichessAPIClient) -> Task<Void, Never> {
    let request = URLRequest(url: URL(string: "https://example.test/offline/\(name)")!)
    return Task {
      do { _ = try await api.data(for: request) }
      catch { XCTFail("Unrelated request failed: \(error)") }
    }
  }

  private func acknowledge(_ request: HeldMove, status: Int = 200) async {
    request.stub.respond(status: status)
    await waitForResponse(request.response)
  }

  private func waitForResponse(_ response: Task<Void, Never>) async {
    let processed = expectation(description: "request owner finished")
    Task {
      await response.value
      processed.fulfill()
    }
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

/// A manually released clock, so no test sleeps through a real 60-second limit.
private actor HeldCooldown {
  private let entered: XCTestExpectation
  private var continuation: CheckedContinuation<Void, Never>?
  private var isOpen = false

  init(_ entered: XCTestExpectation) { self.entered = entered }

  func wait(_ seconds: TimeInterval) async {
    XCTAssertEqual(seconds, 60)
    await withCheckedContinuation { continuation in
      if isOpen { continuation.resume() } else { self.continuation = continuation }
      entered.fulfill()
    }
  }

  func open() {
    isOpen = true
    continuation?.resume()
    continuation = nil
  }
}

/// Each 429 gets its own gate; opening the first cannot release the second.
private actor CooldownScript {
  private var remaining: [HeldCooldown]

  init(_ gates: [HeldCooldown]) { remaining = gates }

  func wait(_ seconds: TimeInterval) async {
    guard !remaining.isEmpty else { XCTFail("Unexpected additional cooldown"); return }
    let gate = remaining.removeFirst()
    await gate.wait(seconds)
  }
}

/// Holds each request until the test responds, so no request leaves the process.
private final class MoveStubURLProtocol: URLProtocol {
  private static let lock = NSLock()
  private static var held: [MoveStubURLProtocol] = []
  private static var arrivals: [Int: XCTestExpectation] = [:]

  static var paths: [String] {
    lock.withLock { held.compactMap { $0.request.url?.path } }
  }

  static func wireRequest(_ number: Int) -> MoveStubURLProtocol? {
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
    guard let path = request.url?.path, path.contains("/move/") || path.hasPrefix("/offline/") else { return }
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
