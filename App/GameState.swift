import ChessKit
import Foundation

/// What the game screen says, derived only from values the model already holds.
enum GameState {
  enum Urgency: Equatable { case normal, low, critical }

  /// Lichess reports `created` before the first move; every other status but `started` is over.
  static func isOver(_ status: String) -> Bool { status != "started" && status != "created" }

  /// The model stores clocks as `MM:SS`, where minutes may run past sixty.
  static func seconds(in clock: String) -> Int? {
    let parts = clock.split(separator: ":").map { Int($0) }
    guard parts.count == 2, let minutes = parts[0], let seconds = parts[1] else { return nil }
    return minutes * 60 + seconds
  }

  static func clockText(_ seconds: Int) -> String {
    if seconds >= 86_400 {
      let days = seconds / 86_400
      return days == 1 ? "1 day" : "\(days) days"
    }
    if seconds >= 3_600 {
      return String(format: "%d:%02d:%02d", seconds / 3_600, seconds / 60 % 60, seconds % 60)
    }
    return String(format: "%d:%02d", seconds / 60, seconds % 60)
  }

  static func spokenClock(_ seconds: Int) -> String {
    Duration.seconds(seconds).formatted(.units(allowed: [.days, .hours, .minutes, .seconds], width: .wide))
  }

  /// What VoiceOver reads for a clock. A counting clock is called an estimate.
  static func clockValue(seconds: Int?, isRunning: Bool, isStale: Bool, isToMove: Bool, urgency: Urgency) -> String {
    guard let seconds else { return "Not available" }
    let time = spokenClock(seconds)
    let value: String
    if isStale {
      value = "\(time) at the last update, stopped updating"
    } else if isRunning {
      value = "About \(time), estimated, running"
    } else {
      value = "\(time) at the last update, \(isToMove ? "not counting down" : "waiting")"
    }
    switch urgency {
    case .normal: return value
    case .low: return value + ", low"
    case .critical: return value + ", critically low"
    }
  }

  static func urgency(seconds: Int, speed: String) -> Urgency {
    if speed.hasPrefix("Correspondence") { return .normal }
    if seconds <= 20 { return .critical }
    return seconds <= 60 ? .low : .normal
  }

  /// The model logs a game stream outage and then `Board ready` once `gameFull` arrives again.
  static func isReconnecting(_ events: [LichessEvent]) -> Bool {
    let marker = events.first {
      ["Game stream reconnecting", "Board ready", "Game started"].contains($0.title)
    }
    return marker?.title == "Game stream reconnecting"
  }

  /// Names a winner only when Lichess sent one, or the board shows checkmate.
  static func result(
    status: String, winner: Piece.Color? = nil, boardState: Board.State, myColor: Piece.Color, opponent: String
  ) -> (title: String, detail: String) {
    var winner = winner
    if winner == nil, status == "mate", case .checkmate(let loser) = boardState { winner = loser.opposite }
    let outcome = winner.map { $0 == myColor ? "You won" : "\(opponent) won" }
    let loser = winner.map { $0 == myColor ? opponent : "You" }
    let title = outcome ?? "Game over"
    switch status {
    case "mate": return (title, "Checkmate")
    case "draw": return ("Draw", "The game was drawn")
    case "stalemate": return ("Draw", "Stalemate")
    case "insufficientMaterialClaim": return ("Draw", "Insufficient material")
    case "resign": return (title, "\(loser ?? "A player") resigned")
    case "outoftime": return (title, loser.map { "\($0) ran out of time" } ?? "Time ran out")
    case "timeout": return (title, "\(loser ?? "A player") left the game")
    case "aborted": return ("Game aborted", "No result")
    case "noStart": return (title, loser.map { "\($0) never made a move" } ?? "The game never started")
    default: return (title, "Finished on Lichess")
    }
  }

  struct Ply: Equatable, Identifiable {
    var id: Int
    var number: String?
    var text: String
  }

  /// Standard notation when replaying from the usual start reproduces the board on screen.
  /// A custom starting position can't be replayed here, so it keeps the server's move codes.
  static func history(moves: [String], board: Board) -> [Ply] {
    var replay = Board()
    var notation: [String] = []
    for uci in moves {
      guard let move = LichessBoardPositionBuilder.apply(uciMove: uci, to: &replay) else { break }
      notation.append(move.san)
    }
    let placed: (Board) -> Set<String> = { board in
      Set(board.position.pieces.map { "\($0.color)\($0.kind)\($0.square.notation)" })
    }
    guard notation.count == moves.count, placed(replay) == placed(board) else {
      return moves.enumerated().map { Ply(id: $0.offset, text: $0.element) }
    }
    return notation.enumerated().map {
      Ply(id: $0.offset, number: $0.offset.isMultiple(of: 2) ? "\($0.offset / 2 + 1)." : nil, text: $0.element)
    }
  }

  /// "knight to f6", for VoiceOver.
  static func spokenMove(_ uci: String, board: Board) -> String? {
    guard uci.count >= 4 else { return nil }
    let square = String(uci.dropFirst(2).prefix(2))
    return board.position.piece(at: Square(square)).map { "\($0.kind.description) to \(square)" }
  }
}
