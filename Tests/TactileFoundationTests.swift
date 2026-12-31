import ChessKit
import UIKit
import XCTest
@testable import Lichess_Board

/// Bundled assets and defaults behind the tactile Welcome screen and board.
final class TactileFoundationTests: XCTestCase {
  func testBundledGeistFontRegisters() {
    XCTAssertTrue(TactileFonts.isAvailable)
    XCTAssertNotNil(UIFont(name: TactileTheme.TypeScale.postScriptName, size: 16))
  }

  /// Checks the files as shipped: a placeholder image would be opaque or nearly blank.
  func testEveryPorcelainPieceIsARealTransparentImage() throws {
    for color in ["w", "b"] {
      for piece in ["K", "Q", "R", "B", "N", "P"] {
        let name = "porcelain_\(color)\(piece)"
        let url = try XCTUnwrap(Bundle.main.url(forResource: name, withExtension: "png"), name)
        let image = try XCTUnwrap(UIImage(contentsOfFile: url.path)?.cgImage, name)
        XCTAssertEqual(image.width, 128, name)
        XCTAssertEqual(image.height, 128, name)

        let alpha = try alphaValues(of: image)
        for corner in [0, 127, 127 * 128, 128 * 128 - 1] {
          XCTAssertEqual(alpha[corner], 0, "\(name) corner must be transparent")
        }
        let opaqueShare = Double(alpha.filter { $0 > 250 }.count) / Double(alpha.count)
        XCTAssertGreaterThan(opaqueShare, 0.15, "\(name) has no solid piece body")
        XCTAssertLessThan(opaqueShare, 0.75, "\(name) is not cut out")
      }
    }
  }

  func testNewInstallsDefaultToTactileBoardAndPorcelainPieces() {
    XCTAssertEqual(AppPreferences.defaultBoardStyle, .tactileBlue)
    XCTAssertEqual(AppPreferences.defaultPieceTheme, .porcelain)
  }

  func testPreviouslySavedAppearanceChoicesStillResolve() {
    for saved in ["walnut", "slate", "paper"] {
      XCTAssertNotNil(BoardStyle(rawValue: saved), saved)
    }
    for saved in ["rhosgfx", "staunton", "fantasy", "spatial", "celtic", "sashite"] {
      XCTAssertNotNil(PieceTheme(rawValue: saved), saved)
    }
  }

  func testCreateAccountLinkIsTheOfficialSignUpPage() {
    XCTAssertEqual(WelcomeView.signUpURL.absoluteString, "https://lichess.org/signup")
  }

  private func alphaValues(of image: CGImage) throws -> [UInt8] {
    let context = try XCTUnwrap(CGContext(
      data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
      bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let bytes = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
    return (0..<(image.width * image.height)).map { bytes[$0 * 4 + 3] }
  }
}
