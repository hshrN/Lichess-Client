import Foundation

struct LichessOAuthSession {
  var accessToken: String
  var username: String
}

enum LichessOAuthError: LocalizedError {
  case invalidAuthorizationCallback
  case missingAuthorizationCode
  case invalidState
  case tokenExchangeFailed
  case profileFetchFailed

  var errorDescription: String? {
    switch self {
    case .invalidAuthorizationCallback:
      return "Lichess returned an invalid authorization callback."
    case .missingAuthorizationCode:
      return "Lichess did not return an authorization code."
    case .invalidState:
      return "The Lichess authorization state did not match."
    case .tokenExchangeFailed:
      return "The Lichess token exchange failed."
    case .profileFetchFailed:
      return "The signed-in Lichess profile could not be loaded."
    }
  }
}

struct LichessOAuthContract {
  let baseURL: URL
  let clientID: String
  let redirectURI: URL

  static let scopes = ["board:play", "challenge:read", "challenge:write", "follow:read"]

  func signIn(
    verifier: String,
    challenge: (String) -> String,
    state: String,
    session: URLSession,
    authorize: (URL) async throws -> URL
  ) async throws -> LichessOAuthSession {
    let url = try authorizeURL(challenge: challenge(verifier), state: state)
    let callback = try await authorize(url)
    let code = try authorizationCode(from: callback, expectedState: state)
    let token = try await exchangeCode(code, verifier: verifier, session: session)
    let username = try await fetchUsername(token: token, session: session)
    return LichessOAuthSession(accessToken: token, username: username)
  }

  func revoke(token: String, session: URLSession) async throws {
    var request = URLRequest(url: baseURL.appending(path: "/api/token"))
    request.httpMethod = "DELETE"
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    let (_, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse, 200..<300 ~= http.statusCode else {
      throw LichessOAuthError.tokenExchangeFailed
    }
  }

  private func authorizeURL(challenge: String, state: String) throws -> URL {
    var components = URLComponents(url: baseURL.appending(path: "/oauth"), resolvingAgainstBaseURL: false)
    components?.queryItems = [
      URLQueryItem(name: "response_type", value: "code"),
      URLQueryItem(name: "client_id", value: clientID),
      URLQueryItem(name: "redirect_uri", value: redirectURI.absoluteString),
      URLQueryItem(name: "scope", value: Self.scopes.joined(separator: " ")),
      URLQueryItem(name: "code_challenge", value: challenge),
      URLQueryItem(name: "code_challenge_method", value: "S256"),
      URLQueryItem(name: "state", value: state)
    ]
    guard let url = components?.url else {
      throw LichessOAuthError.invalidAuthorizationCallback
    }
    return url
  }

  private func authorizationCode(from callback: URL, expectedState: String) throws -> String {
    guard callback.scheme == redirectURI.scheme,
          callback.host == redirectURI.host,
          callback.path == redirectURI.path,
          callback.user == nil, callback.password == nil,
          callback.port == redirectURI.port, callback.fragment == nil else {
      throw LichessOAuthError.invalidAuthorizationCallback
    }
    let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
    let states = items.filter { $0.name == "state" }
    guard states.count == 1, states.first?.value == expectedState else {
      throw LichessOAuthError.invalidState
    }
    let codes = items.filter { $0.name == "code" }
    guard codes.count == 1, let code = codes.first?.value, !code.isEmpty,
          !items.contains(where: { $0.name == "error" }) else {
      throw LichessOAuthError.missingAuthorizationCode
    }
    return code
  }

  private func exchangeCode(_ code: String, verifier: String, session: URLSession) async throws -> String {
    var request = URLRequest(url: baseURL.appending(path: "/api/token"))
    request.httpMethod = "POST"
    request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
    var body = URLComponents()
    body.queryItems = [
      URLQueryItem(name: "grant_type", value: "authorization_code"),
      URLQueryItem(name: "code", value: code),
      URLQueryItem(name: "redirect_uri", value: redirectURI.absoluteString),
      URLQueryItem(name: "client_id", value: clientID),
      URLQueryItem(name: "code_verifier", value: verifier)
    ]
    request.httpBody = body.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse, 200..<300 ~= http.statusCode,
          let token = try? JSONDecoder().decode(TokenResponse.self, from: data).accessToken, !token.isEmpty else {
      throw LichessOAuthError.tokenExchangeFailed
    }
    return token
  }

  private func fetchUsername(token: String, session: URLSession) async throws -> String {
    var request = URLRequest(url: baseURL.appending(path: "/api/account"))
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse, 200..<300 ~= http.statusCode,
          let username = try? JSONDecoder().decode(AccountProfile.self, from: data).username, !username.isEmpty else {
      throw LichessOAuthError.profileFetchFailed
    }
    return username
  }
}

private struct TokenResponse: Decodable {
  var accessToken: String

  enum CodingKeys: String, CodingKey {
    case accessToken = "access_token"
  }
}

private struct AccountProfile: Decodable {
  var username: String
}
