import Foundation

/// Pure rules for what the Home screen shows, built only from what the model really knows.
enum HomeState {
  static func seekPreset(_ base: SeekPreset, rated: Bool, color: SeekColor) -> SeekPreset {
    var preset = base
    preset.rated = rated
    preset.color = color
    return preset
  }

  static func isSameClock(_ first: SeekPreset, _ second: SeekPreset) -> Bool {
    first.time == second.time && first.increment == second.increment
  }

  static func accessibilityLabel(for preset: SeekPreset) -> String {
    "Play Rapid, \(preset.time ?? 0) minutes plus \(preset.increment ?? 0) seconds"
  }

  static func elapsed(_ seconds: Int) -> String {
    "\(seconds / 60):" + String(format: "%02d", seconds % 60)
  }

  /// Pending challenges someone else is waiting on: not our own tracked challenge or invite link.
  static func incomingChallenges(
    _ challenges: [LichessChallenge], outgoingID: String?, inviteID: String?
  ) -> [LichessChallenge] {
    challenges.filter { $0.status == .pending && $0.id != outgoingID && $0.id != inviteID }
  }

  /// The model stores the challenge's recipient as `opponent`, so an incoming challenge can
  /// carry our own name. Never present that name as the challenger's.
  static func challengerName(_ challenge: LichessChallenge, username: String) -> String? {
    challenge.opponent.caseInsensitiveCompare(username) == .orderedSame ? nil : challenge.opponent
  }

  /// The newest seek or challenge problem, until a later action replaces it.
  static func problem(in events: [LichessEvent]) -> (id: UUID, message: String)? {
    let failures = [
      "Seek ended": "",
      "Challenge failed": "Couldn’t send the challenge. ",
      "Challenge response failed": "Couldn’t answer the challenge. ",
      "Challenge cancel failed": "Couldn’t cancel the challenge. ",
    ]
    let resolutions: Set = [
      "Searching rapid", "Seek canceled", "Game started", "Challenge sent", "Challenge canceled",
      "Challenge accepted", "Challenge declined", "Challenge accepted requested",
      "Challenge declined requested",
    ]
    guard let event = events.first(where: { failures[$0.title] != nil || resolutions.contains($0.title) }),
          let prefix = failures[event.title] else { return nil }
    return (event.id, prefix + event.detail)
  }
}

/// The last finished game, worded for the Home slot.
struct HomeLastGame: Equatable {
  var opponent: String
  var title: String
  var detail: String

  init(_ game: LichessResponse.RecentGame, username: String) {
    let isWhite = game.players.white.user?.id == username.lowercased()
    let other = isWhite ? game.players.black : game.players.white
    opponent = other.user?.name ?? other.aiLevel.map { "Stockfish level \($0)" } ?? "Anonymous"

    if let winner = game.winner {
      title = (winner == "white") == isWhite ? "You beat \(opponent)" : "\(opponent) beat you"
    } else if ["draw", "stalemate", "outoftime", "timeout", "insufficientMaterialClaim"].contains(game.status) {
      title = "You drew with \(opponent)"
    } else if game.status == "aborted" || game.status == "noStart" {
      title = "Game with \(opponent) was aborted"
    } else {
      title = "Your game with \(opponent)"
    }

    var parts: [String] = []
    if let clock = game.clock {
      let minutes = clock.initial % 60 == 0 ? "\(clock.initial / 60)" : "\(clock.initial)s"
      parts.append("\(minutes)+\(clock.increment)")
    } else if let days = game.daysPerTurn {
      parts.append(days == 1 ? "1 day per move" : "\(days) days per move")
    }
    parts.append(game.rated ? "Rated" : "Casual")
    detail = parts.joined(separator: " · ")
  }
}
