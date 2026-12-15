import ChessKit
import XCTest
@testable import Lichess_Board

final class PieceResourceTests: XCTestCase {
  // Uses the production lookup, not assumed flat or nested Xcode bundle paths.
  @MainActor
  func testHostAppCanLoadEveryPieceInEveryTheme() throws {
    let position = Board().position
    let squares = ["a1", "b1", "c1", "d1", "e1", "a2",
                   "a8", "b8", "c8", "d8", "e8", "a7"]
    for theme in PieceTheme.allCases {
      for square in squares {
        let piece = try XCTUnwrap(position.piece(at: Square(square)))
        let name = theme.imageName(for: piece)
        XCTAssertNotNil(ChessAssetImage.uiImage(theme: theme, imageName: name),
                        "Missing or undecodable piece: \(theme.resourcePrefix)\(name)")
      }
    }
  }
}
