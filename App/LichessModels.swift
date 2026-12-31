import Foundation

enum ClientSection: String, CaseIterable, Identifiable {
  case game
  case settings

  var id: String { rawValue }

  var title: String {
    switch self {
    case .game: "Game"
    case .settings: "Token"
    }
  }

  var systemImage: String {
    switch self {
    case .game: "checkerboard.rectangle"
    case .settings: "key"
    }
  }
}

enum StreamConnectionState: String {
  case disconnected
  case preview
  case connected
  case reconnecting

  var title: String {
    switch self {
    case .disconnected: "Disconnected"
    case .preview: "Preview"
    case .connected: "Connected"
    case .reconnecting: "Reconnecting"
    }
  }
}

enum AppearanceMode: String, CaseIterable, Identifiable {
  case system
  case light
  case dark

  var id: String { rawValue }

  var title: String {
    switch self {
    case .system: "System"
    case .light: "Light"
    case .dark: "Dark"
    }
  }
}

enum ChatRoom: String, CaseIterable, Identifiable {
  case player
  case spectator

  var id: String { rawValue }

  var title: String {
    switch self {
    case .player: "Player"
    case .spectator: "Spectator"
    }
  }
}

enum ChallengeStatus: String {
  case pending
  case accepted
  case declined
  case canceled

  var title: String {
    switch self {
    case .pending: "Pending"
    case .accepted: "Accepted"
    case .declined: "Declined"
    case .canceled: "Canceled"
    }
  }
}

enum ChallengeDeclineReason: String, CaseIterable, Identifiable {
  case generic
  case later
  case tooFast
  case tooSlow
  case timeControl
  case rated
  case casual
  case standard
  case variant
  case noBot
  case onlyBot

  var id: String { rawValue }
}

enum SeekColor: String, CaseIterable, Identifiable {
  case random
  case white
  case black

  var id: String { rawValue }

  var title: String {
    switch self {
    case .random: "Random"
    case .white: "White"
    case .black: "Black"
    }
  }
}

struct LichessBotPlayer: Identifiable {
  var id: String
  var username: String
  var rating: Int?
  var online: Bool
  var title: String

  static var samples: [LichessBotPlayer] {
    [
      LichessBotPlayer(id: "maia5", username: "maia5", rating: 1860, online: true, title: "BOT"),
      LichessBotPlayer(id: "bot950", username: "bot950", rating: 950, online: true, title: "BOT")
    ]
  }
}

struct LichessFollowedPlayer: Identifiable {
  var id: String
  var username: String
  var rapidRating: Int?
  var online: Bool
  var url: String

  static var samples: [LichessFollowedPlayer] {
    [
      LichessFollowedPlayer(id: "bobby", username: "bobby", rapidRating: 1751, online: true, url: "https://lichess.org/@/bobby"),
      LichessFollowedPlayer(id: "mary", username: "mary", rapidRating: 1021, online: true, url: "https://lichess.org/@/mary"),
      LichessFollowedPlayer(id: "aaron", username: "aaron", rapidRating: 797, online: false, url: "https://lichess.org/@/aaron")
    ]
  }
}

struct LichessGame {
  var id: String
  var opponent: String
  /// `nil` when Lichess gave none.
  var opponentRating: Int?
  var myColor: String
  var speed: String
  var status: String
  var whiteTime: String
  var blackTime: String
  var isMyTurn: Bool
  var lastMove: String
  var moves: [String]
  var chat: [ChatLine]

  static var sample: LichessGame {
    LichessGame(
      id: "BEOucQJo",
      opponent: "mary",
      opponentRating: 1021,
      myColor: "White",
      speed: "Rapid 15+0",
      status: "started",
      whiteTime: "15:00",
      blackTime: "15:00",
      isMyTurn: true,
      lastMove: "",
      moves: [],
      chat: [
        ChatLine(user: "lichess", text: "Good luck, have fun.", room: .player),
        ChatLine(user: "mary", text: "Hi!", room: .player)
      ]
    )
  }

  init(
    id: String,
    opponent: String,
    opponentRating: Int?,
    myColor: String,
    speed: String,
    status: String,
    whiteTime: String,
    blackTime: String,
    isMyTurn: Bool,
    lastMove: String,
    moves: [String],
    chat: [ChatLine]
  ) {
    self.id = id
    self.opponent = opponent
    self.opponentRating = opponentRating
    self.myColor = myColor
    self.speed = speed
    self.status = status
    self.whiteTime = whiteTime
    self.blackTime = blackTime
    self.isMyTurn = isMyTurn
    self.lastMove = lastMove
    self.moves = moves
    self.chat = chat
  }
}

enum ChallengeDirection {
  case incoming, outgoing
}

extension IncomingChallenge {
  /// Which side of the challenge `username` is on. `nil` when the event does not settle it.
  func side(for username: String) -> ChallengeDirection? {
    func isAccount(_ user: ChallengeUser?) -> Bool {
      !username.isEmpty && user?.name.caseInsensitiveCompare(username) == .orderedSame
    }
    let sentByAccount = isAccount(challenger)
    let sentToAccount = isAccount(destUser)
    if sentByAccount && sentToAccount { return nil }
    switch direction {
    case "in":
      let sentElsewhere = !username.isEmpty && destUser != nil && !sentToAccount
      return sentByAccount || sentElsewhere ? nil : .incoming
    case "out":
      let sentBySomeoneElse = !username.isEmpty && !sentByAccount
      return sentToAccount || sentBySomeoneElse ? nil : .outgoing
    case nil:
      if sentToAccount { return .incoming }
      return sentByAccount ? .outgoing : nil
    default:
      return nil
    }
  }

  /// The other player, seen from `side`. An open link has nobody on the other side yet.
  func opponent(on side: ChallengeDirection) -> ChallengeUser? {
    side == .incoming ? challenger : destUser
  }
}

struct LichessChallenge: Identifiable {
  var id: String
  var direction: ChallengeDirection
  /// The other player, never the signed-in account.
  var opponent: String
  var rating: Int?
  var control: String
  var rated: Bool
  var status: ChallengeStatus

  static var samples: [LichessChallenge] {
    [
      LichessChallenge(id: "c1", direction: .incoming, opponent: "bobby", rating: 1751, control: "15+10 Rapid", rated: false, status: .pending),
      LichessChallenge(id: "c2", direction: .incoming, opponent: "aaron", rating: 797, control: "3 days", rated: true, status: .pending)
    ]
  }
}

struct LichessEvent: Identifiable {
  var id = UUID()
  var title: String
  var detail: String
  var systemImage: String

  static var samples: [LichessEvent] {
    [
      LichessEvent(title: "Game stream", detail: "Waiting for gameFull event.", systemImage: "dot.radiowaves.left.and.right"),
      LichessEvent(title: "Board API", detail: "Rapid, Classical, and Correspondence are ready.", systemImage: "checkerboard.shield")
    ]
  }
}

struct ChatLine: Identifiable {
  var id = UUID()
  var user: String
  var text: String
  var room: ChatRoom
}

struct SeekPreset: Hashable, Identifiable {
  var id: String { title }
  var title: String
  var time: Int?
  var increment: Int?
  var days: Int?
  var rated: Bool
  var color: SeekColor

  static var defaults: [SeekPreset] {
    [
      SeekPreset(title: "Rapid 10+5", time: 10, increment: 5, days: nil, rated: false, color: .random),
      SeekPreset(title: "Rapid 15+10", time: 15, increment: 10, days: nil, rated: false, color: .random),
      SeekPreset(title: "Rapid 25+10", time: 25, increment: 10, days: nil, rated: true, color: .random)
    ]
  }
}


struct BoardSquare: Hashable {
  var file: Int
  var rank: Int

  var id: String { uci }

  var uci: String {
    let fileName = String(UnicodeScalar(97 + file) ?? "a")
    return "\(fileName)\(rank + 1)"
  }
}

// Finite REST responses. The board and event streams keep their own models.
enum LichessResponse {
  struct UserStatus: Decodable, Sendable {
    let id: String
    let name: String
    let online: Bool?
    let playing: Bool?
    let playingId: String?
  }

  struct OpenChallenge: Decodable, Sendable {
    let id: String
    let url: URL
    let urlWhite: URL
    let urlBlack: URL
  }

  struct AIGame: Decodable, Sendable {
    let id: String
    let player: String?
  }

  struct Playing: Decodable, Sendable {
    struct Game: Decodable, Sendable {
      struct Opponent: Decodable, Sendable {
        let id: String?
        let username: String?
        let rating: Int?
        let ai: Int?
      }

      let gameId: String
      let opponent: Opponent
      let color: String
      let isMyTurn: Bool
      let secondsLeft: Int?
    }

    let nowPlaying: [Game]
  }

  struct RecentGame: Decodable, Sendable {
    struct Player: Decodable, Sendable {
      struct User: Decodable, Sendable { let id: String; let name: String }
      let user: User?
      let aiLevel: Int?
    }
    struct Players: Decodable, Sendable { let white: Player; let black: Player }
    struct Clock: Decodable, Sendable { let initial: Int; let increment: Int }

    let id: String
    let players: Players
    let status: String
    let winner: String?
    let rated: Bool
    let clock: Clock?
    let daysPerTurn: Int?
  }

  struct Crosstable: Decodable, Sendable {
    let users: [String: Double]
    let nbGames: Int
  }

  // Standalone daily training material; never used by an active game's board.
  struct DailyPuzzle: Decodable, Sendable {
    struct Game: Decodable, Sendable { let id: String; let pgn: String }
    struct Puzzle: Decodable, Sendable {
      let id: String
      let rating: Int
      let initialPly: Int
      let solution: [String]
      let themes: [String]
    }
    let game: Game
    let puzzle: Puzzle
  }

  struct PuzzleDashboard: Decodable, Sendable {
    struct Results: Decodable, Sendable {
      let nb: Int
      let firstWins: Int
      let replayWins: Int
      let performance: Int
      let puzzleRatingAvg: Int
    }
    struct Theme: Decodable, Sendable { let theme: String; let results: Results }
    let days: Int
    let global: Results
    let themes: [String: Theme]
  }
}
