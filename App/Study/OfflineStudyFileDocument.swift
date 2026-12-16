import SwiftUI
import UniformTypeIdentifiers

struct OfflineStudyFileDocument: FileDocument {
  static let pgnType = UTType(filenameExtension: "pgn", conformingTo: .data) ?? .plainText
  static let fenType = UTType(filenameExtension: "fen", conformingTo: .plainText) ?? .plainText

  static var readableContentTypes: [UTType] {
    [pgnType, fenType, .plainText, .json].reduce(into: []) { types, type in
      if !types.contains(type) { types.append(type) }
    }
  }

  let data: Data
  let format: OfflineStudyFiles.Format

  var contentType: UTType {
    switch format {
    case .selectedPGN, .fullPGN: Self.pgnType
    case .fullStudy: .json
    case .fen: Self.fenType
    }
  }
  var filename: String {
    switch format {
    case .selectedPGN: "Lichess Study.pgn"
    case .fullPGN: "Lichess Full Study.pgn"
    case .fullStudy: "Lichess Study.json"
    case .fen: "Lichess Position.fen"
    }
  }

  init(data: Data, format: OfflineStudyFiles.Format) {
    self.data = data
    self.format = format
  }

  init(configuration: ReadConfiguration) throws {
    guard let data = configuration.file.regularFileContents else { throw OfflineStudyFiles.Failure.notRegularFile }
    let type = configuration.contentType
    let format: OfflineStudyFiles.Format = if type.conforms(to: .json) {
      .fullStudy
    } else if type == Self.fenType, Self.fenType != .plainText {
      .fen
    } else if type == .plainText, (try? OfflineStudyFiles.decode(data, format: .fen)) != nil {
      .fen
    } else {
      .selectedPGN
    }
    let imported = try OfflineStudyFiles.decode(data, format: format)
    self.init(data: data, format: imported.format)
  }

  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    FileWrapper(regularFileWithContents: data)
  }

  static func readPickedFile(_ url: URL) throws -> OfflineStudyFiles.Import {
    guard url.isFileURL else { throw OfflineStudyFiles.Failure.notRegularFile }
    let format = try OfflineStudyFiles.Format(fileExtension: url.pathExtension)
    let scoped = url.startAccessingSecurityScopedResource()
    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
    let coordinator = NSFileCoordinator(filePresenter: nil)
    var error: NSError?
    var incoming: Result<OfflineStudyFiles.Import, Error>?
    coordinator.coordinate(readingItemAt: url, options: .withoutChanges, error: &error) { file in
      incoming = Result { try OfflineStudyFiles.load(file, expectedFormat: format) }
    }
    if let error { throw error }
    guard let incoming else { throw CocoaError(.fileReadUnknown) }
    return try incoming.get()
  }
}
