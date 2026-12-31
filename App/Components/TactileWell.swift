import SwiftUI

/// A sunk notice that reports a problem. Wells hold content and are never pressable themselves.
struct TactileErrorNotice: View {
  var message: String
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: TactileTheme.Radius.key)

    HStack(spacing: TactileTheme.Space.s3) {
      Image(systemName: "info.circle")
        .font(.title3)
        .accessibilityHidden(true)
      Text(message)
        .tactileText(TactileTheme.TypeScale.caption)
        .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
    }
    .foregroundStyle(TactileTheme.Colors.danger(scheme))
    .padding(.horizontal, TactileTheme.Space.s4)
    .padding(.vertical, TactileTheme.Space.s3)
    .background {
      shape
        .fill(
          TactileTheme.Colors.wellDanger(scheme)
            .shadow(.inner(color: TactileTheme.Colors.wellShade(scheme), radius: 3.5, y: 3)))
        .overlay { shape.strokeBorder(TactileTheme.Colors.wellEdge(scheme), lineWidth: 1) }
        .background { shape.fill(TactileTheme.Colors.wellLip(scheme)).offset(y: 1) }
    }
    .accessibilityElement(children: .combine)
  }
}

#Preview("Well, light") {
  TactileErrorNotice(message: "Sign-in didn’t finish. Nothing was changed. Try again.")
    .padding(20).preferredColorScheme(.light)
}
#Preview("Well, dark") {
  TactileErrorNotice(message: "Sign-in didn’t finish. Nothing was changed. Try again.")
    .padding(20).preferredColorScheme(.dark)
}
