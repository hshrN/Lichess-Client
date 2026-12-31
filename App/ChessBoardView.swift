import ChessKit
import SwiftUI

/// A pawn waiting on the last rank for the player's choice.
struct ChessBoardPromotion {
  var square: Square
  var color: Piece.Color
  var select: (PromotionPieceOption) -> Void
  var cancel: () -> Void
}

struct ChessBoardView: View {
  var state: ChessBoardState
  var isInteractionEnabled = true
  var syncingMessage: String?
  /// Defaults to dimming a board that can't be tapped.
  var isDimmed: Bool?
  var promotion: ChessBoardPromotion?
  var onSelectSquare: (Square) -> Void

  @AppStorage(AppPreferences.pieceThemeKey) private var pieceThemeRawValue = AppPreferences.defaultPieceTheme.rawValue
  @AppStorage(AppPreferences.boardStyleKey) private var boardStyleRawValue = AppPreferences.defaultBoardStyle.rawValue

  @Environment(\.colorScheme) private var scheme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var pendingTap: (move: ChessBoardMoveHighlight, pieceCount: Int)?
  @State private var landing: LandingBeat?

  private struct LandingBeat: Equatable {
    let square: Square
    let isCapture: Bool
  }

  var body: some View {
    Group {
      if boardStyle == .tactileBlue {
        tactileBoard
      } else {
        framedBoard
      }
    }
    .opacity((isDimmed ?? !isInteractionEnabled) ? 0.72 : 1)
    .saturation((isDimmed ?? false) ? 0.6 : 1)
    .overlay {
      if let syncingMessage {
        Text(syncingMessage)
          .font(.headline)
          .padding(.horizontal, 16)
          .padding(.vertical, 10)
          .background(Color(.systemBackground).opacity(0.92), in: .capsule)
      }
    }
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

  /// Sits exactly over the 8 by 8 squares.
  @ViewBuilder private func promotionOverlay(squareLength: CGFloat) -> some View {
    if let promotion, let index = state.orderedSquares.firstIndex(of: promotion.square) {
      let fromTop = index / 8 == 0
      ZStack(alignment: fromTop ? .topLeading : .bottomLeading) {
        TactileTheme.Board.promoScrim(scheme)
          .contentShape(.rect)
          .onTapGesture { promotion.cancel() }
          .accessibilityHidden(true)
        PromotionPickerView(
          color: promotion.color, onSelect: promotion.select, onCancel: promotion.cancel,
          columnSquare: squareLength, growsDownward: fromTop
        )
        .offset(x: CGFloat(index % 8) * squareLength)
      }
      .frame(width: squareLength * 8, height: squareLength * 8)
      .accessibilityAddTraits(.isModal)
      .accessibilityAction(.escape) { promotion.cancel() }
    }
  }

  /// The handoff board: a raised slab of enamel tiles set in grout.
  private var tactileBoard: some View {
    let radius = TactileTheme.Geometry.radius

    return GeometryReader { proxy in
      let length = min(proxy.size.width, proxy.size.height)

      VStack(spacing: 0) {
        ForEach(0..<8, id: \.self) { row in
          HStack(spacing: 0) {
            ForEach(0..<8, id: \.self) { column in
              let square = state.orderedSquares[row * 8 + column]
              squareView(square, length: length / 8, row: row, column: column)
                .zIndex(state.selectedSquare == square ? 1 : 0)
            }
          }
        }
      }
      .frame(width: length, height: length)
      .background(TactileTheme.Board.grout(scheme))
      .clipShape(.rect(cornerRadius: radius))
      .overlay { promotionOverlay(squareLength: length / 8) }
      .overlay {
        RoundedRectangle(cornerRadius: radius)
          .strokeBorder(
            LinearGradient(
              colors: [.white.opacity(scheme == .dark ? 0.12 : 0.5), .clear, .black.opacity(0.18)],
              startPoint: .top, endPoint: .bottom),
            lineWidth: 1)
          .allowsHitTesting(false)
      }
      .background {
        RoundedRectangle(cornerRadius: radius)
          .fill(TactileTheme.Colors.boardEdge(scheme))
          .offset(y: TactileTheme.Geometry.slabDepth)
          .shadow(color: TactileTheme.Colors.boardShadow(scheme), radius: 11.5, y: 9)
      }
    }
    .aspectRatio(1, contentMode: .fit)
    .padding(.bottom, TactileTheme.Geometry.slabDepth)
  }

  private var framedBoard: some View {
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
    .overlay {
      RoundedRectangle(cornerRadius: 8)
        .stroke(.black.opacity(0.14), lineWidth: 1)
        .allowsHitTesting(false)
    }
    .shadow(color: .black.opacity(0.18), radius: 20, y: 8)
  }

  private func squareView(_ square: Square, length: CGFloat, row: Int = 0, column: Int = 0) -> some View {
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
      if boardStyle == .tactileBlue {
        TactileSquare(
          isLight: square.color == .light,
          isSelected: isSelected,
          isTarget: isTarget,
          isLastMove: isLastMoveSquare,
          isChecked: isCheckedKingSquare,
          isOccupied: piece != nil,
          rankLabel: column == 0 ? "\(displayRanks[row])" : nil,
          fileLabel: row == 7 ? displayFiles[column].rawValue : nil,
          image: piece.flatMap {
            ChessAssetImage.uiImage(theme: pieceTheme, imageName: pieceTheme.imageName(for: $0))
          },
          fallback: piece.map(fallbackSymbol),
          isLandingCapture: isLanding && landing?.isCapture == true,
          isSettling: isLanding && !reduceMotion,
          length: length
        )
      } else {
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
    }
    .frame(width: length, height: length)
    .buttonStyle(LegalTargetPressStyle(isTarget: isTarget))
    .allowsHitTesting(isInteractionEnabled)
    // Also stops VoiceOver from activating a square the board won't accept.
    .disabled(!isInteractionEnabled)
    .accessibilityHidden(promotion != nil)
    .accessibilityLabel(accessibilityLabel(square: square, piece: piece, isTarget: isTarget))
    .accessibilityValue(
      [isSelected ? "Selected" : nil, isTarget && piece != nil ? "Can capture" : nil,
       isCheckedKingSquare ? "In check" : nil].compactMap(\.self).joined(separator: ", "))
    .accessibilityAddTraits(isSelected ? .isSelected : [])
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
        .overlay { promotionOverlay(squareLength: squareLength) }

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
    PieceTheme(rawValue: pieceThemeRawValue) ?? AppPreferences.defaultPieceTheme
  }

  private var boardStyle: BoardStyle {
    BoardStyle(rawValue: boardStyleRawValue) ?? AppPreferences.defaultBoardStyle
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

/// One enamel tile with its marks, coordinates and piece.
private struct TactileSquare: View {
  var isLight: Bool
  var isSelected: Bool
  var isTarget: Bool
  var isLastMove: Bool
  var isChecked: Bool
  var isOccupied: Bool
  var rankLabel: String?
  var fileLabel: String?
  var image: UIImage?
  var fallback: String?
  var isLandingCapture: Bool
  var isSettling: Bool
  var length: CGFloat

  @Environment(\.colorScheme) private var scheme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var shade: Color { Color(.sRGB, red: 10 / 255, green: 24 / 255, blue: 60 / 255) }

  private var tileColor: Color {
    let board = TactileTheme.Board.self
    if isSelected { return (isLight ? board.selLight : board.selDark)(scheme) }
    if isLastMove { return (isLight ? board.lastLight : board.lastDark)(scheme) }
    return (isLight ? board.lightSq : board.darkSq)(scheme)
  }

  private var coordinateColor: Color {
    if isSelected || isLastMove { return TactileSRGB(0x10265C, opacity: 0.55).color }
    return (isLight ? TactileTheme.Board.coordOnLight : TactileTheme.Board.coordOnDark)(scheme)
  }

  var body: some View {
    let tile = RoundedRectangle(cornerRadius: TactileTheme.Geometry.tileRadius)
    let isLifted = isSelected && !reduceMotion

    ZStack {
      tile
        .fill(
          tileColor.shadow(
            .inner(color: isSelected ? shade.opacity(0.32) : .clear, radius: 2, y: 2)))
        .overlay {
          tile.fill(
            LinearGradient(
              colors: [.white.opacity(0.10), .clear],
              startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.4)))
        }
        .overlay {
          tile.strokeBorder(
            LinearGradient(
              colors: [.white.opacity(scheme == .dark ? 0.2 : 0.7), .clear],
              startPoint: .top, endPoint: .center),
            lineWidth: 1)
        }
        .shadow(color: scheme == .dark ? .black.opacity(0.18) : shade.opacity(0.14), radius: 0.75, y: 1)
        .padding(TactileTheme.Geometry.tileGap / 2)

      if isChecked {
        let glow = TactileTheme.Board.check(scheme)
        Rectangle().fill(
          RadialGradient(
            stops: [
              .init(color: glow, location: 0),
              .init(color: glow.opacity(0.85), location: 0.32),
              .init(color: .clear, location: 0.74),
            ],
            center: .center, startRadius: 0, endRadius: length * 0.707))
      }

      if isTarget && !isOccupied {
        Circle()
          .fill(TactileTheme.Board.moveDot(scheme))
          .frame(
            width: length * TactileTheme.Geometry.moveDotRatio,
            height: length * TactileTheme.Geometry.moveDotRatio)
      } else if isTarget {
        Rectangle().fill(
          RadialGradient(
            stops: [
              .init(color: .clear, location: 0.74),
              .init(color: TactileTheme.Board.moveDot(scheme), location: 0.77),
            ],
            center: .center, startRadius: 0, endRadius: length * 0.707))
      }

      if isLandingCapture {
        tile.strokeBorder(Color.primary.opacity(0.4), lineWidth: 2).padding(3)
      }

      piece(isLifted: isLifted)
        .scaleEffect(isSettling ? 0.96 : 1)
    }
    .frame(width: length, height: length)
    .overlay(alignment: .topLeading) { coordinate(rankLabel).padding(.leading, 4).padding(.top, 3) }
    .overlay(alignment: .bottomTrailing) { coordinate(fileLabel).padding(.trailing, 4).padding(.bottom, 3) }
    .contentShape(.rect)
    .animation(reduceMotion ? nil : TactileTheme.Motion.pieceLift.animation, value: isSelected)
  }

  @ViewBuilder
  private func piece(isLifted: Bool) -> some View {
    if image != nil || fallback != nil {
      Ellipse()
        .fill(
          EllipticalGradient(
            stops: [
              .init(color: scheme == .dark ? .black.opacity(0.45) : shade.opacity(0.30), location: 0),
              .init(color: .clear, location: 0.7),
            ],
            center: .center, startRadiusFraction: 0, endRadiusFraction: 0.707))
        .frame(width: length * (isLifted ? 0.52 : 0.66), height: length * 0.16)
        .offset(y: length * 0.37)
        .opacity(isLifted ? 0.75 : 1)
    }

    Group {
      if let image {
        Image(uiImage: image.withRenderingMode(.alwaysOriginal))
          .resizable()
          .interpolation(.high)
          .scaledToFit()
      } else if let fallback {
        Text(fallback)
          .font(.system(size: length * 0.7, weight: .semibold))
      }
    }
    .shadow(
      color: isLifted ? shade.opacity(0.36) : (scheme == .dark ? .black.opacity(0.5) : shade.opacity(0.30)),
      radius: isLifted ? 4.5 : 0.7,
      y: isLifted ? 12 : 1.8)
    .scaleEffect(isLifted ? TactileTheme.Geometry.LiftedPiece.scale : 1)
    .offset(y: isLifted ? TactileTheme.Geometry.LiftedPiece.translateY : 0)
  }

  @ViewBuilder
  private func coordinate(_ label: String?) -> some View {
    if let label {
      Text(label)
        .font(TactileFonts.isAvailable
          ? .custom(TactileTheme.TypeScale.postScriptName, fixedSize: TactileTheme.Geometry.coordSize).weight(.semibold)
          : .system(size: TactileTheme.Geometry.coordSize, weight: .semibold))
        .foregroundStyle(coordinateColor)
        .accessibilityHidden(true)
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
