import SwiftUI

/// The follow list (handoff C1, C2 and the list filter from C3).
struct FriendsView: View {
  @Bindable var model: LichessClientModel
  var showInvite: () -> Void

  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var scheme
  @State private var isRefreshing = false
  @State private var selected: String?
  @State private var challenged: LichessFollowedPlayer?

  private var friends: [LichessFollowedPlayer] {
    FriendState.sorted(model.following, matching: model.playerSearchText)
  }

  private var refreshFailed: Bool {
    model.events.first { $0.title == "Following refresh failed" || $0.title == "Following updated" }?.title
      == "Following refresh failed"
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
          Text("Friends")
            .tactileText(TactileTheme.TypeScale.pageTitle)
            .foregroundStyle(TactileTheme.Colors.ink(scheme))
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, TactileTheme.Space.pageMargin)
            .padding(.bottom, 14)
          content
        }
        .padding(.bottom, TactileTheme.Space.s6)
        .frame(maxWidth: 440)
        .frame(maxWidth: .infinity)
      }
      .refreshable { await refresh() }
      // Never claim "No friends yet" for a list that hasn't been asked for.
      .task {
        if model.following.isEmpty, model.isConfigured { await refresh() }
      }
      .scrollDismissesKeyboard(.interactively)
      .background(TactileTheme.Colors.bg(scheme).ignoresSafeArea())
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          Button("Back", systemImage: "chevron.left") { dismiss() }
        }
        ToolbarItem(placement: .topBarTrailing) {
          Button("Refresh", systemImage: "arrow.clockwise") { Task { await refresh() } }
            .disabled(isRefreshing || model.followingAccess != .available)
        }
      }
      .navigationDestination(item: $selected) { id in
        if let player = model.following.first(where: { $0.id == id }) {
          FriendDetailView(model: model, player: player)
        }
      }
      .sheet(item: $challenged) { player in
        FriendChallengeSheet(model: model, player: player)
      }
    }
    .tint(TactileTheme.Colors.ink(scheme))
  }

  private func refresh() async {
    isRefreshing = true
    await model.refreshFollowing()
    isRefreshing = false
  }

  @ViewBuilder private var content: some View {
    if model.followingAccess == .needsSignIn {
      emptyState(
        title: "Friends need permission",
        message: "Sign in again to let the app read who you follow.",
        action: "Sign in again") { Task { await model.signIn() } }
    } else if model.following.isEmpty {
      if isRefreshing || model.followingAccess == .authorizing {
        HStack(spacing: TactileTheme.Space.s3) {
          ProgressView()
          Text("Loading friends…").tactileText(TactileTheme.TypeScale.body)
        }
        .foregroundStyle(TactileTheme.Colors.ink2(scheme))
        .frame(maxWidth: .infinity)
        .padding(.top, TactileTheme.Space.s10)
      } else if refreshFailed {
        emptyState(
          title: "Couldn’t load friends", message: "Check your connection and try again.",
          action: "Try again") { Task { await refresh() } }
      } else {
        emptyState(
          title: "No friends yet",
          message: "Friends are the people you follow on Lichess. Follow them there, or send a link that starts a game.",
          action: "Send an invite link", perform: showInvite)
      }
    } else {
      searchField
      if friends.isEmpty {
        Text("No friends match “\(model.playerSearchText)”.")
          .tactileText(TactileTheme.TypeScale.body)
          .foregroundStyle(TactileTheme.Colors.ink2(scheme))
          .padding(TactileTheme.Space.pageMargin)
      } else {
        if model.playerSearchText.isEmpty { inviteRow }
        section("Online · \(friends.filter(\.online).count)", friends.filter(\.online))
        section("Offline", friends.filter { !$0.online })
      }
    }
  }

  private var searchField: some View {
    HStack(spacing: 10) {
      Image(systemName: "magnifyingglass")
        .accessibilityHidden(true)
      TextField(
        "Search your friends", text: $model.playerSearchText,
        prompt: Text("Search your friends").foregroundStyle(TactileTheme.Colors.ink2(scheme)))
        .tactileText(TactileTheme.TypeScale.body)
        .foregroundStyle(TactileTheme.Colors.ink(scheme))
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .tint(TactileTheme.Colors.accent(scheme))
      if !model.playerSearchText.isEmpty {
        Button("Clear search", systemImage: "xmark") { model.playerSearchText = "" }
          .labelStyle(.iconOnly)
          .frame(width: TactileTheme.Size.touchTargetMin, height: TactileTheme.Size.touchTargetMin)
          .contentShape(.rect)
      }
    }
    .foregroundStyle(TactileTheme.Colors.ink2(scheme))
    .padding(.leading, 14)
    .padding(.trailing, TactileTheme.Space.s1)
    .frame(minHeight: TactileTheme.Size.Field.height)
    .tactileWell(radius: TactileTheme.Size.Field.radius)
    .padding(.horizontal, TactileTheme.Space.pageMargin)
  }

  private var inviteRow: some View {
    Button(action: showInvite) {
      HStack(spacing: TactileTheme.Space.s3) {
        LinkKeyFace(size: TactileTheme.Size.Avatar.row)
        rowText("Invite a friend", Text("Send a link, or show a code to scan"))
        Spacer(minLength: 0)
        chevron
      }
      .padding(.horizontal, TactileTheme.Space.pageMargin)
      .frame(minHeight: TactileTheme.Space.rowHeight)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .padding(.top, TactileTheme.Space.s2)
  }

  @ViewBuilder
  private func section(_ title: String, _ players: [LichessFollowedPlayer]) -> some View {
    if !players.isEmpty {
      Text(title)
        .tactileText(TactileTheme.TypeScale.overline)
        .foregroundStyle(TactileTheme.Colors.ink2(scheme))
        .accessibilityAddTraits(.isHeader)
        .padding(.horizontal, TactileTheme.Space.pageMargin)
        .padding(.top, 18)
        .padding(.bottom, 6)
      ForEach(players) { player in
        row(player)
        if player.id != players.last?.id {
          Rectangle()
            .fill(TactileTheme.Colors.line(scheme))
            .frame(height: 1)
            .padding(.leading, 76)
        }
      }
    }
  }

  private func row(_ player: LichessFollowedPlayer) -> some View {
    HStack(spacing: TactileTheme.Space.s3) {
      Button {
        selected = player.id
      } label: {
        HStack(spacing: TactileTheme.Space.s3) {
          HomeAvatar(name: player.username, size: TactileTheme.Size.Avatar.row)
            .overlay(alignment: .bottomTrailing) { if player.online { PresenceDot() } }
          VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
              Text(player.username)
                .tactileText(.init(size: 17, line: 1.3, weight: .medium, tracking: -0.01, relativeTo: .headline))
                .foregroundStyle(TactileTheme.Colors.ink(scheme))
              if let rating = player.rapidRating {
                Text(String(rating))
                  .tactileText(TactileTheme.TypeScale.body)
                  .foregroundStyle(TactileTheme.Colors.ink2(scheme))
              }
            }
            Text(player.online ? "Online" : "Offline")
              .tactileText(TactileTheme.TypeScale.caption)
              .foregroundStyle((player.online ? TactileTheme.Colors.positive : TactileTheme.Colors.ink2)(scheme))
          }
          Spacer(minLength: 0)
          if !player.online { chevron }
        }
        .frame(minHeight: TactileTheme.Space.rowHeight)
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .accessibilityElement(children: .combine)
      .accessibilityHint("Shows this friend")

      if player.online {
        Button("Play") { challenged = player }
          .buttonStyle(TactileKeyStyle(variant: .primary, size: .small))
          .accessibilityLabel("Challenge \(player.username)")
      }
    }
    .padding(.horizontal, TactileTheme.Space.pageMargin)
  }

  private func rowText(_ title: String, _ subtitle: Text) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(title)
        .tactileText(.init(size: 17, line: 1.3, weight: .medium, tracking: -0.01, relativeTo: .headline))
        .foregroundStyle(TactileTheme.Colors.ink(scheme))
      subtitle
        .tactileText(TactileTheme.TypeScale.caption)
        .foregroundStyle(TactileTheme.Colors.ink2(scheme))
    }
    .multilineTextAlignment(.leading)
  }

  private var chevron: some View {
    Image(systemName: "chevron.right")
      .font(.footnote.weight(.semibold))
      .foregroundStyle(TactileTheme.Colors.ink2(scheme))
      .accessibilityHidden(true)
  }

  private func emptyState(
    title: String, message: String, action: String, perform: @escaping () -> Void
  ) -> some View {
    VStack(spacing: TactileTheme.Space.s4) {
      LinkKeyFace(size: 92)
      Text(title)
        .tactileText(TactileTheme.TypeScale.title)
        .foregroundStyle(TactileTheme.Colors.ink(scheme))
      Text(message)
        .tactileText(TactileTheme.TypeScale.body)
        .foregroundStyle(TactileTheme.Colors.ink2(scheme))
        .fixedSize(horizontal: false, vertical: true)
      Button(action, action: perform)
        .buttonStyle(TactileKeyStyle(variant: .primary))
        .padding(.top, TactileTheme.Space.s2)
    }
    .multilineTextAlignment(.center)
    .padding(.horizontal, TactileTheme.Space.pageMargin)
    .padding(.top, TactileTheme.Space.s10)
  }
}

/// A raised round face with the link symbol. Decoration inside a row or empty state.
private struct LinkKeyFace: View {
  let size: CGFloat
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    Image(systemName: "link")
      .font(.system(size: size * 0.34))
      .foregroundStyle(TactileTheme.Colors.accent(scheme))
      .frame(width: size, height: size)
      .background {
        Circle().fill(TactileTheme.Colors.keyFace(scheme))
          .overlay { Circle().stroke(TactileTheme.Colors.keyRing(scheme), lineWidth: 1) }
          .background {
            Circle().fill(TactileTheme.Colors.keySide(scheme)).offset(y: TactileTheme.Size.KeyLarge.depth)
          }
          .shadow(color: TactileTheme.Colors.keyContact(scheme), radius: 1.5, y: 2)
      }
      .padding(.bottom, TactileTheme.Size.KeyLarge.depth)
      .accessibilityHidden(true)
  }
}
