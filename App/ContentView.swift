import SwiftUI

struct ContentView: View {
  @AppStorage("appearanceMode") private var appearanceModeRaw = AppearanceMode.system.rawValue
  @State private var model: LichessClientModel
  @State private var showingSettings = false
  @State private var showingOpenInvite = false
  @State private var showingFriends = false
  @State private var inviteAfterFriends = false
  @State private var challengedFriend: LichessFollowedPlayer?

  /// Tests pass a model holding local sample data; the app uses the default.
  init(model: LichessClientModel? = nil) {
    _model = State(initialValue: model ?? LichessClientModel())
  }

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
          RapidHomeView(model: model) {
            showingSettings = true
          } showInvite: {
            showingOpenInvite = true
          } showFriends: {
            showingFriends = true
          } challengeFriend: {
            challengedFriend = $0
          }
        }
      }
      .navigationTitle("Rapid")
      // Welcome and Home carry their own headers.
      .toolbar(model.isInGame ? .automatic : .hidden, for: .navigationBar)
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
      .sheet(isPresented: $showingFriends, onDismiss: {
        // The invite sheet opens once this one has closed.
        if inviteAfterFriends {
          inviteAfterFriends = false
          showingOpenInvite = true
        }
      }) {
        FriendsView(model: model) {
          inviteAfterFriends = true
          showingFriends = false
        }
      }
      .sheet(item: $challengedFriend) { player in
        FriendChallengeSheet(model: model, player: player)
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
          showingFriends = false
          inviteAfterFriends = false
          challengedFriend = nil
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
