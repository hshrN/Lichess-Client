import ChessKit
import SwiftUI

/// F2 Pieces and board, with a board you can try offline.
struct BoardAppearanceView: View {
  @AppStorage(AppPreferences.pieceThemeKey) private var pieceThemeRawValue = AppPreferences.defaultPieceTheme.rawValue
  @AppStorage(AppPreferences.boardStyleKey) private var boardStyleRawValue = AppPreferences.defaultBoardStyle.rawValue

  @Environment(\.colorScheme) private var scheme

  private var pieceTheme: PieceTheme { PieceTheme(rawValue: pieceThemeRawValue) ?? AppPreferences.defaultPieceTheme }

  var body: some View {
    SettingsPage(title: "Pieces and board") {
      ChessBoardPreviewView()

      SettingsLabel(text: "Pieces")
      LazyVGrid(
        columns: [GridItem(.adaptive(minimum: 76), spacing: TactileTheme.Space.s3)],
        spacing: TactileTheme.Space.s3
      ) {
        ForEach(PieceTheme.allCases) { theme in
          pieceTile(theme)
        }
      }

      SettingsLabel(text: "Board")
      BoardStylePicker(rawValue: $boardStyleRawValue)

      if pieceTheme == .porcelain {
        Text(Licences.cburnettCredit)
          .tactileText(TactileTheme.TypeScale.caption)
          .foregroundStyle(TactileTheme.Colors.ink2(scheme))
          .padding(.top, TactileTheme.Space.s2)
      }
    }
  }

  private func pieceTile(_ theme: PieceTheme) -> some View {
    let isSelected = theme == pieceTheme
    let knight = ChessAssetImage.uiImage(
      theme: theme, imageName: theme.imageName(for: Piece(.knight, color: .white, square: .b1)))

    return VStack(spacing: TactileTheme.Space.s1) {
      Button {
        pieceThemeRawValue = theme.rawValue
      } label: {
        Group {
          if let knight {
            Image(uiImage: knight.withRenderingMode(.alwaysOriginal)).resizable().scaledToFit()
          } else {
            Text("♘").font(.title)
          }
        }
        .frame(width: 40, height: 40)
      }
      .buttonStyle(TactileKeyStyle(variant: isSelected ? .chosen : .standard, size: .tile, isHeld: isSelected))
      .accessibilityLabel("\(theme.title) pieces")
      .accessibilityAddTraits(isSelected ? .isSelected : [])
      Text(theme.title)
        .tactileText(TactileTheme.TypeScale.caption)
        .foregroundStyle((isSelected ? TactileTheme.Colors.chosenInk : TactileTheme.Colors.ink2)(scheme))
        .accessibilityHidden(true)
    }
  }
}
