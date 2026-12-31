import Foundation

/// A sheet-local choice. Changing one setting never changes the others.
struct FriendChallengeDraft: Equatable {
  var timeControl = SeekPreset.defaults[0]
  var rated = false
  var color: SeekColor = .random

  var preset: SeekPreset {
    HomeState.seekPreset(timeControl, rated: rated, color: color)
  }

  var summary: String {
    FriendState.summary(preset)
  }
}

/// Where a challenge sent from the sheet stands, read from the model's own challenge list.
enum FriendChallengePhase: Equatable {
  case setup, waiting, declined, unanswered

  static func current(
    player: String, sentID: String?, pendingOpponent: String?, challenges: [LichessChallenge]
  ) -> FriendChallengePhase {
    if pendingOpponent?.caseInsensitiveCompare(player) == .orderedSame { return .waiting }
    switch challenges.first(where: { $0.id == sentID })?.status {
    case .declined: return .declined
    case .canceled: return .unanswered
    default: return .setup
    }
  }
}

/// Wording for the friend screens, limited to fields Lichess actually returned.
enum FriendState {
  static func sorted(_ friends: [LichessFollowedPlayer], matching query: String = "") -> [LichessFollowedPlayer] {
    let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
    return friends
      .filter { text.isEmpty || $0.username.localizedCaseInsensitiveContains(text) }
      .sorted {
        $0.online != $1.online
          ? $0.online : $0.username.localizedCaseInsensitiveCompare($1.username) == .orderedAscending
      }
  }

  static func summary(_ preset: SeekPreset) -> String {
    let color = preset.color == .random ? "random colour" : "you play \(preset.color.rawValue)"
    return "\(preset.time ?? 0)+\(preset.increment ?? 0) · \(preset.rated ? "Rated" : "Casual") · \(color)"
  }

  /// "4" or "3½": head-to-head points from the crosstable.
  static func points(_ value: Double) -> String {
    let whole = Int(value)
    guard value - Double(whole) >= 0.5 else { return "\(whole)" }
    return whole == 0 ? "½" : "\(whole)½"
  }

  static func score(_ table: LichessResponse.Crosstable, me: String, friend: String) -> (mine: String, theirs: String)? {
    guard table.nbGames > 0,
          let mine = table.users[me.lowercased()],
          let theirs = table.users[friend.lowercased()] else { return nil }
    return (points(mine), points(theirs))
  }

  static func result(_ game: LichessResponse.RecentGame, username: String) -> String {
    let isWhite = game.players.white.user?.id == username.lowercased()
    guard let winner = game.winner else {
      return game.status == "aborted" || game.status == "noStart" ? "Aborted" : "Draw"
    }
    return (winner == "white") == isWhite ? "Won" : "Lost"
  }

  static func ending(_ status: String) -> String {
    switch status {
    case "mate": "Checkmate"
    case "resign": "Resignation"
    case "outoftime": "On time"
    case "timeout": "Left the game"
    case "stalemate": "Stalemate"
    case "draw": "Agreed or repetition"
    case "aborted", "noStart": "Not played"
    default: "Finished"
    }
  }
}
