import SwiftUI

/// A1 Welcome, with the A2 (signing in) and A4 (sign-in didn't finish) states.
struct WelcomeView: View {
  var model: LichessClientModel
  var showSettings: () -> Void

  static let signUpURL = URL(string: "https://lichess.org/signup")!

  @Environment(\.colorScheme) private var scheme
  @Environment(\.openURL) private var openURL
  @State private var previewGame = ChessPreviewGameModel()

  var body: some View {
    GeometryReader { proxy in
      let boardWidth = max(160, min(proxy.size.width - 128, proxy.size.height * 0.36, 360))

      ScrollView {
        VStack(spacing: 0) {
          // Equal spacers share the free height, giving the handoff's 0.9 : 1 split around the board.
          ForEach(0..<9, id: \.self) { _ in Spacer(minLength: 0) }

          ChessBoardView(state: previewGame.chessBoardState, onSelectSquare: { _ in })
            .frame(width: boardWidth)
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Chess board")
            .accessibilityAddTraits(.isImage)
            .padding(.top, TactileTheme.Space.s2)

          ForEach(0..<10, id: \.self) { _ in Spacer(minLength: 0) }

          introduction
            .padding(.top, TactileTheme.Space.s2)
        }
        .frame(maxWidth: 440)
        .frame(maxWidth: .infinity, minHeight: proxy.size.height)
      }
      .scrollBounceBehavior(.basedOnSize)
    }
    .background(TactileTheme.Colors.bg(scheme).ignoresSafeArea())
    .overlay(alignment: .topTrailing) {
      Button("Account and settings", systemImage: "ellipsis", action: showSettings)
        .labelStyle(.iconOnly)
        .font(.title3)
        // Capped so the glyph never grows into the board at accessibility sizes.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .foregroundStyle(TactileTheme.Colors.ink2(scheme))
        .frame(width: TactileTheme.Size.touchTargetMin, height: TactileTheme.Size.touchTargetMin)
        .contentShape(.rect)
        .padding(.trailing, TactileTheme.Space.s3)
    }
  }

  private var introduction: some View {
    VStack(alignment: .leading, spacing: TactileTheme.Space.s3) {
      avatarMarks

      Text("Rapid chess\nwith your friends")
        .tactileText(TactileTheme.TypeScale.result)
        .foregroundStyle(TactileTheme.Colors.ink(scheme))
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.isHeader)

      Text("Play 10, 15 and 25 minute games on Lichess, against friends or anyone. Free, no ads.")
        .tactileText(TactileTheme.TypeScale.body)
        .foregroundStyle(TactileTheme.Colors.ink2(scheme))
        .fixedSize(horizontal: false, vertical: true)
        .padding(.bottom, 10)

      if model.authError != nil, !model.isAuthenticating {
        TactileErrorNotice(message: "Sign-in didn’t finish. Nothing was changed. Try again.")
          .padding(.bottom, TactileTheme.Space.s3)
      }

      signInKey

      Button("Create a free Lichess account") {
        openURL(Self.signUpURL)
      }
      .buttonStyle(TactileKeyStyle())
      .disabled(model.isAuthenticating)
      .accessibilityHint("Opens lichess.org in your browser")

      Text("You sign in on lichess.org. This app never sees your password.")
        .tactileText(TactileTheme.TypeScale.caption)
        .foregroundStyle(TactileTheme.Colors.ink2(scheme))
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.top, 2)
        .padding(.bottom, TactileTheme.Space.s3)
    }
    .padding(.horizontal, TactileTheme.Space.pageMargin)
  }

  private var signInKey: some View {
    Button {
      Task { await model.signIn() }
    } label: {
      if model.isAuthenticating {
        HStack(spacing: TactileTheme.Space.s3) {
          ProgressView()
            .tint(TactileTheme.Colors.inkOnAccent(scheme))
          Text("Waiting for lichess.org")
        }
      } else {
        Text("Sign in with Lichess")
      }
    }
    .buttonStyle(TactileKeyStyle(variant: .primary, isHeld: model.isAuthenticating))
    .allowsHitTesting(!model.isAuthenticating)
  }

  /// Decoration only; these are not real friends.
  private var avatarMarks: some View {
    HStack(spacing: -TactileTheme.Space.s2) {
      avatar("M", background: scheme == .dark ? 0x3A2616 : 0xF6E3D3, ink: scheme == .dark ? 0xF2BE91 : 0x8B4A1C)
      avatar("Z", background: scheme == .dark ? 0x15301E : 0xDDF0E1, ink: scheme == .dark ? 0x8FD9A3 : 0x2B7A3E)
      avatar("D", background: scheme == .dark ? 0x17284A : 0xDCE6F8, ink: scheme == .dark ? 0x9DB6F5 : 0x2F5FB0)
    }
    .accessibilityHidden(true)
  }

  private func avatar(_ letter: String, background: UInt32, ink: UInt32) -> some View {
    Text(letter)
      .font(TactileFonts.isAvailable
        ? .custom(TactileTheme.TypeScale.postScriptName, fixedSize: 14.3).weight(.semibold)
        : .system(size: 14.3, weight: .semibold))
      .foregroundStyle(TactileSRGB(ink).color)
      .frame(width: 34, height: 34)
      .background(TactileSRGB(background).color, in: .circle)
  }
}

#Preview("Welcome, light") {
  WelcomeView(model: LichessClientModel(restoreSession: false), showSettings: {})
    .preferredColorScheme(.light)
}
#Preview("Welcome, dark") {
  WelcomeView(model: LichessClientModel(restoreSession: false), showSettings: {})
    .preferredColorScheme(.dark)
}
