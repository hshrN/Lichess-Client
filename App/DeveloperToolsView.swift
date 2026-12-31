import SwiftUI

/// F4. Only reachable after switching on developer tools in Settings.
struct DeveloperToolsView: View {
  var model: LichessClientModel

  var body: some View {
    SettingsPage(title: "Developer tools") {
      TactileNotice(kind: .warning, systemImage: "info.circle", message: "Internal testing screens.")
      VStack(spacing: 0) {
        NavigationLink {
          BotMatchTestView(model: model)
        } label: {
          SettingsRow(title: "Bot Match Test", subtitle: "Challenges a real bot when signed in")
        }
        .buttonStyle(.plain)
        NavigationLink {
          ChessRulesLabView()
        } label: {
          SettingsRow(title: "Rules Lab", subtitle: "Castling, checks, en passant and promotion")
        }
        .buttonStyle(.plain)
      }
    }
  }
}
