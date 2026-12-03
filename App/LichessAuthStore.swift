import Foundation
#if canImport(Security)
import Security
#endif

struct LichessAccountSession {
  var accessToken: String
  var username: String
}

protocol AuthTokenStoring {
  func loadSession() -> LichessAccountSession?
  func saveSession(accessToken: String, username: String)
  func clearSession()
}

#if canImport(Security)
struct KeychainAuthTokenStore: AuthTokenStoring {
  private let service = "app.bitrig.lichess-board.auth"
  private let accessTokenKey = "access-token"
  private let usernameKey = "username"
  private let legacyTokenKey = "lichessAccessToken"
  private let legacyUsernameKey = "lichessUsername"

  func loadSession() -> LichessAccountSession? {
    migrateLegacySessionIfNeeded()

    guard
      let accessToken = read(account: accessTokenKey),
      let username = read(account: usernameKey),
      !accessToken.isEmpty,
      !username.isEmpty
    else {
      return nil
    }

    return LichessAccountSession(accessToken: accessToken, username: username)
  }

  func saveSession(accessToken: String, username: String) {
    write(accessToken, account: accessTokenKey)
    write(username, account: usernameKey)
  }

  func clearSession() {
    delete(account: accessTokenKey)
    delete(account: usernameKey)
  }

  private func migrateLegacySessionIfNeeded() {
    guard read(account: accessTokenKey) == nil || read(account: usernameKey) == nil else {
      clearLegacySession()
      return
    }

    let defaults = UserDefaults.standard
    guard
      let token = defaults.string(forKey: legacyTokenKey),
      let username = defaults.string(forKey: legacyUsernameKey),
      !token.isEmpty,
      !username.isEmpty
    else {
      clearLegacySession()
      return
    }

    saveSession(accessToken: token, username: username)
    clearLegacySession()
  }

  private func clearLegacySession() {
    let defaults = UserDefaults.standard
    defaults.removeObject(forKey: legacyTokenKey)
    defaults.removeObject(forKey: legacyUsernameKey)
  }

  private func read(account: String) -> String? {
    let query: [CFString: Any] = [
      kSecClass: kSecClassGenericPassword,
      kSecAttrService: service,
      kSecAttrAccount: account,
      kSecReturnData: true,
      kSecMatchLimit: kSecMatchLimitOne
    ]

    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    guard status == errSecSuccess, let data = item as? Data else {
      return nil
    }

    return String(data: data, encoding: .utf8)
  }

  private func write(_ value: String, account: String) {
    let data = Data(value.utf8)
    let query: [CFString: Any] = [
      kSecClass: kSecClassGenericPassword,
      kSecAttrService: service,
      kSecAttrAccount: account
    ]

    let attributes: [CFString: Any] = [
      kSecValueData: data,
      kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    ]

    let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
    if status == errSecItemNotFound {
      var createQuery = query
      createQuery[kSecValueData] = data
      createQuery[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
      SecItemAdd(createQuery as CFDictionary, nil)
    }
  }

  private func delete(account: String) {
    let query: [CFString: Any] = [
      kSecClass: kSecClassGenericPassword,
      kSecAttrService: service,
      kSecAttrAccount: account
    ]

    SecItemDelete(query as CFDictionary)
  }
}
#else

/// Placeholder for platforms without Apple's Security framework.
/// The Skip conversion must replace this with cross-platform secure storage.
struct KeychainAuthTokenStore: AuthTokenStoring {
  func loadSession() -> LichessAccountSession? {
    nil
  }

  func saveSession(accessToken: String, username: String) {
    // Intentionally empty until the Skip secure-storage implementation is wired.
  }

  func clearSession() {
    // Intentionally empty until the Skip secure-storage implementation is wired.
  }
}
#endif

enum LichessAuthStore {
  private static let store: AuthTokenStoring = KeychainAuthTokenStore()

  static func loadSession() -> LichessAccountSession? {
    store.loadSession()
  }

  static func saveSession(accessToken: String, username: String) {
    store.saveSession(accessToken: accessToken, username: username)
  }

  static func clearSession() {
    store.clearSession()
  }
}
