import Foundation

struct OfflineStudyStore: Sendable {
  enum Failure: Error, Equatable {
    case unavailable
    case notFound
    case notRegularFile
  }

  let directory: URL
  private let write: @Sendable (Data, URL) throws -> Void

  var file: URL { directory.appendingPathComponent("study.json", isDirectory: false) }

  init(directory: URL, write: @escaping @Sendable (Data, URL) throws -> Void = { data, file in
    try OfflineStudyStore.writeAtomically(data, to: file)
  }) {
    self.directory = directory
    self.write = write
  }

  static func onDevice() throws -> Self {
    guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
      throw Failure.unavailable
    }
    return Self(directory: support.appendingPathComponent("OfflineStudy", isDirectory: true))
  }

  func save(_ study: OfflineStudy) throws {
    let data = try OfflineStudyArchive.encode(study)
    try FileManager.default.createDirectory(
      at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
    )
    #if os(iOS)
    var localDirectory = directory
    var flags = URLResourceValues()
    flags.isExcludedFromBackup = true
    try localDirectory.setResourceValues(flags)
    #endif
    try write(data, file)
  }

  func load() throws -> OfflineStudy {
    do {
      let info = try FileManager.default.attributesOfItem(atPath: file.path)
      guard info[.type] as? FileAttributeType == .typeRegular else { throw Failure.notRegularFile }
      let limit = OfflineStudyArchive.maximumBytes
      if let size = info[.size] as? NSNumber, size.int64Value > Int64(limit) {
        throw OfflineStudyArchive.Failure.tooLarge
      }
      let handle = try FileHandle(forReadingFrom: file)
      defer { try? handle.close() }
      var data = Data()
      while let bytes = try handle.read(upToCount: min(8192, limit - data.count + 1)), !bytes.isEmpty {
        data.append(bytes)
        guard data.count <= limit else { throw OfflineStudyArchive.Failure.tooLarge }
      }
      return try OfflineStudyArchive.decode(data)
    } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
      throw Failure.notFound
    }
  }

  private static func writeAtomically(_ data: Data, to file: URL) throws {
    #if os(iOS)
    try data.write(to: file, options: [.atomic, .completeFileProtection])
    #else
    try data.write(to: file, options: [.atomic])
    #endif
  }
}
