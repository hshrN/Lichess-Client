import UIKit
import XCTest
@testable import Lichess_Board

/// Pixel-level checks for the baked-white background removal in `ChessAssetImage`.
final class ChessAssetImageTests: XCTestCase {
  private struct RGBA: Equatable {
    var r, g, b, a: UInt8
    static let white = RGBA(r: 255, g: 255, b: 255, a: 255)
    static let black = RGBA(r: 0, g: 0, b: 0, a: 255)
    static let gray = RGBA(r: 128, g: 128, b: 128, a: 255)
    static let magenta = RGBA(r: 255, g: 0, b: 255, a: 255)
  }

  private struct Bitmap {
    let width: Int
    let height: Int
    let pixels: [RGBA]
    subscript(x: Int, y: Int) -> RGBA { pixels[y * width + x] }
  }

  private let size = 20

  /// White canvas, gray antialiasing ring, black outline, and an enclosed white center.
  private func syntheticPiece() throws -> UIImage {
    var bytes: [UInt8] = []
    for y in 0..<size {
      for x in 0..<size {
        let ring = max(abs(2 * x - (size - 1)), abs(2 * y - (size - 1))) / 2
        let color: RGBA = ring == 6 ? .gray : (ring == 5 ? .black : .white)
        bytes += [color.r, color.g, color.b, color.a]
      }
    }
    let provider = try XCTUnwrap(CGDataProvider(data: Data(bytes) as CFData))
    let image = try XCTUnwrap(CGImage(
      width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
      space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
      provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
    ))
    return UIImage(cgImage: image)
  }

  /// Draws the image over an opaque background, the way the board composites a piece.
  private func composite(_ image: UIImage, over background: RGBA?) throws -> Bitmap {
    let cgImage = try XCTUnwrap(image.cgImage)
    let width = cgImage.width
    let height = cgImage.height
    let context = try XCTUnwrap(CGContext(
      data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    let bounds = CGRect(x: 0, y: 0, width: width, height: height)
    if let background {
      context.setFillColor(
        red: CGFloat(background.r) / 255, green: CGFloat(background.g) / 255,
        blue: CGFloat(background.b) / 255, alpha: 1)
      context.fill(bounds)
    }
    context.draw(cgImage, in: bounds)
    let data = try XCTUnwrap(context.data).bindMemory(to: UInt8.self, capacity: width * height * 4)
    let pixels = (0..<(width * height)).map {
      RGBA(r: data[$0 * 4], g: data[$0 * 4 + 1], b: data[$0 * 4 + 2], a: data[$0 * 4 + 3])
    }
    return Bitmap(width: width, height: height, pixels: pixels)
  }

  /// Counts stored pixels whose color exceeds their alpha, reading the output bytes directly.
  private func invalidPremultipliedPixels(_ image: UIImage) throws -> Int {
    let cgImage = try XCTUnwrap(image.cgImage)
    XCTAssertEqual(cgImage.alphaInfo, .premultipliedLast)
    let data = try XCTUnwrap(cgImage.dataProvider?.data) as Data
    var count = 0
    for y in 0..<cgImage.height {
      for x in 0..<cgImage.width {
        let i = y * cgImage.bytesPerRow + x * 4
        if max(data[i], data[i + 1], data[i + 2]) > data[i + 3] { count += 1 }
      }
    }
    return count
  }

  func testExteriorWhiteShowsTheBoardBehindIt() throws {
    let output = ChessAssetImage.processedImage(from: try syntheticPiece())
    for background in [RGBA.black, .magenta] {
      let result = try composite(output, over: background)
      for point in [(0, 0), (size - 1, 0), (0, size - 1), (size - 1, size - 1), (10, 1), (2, 10)] {
        XCTAssertEqual(result[point.0, point.1], background, "exterior pixel \(point)")
      }
    }
  }

  func testEnclosedWhiteOutlineAndAntialiasingArePreserved() throws {
    let output = ChessAssetImage.processedImage(from: try syntheticPiece())
    let result = try composite(output, over: .magenta)
    XCTAssertEqual(result[10, 10], .white, "enclosed white")
    XCTAssertEqual(result[4, 10], .black, "outline")
    XCTAssertEqual(result[3, 10], .gray, "antialiasing ring")
  }

  func testRemovedPixelsAreValidPremultipliedAlpha() throws {
    let output = ChessAssetImage.processedImage(from: try syntheticPiece())
    XCTAssertEqual(try invalidPremultipliedPixels(output), 0)
  }

  func testEveryBundledPieceOnlyLosesItsNearWhiteBackground() throws {
    for theme in PieceTheme.allCases {
      for name in ["wK", "wQ", "wR", "wB", "wN", "wP", "bK", "bQ", "bR", "bB", "bN", "bP"] {
        let label = "\(theme.rawValue) \(name)"
        let sourceURL = Bundle.main.url(
          forResource: "\(theme.resourcePrefix)\(name)", withExtension: "png")
        let source = try XCTUnwrap(sourceURL.flatMap { UIImage(contentsOfFile: $0.path) }, label)
        let output = try XCTUnwrap(ChessAssetImage.uiImage(theme: theme, imageName: name), label)
        let before = try composite(source, over: nil)
        let after = try composite(output, over: nil)
        let onBoard = try composite(output, over: .magenta)

        let corners = [
          onBoard[0, 0], onBoard[onBoard.width - 1, 0],
          onBoard[0, onBoard.height - 1], onBoard[onBoard.width - 1, onBoard.height - 1],
        ]
        XCTAssertEqual(corners, Array(repeating: .magenta, count: 4), "\(label) corners")

        // CoreGraphics can hide invalid pixels that the screen compositor adds as white, so
        // inspect the stored bytes of every image the renderer rewrote.
        if output.cgImage?.alphaInfo == .premultipliedLast {
          XCTAssertEqual(try invalidPremultipliedPixels(output), 0, "\(label) stored alpha")
        }

        var altered = 0
        var opaque = 0
        for (old, new) in zip(before.pixels, after.pixels) {
          if new.a == 255 { opaque += 1 }
          guard old != new else { continue }
          let wasNearWhite = old.a > 0 && min(old.r, old.g, old.b) >= 245
          if !wasNearWhite || new != RGBA(r: 0, g: 0, b: 0, a: 0) { altered += 1 }
        }
        XCTAssertEqual(altered, 0, "\(label) changed art pixels")
        XCTAssertGreaterThan(opaque, before.pixels.count / 20, "\(label) piece is missing")
      }
    }
  }
}
