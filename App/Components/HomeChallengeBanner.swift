import SwiftUI

/// A newly arrived challenge. It hides itself; the Home slot keeps the challenge.
struct HomeChallengeBanner: View {
  var title: String
  var detail: String
  var initial: String
  var isBusy: Bool
  var decline: () -> Void
  var accept: () -> Void

  @Environment(\.colorScheme) private var scheme
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    let layout = typeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: TactileTheme.Space.s3))
      : AnyLayout(HStackLayout(spacing: TactileTheme.Space.s3))
    let shape = RoundedRectangle(cornerRadius: TactileTheme.Radius.sheet - 4)

    layout {
      HStack(spacing: TactileTheme.Space.s3) {
        HomeAvatar(name: initial, size: TactileTheme.Size.Avatar.row)
        VStack(alignment: .leading, spacing: 2) {
          Text(title)
            .tactileText(.init(size: 17, line: 1.3, weight: .medium, tracking: -0.01, relativeTo: .headline))
            .foregroundStyle(TactileTheme.Colors.ink(scheme))
          Text(detail)
            .tactileText(TactileTheme.TypeScale.caption)
            .foregroundStyle(TactileTheme.Colors.ink2(scheme))
        }
        .fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 0)
      }
      .accessibilityElement(children: .combine)

      HStack(spacing: TactileTheme.Space.s2) {
        Button("No", action: decline)
          .buttonStyle(TactileKeyStyle(size: .small))
          .accessibilityLabel("Decline challenge")
        Button("Play", action: accept)
          .buttonStyle(TactileKeyStyle(variant: .primary, size: .small))
          .accessibilityLabel("Accept challenge")
      }
      .disabled(isBusy)
    }
    .padding(TactileTheme.Space.s3)
    .background {
      shape.fill(TactileTheme.Colors.card(scheme))
        .overlay { shape.strokeBorder(TactileTheme.Colors.keyRing(scheme), lineWidth: 1) }
        .shadow(color: TactileTheme.Colors.boardShadow(scheme), radius: 14, y: 8)
    }
    .frame(maxWidth: 440)
    .padding(.horizontal, TactileTheme.Space.s3)
    .padding(.top, 6)
  }
}
