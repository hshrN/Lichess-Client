import SwiftUI

/// Actions that need a second, explicit tap.
enum GameConfirmation: String, Identifiable, CaseIterable {
  case resign, draw, abort, berserk, leave

  var id: String { rawValue }

  func title(opponent: String) -> String {
    switch self {
    case .resign: "Resign this game?"
    case .draw: "Offer a draw?"
    case .abort: "Abort this game?"
    case .berserk: "Go berserk?"
    case .leave: "Leave the board?"
    }
  }

  func message(opponent: String) -> String {
    switch self {
    case .resign: "\(opponent) wins the game."
    case .draw: "If \(opponent) has already offered a draw, this accepts it and ends the game."
    case .abort: "The game ends without a result."
    case .berserk: "Your clock time is halved. This only applies to arena games."
    case .leave: "The game and your clock keep running on Lichess."
    }
  }

  var confirmTitle: String {
    switch self {
    case .resign: "Resign"
    case .draw: "Offer draw"
    case .abort: "Abort game"
    case .berserk: "Berserk"
    case .leave: "Leave"
    }
  }

  var isDestructive: Bool { self == .resign || self == .abort }
}

struct GameConfirmSheet: View {
  var confirmation: GameConfirmation
  var opponent: String
  var cancel: () -> Void
  var confirm: () -> Void

  @Environment(\.colorScheme) private var scheme

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: TactileTheme.Space.s3) {
        Text(confirmation.title(opponent: opponent))
          .tactileText(TactileTheme.TypeScale.title)
          .foregroundStyle(TactileTheme.Colors.ink(scheme))
          .accessibilityAddTraits(.isHeader)
        Text(confirmation.message(opponent: opponent))
          .tactileText(TactileTheme.TypeScale.body)
          .foregroundStyle(TactileTheme.Colors.ink2(scheme))
          .fixedSize(horizontal: false, vertical: true)
        ViewThatFits(in: .horizontal) {
          HStack(spacing: TactileTheme.Space.s3) { keys }
          VStack(spacing: TactileTheme.Space.s3) { keys }
        }
        .padding(.top, TactileTheme.Space.s2)
      }
      .padding(TactileTheme.Space.pageMargin)
      .padding(.top, TactileTheme.Space.s3)
    }
    .scrollBounceBehavior(.basedOnSize)
    .presentationBackground(TactileTheme.Colors.sheet(scheme))
  }

  @ViewBuilder private var keys: some View {
    Button(confirmation == .leave ? "Stay" : "Keep playing", action: cancel)
      .buttonStyle(TactileKeyStyle())
    Button(confirmation.confirmTitle, action: confirm)
      .buttonStyle(TactileKeyStyle(variant: confirmation.isDestructive ? .danger : .primary))
  }
}

struct GameMoreSheet: View {
  var model: LichessClientModel
  var askToConfirm: (GameConfirmation) -> Void
  var openSettings: () -> Void
  var close: () -> Void

  @Environment(\.colorScheme) private var scheme
  @AppStorage(AppPreferences.soundEnabledKey) private var soundEnabled = AppPreferences.soundEnabled

  private var isLive: Bool { model.activeGame.status == "started" }
  private var isBusy: Bool { model.isSubmittingGameAction }

  var body: some View {
    NavigationStack {
      List {
        if isLive {
          Section {
            Button("Ask for a takeback", systemImage: "arrow.uturn.backward") {
              model.requestTakeback()
              close()
            }
            .gameRow(enabled: !isBusy)
            Button("Abort game", systemImage: "xmark") { askToConfirm(.abort) }
              .gameRow(enabled: !isBusy && model.activeGame.moves.count < 2)
            Button("Claim victory", systemImage: "crown") {
              model.claimVictory()
              close()
            }
            .gameRow(enabled: !isBusy && model.canClaimVictory)
            Button("Claim draw", systemImage: "equal.square") {
              model.claimDraw()
              close()
            }
            .gameRow(enabled: !isBusy && model.canClaimDraw)
            Button("Berserk", systemImage: "bolt") { askToConfirm(.berserk) }
              .gameRow(enabled: !isBusy)
          } footer: {
            Text("Abort works only before both sides have moved. Claims open when your opponent leaves.")
          }
        }
        Section {
          Button("Flip board", systemImage: "arrow.up.arrow.down") {
            model.flipBoard()
            close()
          }
          Toggle("Sounds", systemImage: "speaker.wave.2", isOn: $soundEnabled)
          Button("Refresh connection", systemImage: "arrow.clockwise") {
            model.refreshMockStream()
            close()
          }
          Button("Settings", systemImage: "gearshape", action: openSettings)
        }
      }
      .navigationTitle("More")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) { Button("Done", action: close) }
      }
    }
    .tint(TactileTheme.Colors.accent(scheme))
  }
}

struct GameChatSheet: View {
  @Bindable var model: LichessClientModel
  var close: () -> Void

  @Environment(\.colorScheme) private var scheme

  var body: some View {
    NavigationStack {
      List {
        // The model keeps the newest line first.
        ForEach(model.activeGame.chat.reversed()) { line in
          VStack(alignment: .leading, spacing: 2) {
            Text(line.user)
              .font(.caption.weight(.semibold))
              .foregroundStyle(.secondary)
            Text(line.text)
          }
          .accessibilityElement(children: .combine)
        }
      }
      .defaultScrollAnchor(.bottom)
      .overlay {
        if model.activeGame.chat.isEmpty {
          ContentUnavailableView("No messages", systemImage: "bubble.left")
        }
      }
      .safeAreaInset(edge: .bottom) {
        HStack(spacing: 8) {
          TextField("Message", text: $model.draftMessage)
            .textFieldStyle(.roundedBorder)
            .frame(minHeight: TactileTheme.Size.touchTargetMin)
          Button("Send chat", systemImage: "paperplane.fill") { model.sendChat() }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderedProminent)
            .frame(minWidth: TactileTheme.Size.touchTargetMin, minHeight: TactileTheme.Size.touchTargetMin)
            .disabled(model.isSendingChat)
        }
        .padding()
        .background(.bar)
      }
      .navigationTitle("Chat with \(model.activeGame.opponent)")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) { Button("Done", action: close) }
      }
    }
    .tint(TactileTheme.Colors.accent(scheme))
  }
}

private extension View {
  /// List rows with icons don't look disabled on their own.
  func gameRow(enabled: Bool) -> some View {
    disabled(!enabled).opacity(enabled ? 1 : 0.4)
  }
}
