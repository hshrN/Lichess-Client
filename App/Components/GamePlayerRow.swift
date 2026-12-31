import SwiftUI

/// Name, colour and the clock: the server's last report, or an estimate counting from it.
struct GamePlayerRow: View {
  var name: String
  var isMe: Bool
  var colorName: String
  var note: String?
  /// `nil` until the live game state has arrived, or when Lichess gave no time.
  var seconds: Int?
  var speed: String
  var isToMove: Bool
  var isStale: Bool
  var isRunning = false

  @Environment(\.colorScheme) private var scheme

  var body: some View {
    HStack(spacing: TactileTheme.Space.s3) {
      HomeAvatar(name: name, size: TactileTheme.Size.Avatar.player)
      VStack(alignment: .leading, spacing: 2) {
        Text(name)
          .tactileText(TactileTheme.TypeScale.headline)
          .foregroundStyle(TactileTheme.Colors.ink(scheme))
        Text(note.map { "\(colorName) · \($0)" } ?? colorName)
          .tactileText(TactileTheme.TypeScale.caption)
          .foregroundStyle(TactileTheme.Colors.ink2(scheme))
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityElement(children: .combine)
      clock
    }
    .frame(minHeight: 52)
  }

  private var urgency: GameState.Urgency {
    guard isToMove, !isStale, let seconds else { return .normal }
    return GameState.urgency(seconds: seconds, speed: speed)
  }

  private var clockColors: (fill: TactilePair, ink: TactilePair) {
    let colors = TactileTheme.Colors.self
    guard isToMove, !isStale else { return (colors.well, colors.ink2) }
    switch urgency {
    case .normal: return (colors.wellAccent, colors.wellAccentInk)
    case .low: return (colors.wellWarn, colors.wellWarnInk)
    case .critical: return (colors.wellDanger, colors.wellDangerInk)
    }
  }

  private var clock: some View {
    Text(seconds.map(GameState.clockText) ?? "–:––")
      .font(.system(size: TactileTheme.TypeScale.clock.size, weight: .semibold).monospacedDigit())
      .foregroundStyle(clockColors.ink(scheme))
      .lineLimit(1)
      .fixedSize()
      .padding(.horizontal, TactileTheme.Space.s3)
      .frame(minWidth: 92, minHeight: 42)
      .tactileWell(clockColors.fill, radius: TactileTheme.Radius.clock)
      .opacity(isStale ? 0.55 : 1)
      .accessibilityLabel(isMe ? "Your clock" : "\(name)’s clock")
      .accessibilityValue(
        GameState.clockValue(
          seconds: seconds, isRunning: isRunning, isStale: isStale, isToMove: isToMove, urgency: urgency))
      .accessibilityAddTraits(isRunning ? .updatesFrequently : [])
  }

}
