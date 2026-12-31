import SwiftUI

extension View {
  /// The sunk recipe: inner shade from the top, a thin edge and a lip of light below.
  /// Wells hold content and are never pressable themselves.
  func tactileWell(_ fill: TactilePair = TactileTheme.Colors.well, radius: CGFloat = TactileTheme.Radius.card) -> some View {
    modifier(TactileWellModifier(fill: fill, radius: radius))
  }
}

private struct TactileWellModifier: ViewModifier {
  let fill: TactilePair
  let radius: CGFloat
  @Environment(\.colorScheme) private var scheme

  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: radius)
    content.background {
      shape
        .fill(fill(scheme).shadow(.inner(color: TactileTheme.Colors.wellShade(scheme), radius: 3.5, y: 3)))
        .overlay { shape.strokeBorder(TactileTheme.Colors.wellEdge(scheme), lineWidth: 1) }
        .background { shape.fill(TactileTheme.Colors.wellLip(scheme)).offset(y: 1) }
    }
  }
}

/// A sunk notice that reports a problem, with an optional dismiss button.
struct TactileNotice: View {
  enum Kind { case warning, error }

  var kind: Kind
  var systemImage: String
  var message: String
  var dismiss: (() -> Void)?
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    let ink = (kind == .error ? TactileTheme.Colors.danger : TactileTheme.Colors.wellWarnInk)(scheme)

    HStack(spacing: TactileTheme.Space.s3) {
      HStack(spacing: TactileTheme.Space.s3) {
        Image(systemName: systemImage)
          .font(.title3)
          .accessibilityHidden(true)
        Text(message)
          .tactileText(TactileTheme.TypeScale.caption)
          .fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 0)
      }
      .accessibilityElement(children: .combine)

      if let dismiss {
        Button("Dismiss", systemImage: "xmark", action: dismiss)
          .labelStyle(.iconOnly)
          .frame(width: TactileTheme.Size.touchTargetMin, height: TactileTheme.Size.touchTargetMin)
          .contentShape(.rect)
      }
    }
    .foregroundStyle(ink)
    .padding(.leading, TactileTheme.Space.s4)
    .padding(.trailing, dismiss == nil ? TactileTheme.Space.s4 : TactileTheme.Space.s1)
    .padding(.vertical, dismiss == nil ? TactileTheme.Space.s3 : TactileTheme.Space.s1)
    .tactileWell(
      kind == .error ? TactileTheme.Colors.wellDanger : TactileTheme.Colors.wellWarn,
      radius: TactileTheme.Radius.key)
  }
}

struct TactileErrorNotice: View {
  var message: String

  var body: some View {
    TactileNotice(kind: .error, systemImage: "info.circle", message: message)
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
