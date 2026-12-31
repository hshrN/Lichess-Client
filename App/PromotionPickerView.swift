import ChessKit
import SwiftUI

struct PromotionPickerView: View {
  var color: Piece.Color
  var onSelect: (PromotionPieceOption) -> Void
  var onCancel: () -> Void
  /// Set when the keys stand on the promotion file of a board; `nil` lays them out in a sheet.
  var columnSquare: CGFloat?
  var growsDownward = true

  @AppStorage(AppPreferences.pieceThemeKey) private var pieceThemeRawValue = AppPreferences.defaultPieceTheme.rawValue

  var body: some View {
    if let columnSquare {
      column(square: columnSquare)
    } else {
      sheet
    }
  }

  /// Queen is nearest the promotion square, Cancel furthest.
  private func column(square: CGFloat) -> some View {
    let options = PromotionPieceOption.allCases
    return VStack(spacing: 0) {
      if !growsDownward { cancelKey(square: square) }
      ForEach(growsDownward ? Array(options) : options.reversed()) { option in
        Button {
          onSelect(option)
        } label: {
          pieceImage(for: option).frame(width: square - 8, height: square - 8)
        }
        .buttonStyle(PromotionKeyStyle(length: square))
        .accessibilityLabel(option.title)
      }
      if growsDownward { cancelKey(square: square) }
    }
  }

  private func cancelKey(square: CGFloat) -> some View {
    Button(action: onCancel) {
      Image(systemName: "xmark").font(.system(size: 17, weight: .semibold))
    }
    .buttonStyle(PromotionKeyStyle(length: square))
    .accessibilityLabel("Cancel promotion")
  }

  private var sheet: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("Choose Promotion")
        .font(.headline)

      HStack(spacing: 10) {
        ForEach(PromotionPieceOption.allCases) { option in
          Button {
            onSelect(option)
          } label: {
            VStack(spacing: 8) {
              pieceImage(for: option)
                .frame(width: 36, height: 36)
              Text(option.title)
                .font(.caption.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
          }
          .buttonStyle(.borderedProminent)
        }
      }

      Button("Cancel") {
        onCancel()
      }
      .buttonStyle(.bordered)
    }
    .padding(18)
  }

  @ViewBuilder
  private func pieceImage(for option: PromotionPieceOption) -> some View {
    if let image = ChessAssetImage.uiImage(theme: pieceTheme, imageName: imageName(for: option)) {
      Image(uiImage: image.withRenderingMode(.alwaysOriginal))
        .resizable()
        .renderingMode(.original)
        .interpolation(.high)
        .scaledToFit()
    } else {
      Text(symbol(for: option))
        .font(.system(size: 28, weight: .semibold))
    }
  }

  private var pieceTheme: PieceTheme {
    PieceTheme(rawValue: pieceThemeRawValue) ?? AppPreferences.defaultPieceTheme
  }

  private func symbol(for option: PromotionPieceOption) -> String {
    switch (color, option) {
    case (.white, .queen): "♕"
    case (.white, .rook): "♖"
    case (.white, .bishop): "♗"
    case (.white, .knight): "♘"
    case (.black, .queen): "♛"
    case (.black, .rook): "♜"
    case (.black, .bishop): "♝"
    case (.black, .knight): "♞"
    default: "♕"
    }
  }

  private func imageName(for option: PromotionPieceOption) -> String {
    let prefix = color == .white ? "w" : "b"
    let suffix: String
    switch option {
    case .queen:
      suffix = "Q"
    case .rook:
      suffix = "R"
    case .bishop:
      suffix = "B"
    case .knight:
      suffix = "N"
    }
    return "\(prefix)\(suffix)"
  }
}

private struct PromotionKeyStyle: ButtonStyle {
  var length: CGFloat
  @Environment(\.colorScheme) private var scheme

  func makeBody(configuration: Configuration) -> some View {
    let shape = RoundedRectangle(cornerRadius: 10)
    configuration.label
      .foregroundStyle(TactileTheme.Colors.ink(scheme))
      .frame(width: length - 2, height: length - 4)
      .background(TactileTheme.Colors.keyFace(scheme), in: shape)
      .offset(y: configuration.isPressed ? 2 : 0)
      .background { shape.fill(TactileTheme.Colors.keySide(scheme)).offset(y: 3) }
      .frame(width: length, height: length)
      .contentShape(.rect)
  }
}
