import SwiftUI

/// The challenge sheet (handoff C5, C6 and C8). Nothing is sent without the Send key.
struct FriendChallengeSheet: View {
  @Bindable var model: LichessClientModel
  let player: LichessFollowedPlayer

  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var scheme
  @State private var draft = FriendChallengeDraft()
  @State private var sentID: String?
  @State private var sent: SeekPreset?
  @State private var isSending = false
  @State private var score: (mine: String, theirs: String)?
  @State private var height: CGFloat = 460

  private var phase: FriendChallengePhase {
    .current(
      player: player.username, sentID: sentID,
      pendingOpponent: model.pendingDirectChallengeOpponent, challenges: model.challenges)
  }

  /// Someone else is already being waited on.
  private var blockedBy: String? {
    phase == .waiting ? nil : model.pendingDirectChallengeOpponent
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: TactileTheme.Space.s4) {
        header
        switch phase {
        case .setup: setup
        case .waiting: waiting
        case .declined:
          outcome(
            "\(player.username) can’t play now",
            "The challenge was declined. You can change the time and ask again.")
        case .unanswered:
          outcome("No answer yet", "The challenge to \(player.username) expired or was withdrawn.")
        }
      }
      .padding(.horizontal, TactileTheme.Space.pageMargin)
      .padding(.top, TactileTheme.Space.s8)
      .padding(.bottom, TactileTheme.Space.s3)
      .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
    }
    .scrollBounceBehavior(.basedOnSize)
    .presentationDetents([.height(height), .large])
    .presentationDragIndicator(.visible)
    .presentationCornerRadius(TactileTheme.Radius.sheet)
    .presentationBackground(TactileTheme.Colors.sheet(scheme))
    .onChange(of: model.pendingDirectChallengeID, initial: true) {
      if phase == .waiting { sentID = model.pendingDirectChallengeID }
    }
    .task {
      let me = model.accountUsername
      let table = try? await model.crosstable(first: me, second: player.username)
      score = table.flatMap { FriendState.score($0, me: me, friend: player.username) }
    }
  }

  private var header: some View {
    HStack(spacing: 14) {
      HomeAvatar(name: player.username, size: TactileTheme.Size.Avatar.friend)
        .overlay(alignment: .bottomTrailing) { if player.online { PresenceDot() } }
      VStack(alignment: .leading, spacing: 2) {
        Text(phase == .waiting || phase == .setup ? "Play \(player.username)" : player.username)
          .tactileText(TactileTheme.TypeScale.title)
          .foregroundStyle(TactileTheme.Colors.ink(scheme))
          .accessibilityAddTraits(.isHeader)
        Text([player.rapidRating.map { "Rapid \($0)" }, player.online ? "Online" : "Offline"]
          .compactMap { $0 }.joined(separator: " · "))
          .tactileText(TactileTheme.TypeScale.caption)
          .foregroundStyle(TactileTheme.Colors.ink2(scheme))
      }
      Spacer(minLength: 0)
      if let score {
        VStack(alignment: .trailing, spacing: 2) {
          Text("You and \(player.username)")
            .tactileText(TactileTheme.TypeScale.caption)
            .foregroundStyle(TactileTheme.Colors.ink2(scheme))
            .lineLimit(1)
          Text("\(score.mine) – \(score.theirs)")
            .tactileText(TactileTheme.TypeScale.title)
            .foregroundStyle(TactileTheme.Colors.ink(scheme))
        }
        .accessibilityElement(children: .combine)
      }
    }
  }

  @ViewBuilder private var setup: some View {
    if let problem = HomeState.problem(in: model.events), sent != nil {
      TactileErrorNotice(message: problem.message)
    }

    VStack(alignment: .leading, spacing: TactileTheme.Space.s2) {
      Text("Time")
        .tactileText(TactileTheme.TypeScale.overline)
        .foregroundStyle(TactileTheme.Colors.ink2(scheme))
      HStack(spacing: TactileTheme.Space.s3) {
        ForEach(SeekPreset.defaults) { control in
          timeTile(control)
        }
      }
    }

    ViewThatFits(in: .horizontal) {
      HStack {
        ratedControl
        Spacer(minLength: TactileTheme.Space.s3)
        SeekColorControl(color: $draft.color)
      }
      VStack(alignment: .leading) {
        ratedControl
        SeekColorControl(color: $draft.color)
      }
    }

    VStack(spacing: TactileTheme.Space.s2) {
      Text(blockedBy.map { "You’re already waiting for \($0). Cancel that challenge first." }
        ?? "\(player.username) · \(draft.summary)")
        .tactileText(TactileTheme.TypeScale.caption)
        .foregroundStyle(TactileTheme.Colors.ink2(scheme))
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)

      Button("Send challenge", action: send)
        .buttonStyle(TactileKeyStyle(variant: .primary))
        .disabled(!model.isConfigured || model.isSendingDirectChallenge || model.isCancellingDirectChallenge || isSending)

      textButton("Cancel") { dismiss() }
    }
  }

  private var ratedControl: some View {
    TactileSegmented(
      options: [false, true], selection: $draft.rated, optionName: { $0 ? "Rated" : "Casual" }
    ) {
      Text($0 ? "Rated" : "Casual")
        .tactileText(TactileTheme.TypeScale.labelSmall)
        .fixedSize()
    }
  }

  private func timeTile(_ control: SeekPreset) -> some View {
    let isChosen = HomeState.isSameClock(control, draft.timeControl)
    return Button {
      draft.timeControl = control
    } label: {
      HStack(spacing: TactileTheme.Space.s1) {
        Text("\(control.time ?? 0)")
        Text("+").foregroundStyle(TactileTheme.Colors.ink3(scheme))
        Text("\(control.increment ?? 0)")
      }
      .tactileText(.init(size: 24, line: 1.2, weight: .medium, tracking: -0.02, relativeTo: .title2))
      .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
    .buttonStyle(TactileKeyStyle(variant: isChosen ? .chosen : .standard, size: .tile, isHeld: isChosen))
    .accessibilityLabel("\(control.time ?? 0) minutes plus \(control.increment ?? 0) seconds")
    .accessibilityAddTraits(isChosen ? .isSelected : [])
  }

  @ViewBuilder private var waiting: some View {
    HStack(spacing: TactileTheme.Space.s3) {
      ProgressView()
      VStack(alignment: .leading, spacing: 2) {
        Text("Waiting for \(player.username)")
          .tactileText(TactileTheme.TypeScale.headline)
          .foregroundStyle(TactileTheme.Colors.ink(scheme))
        // A sheet reopened later only knows the clock in the model's label.
        Text(sent.map(FriendState.summary)
          ?? model.pendingDirectChallengeLabel?.components(separatedBy: " • ").last?
            .replacingOccurrences(of: "Rapid ", with: "") ?? "Challenge sent")
          .tactileText(TactileTheme.TypeScale.caption)
          .foregroundStyle(TactileTheme.Colors.ink2(scheme))
      }
      .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
    }
    .padding(TactileTheme.Space.s4)
    .tactileWell(TactileTheme.Colors.wellOnSheet)
    .accessibilityElement(children: .combine)

    VStack(spacing: TactileTheme.Space.s2) {
      Button("Cancel challenge") {
        Task {
          await model.cancelPendingDirectChallenge()
          // Stay open when Lichess did not confirm, so Cancel remains available.
          if model.pendingDirectChallengeOpponent == nil { dismiss() }
        }
      }
      .buttonStyle(TactileKeyStyle())
      .disabled(model.pendingDirectChallengeID == nil || model.isCancellingDirectChallenge)

      if let problem = HomeState.problem(in: model.events) {
        TactileErrorNotice(message: problem.message)
      }

      Text("The game starts as soon as \(player.username) accepts.")
        .tactileText(TactileTheme.TypeScale.caption)
        .foregroundStyle(TactileTheme.Colors.ink2(scheme))
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }
  }

  private func outcome(_ title: String, _ detail: String) -> some View {
    VStack(alignment: .leading, spacing: TactileTheme.Space.s3) {
      Text(title)
        .tactileText(TactileTheme.TypeScale.headline)
        .foregroundStyle(TactileTheme.Colors.ink(scheme))
      Text(detail)
        .tactileText(TactileTheme.TypeScale.body)
        .foregroundStyle(TactileTheme.Colors.ink2(scheme))
        .fixedSize(horizontal: false, vertical: true)
      Button("Change time and try again") {
        sentID = nil
        sent = nil
      }
      .buttonStyle(TactileKeyStyle(variant: .primary))
      textButton("Close") { dismiss() }
    }
  }

  private func textButton(_ title: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title)
        .tactileText(TactileTheme.TypeScale.label)
        .foregroundStyle(TactileTheme.Colors.ink2(scheme))
        .frame(maxWidth: .infinity, minHeight: TactileTheme.Size.touchTargetMin)
        .contentShape(.rect)
    }
    .buttonStyle(.plain)
  }

  private func send() {
    // Set synchronously so a second tap cannot send twice.
    guard !isSending else { return }
    isSending = true
    let preset = draft.preset
    sent = preset
    Task {
      await model.challenge(player, preset: preset)
      sentID = model.pendingDirectChallengeID ?? sentID
      isSending = false
    }
  }
}

struct PresenceDot: View {
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    Circle()
      .fill(TactileTheme.Colors.positiveDot(scheme))
      .frame(width: TactileTheme.Size.presenceDot, height: TactileTheme.Size.presenceDot)
      .overlay { Circle().stroke(TactileTheme.Colors.bg(scheme), lineWidth: 2.5) }
      .accessibilityHidden(true)
  }
}
