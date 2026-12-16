import Foundation

enum OfflineStudyFiles {
  enum Failure: Error, Equatable {
    case unsupportedType
    case notRegularFile
    case tooLarge
    case invalidText
  }

  enum Format: Equatable, Sendable {
    case selectedPGN
    case fullPGN
    case fullStudy
    case fen

    init(fileExtension value: String) throws {
      switch value.lowercased() {
      case "pgn", "txt": self = .selectedPGN
      case "json": self = .fullStudy
      case "fen": self = .fen
      default: throw Failure.unsupportedType
      }
    }

    var maximumFileBytes: Int {
      switch self {
      case .selectedPGN, .fullPGN: 2 * OfflineStudy.maximumPGNBytes + 2
      case .fullStudy: OfflineStudyArchive.maximumBytes
      case .fen: 2 * StudyFEN.maximumBytes + 2
      }
    }
  }

  struct Import: Sendable {
    let study: OfflineStudy
    let format: Format

    func applying(to current: OfflineStudy) -> OfflineStudy {
      var imported = study
      if format == .selectedPGN || format == .fen {
        imported.tree.isFlipped = current.tree.isFlipped
      }
      return imported
    }
  }

  static func export(_ study: OfflineStudy, format: Format) throws -> Data {
    switch format {
    case .selectedPGN:
      return Data(try study.exportSelectedLine().utf8)
    case .fullPGN:
      return Data(try study.exportFullPGN().utf8)
    case .fullStudy:
      return try OfflineStudyArchive.encode(study)
    case .fen:
      return Data((study.exportFEN() + "\n").utf8)
    }
  }

  static func load(_ file: URL, expectedFormat: Format? = nil) throws -> Import {
    guard file.isFileURL else { throw Failure.notRegularFile }
    let format = try expectedFormat ?? Format(fileExtension: file.pathExtension)
    let info = try FileManager.default.attributesOfItem(atPath: file.path)
    guard info[.type] as? FileAttributeType == .typeRegular else { throw Failure.notRegularFile }
    let limit = format.maximumFileBytes
    if let size = info[.size] as? NSNumber, size.int64Value > Int64(limit) {
      throw Failure.tooLarge
    }
    let handle = try FileHandle(forReadingFrom: file)
    defer { try? handle.close() }
    var data = Data()
    while let chunk = try handle.read(upToCount: min(8192, limit - data.count + 1)), !chunk.isEmpty {
      data.append(chunk)
      guard data.count <= limit else { throw Failure.tooLarge }
    }
    return try decode(data, format: format)
  }

  static func decode(_ data: Data, format: Format) throws -> Import {
    guard data.count <= format.maximumFileBytes else { throw Failure.tooLarge }
    switch format {
    case .selectedPGN, .fullPGN:
      var study = try OfflineStudy(pgn: studyText(data))
      if study.hasPGNNavigation {
        return Import(study: study, format: .fullPGN)
      }
      study.tree.rewind()
      return Import(study: study, format: .selectedPGN)
    case .fullStudy:
      return Import(study: try OfflineStudyArchive.decode(data), format: format)
    case .fen:
      return Import(study: try OfflineStudy(fen: studyText(data)), format: format)
    }
  }

  private static func studyText(_ data: Data) throws -> String {
    let text: String?
    if data.starts(with: [0xFF, 0xFE]) {
      text = String(data: data.dropFirst(2), encoding: .utf16LittleEndian)
    } else if data.starts(with: [0xFE, 0xFF]) {
      text = String(data: data.dropFirst(2), encoding: .utf16BigEndian)
    } else {
      text = String(data: data, encoding: .utf8)
    }
    guard let text, !text.utf8.contains(0) else { throw Failure.invalidText }
    return text
  }
}
