import SwiftUI

/// F3 About. Everything here is readable without a connection.
struct AboutView: View {
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    SettingsPage(title: "About") {
      Text("A small Rapid client for Lichess. It talks to lichess.org and keeps your sign-in in this device’s Keychain.")
        .tactileText(TactileTheme.TypeScale.body)
      caption("Not made by or affiliated with Lichess. \(Self.version)")

      SettingsLabel(text: "Fair play")
      caption("No engine analysis, evaluations, hints or opening help. The board only checks which of your own moves are legal.")

      SettingsLabel(text: "Lichess permissions")
      caption("Sign-in asks to play games on the board, read, send and answer challenges, and read and change who you follow. It does not ask for your password here.")

      SettingsLabel(text: "Credits and licences")
      VStack(spacing: 0) {
        ForEach(Licences.all) { licence in
          NavigationLink {
            LicenceView(licence: licence)
          } label: {
            SettingsRow(title: licence.title, subtitle: licence.credit)
          }
          .buttonStyle(.plain)
        }
      }

      SettingsLabel(text: "Privacy")
      caption("No tracking and no ads. The app has no account of its own.")
    }
  }

  static var version: String {
    let info = Bundle.main.infoDictionary
    let version = info?["CFBundleShortVersionString"] as? String ?? "?"
    let build = info?["CFBundleVersion"] as? String ?? "?"
    return "Version \(version) (\(build))"
  }

  private func caption(_ text: String) -> some View {
    Text(text)
      .tactileText(TactileTheme.TypeScale.caption)
      .foregroundStyle(TactileTheme.Colors.ink2(scheme))
      .fixedSize(horizontal: false, vertical: true)
  }
}

struct LicenceView: View {
  var licence: Licences.Entry

  var body: some View {
    SettingsPage(title: licence.title) {
      Text(licence.credit)
        .tactileText(TactileTheme.TypeScale.body)
      Text(licence.text)
        .font(.footnote)
        .textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}
