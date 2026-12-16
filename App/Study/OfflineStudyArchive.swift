import Foundation

enum OfflineStudyArchive {
  static let maximumBytes = 256 * 1024

  enum Failure: Error, Equatable {
    case tooLarge
    case invalid
    case unsupportedVersion
  }

  enum RecordedResult: String, Codable, Sendable {
    case unrecorded
    case unfinished = "*"
    case white = "1-0"
    case black = "0-1"
    case draw = "1/2-1/2"
  }

  struct Document: Codable, Sendable {
    var version: Int
    var tree: StudyTreeArchive
    var result: RecordedResult
    var closingComments: [String]? = nil
    var initialFEN: String? = nil
  }

  static func encode(_ study: OfflineStudy) throws -> Data {
    guard let result = RecordedResult(rawValue: study.recordedResult ?? RecordedResult.unrecorded.rawValue) else {
      throw Failure.invalid
    }
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    let data = try encoder.encode(Document(
      version: study.initialFEN == nil ? 1 : 2, tree: study.tree.archive, result: result,
      closingComments: study.closingComments.isEmpty ? nil : study.closingComments,
      initialFEN: study.initialFEN
    ))
    guard data.count <= maximumBytes else { throw Failure.tooLarge }
    return data
  }

  static func decode(_ data: Data) throws -> OfflineStudy {
    guard data.count <= maximumBytes else { throw Failure.tooLarge }
    let document: Document
    do {
      document = try JSONDecoder().decode(Document.self, from: data)
    } catch {
      throw Failure.invalid
    }
    guard (document.version == 1 && document.initialFEN == nil) ||
      (document.version == 2 && document.initialFEN != nil) else { throw Failure.unsupportedVersion }

    let result = document.result == .unrecorded ? nil : document.result.rawValue
    do {
      return try OfflineStudy(
        archive: document.tree, recordedResult: result, closingComments: document.closingComments ?? [],
        initialFEN: document.initialFEN
      )
    } catch {
      throw Failure.invalid
    }
  }
}
