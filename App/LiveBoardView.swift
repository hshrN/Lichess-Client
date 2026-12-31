import ChessKit
import SwiftUI

struct LiveBoardView: View {
  @Bindable var model: LichessClientModel
  var showSettings: () -> Void = {}

  private enum Sheet: Identifiable {
    case more
    case chat
    case confirm(GameConfirmation)

    var id: String {
      switch self {
      case .more: "more"
      case .chat: "chat"
      case .confirm(let confirmation): confirmation.id
      }
    }
  }

  @State private var sheet: Sheet?
  @State private var opensSettingsAfterSheet = false
  @State private var seenChatCount = 0

  @Environment(\.colorScheme) private var scheme
  @Environment(\.dynamicTypeSize) private var typeSize

  private var game: LichessGame { model.activeGame }
  private var isOver: Bool { GameState.isOver(game.status) }
  private var canClaim: Bool {
    model.opponentPresenceMessage != nil && (model.canClaimVictory || model.canClaimDraw)
  }
  private var isReconnecting: Bool { !isOver && GameState.isReconnecting(model.events) }
  private var myColor: Piece.Color { game.myColor.lowercased() == "white" ? .white : .black }

  var body: some View {
    GeometryReader { proxy in
      if proxy.size.width > proxy.size.height {
        HStack(spacing: TactileTheme.Space.s3) {
          board.frame(width: max(proxy.size.height - TactileTheme.Space.s3 * 2, 0))
          ScrollView {
            VStack(spacing: TactileTheme.Space.s2) {
              topBar
              moveStrip
              opponentRow
              playerRow
              bottomArea
            }
          }
        }
        .padding(.horizontal, TactileTheme.Space.s3)
        .padding(.vertical, TactileTheme.Space.s2)
      } else if typeSize.isAccessibilitySize {
        // Large text scrolls with the page so nothing squeezes the board.
        ScrollView { portrait }
      } else {
        // Everything stays on screen: the board gives up height when a card needs it.
        portrait
      }
    }
    .background(TactileTheme.Colors.bg(scheme).ignoresSafeArea())
    .sheet(item: $sheet, onDismiss: {
      if opensSettingsAfterSheet {
        opensSettingsAfterSheet = false
        showSettings()
      }
    }) { sheet in
      sheetContent(sheet)
    }
    .onChange(of: sheet?.id) { old, new in
      if old == "chat" || new == "chat" { seenChatCount = game.chat.count }
    }
    .onChange(of: game.id) {
      sheet = nil
      seenChatCount = 0
    }
    // A finished game has nothing left to confirm; an open chat stays.
    .onChange(of: isOver) { if isOver, sheet?.id != "chat" { sheet = nil } }
    .onChange(of: game.lastMove) { announceMove() }
  }

  private var portrait: some View {
    VStack(spacing: TactileTheme.Space.s2) {
      topBar
      moveStrip
      opponentRow.padding(.horizontal, TactileTheme.Space.pageMargin)
      board
        .padding(.horizontal, TactileTheme.Space.s2)
        .layoutPriority(1)
      playerRow.padding(.horizontal, TactileTheme.Space.pageMargin)
      if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
      bottomArea
    }
    .frame(maxWidth: 520)
    .frame(maxWidth: .infinity)
  }

  // MARK: Header

  private var title: String {
    if isOver { return "Game over" }
    if isReconnecting { return "Reconnecting" }
    if !model.hasLoadedGameState { return "Syncing board…" }
    if model.pendingPromotion != nil { return "Choose a piece" }
    if model.isAwaitingState { return "Checking with Lichess…" }
    if model.isSubmittingMove { return "Sending move…" }
    return game.isMyTurn ? "Your move" : "\(game.opponent) to move"
  }

  private var topBar: some View {
    HStack(spacing: 0) {
      Button("Home", systemImage: "chevron.left") {
        if isOver { model.returnHome() } else { sheet = .confirm(.leave) }
      }
      .labelStyle(.iconOnly)
      .font(.title3.weight(.medium))
      .frame(width: TactileTheme.Size.touchTargetMin, height: TactileTheme.Size.touchTargetMin)
      .contentShape(.rect)

      VStack(spacing: 2) {
        Text(title)
          .tactileText(TactileTheme.TypeScale.headline)
          .accessibilityAddTraits(.isHeader)
        Text(game.speed)
          .tactileText(TactileTheme.TypeScale.caption)
          .foregroundStyle(TactileTheme.Colors.ink2(scheme))
      }
      .multilineTextAlignment(.center)
      .frame(maxWidth: .infinity)

      Color.clear
        .frame(width: TactileTheme.Size.touchTargetMin, height: 1)
        .accessibilityHidden(true)
    }
    .foregroundStyle(TactileTheme.Colors.ink(scheme))
    .padding(.horizontal, TactileTheme.Space.s2)
  }

  private var moveStrip: some View {
    // Before the full state arrives the model only knows the latest move.
    GameMoveStrip(plies: model.hasLoadedGameState ? GameState.history(moves: game.moves, board: model.board) : [])
  }

  // MARK: Players and board

  private var opponentRow: some View {
    playerRow(
      name: game.opponent, isMe: false, color: myColor.opposite,
      isToMove: !game.isMyTurn, note: model.opponentPresenceMessage == nil ? nil : "Left the game")
  }

  private var playerRow: some View {
    playerRow(
      name: model.accountUsername.isEmpty ? "You" : model.accountUsername, isMe: true, color: myColor,
      isToMove: game.isMyTurn, note: nil)
  }

  private func playerRow(
    name: String, isMe: Bool, color: Piece.Color, isToMove: Bool, note: String?
  ) -> some View {
    GameClockTicker(model: model, color: color) {
      // Without a server snapshot (the local preview) the stored clock stays as it is.
      let reading = model.clockReading(for: color)
      let stored = color == .white ? game.whiteTime : game.blackTime
      let isRunning = reading?.isRunning == true && !isOver && !isReconnecting
      GamePlayerRow(
        name: name,
        isMe: isMe,
        colorName: color == .white ? "White" : "Black",
        note: note,
        seconds: model.hasLoadedGameState ? (reading.map(\.seconds) ?? GameState.seconds(in: stored)) : nil,
        speed: game.speed,
        // A running clock is the server's turn, which a move still being sent doesn't change.
        isToMove: (isRunning || isToMove && model.clockSnapshot?.running == nil) && !isOver
          && model.hasLoadedGameState,
        isStale: isOver || isReconnecting || reading?.isHeld == true,
        isRunning: isRunning)
    }
  }

  private var board: some View {
    ChessBoardView(
      state: model.chessBoardState,
      isInteractionEnabled: model.hasLoadedGameState && game.isMyTurn && game.status == "started"
        && !model.isSubmittingMove && !model.isAwaitingState && !isReconnecting,
      syncingMessage: model.hasLoadedGameState ? nil : "Syncing board…",
      isDimmed: !model.hasLoadedGameState || isReconnecting,
      promotion: model.pendingPromotionColor.flatMap { color in
        model.pendingPromotion.map {
          ChessBoardPromotion(
            square: $0.end, color: color, select: model.choosePromotion, cancel: model.cancelPromotion)
        }
      },
      onSelectSquare: model.selectBoardSquare
    )
  }

  // MARK: Actions, notices and result

  private var bottomArea: some View {
    VStack(spacing: TactileTheme.Space.s3) {
      if isReconnecting {
        TactileNotice(
          kind: .warning, systemImage: "wifi.exclamationmark",
          message: "Reconnecting. Your clock keeps running on Lichess.")
      }
      if model.isAwaitingState {
        TactileNotice(
          kind: .warning, systemImage: "questionmark.circle",
          message: "Outcome unknown. Waiting for Lichess to say what happened.")
      }
      OtherGameNotice(model: model)
      if let message = model.opponentPresenceMessage, !isOver {
        presenceCard(message)
      }
      if !isOver, !isReconnecting {
        ForEach(model.incomingOffers, id: \.self) { offerCard($0) }
        ForEach(model.outgoingOffers, id: \.self) { kind in
          Text(kind == .draw ? "You offered a draw." : "You asked for a takeback.")
            .tactileText(TactileTheme.TypeScale.caption)
            .foregroundStyle(TactileTheme.Colors.ink2(scheme))
        }
      }
      if isOver {
        resultView
      } else if !canClaim {
        keyRow {
          actionKey("Draw", "circle.lefthalf.filled") { sheet = .confirm(.draw) }
            .disabled(model.isSubmittingGameAction || game.status != "started")
          actionKey("Resign", "flag") { sheet = .confirm(.resign) }
            .disabled(model.isSubmittingGameAction || game.status != "started")
          chatKey
          moreKey
        }
      }
    }
    .padding(.horizontal, TactileTheme.Space.pageMargin)
    .padding(.top, TactileTheme.Space.s2)
    .padding(.bottom, TactileTheme.Space.s2)
  }

  private func keyRow(@ViewBuilder _ keys: () -> some View) -> some View {
    // Four abreast, or two rows once the text is large.
    let columns = Array(
      repeating: GridItem(.flexible(), spacing: TactileTheme.Space.s3),
      count: typeSize.isAccessibilitySize ? 2 : 4)
    return LazyVGrid(columns: columns, spacing: TactileTheme.Space.s3, content: keys)
  }

  private func actionKey(
    _ title: String, _ systemImage: String, badge: Bool = false, action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      VStack(spacing: TactileTheme.Space.s1) {
        Image(systemName: systemImage)
          .font(.system(size: 20))
          .frame(height: 22)
          .overlay(alignment: .topTrailing) {
            if badge {
              Circle()
                .fill(TactileTheme.Colors.primaryFace(scheme))
                .frame(width: 8, height: 8)
                .offset(x: 6, y: -3)
            }
          }
          .accessibilityHidden(true)
        Text(title).tactileText(TactileTheme.Size.ActionKey.label)
      }
    }
    .buttonStyle(TactileKeyStyle(size: .tile))
  }

  private var chatKey: some View {
    let unread = game.chat.count > seenChatCount
    return actionKey("Chat", "bubble.left", badge: unread) { sheet = .chat }
      .accessibilityValue(unread ? "New messages" : "")
  }

  private var moreKey: some View {
    actionKey("More", "ellipsis") { sheet = .more }
      .accessibilityLabel("More game actions")
  }

  private func presenceCard(_ message: String) -> some View {
    VStack(alignment: .leading, spacing: TactileTheme.Space.s3) {
      HStack(alignment: .top, spacing: 0) {
        VStack(alignment: .leading, spacing: 2) {
          Text("\(game.opponent) left the game")
            .tactileText(TactileTheme.TypeScale.headline)
            .foregroundStyle(TactileTheme.Colors.ink(scheme))
          Text(message)
            .tactileText(TactileTheme.TypeScale.caption)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(TactileTheme.Colors.ink2(scheme))
        }
        .accessibilityElement(children: .combine)
        .frame(maxWidth: .infinity, alignment: .leading)
        if canClaim {
          // The action keys step aside for the claim keys; chat and More stay reachable.
          iconButton("Chat", "bubble.left") { sheet = .chat }
          iconButton("More game actions", "ellipsis") { sheet = .more }
        }
      }
      if canClaim {
        HStack(spacing: TactileTheme.Space.s3) {
          if model.canClaimDraw {
            Button("Call it a draw") { model.claimDraw() }
              .buttonStyle(TactileKeyStyle())
          }
          if model.canClaimVictory {
            Button("Claim the win") { model.claimVictory() }
              .buttonStyle(TactileKeyStyle(variant: .primary))
          }
        }
        .disabled(model.isSubmittingGameAction)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(TactileTheme.Space.s4)
    .tactileWell()
  }

  private func offerCard(_ kind: LichessClientModel.GameOffer.Kind) -> some View {
    let title = kind == .draw ? "\(game.opponent) offers a draw" : "\(game.opponent) asks for a takeback"
    let name = kind == .draw ? "draw offer" : "takeback request"
    return VStack(alignment: .leading, spacing: TactileTheme.Space.s3) {
      Text(title)
        .tactileText(TactileTheme.TypeScale.headline)
        .foregroundStyle(TactileTheme.Colors.ink(scheme))
      HStack(spacing: TactileTheme.Space.s3) {
        Button("Decline") { model.answerOffer(kind, accept: false) }
          .buttonStyle(TactileKeyStyle())
          .accessibilityLabel("Decline \(name)")
        Button("Accept") { model.answerOffer(kind, accept: true) }
          .buttonStyle(TactileKeyStyle(variant: .primary))
          .accessibilityLabel("Accept \(name)")
      }
      .disabled(model.isSubmittingGameAction)
      Text("If it's withdrawn just as you accept, Lichess may count your reply as your own offer.")
        .tactileText(TactileTheme.TypeScale.caption)
        .foregroundStyle(TactileTheme.Colors.ink2(scheme))
        .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(TactileTheme.Space.s4)
    .tactileWell()
    .onAppear { AccessibilityNotification.Announcement(title).post() }
  }

  private var resultView: some View {
    let result = GameState.result(
      status: game.status, winner: model.winner, boardState: model.board.state, myColor: myColor,
      opponent: game.opponent)

    return VStack(alignment: .leading, spacing: TactileTheme.Space.s3) {
      VStack(alignment: .leading, spacing: 2) {
        Text(result.title)
          .tactileText(TactileTheme.TypeScale.title)
          .foregroundStyle(TactileTheme.Colors.ink(scheme))
          .accessibilityAddTraits(.isHeader)
        Text(result.detail)
          .tactileText(TactileTheme.TypeScale.body)
          .foregroundStyle(TactileTheme.Colors.ink2(scheme))
      }
      .accessibilityElement(children: .combine)
      HStack(spacing: TactileTheme.Space.s3) {
        actionKey("Home", "house") { model.returnHome() }
        chatKey
        moreKey
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func iconButton(_ title: String, _ systemImage: String, action: @escaping () -> Void) -> some View {
    Button(title, systemImage: systemImage, action: action)
      .labelStyle(.iconOnly)
      .foregroundStyle(TactileTheme.Colors.ink(scheme))
      .frame(width: TactileTheme.Size.touchTargetMin, height: TactileTheme.Size.touchTargetMin)
      .contentShape(.rect)
  }

  // MARK: Sheets and announcements

  @ViewBuilder private func sheetContent(_ sheet: Sheet) -> some View {
    switch sheet {
    case .more:
      GameMoreSheet(
        model: model,
        askToConfirm: { self.sheet = .confirm($0) },
        openSettings: {
          opensSettingsAfterSheet = true
          self.sheet = nil
        },
        close: { self.sheet = nil })
        .presentationDetents([.medium, .large])
    case .chat:
      GameChatSheet(model: model) { self.sheet = nil }
        .presentationDetents([.medium, .large])
    case .confirm(let confirmation):
      GameConfirmSheet(
        confirmation: confirmation,
        opponent: game.opponent,
        cancel: { self.sheet = nil },
        confirm: {
          self.sheet = nil
          perform(confirmation)
        })
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.height(260)])
    }
  }

  private func perform(_ confirmation: GameConfirmation) {
    switch confirmation {
    case .resign: model.resign()
    case .draw: model.offerDraw()
    case .abort: model.abort()
    case .berserk: model.berserk()
    case .leave: model.returnHome()
    }
  }

  private func announceMove() {
    guard model.hasLoadedGameState,
          let move = GameState.spokenMove(game.lastMove, board: model.board) else { return }
    // It is now my turn exactly when the other side made that move.
    let text = game.isMyTurn ? "\(game.opponent) played \(move). Your move" : "You played \(move)"
    AccessibilityNotification.Announcement(text).post()
  }
}

/// Redraws its row when the shown second changes, and only while that clock is counting.
/// It waits on the monotonic clock and holds no time of its own.
private struct GameClockTicker<Row: View>: View {
  var model: LichessClientModel
  var color: Piece.Color
  @ViewBuilder var row: () -> Row

  @State private var redraws = 0

  var body: some View {
    let _ = redraws
    row()
      .task(id: model.clockSnapshot) {
        while let delay = model.clockDelayUntilNextChange(for: color) {
          do { try await Task.sleep(for: delay) } catch { return }
          redraws &+= 1
        }
      }
  }
}

/// Offers the switch to another live game; nothing moves until the player taps.
struct OtherGameNotice: View {
  var model: LichessClientModel

  var body: some View {
    if let game = model.otherGame {
      VStack(spacing: TactileTheme.Space.s2) {
        TactileNotice(
          kind: .warning, systemImage: "rectangle.on.rectangle",
          message: "Another game has started against \(game.opponent.username ?? "your opponent"). Its clock is running.")
        Button("Switch to that game") { model.openOtherGame() }
          .buttonStyle(TactileKeyStyle())
      }
    }
  }
}
