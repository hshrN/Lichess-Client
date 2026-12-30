import ChessKit
import Foundation
import XCTest
@testable import Lichess_Board

final class LichessParsingTests: XCTestCase {
  func testBotPlayerParserReadsRapidRating() throws {
    let data = Data(
      """
      {
        "id": "maia5",
        "username": "maia5",
        "title": "BOT",
        "perfs": {
          "rapid": {
            "rating": 1860
          }
        }
      }
      """.utf8
    )

    let bot = try LichessPlayerParser.parseBotPlayer(from: data)

    XCTAssertEqual(bot.id, "maia5")
    XCTAssertEqual(bot.username, "maia5")
    XCTAssertEqual(bot.title, "BOT")
    XCTAssertEqual(bot.rating, 1860)
    XCTAssertTrue(bot.online)
  }

  func testFollowedPlayerParserReadsNameOnlineAndRapidRating() throws {
    let data = Data(
      """
      {
        "id": "bobby",
        "name": "Bobby",
        "online": true,
        "perfs": {
          "rapid": {
            "rating": 1751
          }
        }
      }
      """.utf8
    )

    let player = try LichessPlayerParser.parseFollowedPlayer(from: data)

    XCTAssertEqual(player.id, "bobby")
    XCTAssertEqual(player.username, "Bobby")
    XCTAssertEqual(player.rapidRating, 1751)
    XCTAssertTrue(player.online)
    XCTAssertEqual(player.url, "https://lichess.org/@/Bobby")
  }

  func testPositionBuilderReplaysUciMovesFromStartPosition() throws {
    let result = LichessBoardPositionBuilder.build(
      initialFEN: "startpos",
      movesString: "e2e4 e7e5 g1f3"
    )

    XCTAssertEqual(result.moves, ["e2e4", "e7e5", "g1f3"])
    XCTAssertEqual(result.lastMove, "g1f3")
    XCTAssertEqual(result.board.position.sideToMove, .black)
    XCTAssertEqual(result.board.position.piece(at: Square("e4"))?.kind, .pawn)
    XCTAssertEqual(result.board.position.piece(at: Square("e5"))?.kind, .pawn)
    XCTAssertEqual(result.board.position.piece(at: Square("f3"))?.kind, .knight)
    XCTAssertNil(result.board.position.piece(at: Square("g1")))
  }

  func testPositionBuilderStartsFromCustomFen() throws {
    let result = LichessBoardPositionBuilder.build(
      initialFEN: "8/8/8/8/8/8/4P3/4K2k w - - 0 1",
      movesString: "e2e4"
    )

    XCTAssertEqual(result.lastMove, "e2e4")
    XCTAssertEqual(result.board.position.piece(at: Square("e4"))?.kind, .pawn)
    XCTAssertNil(result.board.position.piece(at: Square("e2")))
    XCTAssertEqual(result.board.position.sideToMove, .black)
  }

  func testPositionBuilderKeepsCustomFenAcrossLaterGameStateMoveLists() throws {
    let initialFEN = "8/8/8/8/8/8/4P3/4K2k w - - 0 1"
    let first = LichessBoardPositionBuilder.build(
      initialFEN: initialFEN,
      movesString: "e2e4"
    )
    let later = LichessBoardPositionBuilder.build(
      initialFEN: initialFEN,
      movesString: "e2e4 h1h2"
    )

    XCTAssertEqual(first.board.position.piece(at: Square("e4"))?.kind, .pawn)
    XCTAssertEqual(later.moves, ["e2e4", "h1h2"])
    XCTAssertEqual(later.board.position.piece(at: Square("e4"))?.kind, .pawn)
    XCTAssertEqual(later.board.position.piece(at: Square("h2"))?.kind, .king)
    XCTAssertNil(later.board.position.piece(at: Square("h1")))
  }

  func testPositionBuilderCompletesPromotionMoves() throws {
    let result = LichessBoardPositionBuilder.build(
      initialFEN: "4k3/P7/8/8/8/8/8/4K3 w - - 0 1",
      movesString: "a7a8q"
    )

    let promotedPiece = result.board.position.piece(at: Square("a8"))
    XCTAssertEqual(result.lastMove, "a7a8q")
    XCTAssertEqual(promotedPiece?.color, .white)
    XCTAssertEqual(promotedPiece?.kind, .queen)
  }

  func testOutgoingMoveUCIRejectsIllegalMove() {
    let board = Board()

    let move = LichessBoardPositionBuilder.outgoingMoveUCI(
      from: Square("e2"),
      to: Square("e5"),
      on: board
    )

    XCTAssertNil(move)
  }

  func testOutgoingMoveUCIReturnsLegalMove() {
    let board = Board()

    let move = LichessBoardPositionBuilder.outgoingMoveUCI(
      from: Square("e2"),
      to: Square("e4"),
      on: board
    )

    XCTAssertEqual(move, "e2e4")
  }

  func testOutgoingMoveUCIAddsPromotionSuffix() {
    let board = Board(position: Position(fen: "4k3/P7/8/8/8/8/8/4K3 w - - 0 1")!)

    let move = LichessBoardPositionBuilder.outgoingMoveUCI(
      from: Square("a7"),
      to: Square("a8"),
      on: board
    )

    XCTAssertEqual(move, "a7a8q")
  }

  func testOutgoingMoveUCIUsesSelectedPromotionPiece() {
    let board = Board(position: Position(fen: "4k3/P7/8/8/8/8/8/4K3 w - - 0 1")!)

    let move = LichessBoardPositionBuilder.outgoingMoveUCI(
      from: Square("a7"),
      to: Square("a8"),
      on: board,
      promotion: .knight
    )

    XCTAssertEqual(move, "a7a8n")
  }

  func testOutgoingMoveUCIReturnsCastlingMoveWhenLegal() {
    let board = Board(position: Position(fen: "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")!)

    let move = LichessBoardPositionBuilder.outgoingMoveUCI(
      from: Square("e1"),
      to: Square("g1"),
      on: board
    )

    XCTAssertEqual(move, "e1g1")
  }

  func testOutgoingMoveUCIRejectsCastlingWhenBlockedByPiece() {
    let board = Board(position: Position(fen: "r3k2r/8/8/8/8/8/8/R3KB1R w KQkq - 0 1")!)

    let move = LichessBoardPositionBuilder.outgoingMoveUCI(
      from: Square("e1"),
      to: Square("g1"),
      on: board
    )

    XCTAssertNil(move)
  }

  func testOutgoingMoveUCIRejectsCastlingThroughCheck() {
    let board = Board(position: Position(fen: "5r1k/8/8/8/8/8/8/R3K2R w KQ - 0 1")!)

    let move = LichessBoardPositionBuilder.outgoingMoveUCI(
      from: Square("e1"),
      to: Square("g1"),
      on: board
    )

    XCTAssertNil(move)
  }

  func testPositionBuilderAppliesEnPassantCapture() {
    let result = LichessBoardPositionBuilder.build(
      initialFEN: "startpos",
      movesString: "e2e4 a7a6 e4e5 d7d5 e5d6"
    )

    XCTAssertEqual(result.lastMove, "e5d6")
    XCTAssertEqual(result.board.position.piece(at: Square("d6"))?.kind, .pawn)
    XCTAssertEqual(result.board.position.piece(at: Square("d6"))?.color, .white)
    XCTAssertNil(result.board.position.piece(at: Square("d5")))
  }

  func testOutgoingMoveUCIRejectsExpiredEnPassantCapture() {
    let board = Board(position: Position(fen: "4k3/8/8/3pP3/8/8/8/4K3 w - - 0 1")!)

    let move = LichessBoardPositionBuilder.outgoingMoveUCI(
      from: Square("e5"),
      to: Square("d6"),
      on: board
    )

    XCTAssertNil(move)
  }

  func testFriendsHomeAndChallengeWireShapes() throws {
    func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
      try JSONDecoder().decode(type, from: Data(json.utf8))
    }
    let statuses = try decode([LichessResponse.UserStatus].self,
                              #"[{"id":"a","name":"A","online":true,"playingId":"game1"},{"id":"b","name":"B"}]"#)
    XCTAssertEqual(statuses.first?.playingId, "game1")
    XCTAssertNil(statuses.last?.online)
    let playing = try decode(LichessResponse.Playing.self,
      #"{"nowPlaying":[{"gameId":"abc","color":"black","isMyTurn":true,"opponent":{"id":null,"ai":3}}]}"#)
    XCTAssertEqual(playing.nowPlaying.first?.opponent.ai, 3)
    XCTAssertEqual(playing.nowPlaying.first?.isMyTurn, true)
    let crosstable = try decode(LichessResponse.Crosstable.self, #"{"users":{"a":2.5,"b":0.5},"nbGames":3}"#)
    XCTAssertEqual(crosstable.users["a"], 2.5)
    let open = try decode(LichessResponse.OpenChallenge.self,
      #"{"id":"123","url":"https://lichess.org/123","urlWhite":"https://lichess.org/w","urlBlack":"https://lichess.org/b"}"#)
    XCTAssertEqual(open.url.path, "/123")
    XCTAssertEqual(try decode(LichessResponse.AIGame.self, #"{"id":"ai-game","player":"white"}"#).id, "ai-game")
  }

  func testStandalonePuzzleAndDashboardDecodeWithoutLiveGameState() throws {
    let daily = try JSONDecoder().decode(LichessResponse.DailyPuzzle.self, from: Data(
      #"{"game":{"id":"g","pgn":"e4 e5"},"puzzle":{"id":"p","rating":1650,"initialPly":4,"solution":[],"themes":[]}}"#.utf8))
    XCTAssertEqual(daily.puzzle.initialPly, 4)
    let summary = #"{"nb":5,"firstWins":2,"replayWins":1,"performance":1400,"puzzleRatingAvg":1350}"#
    let dashboard = try JSONDecoder().decode(LichessResponse.PuzzleDashboard.self, from: Data(
      #"{"days":30,"global":\#(summary),"themes":{"fork":{"theme":"Fork","results":\#(summary)}}}"#.utf8))
    XCTAssertEqual(dashboard.global.nb, 5)
    XCTAssertEqual(dashboard.themes["fork"]?.results.firstWins, 2)
  }
}
