import ChessKit
import XCTest
@testable import Lichess_Board

@MainActor
final class LichessClientModelTests: XCTestCase {
  func testConfirmedLocalMoveUpdatesBoardImmediately() {
    let model = LichessClientModel()
    model.hasLoadedGameState = true
    model.activeGame.myColor = "White"
    model.activeGame.moves = []
    model.activeGame.lastMove = ""
    model.board = Board()

    model.applyConfirmedLocalMoveForTesting("e2e4")

    XCTAssertEqual(model.activeGame.lastMove, "e2e4")
    XCTAssertEqual(model.activeGame.moves, ["e2e4"])
    XCTAssertEqual(model.board.position.piece(at: Square("e4"))?.kind, .pawn)
    XCTAssertNil(model.board.position.piece(at: Square("e2")))
    XCTAssertFalse(model.activeGame.isMyTurn)
  }

  func testFriendChallengeDraftMapsEachColorToTheSelectedClock() throws {
    let api = LichessBoardAPI(accessToken: "test-only")
    for control in SeekPreset.defaults {
      for color in SeekColor.allCases {
        let draft = FriendChallengeDraft(timeControl: control, color: color)
        var expected = control
        expected.color = color
        XCTAssertEqual(draft.preset, expected)
        XCTAssertEqual(control.color, .random)

        // Use the same request builder as challenge(_:preset:), without sending it.
        let request = api.challengeRequest(username: "friend", preset: draft.preset)
        XCTAssertEqual(request.url?.path, "/api/challenge/friend")
        XCTAssertEqual(request.httpMethod, "POST")
        var form = URLComponents()
        form.percentEncodedQuery = String(decoding: try XCTUnwrap(request.httpBody), as: UTF8.self)
        let fields = try XCTUnwrap(form.queryItems)
        func value(_ key: String) -> String? {
          fields.first { $0.name == key }?.value
        }
        XCTAssertEqual(value("clock.limit"), String(try XCTUnwrap(control.time) * 60))
        XCTAssertEqual(value("clock.increment"), String(try XCTUnwrap(control.increment)))
        XCTAssertEqual(value("rated"), control.rated ? "true" : "false")
        XCTAssertEqual(value("color"), color == .random ? nil : color.rawValue)
      }
    }
  }

  func testNewFriendChallengeDoesNotInheritDiscardedDraft() {
    var discarded = FriendChallengeDraft()
    discarded.timeControl = SeekPreset.defaults[1]
    discarded.color = .black
    let next = FriendChallengeDraft()
    XCTAssertNotEqual(next.preset, discarded.preset)
    XCTAssertEqual(next.preset, SeekPreset.defaults[0])
  }
}
