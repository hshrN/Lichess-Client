import ChessKit
import Foundation
import XCTest
@testable import Lichess_Board

@MainActor
final class GameFinishReconciliationTests: XCTestCase {
  private let gameID = "BEOucQJo"
  private let otherID = "otherGame"
  private let customFEN = "8/8/8/8/8/8/4P3/4K2k w - - 0 1"

  private func makeModel() -> LichessClientModel {
    let model = LichessClientModel(restoreSession: false)
    model.isInGame = true
    model.activeGame.id = gameID
    return model
  }

  private func json(_ object: [String: Any]) throws -> Data {
    try JSONSerialization.data(withJSONObject: object)
  }

  private func finish(_ id: String) throws -> Data {
    try json(["type": "gameFinish", "game": ["gameId": id]])
  }

  private func state(_ status: String, _ moves: String) throws -> Data {
    try json(["type": "gameState", "moves": moves, "wtime": 30000, "btime": 30000, "status": status])
  }

  private func full(_ id: String, status: String = "started", moves: String = "", fen: String = "startpos") throws -> Data {
    try json(["type": "gameFull", "id": id, "initialFen": fen, "speed": "rapid",
              "white": ["name": "White"], "black": ["name": "Black"],
              "state": ["moves": moves, "wtime": 40000, "btime": 40000, "status": status]])
  }

  func testDelayedActiveSnapshotAndDeltaCannotReopenFinishedBoard() throws {
    let model = makeModel()
    model.handleGameStreamLine(try full(gameID, moves: "e2e4"))
    model.handleEventStreamLine(try finish(gameID))
    model.handleGameStreamLine(try state("started", ""))
    model.handleGameStreamLine(try full(gameID))
    XCTAssertEqual(model.activeGame.status, "finished")
    XCTAssertEqual(model.activeGame.moves, ["e2e4"])
    XCTAssertEqual(model.activeGame.whiteTime, "00:40")

    model.handleGameStreamLine(try state("resign", "e2e4"))
    model.handleEventStreamLine(try finish(gameID))
    XCTAssertEqual(model.activeGame.status, "resign")
    XCTAssertEqual(model.activeGame.whiteTime, "00:30")
  }

  func testFinishBeforeFirstSnapshotPreservesFENWithoutReopening() throws {
    let model = makeModel()
    model.handleEventStreamLine(try finish(gameID))
    model.handleGameStreamLine(try full(gameID, fen: customFEN))
    XCTAssertTrue(model.hasLoadedGameState)
    XCTAssertEqual(model.activeGame.status, "finished")
    model.handleGameStreamLine(try state("draw", "e2e4 h1h2"))
    XCTAssertEqual(model.activeGame.status, "draw")
    XCTAssertEqual(model.board.position.piece(at: Square("h2"))?.kind, .king)
  }

  func testUnrelatedFinishOrFullDoesNotChangeDisplayedGame() throws {
    let model = makeModel()
    model.handleGameStreamLine(try full(gameID, moves: "e2e4"))
    model.handleEventStreamLine(try finish(otherID))
    model.handleGameStreamLine(try full(otherID, status: "mate"))
    XCTAssertEqual(model.activeGame.id, gameID)
    XCTAssertEqual(model.activeGame.status, "started")
    XCTAssertEqual(model.activeGame.moves, ["e2e4"])
  }

  func testReplayedAccountStartDoesNotClearOrRestartDisplayedBoard() throws {
    let model = makeModel()
    model.handleGameStreamLine(try full(gameID, status: "resign", moves: "e2e4"))
    let eventCount = model.events.count
    model.handleEventStreamLine(try json(["type": "gameStart", "game": [
      "gameId": gameID, "color": "white", "speed": "rapid", "opponent": ["username": "Black"], "isMyTurn": true
    ]]))
    XCTAssertTrue(model.hasLoadedGameState)
    XCTAssertEqual(model.activeGame.status, "resign")
    XCTAssertEqual(model.activeGame.moves, ["e2e4"])
    XCTAssertEqual(model.events.count, eventCount)
  }
}
