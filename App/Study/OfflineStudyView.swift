import SwiftUI
import UniformTypeIdentifiers

struct OfflineStudyView: View {
  @Binding var session: OfflineStudySession
  @Environment(\.dismiss) private var dismiss
  @State private var showingImport = false
  @State private var showingFileImporter = false
  @State private var showingFileExporter = false
  @State private var exportedFile: OfflineStudyFileDocument?
  @State private var confirmation: StudyConfirmation?
  @State private var storageNotice: String?
  @State private var storageTask: Task<Void, Never>?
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
        Button("Open Study File", systemImage: "doc.badge.plus") { showingFileImporter = true }
          .accessibilityIdentifier("study-file-open")
        Menu("Export Study File", systemImage: "square.and.arrow.up") {
          Button("Selected Line (PGN)") { exportFile(.selectedPGN) }
            .disabled(session.ply == 0)
          Button("Whole Study (JSON)") { exportFile(.fullStudy) }
        }
        .disabled(!session.hasMoves)
        .accessibilityIdentifier("study-file-export")
        Button("Save Study", systemImage: "externaldrive") { confirmation = .save }
          .disabled(!session.hasMoves)
        Button("Open Saved Study", systemImage: "folder") {
          if session.hasMoves {
            confirmation = .open
          } else {
            useStorage(opening: true)
          }
        }
        if session.hasMoves {
          Button("New study", role: .destructive) { confirmation = .reset }
        }
        if storageTask != nil {
          ProgressView("Working with study…")
        }
        if let storageNotice {
          Text(storageNotice)
            .font(.footnote)
            .accessibilityIdentifier("study-storage-status")
        }
        Text("Save keeps one study on this device. Export a whole study to keep every variation in a file.")
          .font(.footnote)
          .foregroundStyle(.secondary)
      }
      .frame(maxWidth: 540)
      .frame(maxWidth: .infinity)
      .padding()
      .disabled(storageTask != nil)
    }
    .navigationTitle("Offline Study")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .confirmationAction) {
        Button("Done") { dismiss() }
          .disabled(storageTask != nil)
      }
    }
    .interactiveDismissDisabled(storageTask != nil)
    .confirmationDialog(confirmation?.title ?? "", isPresented: Binding(
      get: { confirmation != nil },
      set: { if !$0 { confirmation = nil } }
    ), titleVisibility: .visible, presenting: confirmation) { action in
      Button(action.button, role: action.isReplacing ? .destructive : nil) {
        switch action {
        case .reset:
          session.reset()
          storageNotice = nil
        case .save: useStorage(opening: false)
        case .open: useStorage(opening: true)
        case .openFile(let incoming): applyFile(incoming)
        }
      }
    } message: { action in
      Text(action.message)
    }
    .onDisappear { storageTask?.cancel() }
    .alert("Move not added", isPresented: Binding(
      get: { moveIssue != nil },
      set: { if !$0 { moveIssue = nil } }
    )) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(moveIssue ?? "")
    }
    .fileImporter(isPresented: $showingFileImporter, allowedContentTypes: OfflineStudyFileDocument.readableContentTypes) {
      openPickedFile($0)
    }
    .fileExporter(
      isPresented: $showingFileExporter,
      document: exportedFile,
      contentType: exportedFile?.contentType ?? .json,
      defaultFilename: exportedFile?.filename,
      onCompletion: finishFileExport
    )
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
    let draw = session.study.drawClaims
    return VStack(alignment: .leading, spacing: 8) {
      Text(session.line.first { $0.id == session.cursor }?.notation ?? "Starting position")
        .font(.headline)
        .accessibilityIdentifier("study-cursor")

      if draw.threefold || draw.fiftyMove {
        Text(draw.threefold && draw.fiftyMove ? "Draw claim available: threefold repetition or the 50-move rule." :
          (draw.threefold ? "Draw claim available: threefold repetition." : "Draw claim available: 50-move rule."))
          .font(.footnote)
          .foregroundStyle(.secondary)
      }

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
              storageNotice = nil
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

  private func useStorage(opening: Bool) {
    guard storageTask == nil else { return }
    storageNotice = nil
    let snapshot = session.study

    storageTask = Task { @MainActor in
      defer { storageTask = nil }
      do {
        let storage = try OfflineStudyStore.onDevice()
        if opening {
          let restored = try await Task.detached(priority: .userInitiated) { try storage.load() }.value
          guard !Task.isCancelled else { return }
          session.restore(restored)
          storageNotice = "Saved study opened."
        } else {
          try await Task.detached(priority: .userInitiated) { try storage.save(snapshot) }.value
          guard !Task.isCancelled else { return }
          storageNotice = "Study saved on this device."
        }
      } catch {
        guard !Task.isCancelled else { return }
        if !opening {
          storageNotice = "The study could not be saved. The open study is unchanged."
        } else if error as? OfflineStudyStore.Failure == .notFound {
          storageNotice = "No study is saved on this device yet."
        } else if error as? OfflineStudyArchive.Failure == .unsupportedVersion {
          storageNotice = "This save uses a newer format. The open study is unchanged."
        } else {
          storageNotice = "The saved study could not be read. The open study is unchanged."
        }
      }
    }
  }

  private func openPickedFile(_ selection: Result<URL, Error>) {
    guard storageTask == nil else { return }
    storageNotice = nil
    storageTask = Task { @MainActor in
      defer { storageTask = nil }
      do {
        let url = try selection.get()
        let incoming = try await Task.detached(priority: .userInitiated) {
          try OfflineStudyFileDocument.readPickedFile(url)
        }.value
        guard !Task.isCancelled else { return }
        if session.hasMoves {
          confirmation = .openFile(incoming)
        } else {
          applyFile(incoming)
        }
      } catch {
        guard !Task.isCancelled else { return }
        if error as? OfflineStudyFiles.Failure == .unsupportedType {
          storageNotice = "Choose a PGN, text, or whole-study JSON file."
        } else if error as? OfflineStudyFiles.Failure == .tooLarge || error as? OfflineStudy.PGNError == .tooLarge {
          storageNotice = "This file is too large. The open study is unchanged."
        } else if error as? OfflineStudyArchive.Failure == .unsupportedVersion {
          storageNotice = "This file uses a newer study format. The open study is unchanged."
        } else {
          storageNotice = "The study file could not be read. The open study and saved copy are unchanged."
        }
      }
    }
  }

  private func applyFile(_ incoming: OfflineStudyFiles.Import) {
    let study = incoming.applying(to: session.study)
    session.restore(study)
    storageNotice = "Study file opened. The saved copy is unchanged."
  }

  private func exportFile(_ format: OfflineStudyFiles.Format) {
    do {
      let data = try OfflineStudyFiles.export(session.study, format: format)
      exportedFile = OfflineStudyFileDocument(data: data, format: format)
      showingFileExporter = true
    } catch {
      storageNotice = "The study file could not be prepared."
    }
  }

  private func finishFileExport(_ result: Result<URL, Error>) {
    exportedFile = nil
    switch result {
    case .success: storageNotice = "Study file exported."
    case .failure: storageNotice = "The study file could not be exported."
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

  private enum StudyConfirmation {
    case reset, save, open
    case openFile(OfflineStudyFiles.Import)

    var isReplacing: Bool {
      if case .save = self { return false }
      return true
    }

    var title: LocalizedStringKey {
      switch self {
      case .reset: "Start a new study?"
      case .save: "Save this study?"
      case .open: "Open the saved study?"
      case .openFile: "Open this study file?"
      }
    }

    var button: LocalizedStringKey {
      switch self {
      case .reset: "Start New Study"
      case .save: "Save on Device"
      case .open, .openFile: "Replace Open Study"
      }
    }

    var message: LocalizedStringKey {
      switch self {
      case .reset: "This clears the open study, not the saved copy."
      case .save: "This replaces the previous saved study, if there is one."
      case .open, .openFile: "This replaces the open study. The saved copy is not changed."
      }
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
