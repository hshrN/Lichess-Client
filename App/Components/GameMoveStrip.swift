import SwiftUI

/// One scrolling line of the moves played, newest in a sunk chip.
struct GameMoveStrip: View {
  var plies: [GameState.Ply]
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    ScrollView(.horizontal) {
      HStack(spacing: TactileTheme.Space.s2) {
        ForEach(plies) { ply in
          HStack(spacing: TactileTheme.Space.s1) {
            if let number = ply.number {
              Text(number).foregroundStyle(TactileTheme.Colors.ink3(scheme))
            }
            if ply.id == plies.count - 1 {
              Text(ply.text)
                .foregroundStyle(TactileTheme.Colors.ink(scheme))
                .padding(.horizontal, TactileTheme.Space.s3)
                .padding(.vertical, TactileTheme.Space.s1)
                .tactileWell(radius: 8)
            } else {
              Text(ply.text).foregroundStyle(TactileTheme.Colors.ink2(scheme))
            }
          }
        }
      }
      .tactileText(TactileTheme.TypeScale.labelSmall)
      .padding(.horizontal, TactileTheme.Space.pageMargin)
      .padding(.vertical, TactileTheme.Space.s1)
    }
    .scrollIndicators(.hidden)
    .defaultScrollAnchor(.trailing)
    .frame(minHeight: 34)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Moves")
    .accessibilityValue(
      plies.isEmpty ? "None yet" : plies.map { [$0.number, $0.text].compactMap(\.self).joined(separator: " ") }.joined(separator: ", "))
  }
}
