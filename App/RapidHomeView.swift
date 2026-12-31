import SwiftUI

/// Signed-in Rapid Home (handoff A3, B1, B2, B4, B8 and E3).
struct RapidHomeView: View {
  private enum LastGame: Equatable {
    case unknown
    case none
    case game(HomeLastGame)
  }

  @Bindable var model: LichessClientModel
  var showSettings: () -> Void
  var showInvite: () -> Void
  var showFriends: () -> Void

  @AppStorage("homeSeekRated") private var rated = false
  @AppStorage("homeSeekColor") private var colorRaw = SeekColor.random.rawValue
  @State private var lastGame = LastGame.unknown
  @State private var isLoadingFriends = false
  @State private var seekStarted: Date?
  @State private var dismissedProblem: UUID?
  @State private var bannerID: String?

  @Environment(\.colorScheme) private var scheme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var incoming: [LichessChallenge] {
    HomeState.incomingChallenges(
      model.challenges, outgoingID: model.pendingDirectChallengeID, inviteID: model.openInvite?.challenge.id)
  }

  private var isOffline: Bool { model.streamState == .reconnecting }
  private var color: SeekColor { SeekColor(rawValue: colorRaw) ?? .random }

  var body: some View {
    GeometryReader { proxy in
      ScrollView {
        VStack(spacing: 0) {
          header
          notices
          HomeFriendsStrip(
            friends: model.following,
            access: model.followingAccess,
            isLoading: isLoadingFriends,
            hasInvite: model.openInvite != nil,
            showInvite: showInvite,
            showFriends: showFriends,
            signInAgain: { Task { await model.signIn() } })
            .padding(.top, 6)
            // Out of the way while seeking. `disabled` would dim the keys twice.
            .allowsHitTesting(!model.isSearching)
            .accessibilityHidden(model.isSearching)
            .opacity(model.isSearching || isOffline ? 0.5 : 1)
          slot
            .padding(.horizontal, TactileTheme.Space.pageMargin)
            .padding(.top, 14)
          Spacer(minLength: 18)
          play
        }
        .padding(.bottom, 10)
        .frame(maxWidth: 440, minHeight: proxy.size.height)
        .frame(maxWidth: .infinity)
      }
      .scrollBounceBehavior(.basedOnSize)
    }
    .background(TactileTheme.Colors.bg(scheme).ignoresSafeArea())
    .overlay(alignment: .top) { banner }
    .task(id: model.accountUsername) { await load() }
    .onChange(of: model.isSearching, initial: true) {
      seekStarted = model.isSearching ? (seekStarted ?? Date()) : nil
    }
    .onChange(of: incoming.first?.id) {
      guard let challenge = incoming.first else { return bannerID = nil }
      bannerID = challenge.id
      AccessibilityNotification.Announcement(challengeTitle(challenge)).post()
    }
    .task(id: bannerID) {
      guard bannerID != nil else { return }
      try? await Task.sleep(for: .milliseconds(TactileTheme.Motion.bannerAutoHideMilliseconds))
      if !Task.isCancelled { bannerID = nil }
    }
  }

  /// Loads once per appearance. The model guards its own session; results for a
  /// previous account are dropped here.
  private func load() async {
    guard model.isConfigured else { return }
    let username = model.accountUsername
    let games = try? await model.recentGames(username: username)
    guard !Task.isCancelled, username == model.accountUsername else { return }
    if let games {
      lastGame = games.first.map { .game(HomeLastGame($0, username: username)) } ?? .none
    } else {
      lastGame = .unknown
    }

    isLoadingFriends = true
    await model.refreshFollowing()
    isLoadingFriends = false
  }

  private var header: some View {
    HStack(spacing: 10) {
      HomeAvatar(
        name: model.accountUsername,
        size: TactileTheme.Size.Avatar.small,
        colors: .init(face: TactileTheme.Colors.well(scheme), ink: TactileTheme.Colors.ink2(scheme)))
      Text(model.accountLabel)
        .tactileText(.init(size: 17, line: 1.3, weight: .medium, tracking: -0.01, relativeTo: .headline))
        .foregroundStyle(TactileTheme.Colors.ink(scheme))
        .lineLimit(2)
        .accessibilityLabel("Signed in as \(model.accountLabel)")
      Spacer(minLength: 0)
      Button("Account and settings", systemImage: "gearshape", action: showSettings)
        .labelStyle(.iconOnly)
        .font(.title2)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .foregroundStyle(TactileTheme.Colors.ink(scheme))
        .frame(width: TactileTheme.Size.touchTargetMin, height: TactileTheme.Size.touchTargetMin)
        .contentShape(.rect)
    }
    .frame(minHeight: 56)
    .padding(.leading, TactileTheme.Space.pageMargin)
    .padding(.trailing, 10)
  }

  @ViewBuilder private var notices: some View {
    VStack(spacing: TactileTheme.Space.s2) {
      if isOffline {
        TactileNotice(
          kind: .warning, systemImage: "wifi.slash",
          message: "Can’t reach Lichess. Trying to reconnect…")
      }
      if let problem = HomeState.problem(in: model.events), problem.id != dismissedProblem {
        TactileNotice(kind: .error, systemImage: "info.circle", message: problem.message) {
          dismissedProblem = problem.id
        }
      }
    }
    .padding(.horizontal, TactileTheme.Space.pageMargin)
  }

  // MARK: Slot

  /// Priority: someone waiting on you, then your own challenge, then the last game.
  @ViewBuilder private var slot: some View {
    if let challenge = incoming.first {
      let name = HomeState.challengerName(challenge, username: model.accountUsername)
      let more = incoming.count > 1 ? " · \(incoming.count - 1) more waiting" : ""
      HomeSlotCard(title: challengeTitle(challenge), detail: challengeDetail(challenge) + more, isTinted: true) {
        HomeAvatar(name: name ?? "?")
      } trailing: {
        Button("Decline", systemImage: "xmark") { model.decline(challenge) }
          .labelStyle(.iconOnly)
          .foregroundStyle(TactileTheme.Colors.wellAccentInk(scheme))
          .frame(width: TactileTheme.Size.touchTargetMin, height: TactileTheme.Size.touchTargetMin)
          .contentShape(.rect)
          .disabled(model.isSubmittingChallengeAction)
        Button("Play") { model.accept(challenge) }
          .buttonStyle(TactileKeyStyle(variant: .primary, size: .small))
          .accessibilityLabel("Accept challenge")
          .disabled(model.isSubmittingChallengeAction)
      }
    } else if let opponent = model.pendingDirectChallengeOpponent {
      // The model's label is "name • clock"; the name is already in the title.
      let clock = model.pendingDirectChallengeLabel?.components(separatedBy: " • ").last
      HomeSlotCard(title: "Waiting for \(opponent)", detail: clock ?? "Challenge sent") {
        ProgressView().frame(width: TactileTheme.Size.Avatar.player, height: TactileTheme.Size.Avatar.player)
      } trailing: {
        Button("Cancel") { Task { await model.cancelPendingDirectChallenge() } }
          .buttonStyle(TactileKeyStyle(size: .small))
          .accessibilityLabel("Cancel challenge")
          .disabled(model.pendingDirectChallengeID == nil || model.isCancellingDirectChallenge)
      }
    } else if case .game(let game) = lastGame {
      HomeSlotCard(title: game.title, detail: game.detail) {
        HomeAvatar(name: game.opponent)
      } trailing: {}
    } else {
      HomeSlotCard(
        title: lastGame == .none ? "Your first game" : "Ready to play",
        detail: "Pick a time below. Lichess finds you an opponent."
      ) {
        Image(systemName: "bolt")
          .font(.system(size: 18))
          .foregroundStyle(TactileTheme.Colors.wellAccentInk(scheme))
          .frame(width: TactileTheme.Size.Avatar.player, height: TactileTheme.Size.Avatar.player)
          .background(TactileTheme.Colors.wellAccent(scheme), in: .circle)
          .accessibilityHidden(true)
      } trailing: {}
    }
  }

  private func challengeTitle(_ challenge: LichessChallenge) -> String {
    HomeState.challengerName(challenge, username: model.accountUsername).map { "\($0) wants to play" }
      ?? "New challenge"
  }

  private func challengeDetail(_ challenge: LichessChallenge) -> String {
    "\(challenge.control) · \(challenge.rated ? "Rated" : "Casual")"
  }

  // MARK: Play

  private var play: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Rapid")
        .tactileText(TactileTheme.TypeScale.mode)
        .foregroundStyle(TactileTheme.Colors.ink(scheme))
        .accessibilityAddTraits(.isHeader)

      VStack(spacing: TactileTheme.Space.s3) {
        ForEach(SeekPreset.defaults) { preset in
          let isSeeking = model.isSearching && HomeState.isSameClock(preset, model.selectedSeekPreset)
          HomeTimeKey(preset: preset, isSeeking: isSeeking, seekStarted: isSeeking ? seekStarted : nil) {
            if isSeeking {
              model.cancelSeek()
            } else {
              let choice = HomeState.seekPreset(preset, rated: rated, color: color)
              Task { await model.seek(choice) }
            }
          }
          .disabled(!isSeeking && (model.isSearching || isOffline || model.isSendingDirectChallenge))
        }
      }

      controls
        .disabled(model.isSearching || isOffline)
    }
    .padding(.horizontal, TactileTheme.Space.pageMargin)
  }

  private var controls: some View {
    ViewThatFits(in: .horizontal) {
      HStack {
        ratedControl
        Spacer(minLength: TactileTheme.Space.s3)
        colorControl
      }
      VStack(alignment: .leading, spacing: TactileTheme.Space.s2) {
        ratedControl
        colorControl
      }
    }
    .padding(.top, -10)
  }

  private var ratedControl: some View {
    TactileSegmented(options: [false, true], selection: $rated, optionName: { $0 ? "Rated" : "Casual" }) {
      Text($0 ? "Rated" : "Casual")
        .tactileText(TactileTheme.TypeScale.labelSmall)
        .fixedSize()
    }
  }

  private var colorControl: some View {
    TactileSegmented(
      options: [SeekColor.white, .random, .black],
      selection: Binding(get: { color }, set: { colorRaw = $0.rawValue }),
      optionName: { $0 == .random ? "Random colour" : "Play \($0.rawValue)" }
    ) { disc($0) }
  }

  private func disc(_ color: SeekColor) -> some View {
    let black = TactileSRGB(0x16161A).color
    return ZStack {
      Circle().fill(color == .black ? black : .white)
      if color == .random {
        // The right half: a trim starts at three o’clock and runs clockwise.
        Circle().trim(from: 0, to: 0.5).fill(black).rotationEffect(.degrees(-90))
      }
      Circle().strokeBorder(
        scheme == .dark ? Color.white.opacity(0.32) : black.opacity(0.28), lineWidth: 1)
    }
    .frame(width: 18, height: 18)
  }

  // MARK: Banner

  @ViewBuilder private var banner: some View {
    ZStack(alignment: .top) {
      if let challenge = incoming.first(where: { $0.id == bannerID }) {
        HomeChallengeBanner(
          title: HomeState.challengerName(challenge, username: model.accountUsername).map { "\($0) challenges you" }
            ?? "New challenge",
          detail: challengeDetail(challenge),
          initial: HomeState.challengerName(challenge, username: model.accountUsername) ?? "?",
          isBusy: model.isSubmittingChallengeAction,
          decline: {
            bannerID = nil
            model.decline(challenge)
          },
          accept: {
            bannerID = nil
            model.accept(challenge)
          })
          .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
      }
    }
    .animation(
      (reduceMotion ? TactileTheme.Motion.reducedFade : TactileTheme.Motion.banner).animation,
      value: bannerID)
  }
}
