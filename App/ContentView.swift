import SwiftUI

struct ContentView: View {
  @AppStorage("appearanceMode") private var appearanceModeRaw = AppearanceMode.system.rawValue
  @State private var model = LichessClientModel()
  @State private var showingSettings = false
  @State private var showingStudy = false
  @State private var studySession = OfflineStudySession()

  var body: some View {
    NavigationStack {
      Group {
        if model.isInGame {
          LiveBoardView(model: model)
        } else {
          ScrollView {
            VStack(spacing: 18) {
              RapidHomeView(model: model) {
                showingSettings = true
              }
            }
            .frame(maxWidth: .infinity)
            .padding()
          }
          .background(Color(.systemGroupedBackground))
        }
      }
      .navigationTitle("Rapid")
      .toolbar {
        if model.isInGame {
          ToolbarItem(placement: .topBarLeading) {
            Button("Home", systemImage: "chevron.left") {
              model.returnHome()
            }
          }
        }

        ToolbarItemGroup(placement: .topBarTrailing) {
          if canOpenStudy {
            Button("Offline Study", systemImage: "book") {
              guard canOpenStudy else { return }
              showingStudy = true
            }
            .labelStyle(.iconOnly)
          }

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
      .sheet(isPresented: $showingStudy, onDismiss: { studySession.cancelPromotion() }) {
        if canOpenStudy {
          NavigationStack {
            OfflineStudyView(session: $studySession)
          }
        }
      }
      .onChange(of: canOpenStudy) {
        if !canOpenStudy {
          showingStudy = false
        }
      }
      .onChange(of: model.isInGame) {
        if model.isInGame {
          showingSettings = false
        }
      }
      .preferredColorScheme(preferredColorScheme)
    }
  }

  private var canOpenStudy: Bool {
    !model.isConfigured && !model.isInGame
  }

  private var preferredColorScheme: ColorScheme? {
    switch AppearanceMode(rawValue: appearanceModeRaw) ?? .system {
    case .system: nil
    case .light: .light
    case .dark: .dark
    }
  }
}
