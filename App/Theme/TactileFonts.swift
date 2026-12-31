import CoreText
import SwiftUI
import UIKit

/// Registers the bundled Geist variable font the first time it is needed.
enum TactileFonts {
  static let isAvailable: Bool = {
    if let url = Bundle.main.url(forResource: "Geist-Variable", withExtension: "ttf") {
      CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }
    return UIFont(name: TactileTheme.TypeScale.postScriptName, size: 16) != nil
  }()
}

private struct TactileTextModifier: ViewModifier {
  @ScaledMetric private var lineHeight: CGFloat
  private let token: TactileType

  init(_ token: TactileType) {
    self.token = token
    _lineHeight = ScaledMetric(wrappedValue: token.lineHeight(at: token.size), relativeTo: token.relativeTo)
  }

  func body(content: Content) -> some View {
    content
      .tactileType(token, geistAvailable: TactileFonts.isAvailable)
      .lineHeight(.exact(points: lineHeight))
      // A line box at or below the font size would otherwise cut descenders off.
      .textRenderer(DescenderSafeTextRenderer(overflow: lineHeight * 0.3))
  }
}

private struct DescenderSafeTextRenderer: TextRenderer {
  let overflow: CGFloat

  var displayPadding: EdgeInsets {
    EdgeInsets(top: overflow, leading: 0, bottom: overflow, trailing: 0)
  }

  func draw(layout: Text.Layout, in context: inout GraphicsContext) {
    for line in layout {
      context.draw(line)
    }
  }
}

extension View {
  /// Geist (or the system fallback) with the handoff's size, weight, tracking and line box.
  func tactileText(_ token: TactileType) -> some View {
    modifier(TactileTextModifier(token))
  }
}
