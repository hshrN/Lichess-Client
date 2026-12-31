import SwiftUI

/// A raised key: a flat face over a solid side. Pressing moves the face down into it.
struct TactileKeyStyle: ButtonStyle {
  enum Variant {
    case standard
    case primary
  }

  var variant = Variant.standard
  /// Keeps the key down while its action is in progress.
  var isHeld = false

  func makeBody(configuration: Configuration) -> some View {
    TactileKeyBody(configuration: configuration, variant: variant, isHeld: isHeld)
  }
}

private struct TactileKeyBody: View {
  let configuration: ButtonStyle.Configuration
  let variant: TactileKeyStyle.Variant
  let isHeld: Bool

  @Environment(\.colorScheme) private var scheme
  @Environment(\.isEnabled) private var isEnabled
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var isDown: Bool { configuration.isPressed || isHeld }
  private var depth: CGFloat { TactileTheme.Size.KeyLarge.depth }
  private var shape: RoundedRectangle {
    RoundedRectangle(cornerRadius: TactileTheme.Size.KeyLarge.radius)
  }

  var body: some View {
    let isPrimary = variant == .primary
    let colors = TactileTheme.Colors.self
    let face = (isPrimary ? colors.primaryFace : colors.keyFace)(scheme)
    let side = (isPrimary ? colors.primarySide : colors.keySide)(scheme)
    let ring = (isPrimary ? colors.primaryRing : colors.keyRing)(scheme)
    let highlight = (isPrimary ? colors.primaryHl : colors.keyHl)(scheme)
    let contact = (isPrimary ? colors.primaryContact : colors.keyContact)(scheme)
    let ambient = (isPrimary ? colors.primaryAmbient : colors.keyAmbient)(scheme)
    let ink = (isPrimary ? colors.inkOnAccent : colors.ink)(scheme)

    configuration.label
      .tactileText(TactileTheme.Size.KeyLarge.label)
      .foregroundStyle(ink)
      .multilineTextAlignment(.center)
      .padding(.horizontal, 18)
      .padding(.vertical, TactileTheme.Space.s2)
      .frame(maxWidth: .infinity, minHeight: TactileTheme.Size.KeyLarge.height)
      .background {
        shape.fill(face)
          .overlay {
            shape.strokeBorder(
              LinearGradient(colors: [highlight, .clear], startPoint: .top, endPoint: .center),
              lineWidth: 1)
          }
          .overlay { shape.stroke(ring, lineWidth: 1) }
          // Reduce Motion keeps the press visible through colour instead of travel.
          .brightness(configuration.isPressed && reduceMotion ? -0.08 : 0)
      }
      .offset(y: isDown && !reduceMotion ? TactileTheme.Depth.pressedOffset(depth) : 0)
      .background {
        shape.fill(side)
          .overlay { shape.stroke(ring, lineWidth: 1) }
          .shadow(color: contact, radius: isDown ? 1 : 1.5, y: isDown ? 1 : 2)
          .shadow(color: isDown ? .clear : ambient, radius: 7, y: 6)
          .offset(y: depth)
      }
      .padding(.bottom, depth)
      .contentShape(shape)
      .opacity(isEnabled ? 1 : 0.45)
      .animation(
        reduceMotion
          ? nil
          : (isDown ? TactileTheme.Motion.press : TactileTheme.Motion.release).animation,
        value: isDown)
      .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, pressed in pressed }
  }
}

private struct TactileKeyPreview: View {
  var body: some View {
    VStack(spacing: 12) {
      Button("Sign in with Lichess") {}.buttonStyle(TactileKeyStyle(variant: .primary))
      Button("Create a free Lichess account") {}.buttonStyle(TactileKeyStyle())
      Button("Disabled") {}.buttonStyle(TactileKeyStyle()).disabled(true)
    }
    .padding(20)
    .frame(maxHeight: .infinity)
    .background(TactilePreviewCanvas())
  }
}

struct TactilePreviewCanvas: View {
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    TactileTheme.Colors.bg(scheme).ignoresSafeArea()
  }
}

#Preview("Keys, light") { TactileKeyPreview().preferredColorScheme(.light) }
#Preview("Keys, dark") { TactileKeyPreview().preferredColorScheme(.dark) }
