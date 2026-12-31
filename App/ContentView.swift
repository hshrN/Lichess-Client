import SwiftUI

struct ContentView: View {
  @AppStorage("appearanceMode") private var appearanceModeRaw = AppearanceMode.system.rawValue
  @State private var model = LichessClientModel()
  @State private var showingSettings = false
  @State private var showingOpenInvite = false

  var body: some View {
    NavigationStack {
      Group {
        if model.isInGame {
          LiveBoardView(model: model)
        } else if !model.isConfigured {
          WelcomeView(model: model) {
            showingSettings = true
          }
        } else {
          ScrollView {
            VStack(spacing: 18) {
              RapidHomeView(model: model) {
                showingSettings = true
              }
              if model.isConfigured {
                Button(model.openInvite == nil ? "Create an invite link" : "Manage invite link") {
                  showingOpenInvite = true
                }
                .buttonStyle(.bordered)
              }
            }
            .frame(maxWidth: .infinity)
            .padding()
          }
          .background(Color(.systemGroupedBackground))
        }
      }
      .navigationTitle("Rapid")
      .toolbar(model.isConfigured || model.isInGame ? .automatic : .hidden, for: .navigationBar)
      .toolbar {
        if model.isInGame {
          ToolbarItem(placement: .topBarLeading) {
            Button("Home", systemImage: "chevron.left") {
              model.returnHome()
            }
          }
        }

        ToolbarItemGroup(placement: .topBarTrailing) {
          Button("Refresh", systemImage: "arrow.clockwise") {
            model.refreshMockStream()
          }
          .labelStyle(.iconOnly)
          .accessibilityLabel("Refresh stream")

          Button("Settings", systemImage: "ellipsis.circle") {
            showingSettings = true
          }
          .labelStyle(.iconOnly)
          .accessibilityLabel("Settings")
        }
      }
      .sheet(isPresented: $showingOpenInvite) {
        OpenChallengeInviteView(model: model)
      }
      .sheet(isPresented: $showingSettings) {
        NavigationStack {
          ScrollView {
            ConnectionSettingsView(model: model)
              .padding()
          }
          .background(Color(.systemGroupedBackground))
            .navigationTitle("Lichess Account")
            .toolbar {
              ToolbarItem(placement: .topBarTrailing) {
                Button("Done") {
                  showingSettings = false
                }
              }
            }
        }
      }
      .onChange(of: model.isInGame) {
        if model.isInGame {
          showingSettings = false
          showingOpenInvite = false
        }
      }
      .preferredColorScheme(preferredColorScheme)
    }
  }

  private var preferredColorScheme: ColorScheme? {
    switch AppearanceMode(rawValue: appearanceModeRaw) ?? .system {
    case .system: nil
    case .light: .light
    case .dark: .dark
    }
  }
}
