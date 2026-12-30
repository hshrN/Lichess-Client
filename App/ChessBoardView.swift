import ChessKit
import SwiftUI

struct ChessBoardView: View {
  var state: ChessBoardState
  var isInteractionEnabled = true
  var syncingMessage: String?
  var onSelectSquare: (Square) -> Void

  @AppStorage(AppPreferences.pieceThemeKey) private var pieceThemeRawValue = PieceTheme.rhosgfx.rawValue
  @AppStorage(AppPreferences.boardStyleKey) private var boardStyleRawValue = BoardStyle.walnut.rawValue

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var pendingTap: (move: ChessBoardMoveHighlight, pieceCount: Int)?
  @State private var landing: LandingBeat?

  private struct LandingBeat: Equatable {
    let square: Square
    let isCapture: Bool
  }

  var body: some View {
    GeometryReader { proxy in
      let boardLength = min(proxy.size.width, proxy.size.height)
      let gutterLength = max(14, boardLength * 0.052)
      let squareLength = (boardLength - gutterLength * 2) / 8

      ZStack {
        boardStyle.frameGradient

        boardContent(squareLength: squareLength, gutterLength: gutterLength)
      }
    }
    .aspectRatio(1, contentMode: .fit)
    .clipShape(.rect(cornerRadius: 8))
    .opacity(isInteractionEnabled ? 1 : 0.72)
    .allowsHitTesting(isInteractionEnabled)
    .overlay {
      ZStack {
        RoundedRectangle(cornerRadius: 8)
          .stroke(.black.opacity(0.14), lineWidth: 1)

        if let syncingMessage {
          Text(syncingMessage)
            .font(.headline)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(.systemBackground).opacity(0.92), in: .capsule)
        }
      }
    }
    .shadow(color: .black.opacity(0.18), radius: 20, y: 8)
    .animation(reduceMotion ? nil : .snappy(duration: 0.12), value: state.lastMove)
    .animation(reduceMotion ? nil : .easeOut(duration: 0.08), value: state.selectedSquare)
    .animation(reduceMotion ? nil : .easeOut(duration: 0.08), value: state.legalTargets)
    .sensoryFeedback(.selection, trigger: state.selectedSquare) { _, selected in selected != nil }
    .onChange(of: state.lastMove) { _, move in
      defer { pendingTap = nil }
      guard let pendingTap, let move, move == pendingTap.move else {
        landing = nil
        return
      }
      // Use the confirmed position, not destination occupancy (en passant lands on an empty square).
      landing = LandingBeat(square: move.end, isCapture: state.board.position.pieces.count < pendingTap.pieceCount)
    }
    .sensoryFeedback(trigger: landing) { _, beat in
      guard let beat else { return nil }
      return beat.isCapture ? .impact(weight: .medium, intensity: 0.65) : .impact(weight: .light, intensity: 0.45)
    }
    .task(id: landing) {
      guard let beat = landing else { return }
      do {
        try await Task.sleep(for: .milliseconds(beat.isCapture ? 160 : 80))
      } catch { return }
      guard !Task.isCancelled, landing == beat else { return }
      withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) { landing = nil }
    }
    .onDisappear {
      pendingTap = nil
      landing = nil
    }
  }

  private func squareView(_ square: Square, length: CGFloat) -> some View {
    let piece = state.piece(at: square)
    let isSelected = state.selectedSquare == square
    let isTarget = state.legalTargets.contains(square)
    let isLastMoveSquare = state.lastMove?.start == square || state.lastMove?.end == square
    let isCheckedKingSquare = state.checkedKingSquare == square

    let isLanding = landing?.square == square
    let lifted = isSelected && !reduceMotion

    return Button {
      // Observe the tap for feedback; the model still handles every tap, including invalid ones.
      if isTarget, let start = state.selectedSquare {
        pendingTap = (ChessBoardMoveHighlight(start: start, end: square), state.board.position.pieces.count)
      } else {
        pendingTap = nil
      }
      onSelectSquare(square)
    } label: {
      ZStack {
        Rectangle()
          .fill(square.color == .light ? boardStyle.lightSquare : boardStyle.darkSquare)

        if isLastMoveSquare {
          Rectangle()
            .fill(Color.yellow.opacity(0.18))
        }

        if isCheckedKingSquare {
          RoundedRectangle(cornerRadius: 6)
            .fill(Color.red.opacity(0.28))
            .padding(3)
        }

        if isSelected {
          RoundedRectangle(cornerRadius: 6)
            .stroke(Color.white.opacity(0.9), lineWidth: 3)
            .padding(3)
        } else if isTarget {
          Circle()
            .fill(piece == nil ? Color.black.opacity(0.2) : Color.clear)
            .frame(width: 18, height: 18)

          if piece != nil {
            RoundedRectangle(cornerRadius: 6)
              .stroke(Color.black.opacity(0.28), lineWidth: 3)
              .padding(3)
          }
        }

        if isLanding, landing?.isCapture == true {
          RoundedRectangle(cornerRadius: 6)
            .strokeBorder(Color.primary.opacity(0.4), lineWidth: 2)
            .padding(4)
        }

        pieceImage(piece)
          .scaleEffect(lifted ? 1.15 : (isLanding && !reduceMotion ? 0.96 : 1))
          .offset(y: lifted ? -length * 0.07 : 0)
          .shadow(color: .black.opacity(lifted ? 0.25 : 0.16), radius: lifted ? 5 : 3, y: lifted ? 5 : 2)
      }
      .frame(width: length, height: length)
      .contentShape(.rect)
    }
    .frame(width: length, height: length)
    .buttonStyle(LegalTargetPressStyle(isTarget: isTarget))
    .accessibilityLabel(accessibilityLabel(square: square, piece: piece, isTarget: isTarget))
  }

  @ViewBuilder
  private func pieceImage(_ piece: Piece?) -> some View {
    if let piece,
       let image = ChessAssetImage.uiImage(theme: pieceTheme, imageName: pieceTheme.imageName(for: piece)) {
      Image(uiImage: image.withRenderingMode(.alwaysOriginal))
        .resizable()
        .renderingMode(.original)
        .interpolation(.high)
        .scaledToFit()
        .padding(4)
    } else if let piece {
      Text(fallbackSymbol(for: piece))
        .font(.system(size: 28, weight: .semibold))
        .foregroundStyle(piece.color == .white ? Color.white : Color.black)
        .minimumScaleFactor(0.7)
        .padding(4)
    }
  }

  private func boardContent(squareLength: CGFloat, gutterLength: CGFloat) -> some View {
    VStack {
      HStack(spacing: 0) {
        Color.clear
          .frame(width: gutterLength)

        fileLabels(squareLength: squareLength, gutterLength: gutterLength)

        Color.clear
          .frame(width: gutterLength)
      }
      .frame(height: gutterLength)

      HStack(spacing: 0) {
        rankLabels(squareLength: squareLength, gutterLength: gutterLength)
          .frame(width: gutterLength)

        VStack(spacing: 0) {
          ForEach(0..<8, id: \.self) { row in
            HStack(spacing: 0) {
              ForEach(0..<8, id: \.self) { column in
                let square = state.orderedSquares[row * 8 + column]
                squareView(square, length: squareLength)
              }
            }
          }
        }

        rankLabels(squareLength: squareLength, gutterLength: gutterLength)
          .frame(width: gutterLength)
      }

      HStack(spacing: 0) {
        Color.clear
          .frame(width: gutterLength)

        fileLabels(squareLength: squareLength, gutterLength: gutterLength)

        Color.clear
          .frame(width: gutterLength)
      }
      .frame(height: gutterLength)
    }
  }

  private func rankLabels(squareLength: CGFloat, gutterLength: CGFloat) -> some View {
    VStack(spacing: 0) {
      ForEach(displayRanks, id: \.self) { rank in
        Text("\(rank)")
          .font(coordinateFont)
          .foregroundStyle(boardStyle.coordinateColor)
          .frame(width: gutterLength, height: squareLength)
      }
    }
  }

  private func fileLabels(squareLength: CGFloat, gutterLength: CGFloat) -> some View {
    HStack(spacing: 0) {
      ForEach(displayFiles, id: \.self) { file in
        Text(file.rawValue)
          .font(coordinateFont)
          .foregroundStyle(boardStyle.coordinateColor)
          .frame(width: squareLength, height: gutterLength)
      }
    }
  }

  private var coordinateFont: Font {
    .system(size: 10, weight: .semibold, design: .rounded)
  }

  private var pieceTheme: PieceTheme {
    PieceTheme(rawValue: pieceThemeRawValue) ?? .rhosgfx
  }

  private var boardStyle: BoardStyle {
    BoardStyle(rawValue: boardStyleRawValue) ?? .walnut
  }

  private var displayFiles: [Square.File] {
    let files = (1...8).map(Square.File.init)
    return state.isFlipped ? Array(files.reversed()) : files
  }

  private var displayRanks: [Int] {
    state.isFlipped ? Array(1...8) : Array((1...8).reversed())
  }

  private func accessibilityLabel(square: Square, piece: Piece?, isTarget: Bool) -> String {
    if let piece {
      return "\(piece.color.description) \(piece.kind.description), \(square.notation)"
    }
    if isTarget {
      return "Legal move, \(square.notation)"
    }
    return square.notation
  }

  private func fallbackSymbol(for piece: Piece) -> String {
    switch (piece.color, piece.kind) {
    case (.white, .king): "♔"
    case (.white, .queen): "♕"
    case (.white, .rook): "♖"
    case (.white, .bishop): "♗"
    case (.white, .knight): "♘"
    case (.white, .pawn): "♙"
    case (.black, .king): "♚"
    case (.black, .queen): "♛"
    case (.black, .rook): "♜"
    case (.black, .bishop): "♝"
    case (.black, .knight): "♞"
    case (.black, .pawn): "♟"
    }
  }
}

// The inset ring changes only the label's appearance, not the tap target or move routing.
private struct LegalTargetPressStyle: ButtonStyle {
  let isTarget: Bool

  func makeBody(configuration: Configuration) -> some View {
    configuration.label.overlay {
      if isTarget && configuration.isPressed {
        RoundedRectangle(cornerRadius: 6)
          .strokeBorder(Color.primary.opacity(0.55), lineWidth: 3)
          .padding(2)
          .allowsHitTesting(false)
          .accessibilityHidden(true)
      }
    }
  }
}
