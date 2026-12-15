import AuthenticationServices
import CryptoKit
import Foundation
import UIKit

enum LichessOAuth {
  static let callbackScheme = Bundle.main.bundleIdentifier ?? "app.bitrig.lichess-board"
  static let contract = LichessOAuthContract(
    baseURL: URL(string: "https://lichess.org")!,
    clientID: callbackScheme,
    redirectURI: URL(string: "\(callbackScheme)://oauth-callback")!
  )

  static func signIn() async throws -> LichessOAuthSession {
    try await contract.signIn(
      verifier: PKCE.codeVerifier(),
      challenge: PKCE.codeChallenge,
      state: PKCE.state(),
      session: .shared,
      authorize: { url in
        try await OAuthSessionRunner().authorize(with: url, callbackScheme: callbackScheme)
      }
    )
  }

  static func revoke(token: String) async throws {
    try await contract.revoke(token: token, session: .shared)
  }
}

private final class OAuthSessionRunner: NSObject, ASWebAuthenticationPresentationContextProviding {
  func authorize(with url: URL, callbackScheme: String) async throws -> URL {
    try await withCheckedThrowingContinuation { continuation in
      let session = ASWebAuthenticationSession(url: url, callbackURLScheme: callbackScheme) { callbackURL, error in
        if let callbackURL {
          continuation.resume(returning: callbackURL)
        } else {
          continuation.resume(throwing: error ?? LichessOAuthError.invalidAuthorizationCallback)
        }
      }
      session.presentationContextProvider = self
      session.prefersEphemeralWebBrowserSession = false
      session.start()
      SessionHolder.shared.session = session
    }
  }

  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows)
      .first(where: \.isKeyWindow) ?? ASPresentationAnchor()
  }
}

private final class SessionHolder {
  static let shared = SessionHolder()
  var session: ASWebAuthenticationSession?
}

enum PKCE {
  static func codeVerifier() -> String {
    randomURLSafeString(length: 64)
  }

  static func state() -> String {
    randomURLSafeString(length: 32)
  }

  static func codeChallenge(for verifier: String) -> String {
    let digest = SHA256.hash(data: Data(verifier.utf8))
    return Data(digest).base64URLEncodedString()
  }

  private static func randomURLSafeString(length: Int) -> String {
    let allowed = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
    return String((0..<length).map { _ in allowed.randomElement() ?? "a" })
  }
}

private extension Data {
  func base64URLEncodedString() -> String {
    base64EncodedString()
      .replacingOccurrences(of: "+", with: "-")
      .replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
  }
}
