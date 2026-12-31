import SwiftUI

/// The single sunk card under Friends: avatar, two lines and, when real, one action.
struct HomeSlotCard<Leading: View, Trailing: View>: View {
  var title: String
  var detail: String
  var isTinted = false
  @ViewBuilder var leading: () -> Leading
  @ViewBuilder var trailing: () -> Trailing

  @Environment(\.colorScheme) private var scheme
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    // At accessibility sizes the actions move below the text.
    let layout = typeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: TactileTheme.Space.s3))
      : AnyLayout(HStackLayout(spacing: TactileTheme.Space.s3))

    layout {
      HStack(spacing: TactileTheme.Space.s3) {
        leading()
        VStack(alignment: .leading, spacing: TactileTheme.Space.s1) {
          Text(title)
            .tactileText(.init(size: 17, line: 1.3, weight: .medium, tracking: -0.01, relativeTo: .headline))
            .foregroundStyle(TactileTheme.Colors.ink(scheme))
          Text(detail)
            .tactileText(TactileTheme.TypeScale.caption)
            .foregroundStyle((isTinted ? TactileTheme.Colors.wellAccentInk : TactileTheme.Colors.ink2)(scheme))
        }
        .fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 0)
      }
      .accessibilityElement(children: .combine)

      HStack(spacing: TactileTheme.Space.s1) {
        trailing()
      }
    }
    .padding(.leading, 14)
    .padding(.trailing, TactileTheme.Space.s3)
    .padding(.vertical, TactileTheme.Space.s3)
    .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
    .tactileWell(isTinted ? TactileTheme.Colors.wellAccent : TactileTheme.Colors.well)
  }
}
