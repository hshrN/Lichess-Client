import SwiftUI

/// Initial-letter colours from the handoff. A name always gets the same pair.
struct HomeAvatarColors {
  var face: Color
  var ink: Color

  static func named(_ name: String, scheme: ColorScheme) -> HomeAvatarColors {
    let light: [(UInt32, UInt32)] = [
      (0xF6E3D3, 0x8B4A1C), (0xDDF0E1, 0x2B7A3E), (0xDCE6F8, 0x2F5FB0),
      (0xE9E5F5, 0x6D5BA8), (0xDDEFEF, 0x2C7474), (0xF4E1EA, 0x9A3B66),
    ]
    let dark: [(UInt32, UInt32)] = [
      (0x3A2616, 0xF2BE91), (0x15301E, 0x8FD9A3), (0x17284A, 0x9DB6F5),
      (0x211D38, 0xB6A9E0), (0x12302F, 0x8FD3D3), (0x361A28, 0xE9A6C3),
    ]
    let index = name.lowercased().unicodeScalars.reduce(0) { ($0 + Int($1.value)) % light.count }
    let pair = scheme == .dark ? dark[index] : light[index]
    return HomeAvatarColors(face: TactileSRGB(pair.0).color, ink: TactileSRGB(pair.1).color)
  }
}

struct HomeAvatar: View {
  var name: String
  var size: CGFloat = TactileTheme.Size.Avatar.player
  var colors: HomeAvatarColors?
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    let colors = colors ?? .named(name, scheme: scheme)
    Text(name.prefix(1).uppercased())
      .font(TactileFonts.isAvailable
        ? .custom(TactileTheme.TypeScale.postScriptName, fixedSize: size * 0.4).weight(.semibold)
        : .system(size: size * 0.4, weight: .semibold))
      .foregroundStyle(colors.ink)
      .frame(width: size, height: size)
      .background(colors.face, in: .circle)
      .accessibilityHidden(true)
  }
}
