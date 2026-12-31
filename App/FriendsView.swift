import SwiftUI

/// The list of followed players. Choosing clocks and sending a challenge comes with W5.
struct FriendsView: View {
  @Bindable var model: LichessClientModel
  var showInvite: () -> Void

  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var scheme
  @State private var query = ""
  @State private var isRefreshing = false

  private var friends: [LichessFollowedPlayer] {
    let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
    return model.following
      .filter { text.isEmpty || $0.username.localizedCaseInsensitiveContains(text) }
      .sorted {
        $0.online != $1.online
          ? $0.online : $0.username.localizedCaseInsensitiveCompare($1.username) == .orderedAscending
      }
  }

  var body: some View {
    NavigationStack {
      List {
        if friends.isEmpty {
          Text(emptyText)
            .foregroundStyle(.secondary)
        }
        ForEach(friends) { friend in
          HStack(spacing: TactileTheme.Space.s3) {
            HomeAvatar(name: friend.username, size: TactileTheme.Size.Avatar.row)
            VStack(alignment: .leading, spacing: 2) {
              Text(friend.username)
                .tactileText(TactileTheme.TypeScale.headline)
              Text("\(friend.online ? "Online" : "Offline") · \(friend.rapidRating.map { "Rapid \($0)" } ?? "Rapid rating unavailable")")
                .tactileText(TactileTheme.TypeScale.caption)
                .foregroundStyle(.secondary)
            }
          }
          .frame(minHeight: TactileTheme.Space.rowHeightCompact)
          .accessibilityElement(children: .combine)
        }
        if model.followingAccess == .needsSignIn {
          Button("Sign in again to show friends") { Task { await model.signIn() } }
        }
        Section {
          Button("Invite a friend with a link", systemImage: "link", action: showInvite)
        } footer: {
          Text("Challenging a friend from this list isn’t available yet.")
        }
      }
      .tint(TactileTheme.Colors.accent(scheme))
      .scrollContentBackground(.hidden)
      .background(TactileTheme.Colors.bg(scheme))
      .searchable(text: $query, prompt: "Search friends")
      .navigationTitle("Friends")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          Button("Refresh", systemImage: "arrow.clockwise") {
            Task {
              isRefreshing = true
              await model.refreshFollowing()
              isRefreshing = false
            }
          }
          .disabled(isRefreshing || model.followingAccess != .available)
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") { dismiss() }
        }
      }
    }
  }

  private var emptyText: String {
    if isRefreshing { return "Loading friends…" }
    return model.following.isEmpty
      ? "No friends to show. Players you follow on lichess.org appear here."
      : "No friends match your search."
  }
}
