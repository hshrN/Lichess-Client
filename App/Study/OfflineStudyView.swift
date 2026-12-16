import SwiftUI

struct OfflineStudyView: View {
  @Binding var session: OfflineStudySession
  @Environment(\.dismiss) private var dismiss
  @State private var showingImport = false
  @State private var showingReset = false
  @State private var pgn = ""
  @State private var importIssue: String?
  @State private var moveIssue: String?

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        ChessBoardView(
          state: session.boardState,
          isInteractionEnabled: !session.isTerminal,
          syncingMessage: nil,
          onSelectSquare: { square in perform { try session.select(square) } }
        )

        historyControls
        moveList
        if session.continuationChoices.count > 1 {
          Menu("Choose continuation") {
            ForEach(session.continuationChoices) { move in
              Button(move.notation) { session.visit(move.id) }
            }
          }
        }

        Button("Import PGN", systemImage: "text.badge.plus") {
          pgn = ""
          importIssue = nil
          showingImport = true
        }
        if let selectedLine = try? session.exportSelectedLine() {
          ShareLink(item: selectedLine) {
            Label("Share selected PGN", systemImage: "square.and.arrow.up")
          }
        }
        if session.hasMoves {
          Button("New study", role: .destructive) { showingReset = true }
        }
        Text("Share a PGN to keep the selected line after you close the app.")
          .font(.footnote)
          .foregroundStyle(.secondary)
      }
      .frame(maxWidth: 540)
      .frame(maxWidth: .infinity)
      .padding()
    }
    .navigationTitle("Offline Study")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
    }
    .confirmationDialog("Replace the open study?", isPresented: $showingReset, titleVisibility: .visible) {
      Button("Start New Study", role: .destructive) { session.reset() }
    }
    .alert("Move not added", isPresented: Binding(
      get: { moveIssue != nil },
      set: { if !$0 { moveIssue = nil } }
    )) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(moveIssue ?? "")
    }
    .sheet(isPresented: $showingImport) { importSheet }
    .sheet(isPresented: Binding(
      get: { session.pendingPromotion != nil },
      set: { if !$0 { session.cancelPromotion() } }
    )) {
      if let promotion = session.pendingPromotion {
        PromotionPickerView(
          color: promotion.color,
          onSelect: { option in perform { try session.choosePromotion(option) } },
          onCancel: { session.cancelPromotion() }
        )
      }
    }
  }

  private var historyControls: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(session.line.first { $0.id == session.cursor }?.notation ?? "Starting position")
        .font(.headline)
        .accessibilityIdentifier("study-cursor")

      HStack {
        Button("Start", systemImage: "backward.end") { session.visit(0) }
          .labelStyle(.iconOnly)
          .disabled(!session.canBack)
        Button("Previous move", systemImage: "chevron.left") { session.back() }
          .labelStyle(.iconOnly)
          .keyboardShortcut(.leftArrow, modifiers: [])
          .disabled(!session.canBack)
        Button("Next move", systemImage: "chevron.right") { session.forward() }
          .labelStyle(.iconOnly)
          .keyboardShortcut(.rightArrow, modifiers: [])
          .disabled(!session.canForward)
        Spacer()
        Button("Flip board", systemImage: "arrow.triangle.2.circlepath") { session.flip() }
          .labelStyle(.iconOnly)
      }
      .buttonStyle(.bordered)
    }
  }

  private var moveList: some View {
    ScrollViewReader { proxy in
      ScrollView(.horizontal) {
        LazyHStack {
          ForEach(session.line) { move in
            Button(move.notation) { session.visit(move.id) }
              .buttonStyle(.bordered)
              .tint(move.id == session.cursor ? Color.accentColor : Color.secondary)
              .accessibilityAddTraits(move.id == session.cursor ? .isSelected : [])
              .id(move.id)
          }
        }
      }
      .onChange(of: session.cursor) { _, id in
        if id != 0 { proxy.scrollTo(id, anchor: .center) }
      }
    }
  }

  private var importSheet: some View {
    NavigationStack {
      VStack(alignment: .leading, spacing: 12) {
        Text("Paste a single standard game or unfinished line. Any imported line replaces the open study.")
          .font(.subheadline)
          .foregroundStyle(.secondary)
        TextEditor(text: $pgn)
          .frame(minHeight: 140)
          .border(Color.secondary.opacity(0.25))
          .accessibilityLabel("PGN text")
          .accessibilityIdentifier("study-pgn-input")
        if let importIssue {
          Text(importIssue)
            .foregroundStyle(.secondary)
        }
      }
      .padding()
      .navigationTitle("Import PGN")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { showingImport = false }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Load PGN") {
            do {
              try session.replace(withPGN: pgn)
              showingImport = false
              pgn = ""
            } catch {
              importIssue = importMessage(error)
            }
          }
          .disabled(pgn.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
      }
    }
  }

  private func importMessage(_ error: Error) -> String {
    switch error as? OfflineStudy.PGNError {
    case .tooLarge: "This PGN is too large. Try a shorter single line."
    case .unsupported: "Only standard positions without embedded variations can be imported."
    case .invalidMove(let ply): "Half-move \(ply) is invalid. Check the notation and try again."
    case .invalidResult: "Use a matching result at the end, or * for an unfinished line."
    default: "This PGN couldn't be read. Paste one game and try again."
    }
  }

  private func perform(_ move: () throws -> Void) {
    do {
      try move()
    } catch {
      session.cancelPromotion()
      moveIssue = "The line or study has reached its move limit. Move to an earlier position or start a new study."
    }
  }
}
