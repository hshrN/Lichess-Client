import SwiftUI

/// F1 Settings, reached from Welcome, Home and the game's More sheet.
struct ConnectionSettingsView: View {
  @Bindable var model: LichessClientModel

  @AppStorage("appearanceMode") private var appearanceModeRaw = AppearanceMode.system.rawValue
  @AppStorage(AppPreferences.pieceThemeKey) private var pieceThemeRawValue = AppPreferences.defaultPieceTheme.rawValue
  @AppStorage(AppPreferences.boardStyleKey) private var boardStyleRawValue = AppPreferences.defaultBoardStyle.rawValue
  @AppStorage(AppPreferences.soundEnabledKey) private var soundEnabled = AppPreferences.soundEnabled
  @AppStorage(AppPreferences.autoPromoteToQueenKey) private var autoPromoteToQueen = AppPreferences.autoPromoteToQueen
  @AppStorage("devToolsEnabled") private var devToolsEnabled = false

  @State private var confirmsSignOut = false

  @Environment(\.colorScheme) private var scheme
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    SettingsPage(title: "Settings") {
      account
      if let authError = model.authError {
        TactileErrorNotice(message: authError)
      }

      SettingsLabel(text: "Board")
      BoardStylePicker(rawValue: $boardStyleRawValue)
      NavigationLink {
        BoardAppearanceView()
      } label: {
        SettingsRow(
          title: "Pieces and board",
          value: (PieceTheme(rawValue: pieceThemeRawValue) ?? AppPreferences.defaultPieceTheme).title)
      }
      .buttonStyle(.plain)

      SettingsLabel(text: "Play")
      VStack(spacing: 0) {
        SettingsToggle(title: "Sounds", isOn: $soundEnabled)
        SettingsToggle(title: "Always promote to queen", isOn: $autoPromoteToQueen)
        appearance
      }

      SettingsLabel(text: "More")
      VStack(spacing: 0) {
        NavigationLink {
          AboutView()
        } label: {
          SettingsRow(title: "About and licences")
        }
        .buttonStyle(.plain)

        if model.isConfigured {
          Button {
            model.refreshMockStream()
          } label: {
            SettingsRow(title: "Check connection", subtitle: "Reconnects to Lichess", showsChevron: false)
          }
          .buttonStyle(.plain)
        }

        SettingsToggle(title: "Developer tools (internal testing)", isOn: $devToolsEnabled)
        if devToolsEnabled {
          NavigationLink {
            DeveloperToolsView(model: model)
          } label: {
            SettingsRow(title: "Developer tools")
          }
          .buttonStyle(.plain)
        }
      }
    }
    .alert("Sign out?", isPresented: $confirmsSignOut) {
      Button("Sign out", role: .destructive) {
        Task { await model.signOut() }
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text(model.isInGame
        ? "This removes Lichess access from this device. Your running game stays open on Lichess."
        : "This removes Lichess access from this device.")
    }
  }

  private var account: some View {
    VStack(alignment: .leading, spacing: TactileTheme.Space.s3) {
      HStack(spacing: TactileTheme.Space.s3) {
        HomeAvatar(name: model.isConfigured ? model.accountLabel : "?")
        VStack(alignment: .leading, spacing: 2) {
          Text(model.accountLabel)
            .tactileText(TactileTheme.TypeScale.headline)
          Text(model.isConfigured ? "Signed in with Lichess" : "Sign in to play and challenge.")
            .tactileText(TactileTheme.TypeScale.caption)
            .foregroundStyle(TactileTheme.Colors.ink2(scheme))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        if model.isConfigured && !typeSize.isAccessibilitySize {
          signOutKey
        }
      }
      if model.isConfigured {
        if typeSize.isAccessibilitySize { signOutKey }
      } else {
        Button(model.isAuthenticating ? "Signing in…" : "Sign in with Lichess") {
          Task { await model.signIn() }
        }
        .buttonStyle(TactileKeyStyle(variant: .primary))
        .disabled(model.isAuthenticating)
      }
    }
    .padding(TactileTheme.Space.s4)
    .tactileWell()
  }

  private var signOutKey: some View {
    Button("Sign out") { confirmsSignOut = true }
      .buttonStyle(TactileKeyStyle(size: .small))
  }

  private var appearance: some View {
    let layout = typeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: TactileTheme.Space.s2))
      : AnyLayout(HStackLayout(spacing: TactileTheme.Space.s3))

    return layout {
      Text("Appearance")
        .tactileText(TactileTheme.TypeScale.body)
        .frame(maxWidth: .infinity, alignment: .leading)
      TactileSegmented(
        options: AppearanceMode.allCases,
        selection: Binding(
          get: { AppearanceMode(rawValue: appearanceModeRaw) ?? .system },
          set: { appearanceModeRaw = $0.rawValue }),
        optionName: { "\($0.title) appearance" }
      ) { mode in
        Text(mode == .system ? "Auto" : mode.title)
          .tactileText(TactileTheme.TypeScale.labelSmall)
          .fixedSize()
      }
    }
    .padding(.vertical, TactileTheme.Space.s2)
    .frame(minHeight: 52)
  }
}
