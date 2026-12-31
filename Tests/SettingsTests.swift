import ChessKit
import XCTest
@testable import Lichess_Board

@MainActor
final class SettingsTests: XCTestCase {
  /// Stored choices from earlier builds must keep meaning the same thing.
  func testStoredPreferenceKeysAndValuesAreUnchanged() {
    XCTAssertEqual(AppPreferences.pieceThemeKey, "pieceTheme")
    XCTAssertEqual(AppPreferences.boardStyleKey, "boardStyle")
    XCTAssertEqual(AppPreferences.soundEnabledKey, "soundEnabled")
    XCTAssertEqual(AppPreferences.autoPromoteToQueenKey, "autoPromoteToQueen")
    XCTAssertEqual(BoardStyle.allCases.map(\.rawValue), ["tactileBlue", "walnut", "slate", "paper"])
    XCTAssertEqual(
      PieceTheme.allCases.map(\.rawValue),
      ["porcelain", "rhosgfx", "staunton", "fantasy", "spatial", "celtic", "sashite"])
    XCTAssertEqual(AppearanceMode.allCases.map(\.rawValue), ["system", "light", "dark"])
    XCTAssertEqual(AppPreferences.defaultBoardStyle, .tactileBlue)
    XCTAssertEqual(AppPreferences.defaultPieceTheme, .porcelain)
  }

  func testEveryPieceSetOnOfferCanDrawItsPreview() {
    for theme in PieceTheme.allCases {
      XCTAssertNotNil(
        ChessAssetImage.uiImage(
          theme: theme, imageName: theme.imageName(for: Piece(.knight, color: .white, square: .b1))),
        theme.rawValue)
    }
  }

  func testPreviewPlaysE4PassesTheTurnAndResets() {
    let game = ChessPreviewGameModel()
    game.selectBoardSquare(.e2)
    XCTAssertEqual(game.chessBoardState.legalTargets, [.e3, .e4])
    game.selectBoardSquare(.e4)
    XCTAssertEqual(game.board.position.piece(at: .e4)?.kind, .pawn)
    XCTAssertEqual(game.board.position.piece(at: .e4)?.color, .white)
    XCTAssertNil(game.board.position.piece(at: .e2))
    XCTAssertEqual(game.statusDetail, "Black to move")
    XCTAssertEqual(game.moves, ["e2e4"])

    game.selectBoardSquare(.e4)
    XCTAssertNil(game.selectedSquare, "White can't move twice")

    game.reset()
    XCTAssertEqual(game.statusDetail, "White to move")
    XCTAssertEqual(game.board.position.piece(at: .e2)?.kind, .pawn)
    XCTAssertEqual(game.moves, [])
  }

  func testLicenceTextsAreCompleteAndReadableOffline() {
    let texts = Dictionary(uniqueKeysWithValues: Licences.all.map { ($0.title, $0.text) })
    XCTAssertTrue(texts["Porcelain pieces"]?.contains("Copyright (c) Colin M.L. Burnett") == true)
    XCTAssertTrue(texts["Porcelain pieces"]?.contains("SUCH DAMAGE") == true)
    XCTAssertTrue(texts["Geist typeface"]?.contains("SIL OPEN FONT LICENSE Version 1.1") == true)
    XCTAssertTrue(texts["Geist typeface"]?.contains("OTHER DEALINGS IN THE FONT SOFTWARE") == true)
    for (title, holder) in [
      ("Staunton pieces", "Copyright (c) 2014 clarkerubber"),
      ("Fantasy, Spatial and Celtic pieces", "Copyright (c) Maurizio Monge"),
      ("ChessKit", "Copyright (c) 2023 ChessKit"),
    ] {
      let text = texts[title] ?? ""
      XCTAssertTrue(text.contains(holder), title)
      XCTAssertTrue(text.contains("Permission is hereby granted"), title)
      XCTAssertTrue(text.contains("shall be included in all"), title)
      XCTAssertTrue(text.hasSuffix("SOFTWARE."), title)
    }
    XCTAssertTrue(Licences.cburnettCredit.hasSuffix("used under the BSD licence."))
  }
}
