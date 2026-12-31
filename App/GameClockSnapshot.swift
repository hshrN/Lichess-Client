import ChessKit
import Foundation

/// The clocks from one server message, and what the screen may show until the next one.
/// It only feeds the display: it never changes the game or the board, never calls a flag and
/// is never sent to Lichess.
struct GameClockSnapshot: Equatable {
  enum Control: Equatable { case realtime, correspondence, untimed }

  /// Lichess starts a game clock once each side has moved.
  static let pliesBeforeClockStarts = 2

  var gameID: String
  var whiteMillis: Int?
  var blackMillis: Int?
  /// The side whose time is passing on the server, or `nil` when none is or we can't tell.
  private(set) var running: Piece.Color?
  /// A monotonic reading, so changing the device's time or date can't move a clock.
  var receivedAt: ContinuousClock.Instant
  /// Set once the estimate stops: the connection dropped or the game finished.
  private(set) var heldAt: ContinuousClock.Instant?

  /// `sideToMove` is `nil` unless every move in the message could be replayed on the board.
  init(
    gameID: String, control: Control, state: GameStateEvent, sideToMove: Piece.Color?,
    plies: Int, receivedAt: ContinuousClock.Instant
  ) {
    self.gameID = gameID
    self.receivedAt = receivedAt
    whiteMillis = control == .untimed ? nil : Self.valid(state.wtime)
    blackMillis = control == .untimed ? nil : Self.valid(state.btime)
    let ticking = control == .realtime && state.status == "started"
      && plies >= Self.pliesBeforeClockStarts && whiteMillis != nil && blackMillis != nil
    running = ticking ? sideToMove : nil
  }

  /// Lichess sends the largest 32-bit integer for a side that has no clock.
  private static func valid(_ millis: Int?) -> Int? {
    millis.flatMap { $0 >= 0 && $0 < Int(Int32.max) ? $0 : nil }
  }

  mutating func hold(at now: ContinuousClock.Instant) {
    if heldAt == nil { heldAt = now }
  }

  func millis(for color: Piece.Color, at now: ContinuousClock.Instant) -> Int? {
    guard let millis = color == .white ? whiteMillis : blackMillis else { return nil }
    guard color == running else { return millis }
    let elapsed = Int((heldAt ?? now) - receivedAt, unit: .milliseconds(1))
    return max(millis - max(elapsed, 0), 0)
  }

  /// How long until this side's whole-second reading changes; `nil` when it won't.
  func delayUntilNextChange(for color: Piece.Color, at now: ContinuousClock.Instant) -> Duration? {
    guard color == running, heldAt == nil, let left = millis(for: color, at: now), left > 0 else { return nil }
    // A few milliseconds past the boundary, so waking early can't cause a busy loop.
    return .milliseconds(left % 1000 + 10)
  }
}

private extension Int {
  init(_ duration: Duration, unit: Duration) {
    self.init((duration / unit).rounded(.down))
  }
}

/// Waits between stream attempts. A 429 always waits the full minute Lichess asks for.
enum StreamRetry {
  static func delay(backoff: TimeInterval, statusCode: Int?) -> TimeInterval {
    statusCode == 429 ? max(backoff, 60) : backoff
  }
}

/// One side's clock as the screen should show it now.
struct ClockReading: Equatable {
  /// `nil` when Lichess gave no usable time.
  var seconds: Int?
  /// An estimate that is counting down from the last message.
  var isRunning: Bool
  /// The estimate has been paused, so it may be out of date.
  var isHeld: Bool
}
