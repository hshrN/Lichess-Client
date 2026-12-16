import SwiftUI
import UniformTypeIdentifiers

struct OfflineStudyFileDocument: FileDocument {
  static let pgnType = UTType(filenameExtension: "pgn", conformingTo: .data) ?? .plainText

  static var readableContentTypes: [UTType] {
    pgnType == .plainText ? [.plainText, .json] : [pgnType, .plainText, .json]
  }

  let data: Data
  let format: OfflineStudyFiles.Format

  var contentType: UTType { format.isPGN ? Self.pgnType : .json }
  var filename: String {
    switch format {
    case .selectedPGN: "Lichess Study.pgn"
    case .fullPGN: "Lichess Full Study.pgn"
    case .fullStudy: "Lichess Study.json"
    }
  }

  init(data: Data, format: OfflineStudyFiles.Format) {
    self.data = data
    self.format = format
  }

  init(configuration: ReadConfiguration) throws {
    let format: OfflineStudyFiles.Format = configuration.contentType.conforms(to: .json) ? .fullStudy : .selectedPGN
    guard let data = configuration.file.regularFileContents else { throw OfflineStudyFiles.Failure.notRegularFile }
    _ = try OfflineStudyFiles.decode(data, format: format)
    self.init(data: data, format: format)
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
