import SwiftUI

/// A large time key. While seeking, the chosen key stays held and doubles as Cancel.
struct HomeTimeKey: View {
  var preset: SeekPreset
  var isSeeking: Bool
  var seekStarted: Date?
  var action: () -> Void

  @Environment(\.colorScheme) private var scheme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    TimelineView(.periodic(from: seekStarted ?? .now, by: 1)) { context in
      let elapsed = seekStarted.map { max(0, Int(context.date.timeIntervalSince($0))) }

      Button(action: action) {
        HStack(spacing: TactileTheme.Space.s3) {
          VStack(alignment: .leading, spacing: TactileTheme.Space.s2) {
            clock
            if isSeeking {
              Text("Finding an opponent" + (elapsed.map { " · \(HomeState.elapsed($0))" } ?? ""))
                .tactileText(TactileTheme.TypeScale.labelSmall)
                .monospacedDigit()
            }
          }
          Spacer(minLength: 0)
          if isSeeking {
            Text("Cancel")
              .tactileText(TactileTheme.TypeScale.label)
              .foregroundStyle(TactileTheme.Colors.ink(scheme))
          } else {
            Image(systemName: "arrow.right")
              .font(.system(size: 20))
              .foregroundStyle(TactileTheme.Colors.ink2(scheme))
          }
        }
      }
      .buttonStyle(TactileKeyStyle(variant: isSeeking ? .chosen : .standard, size: .hero, isHeld: isSeeking))
      .overlay(alignment: .bottom) {
        if isSeeking { progressLine }
      }
      .accessibilityLabel(isSeeking
        ? "Finding an opponent" + (elapsed.map { ", \($0) seconds" } ?? "") + ". Cancel search"
        : HomeState.accessibilityLabel(for: preset))
    }
  }

  private var clock: some View {
    HStack(spacing: 2) {
      Text("\(preset.time ?? 0)")
      Text("+").foregroundStyle(TactileTheme.Colors.ink3(scheme))
      Text("\(preset.increment ?? 0)")
    }
    .tactileText(TactileTheme.Size.KeyHero.label)
    // Geist's digits sit low in a line box of exactly one em.
    .offset(y: -3)
    // The display digits are already large enough; the handoff keeps them fixed.
    .dynamicTypeSize(...DynamicTypeSize.large)
  }

  private var progressLine: some View {
    GeometryReader { proxy in
      TimelineView(.animation(paused: reduceMotion)) { context in
        let period = Double(TactileTheme.Motion.searchingBar.milliseconds) / 1000
        let phase = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
        let width = proxy.size.width * 0.38
        ZStack(alignment: .leading) {
          Capsule().fill(TactileTheme.Colors.accent(scheme).opacity(0.15))
          Capsule()
            .fill(TactileTheme.Colors.accent(scheme))
            .frame(width: width)
            .offset(x: reduceMotion ? 0 : phase * (proxy.size.width + width) - width)
        }
        .clipShape(.capsule)
      }
    }
    .frame(height: 3)
    .padding(.horizontal, 18)
    // Sits on the held face, just above the slab.
    .padding(.bottom, 2)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}
