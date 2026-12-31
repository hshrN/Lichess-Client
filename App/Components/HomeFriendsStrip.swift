import SwiftUI

/// The Home friends row. Tapping a friend opens the challenge setup; nothing is sent from here.
struct HomeFriendsStrip: View {
  var friends: [LichessFollowedPlayer]
  var access: LichessClientModel.FollowingAccess
  var isLoading: Bool
  var hasInvite: Bool
  var showInvite: () -> Void
  var showFriends: () -> Void
  var challengeFriend: (LichessFollowedPlayer) -> Void
  var signInAgain: () -> Void

  @Environment(\.colorScheme) private var scheme
  @ScaledMetric(relativeTo: .subheadline) private var chipWidth: CGFloat = 66

  private var sorted: [LichessFollowedPlayer] {
    friends.sorted {
      $0.online != $1.online ? $0.online : $0.username.localizedCaseInsensitiveCompare($1.username) == .orderedAscending
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      header
      ScrollView(.horizontal) {
        HStack(alignment: .top, spacing: 14) {
          inviteChip
          if friends.isEmpty {
            emptyMessage
          } else {
            ForEach(sorted) { chip($0) }
          }
        }
        .padding(.horizontal, TactileTheme.Space.pageMargin)
        .padding(.top, TactileTheme.Space.s1)
        .padding(.bottom, 6)
      }
      .scrollIndicators(.hidden)
      .scrollClipDisabled()
    }
  }

  private var header: some View {
    HStack(alignment: .firstTextBaseline, spacing: TactileTheme.Space.s3) {
      Text("Friends")
        .tactileText(.init(size: 20, line: 1.2, weight: .semibold, tracking: -0.02, relativeTo: .title3))
        .foregroundStyle(TactileTheme.Colors.ink(scheme))
        .accessibilityAddTraits(.isHeader)
      if !friends.isEmpty {
        Text("\(friends.filter(\.online).count) online")
          .tactileText(TactileTheme.TypeScale.body)
          .foregroundStyle(TactileTheme.Colors.ink2(scheme))
      }
      Spacer(minLength: 0)
      Button(action: showFriends) {
        HStack(spacing: 2) {
          Text(friends.isEmpty ? "Find friends" : "See all")
            .tactileText(TactileTheme.TypeScale.body)
          Image(systemName: "chevron.right")
            .font(.footnote.weight(.semibold))
            .accessibilityHidden(true)
        }
        .foregroundStyle(TactileTheme.Colors.ink2(scheme))
        .frame(minHeight: TactileTheme.Size.touchTargetMin)
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
    }
    .padding(.horizontal, TactileTheme.Space.pageMargin)
  }

  private var inviteChip: some View {
    VStack(spacing: 6) {
      Button(action: showInvite) {
        Image(systemName: "plus")
          .font(.title2.weight(.light))
          .foregroundStyle(TactileTheme.Colors.ink2(scheme))
          .dynamicTypeSize(...DynamicTypeSize.xLarge)
      }
      .buttonStyle(TactileKeyStyle(size: .round))
      .accessibilityLabel(hasInvite ? "Manage invite link" : "Invite a friend")

      Text(hasInvite ? "Your link" : "Invite")
        .tactileText(.init(size: 14, line: 1.2, weight: .medium, tracking: 0, relativeTo: .subheadline))
        .foregroundStyle(TactileTheme.Colors.ink2(scheme))
        .accessibilityHidden(true)
    }
    .frame(minWidth: chipWidth)
  }

  @ViewBuilder private var emptyMessage: some View {
    if access == .needsSignIn {
      VStack(alignment: .leading, spacing: 0) {
        Text("Friends need permission")
          .tactileText(TactileTheme.TypeScale.headline)
        Button("Sign in again to show them", action: signInAgain)
          .tactileText(TactileTheme.TypeScale.caption)
          .foregroundStyle(TactileTheme.Colors.accent(scheme))
          .frame(minHeight: TactileTheme.Size.touchTargetMin, alignment: .top)
      }
      .foregroundStyle(TactileTheme.Colors.ink(scheme))
      .containerRelativeFrame(.horizontal, alignment: .leading) { width, _ in max(160, width - 130) }
    } else if isLoading || access == .authorizing {
      HStack(spacing: TactileTheme.Space.s3) {
        ProgressView()
        Text(access == .authorizing ? "Waiting for lichess.org" : "Loading friends…")
          .tactileText(TactileTheme.TypeScale.caption)
          .foregroundStyle(TactileTheme.Colors.ink2(scheme))
      }
      .frame(height: TactileTheme.Size.KeyRound.large)
    } else {
      VStack(alignment: .leading, spacing: TactileTheme.Space.s1) {
        Text("Play your friends here")
          .tactileText(TactileTheme.TypeScale.headline)
          .foregroundStyle(TactileTheme.Colors.ink(scheme))
        Text("Invite them with a link, or follow them on Lichess.")
          .tactileText(TactileTheme.TypeScale.caption)
          .foregroundStyle(TactileTheme.Colors.ink2(scheme))
      }
      .fixedSize(horizontal: false, vertical: true)
      .containerRelativeFrame(.horizontal, alignment: .leading) { width, _ in max(160, width - 130) }
      .accessibilityElement(children: .combine)
    }
  }

  private func chip(_ friend: LichessFollowedPlayer) -> some View {
    let colors = HomeAvatarColors.named(friend.username, scheme: scheme)
    let status = friend.online ? "Online" : "Offline"

    return VStack(spacing: 6) {
      Button { challengeFriend(friend) } label: {
        Text(friend.username.prefix(1).uppercased())
          .font(TactileFonts.isAvailable
            ? .custom(TactileTheme.TypeScale.postScriptName, fixedSize: 24).weight(.semibold)
            : .system(size: 24, weight: .semibold))
      }
      .buttonStyle(TactileKeyStyle(size: .round, tint: (colors.face, colors.ink)))
      .overlay(alignment: .bottomTrailing) {
        if friend.online {
          Circle()
            .fill(TactileTheme.Colors.positiveDot(scheme))
            .frame(width: 14, height: 14)
            .padding(3)
            .background(TactileTheme.Colors.bg(scheme), in: .circle)
            .offset(x: 5, y: -1)
            .allowsHitTesting(false)
        }
      }
      .opacity(friend.online ? 1 : 0.6)
      .accessibilityLabel("\(friend.username), \(status)")
      .accessibilityHint("Sets up a challenge")

      VStack(spacing: 1) {
        Text(friend.username)
          .tactileText(.init(size: 14, line: 1.2, weight: .medium, tracking: 0, relativeTo: .subheadline))
          .foregroundStyle(TactileTheme.Colors.ink(scheme))
        Text(status)
          .tactileText(TactileTheme.TypeScale.caption)
          .foregroundStyle(TactileTheme.Colors.ink2(scheme))
      }
      .lineLimit(1)
      .frame(width: chipWidth)
      .accessibilityHidden(true)
    }
  }
}
