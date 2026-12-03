import Foundation

enum DevFlags {
  static var isEnabled: Bool {
    UserDefaults.standard.bool(forKey: "devToolsEnabled")
  }
}
