import SwiftUI

/// White, random or black, drawn as three discs.
struct SeekColorControl: View {
  @Binding var color: SeekColor
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    TactileSegmented(
      options: [SeekColor.white, .random, .black], selection: $color,
      optionName: { $0 == .random ? "Random colour" : "Play \($0.rawValue)" }
    ) { disc($0) }
  }

  private func disc(_ color: SeekColor) -> some View {
    let black = TactileSRGB(0x16161A).color
    return ZStack {
      Circle().fill(color == .black ? black : .white)
      if color == .random {
        // The right half: a trim starts at three o’clock and runs clockwise.
        Circle().trim(from: 0, to: 0.5).fill(black).rotationEffect(.degrees(-90))
      }
      Circle().strokeBorder(
        scheme == .dark ? Color.white.opacity(0.32) : black.opacity(0.28), lineWidth: 1)
    }
    .frame(width: 18, height: 18)
  }
}
