import SwiftUI

/// One friend (handoff C4): score, recent games, challenge and remove.
struct FriendDetailView: View {
  @Bindable var model: LichessClientModel
  let player: LichessFollowedPlayer

  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var scheme
  @State private var score: (mine: String, theirs: String)?
  @State private var games: [LichessResponse.RecentGame]?
  @State private var showingSetup = false
  @State private var confirmRemoval = false
  @State private var isRemoving = false
  @State private var removalError: String?

  var body: some View {
    ScrollView {
      VStack(spacing: TactileTheme.Space.s4) {
        identity
        if let score { scoreWell(score) }
        Button("Play \(player.username)") { showingSetup = true }
          .buttonStyle(TactileKeyStyle(variant: .primary))
          .disabled(!model.isConfigured)
        history
        if let removalError { TactileErrorNotice(message: removalError) }
        Button {
          confirmRemoval = true
        } label: {
          Text(isRemoving ? "Removing…" : "Remove friend")
            .tactileText(TactileTheme.TypeScale.body)
            .foregroundStyle(TactileTheme.Colors.ink2(scheme))
            .frame(maxWidth: .infinity, minHeight: TactileTheme.Size.touchTargetMin)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(isRemoving)
      }
      .padding(.horizontal, TactileTheme.Space.pageMargin)
      .padding(.vertical, TactileTheme.Space.s3)
      .frame(maxWidth: 440)
      .frame(maxWidth: .infinity)
    }
    .background(TactileTheme.Colors.bg(scheme).ignoresSafeArea())
    .navigationBarTitleDisplayMode(.inline)
    .sheet(isPresented: $showingSetup) {
      FriendChallengeSheet(model: model, player: player)
    }
    .confirmationDialog(
      "Stop following \(player.username)?", isPresented: $confirmRemoval, titleVisibility: .visible
    ) {
      Button("Remove friend", role: .destructive, action: remove)
      Button("Keep friend", role: .cancel) {}
    }
    .task {
      let me = model.accountUsername
      games = try? await model.recentGames(username: me, opponent: player.username, limit: 3)
      let table = try? await model.crosstable(first: me, second: player.username)
      score = table.flatMap { FriendState.score($0, me: me, friend: player.username) }
    }
  }

  private var identity: some View {
    VStack(spacing: TactileTheme.Space.s2) {
      HomeAvatar(name: player.username, size: 100)
        .overlay(alignment: .bottomTrailing) { if player.online { PresenceDot().padding(4) } }
      Text(player.username)
        .tactileText(TactileTheme.TypeScale.pageTitle)
        .foregroundStyle(TactileTheme.Colors.ink(scheme))
        .accessibilityAddTraits(.isHeader)
      HStack(spacing: TactileTheme.Space.s1) {
        Text(player.online ? "Online" : "Offline")
          .foregroundStyle((player.online ? TactileTheme.Colors.positive : TactileTheme.Colors.ink2)(scheme))
        if let rating = player.rapidRating {
          Text("· Rapid " + String(rating)).foregroundStyle(TactileTheme.Colors.ink2(scheme))
        }
      }
      .tactileText(TactileTheme.TypeScale.body)
      .accessibilityElement(children: .combine)
    }
  }

  private func scoreWell(_ score: (mine: String, theirs: String)) -> some View {
    HStack {
      Text("You and \(player.username)")
        .tactileText(TactileTheme.TypeScale.body)
        .foregroundStyle(TactileTheme.Colors.ink2(scheme))
      Spacer()
      Text("\(score.mine) – \(score.theirs)")
        .tactileText(TactileTheme.TypeScale.pageTitle)
        .foregroundStyle(TactileTheme.Colors.ink(scheme))
    }
    .padding(.horizontal, TactileTheme.Space.s5)
    .padding(.vertical, TactileTheme.Space.s3)
    .tactileWell()
    .accessibilityElement(children: .combine)
  }

  @ViewBuilder private var history: some View {
    if let games {
      VStack(alignment: .leading, spacing: 0) {
        Text("Your games")
          .tactileText(TactileTheme.TypeScale.overline)
          .foregroundStyle(TactileTheme.Colors.ink2(scheme))
          .padding(.vertical, TactileTheme.Space.s2)
        if games.isEmpty {
          Text("No finished games together yet.")
            .tactileText(TactileTheme.TypeScale.caption)
            .foregroundStyle(TactileTheme.Colors.ink2(scheme))
        }
        ForEach(games, id: \.id) { game in
          gameRow(game)
          Divider()
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private func gameRow(_ game: LichessResponse.RecentGame) -> some View {
    HStack(spacing: TactileTheme.Space.s3) {
      Text(FriendState.result(game, username: model.accountUsername))
        .tactileText(TactileTheme.TypeScale.labelSmall)
        .foregroundStyle(TactileTheme.Colors.wellAccentInk(scheme))
        .frame(minWidth: 52, minHeight: TactileTheme.Size.Tag.height)
        .padding(.horizontal, TactileTheme.Space.s1)
        .tactileWell(TactileTheme.Colors.wellAccent, radius: TactileTheme.Size.Tag.radius)
      VStack(alignment: .leading, spacing: 2) {
        Text(HomeLastGame(game, username: model.accountUsername).detail)
          .tactileText(TactileTheme.TypeScale.headline)
          .foregroundStyle(TactileTheme.Colors.ink(scheme))
        Text(FriendState.ending(game.status))
          .tactileText(TactileTheme.TypeScale.caption)
          .foregroundStyle(TactileTheme.Colors.ink2(scheme))
      }
      Spacer(minLength: 0)
    }
    .frame(minHeight: TactileTheme.Space.rowHeight)
    .accessibilityElement(children: .combine)
  }

  private func remove() {
    isRemoving = true
    removalError = nil
    Task {
      do {
        try await model.setFollowing(false, username: player.username)
        await model.refreshFollowing()
        dismiss()
      } catch {
        removalError = "Couldn’t remove \(player.username). \(error.localizedDescription)"
      }
      isRemoving = false
    }
  }
}
