import SwiftUI

/// A raised key: a flat face over a solid side. Pressing moves the face down into it.
struct TactileKeyStyle: ButtonStyle {
  enum Variant {
    case standard
    case primary
    /// Pale blue face and blue ink, for a selected or held key.
    case chosen
    /// Red face, only for confirming that a game is given up.
    case danger
  }

  enum Size {
    /// Full-width key with a text label.
    case large
    /// The tall Home time key. Its content sets its own type.
    case hero
    /// Compact pill; the visible face is 36 points and the touch target 44.
    case small
    /// Circular friend key.
    case round
    /// A 64 point selectable tile.
    case tile
  }

  var variant = Variant.standard
  var size = Size.large
  /// Keeps the key down while its action is in progress.
  var isHeld = false
  /// Replaces the face and ink, used by friend keys.
  var tint: (face: Color, ink: Color)?

  func makeBody(configuration: Configuration) -> some View {
    TactileKeyBody(configuration: configuration, style: self)
  }
}

private struct TactileKeyBody: View {
  let configuration: ButtonStyle.Configuration
  let style: TactileKeyStyle

  @Environment(\.colorScheme) private var scheme
  @Environment(\.isEnabled) private var isEnabled
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var isDown: Bool { configuration.isPressed || style.isHeld }

  private var depth: CGFloat {
    style.size == .small ? TactileTheme.Size.KeySmall.depth : TactileTheme.Size.KeyLarge.depth
  }

  private var shape: RoundedRectangle {
    switch style.size {
    case .large: RoundedRectangle(cornerRadius: TactileTheme.Size.KeyLarge.radius)
    case .tile: RoundedRectangle(cornerRadius: TactileTheme.Size.KeyTile.radius)
    case .hero: RoundedRectangle(cornerRadius: TactileTheme.Size.KeyHero.radius)
    case .small: RoundedRectangle(cornerRadius: TactileTheme.Size.KeySmall.radius)
    case .round: RoundedRectangle(cornerRadius: TactileTheme.Size.KeyRound.large / 2, style: .circular)
    }
  }

  @ViewBuilder private var label: some View {
    switch style.size {
    case .large:
      configuration.label
        .tactileText(TactileTheme.Size.KeyLarge.label)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 18)
        .padding(.vertical, TactileTheme.Space.s2)
        .frame(maxWidth: .infinity, minHeight: TactileTheme.Size.KeyLarge.height)
    case .hero:
      configuration.label
        .padding(.horizontal, TactileTheme.Space.s6)
        .padding(.vertical, TactileTheme.Space.s2)
        .frame(maxWidth: .infinity, minHeight: TactileTheme.Size.KeyHero.height)
    case .small:
      configuration.label
        .tactileText(TactileTheme.Size.KeySmall.label)
        .padding(.horizontal, TactileTheme.Space.s4)
        .padding(.vertical, TactileTheme.Space.s2)
        .frame(minHeight: TactileTheme.Size.KeySmall.height)
    case .round:
      configuration.label
        .frame(width: TactileTheme.Size.KeyRound.large, height: TactileTheme.Size.KeyRound.large)
    case .tile:
      configuration.label
        .frame(maxWidth: .infinity, minHeight: TactileTheme.Size.KeyTile.height)
    }
  }

  var body: some View {
    let isPrimary = style.variant == .primary
    let isChosen = style.variant == .chosen
    let isDanger = style.variant == .danger
    let colors = TactileTheme.Colors.self
    let face = style.tint?.face
      ?? (isPrimary ? colors.primaryFace : isDanger ? colors.dangerFace
        : isChosen ? colors.chosenFace : colors.keyFace)(scheme)
    let side = (isPrimary ? colors.primarySide : isDanger ? colors.dangerSide : colors.keySide)(scheme)
    let ring = (isPrimary ? colors.primaryRing : colors.keyRing)(scheme)
    let highlight = (isPrimary ? colors.primaryHl : colors.keyHl)(scheme)
    let contact = (isPrimary ? colors.primaryContact : colors.keyContact)(scheme)
    let ambient = (isPrimary ? colors.primaryAmbient : colors.keyAmbient)(scheme)
    let ink = style.tint?.ink
      ?? (isPrimary || isDanger ? colors.inkOnAccent : isChosen ? colors.chosenInk : colors.ink)(scheme)

    label
      .foregroundStyle(ink)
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
      .contentShape(Rectangle().inset(by: style.size == .small ? -2 : 0))
      // Fades the key as one piece, so the slab doesn't show through the face.
      .compositingGroup()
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
