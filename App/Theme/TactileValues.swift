import SwiftUI

/// Components resolve role pairs with their own environment's color scheme.
struct TactileSRGB {
    let rgb: UInt32
    let opacity: Double

    init(_ rgb: UInt32, opacity: Double = 1) {
        self.rgb = rgb
        self.opacity = opacity
    }

    var color: Color {
        Color(.sRGB,
              red: Double((rgb >> 16) & 255) / 255,
              green: Double((rgb >> 8) & 255) / 255,
              blue: Double(rgb & 255) / 255,
              opacity: opacity)
    }
}

struct TactilePair {
    let light: TactileSRGB
    let dark: TactileSRGB

    func callAsFunction(_ scheme: ColorScheme) -> Color {
        (scheme == .dark ? dark : light).color
    }
}

/// Layers are front-to-back, as in the handoff. Keep an inset distinct from
/// an outer shadow, and a solid extrusion distinct from a diffuse shadow.
struct TactileLayer {
    enum Kind { case inset, outer, slab }
    let kind: Kind
    let x: CGFloat
    let y: CGFloat
    let blur: CGFloat
    let spread: CGFloat
    let color: Color

    init(_ kind: Kind, x: CGFloat = 0, y: CGFloat = 0, blur: CGFloat = 0,
         spread: CGFloat = 0, color: Color) {
        self.kind = kind
        self.x = x
        self.y = y
        self.blur = blur
        self.spread = spread
        self.color = color
    }
}

struct TactileTiming {
    enum Curve { case bezier(Double, Double, Double, Double), easeOut, linear }
    let milliseconds: Int
    let curve: Curve

    var animation: Animation {
        let seconds = Double(milliseconds) / 1000
        switch curve {
        case let .bezier(x1, y1, x2, y2):
            return .timingCurve(x1, y1, x2, y2, duration: seconds)
        case .easeOut:
            return .easeOut(duration: seconds)
        case .linear:
            return .linear(duration: seconds)
        }
    }
}

struct TactileType {
    let size: CGFloat
    let line: CGFloat         // line-box height in em
    let weight: Font.Weight
    let tracking: CGFloat     // letter spacing in em
    let relativeTo: Font.TextStyle

    func lineHeight(at pointSize: CGFloat) -> CGFloat { line * pointSize }
}

private struct TactileTextStyle: ViewModifier {
    @ScaledMetric private var pointSize: CGFloat
    let token: TactileType
    let geistAvailable: Bool
    let tabular: Bool

    init(_ token: TactileType, geistAvailable: Bool, tabular: Bool) {
        self.token = token
        self.geistAvailable = geistAvailable
        self.tabular = tabular
        _pointSize = ScaledMetric(wrappedValue: token.size, relativeTo: token.relativeTo)
    }

    func body(content: Content) -> some View {
        // pointSize has already been scaled for this text role: don't scale twice.
        let font = geistAvailable
            ? Font.custom(TactileTheme.TypeScale.postScriptName, fixedSize: pointSize).weight(token.weight)
            : Font.system(size: pointSize, weight: token.weight)
        return content
            .font(tabular ? font.monospacedDigit() : font)
            .tracking(pointSize * token.tracking)
    }
}

extension View {
    /// Opt into Geist only after the host has registered the variable font.
    func tactileType(_ token: TactileType, geistAvailable: Bool = false,
                     tabular: Bool = false) -> some View {
        modifier(TactileTextStyle(token, geistAvailable: geistAvailable, tabular: tabular))
    }
}
