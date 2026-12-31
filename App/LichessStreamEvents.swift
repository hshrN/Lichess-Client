import Foundation

struct EventEnvelope: Decodable {
  var type: String
}

struct GameStartEvent: Decodable {
  var game: StartedGame
}

struct GameFinishEvent: Decodable {
  var game: FinishedGame
}

struct StartedGame: Decodable {
  var gameId: String
  var color: String
  var lastMove: String?
  var speed: String
  var status: Status?
  var opponent: Opponent
  var isMyTurn: Bool
  var secondsLeft: Int?
}

struct FinishedGame: Decodable {
  var gameId: String
}

struct GameFullEvent: Decodable {
  var id: String
  var initialFen: String
  var speed: String
  var white: GamePlayer
  var black: GamePlayer
  var clock: GameClock?
  var daysPerTurn: Int?
  var state: GameStateEvent
}

/// Lichess omits the name for its AI and for anonymous players.
struct GamePlayer: Decodable {
  var name: String?
  var rating: Int?
  var aiLevel: Int?

  var displayName: String { name ?? aiLevel.map { "Lichess AI level \($0)" } ?? "Anonymous" }
}

struct GameClock: Decodable {
  var initial: Int
  var increment: Int
}

struct GameStateEvent: Decodable {
  var type: String?
  var moves: String
  var wtime: Int?
  var btime: Int?
  var status: String
  /// `white` or `black`, only when the game has a winner.
  var winner: String?
  // Pending offers. Lichess leaves a flag out when there is none.
  var wdraw: Bool?
  var bdraw: Bool?
  var wtakeback: Bool?
  var btakeback: Bool?
}

struct ChatLineEvent: Decodable {
  var username: String
  var text: String
  var room: String

  enum CodingKeys: String, CodingKey {
    case username = "username"
    case text
    case room
  }
}

struct OpponentGoneEvent: Decodable {
  var gone: Bool
  var claimWinInSeconds: Int?
  var claimDrawInSeconds: Int?
}

struct Status: Decodable {
  var name: String
}

struct Opponent: Decodable {
  var id: String?
  var username: String?
  var rating: Int?
}

struct ChallengeEvent: Decodable {
  var challenge: IncomingChallenge
}

struct IncomingChallenge: Decodable {
  var id: String
  var rated: Bool
  var challenger: ChallengeUser
  var destUser: ChallengeUser?
  var timeControl: ChallengeTimeControl?
  /// `in` or `out`. Lichess does not always send it.
  var direction: String?
}

struct ChallengeUser: Decodable {
  var name: String
  var rating: Int?
}

struct ChallengeTimeControl: Decodable {
  var show: String
}

/// `challengeCreate` documents the challenge itself as the body (`ChallengeJson`). The older
/// wrapped form is still accepted.
struct ChallengeCreateResponse: Decodable {
  var challenge: CreatedChallenge

  private enum CodingKeys: String, CodingKey { case challenge }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    challenge = try container.decodeIfPresent(CreatedChallenge.self, forKey: .challenge)
      ?? CreatedChallenge(from: decoder)
  }
}

struct CreatedChallenge: Decodable {
  var id: String
}
