import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import Lichess_Board

final class LichessOAuthContractTests: XCTestCase {
  private let verifier = "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"
  private let challenge = "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"
  private let contract = LichessOAuthContract(
    baseURL: URL(string: "https://oauth.invalid")!,
    clientID: "fixture-client",
    redirectURI: URL(string: "fixture-client://oauth-callback")!
  )

  func testAuthorizationProfileAndRevocationUseOnlyMockTransport() async throws {
    let session = session("oauth.invalid")
    defer { session.invalidateAndCancel() }
    let signedIn = try await contract.signIn(verifier: verifier, challenge: {
      XCTAssertEqual($0, self.verifier)
      return self.challenge
    }, state: "fixture-state", session: session) { url in
      let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
      let fields = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
      XCTAssertEqual(url.host, "oauth.invalid")
      XCTAssertEqual(url.path, "/oauth")
      XCTAssertEqual(fields, [
        "client_id": "fixture-client", "state": "fixture-state", "response_type": "code",
        "redirect_uri": "fixture-client://oauth-callback", "code_challenge": self.challenge,
        "code_challenge_method": "S256", "scope": "board:play challenge:read challenge:write follow:read"
      ])
      return URL(string: "fixture-client://oauth-callback?state=fixture-state&code=some%2Bcode")!
    }

    XCTAssertEqual(signedIn.username, "FixtureUser")
    XCTAssertEqual(signedIn.accessToken, "fixture-token")
    try await contract.revoke(token: signedIn.accessToken, session: session)
  }

  func testInvalidCallbackNeverEntersTheTokenTransport() async throws {
    let session = session("no-call.invalid")
    defer { session.invalidateAndCancel() }
    let denied = [
      ("other-client://oauth-callback?state=fixture-state&code=a", LichessOAuthError.invalidAuthorizationCallback),
      ("fixture-client://wrong?state=fixture-state&code=a", .invalidAuthorizationCallback),
      ("fixture-client://oauth-callback?state=bad&code=a", .invalidState),
      ("fixture-client://oauth-callback?state=fixture-state&state=fixture-state&code=a", .invalidState),
      ("fixture-client://oauth-callback?state=fixture-state&error=access_denied", .missingAuthorizationCode),
      ("fixture-client://oauth-callback?state=fixture-state&code=a&code=b", .missingAuthorizationCode)
    ]
    for (target, expected) in denied {
      do {
        _ = try await contract.signIn(verifier: verifier, challenge: { _ in self.challenge }, state: "fixture-state", session: session) { _ in
          try XCTUnwrap(URL(string: target))
        }
        XCTFail("Accepted callback that should fail before exchange")
      } catch let error as LichessOAuthError {
        XCTAssertEqual(error.errorDescription, expected.errorDescription)
      }
    }
  }

  func testTokenAndProfileFailuresDoNotReturnAnAuthenticatedSession() async throws {
    for (host, expected) in [
      ("token-fails.invalid", LichessOAuthError.tokenExchangeFailed),
      ("profile-fails.invalid", .profileFetchFailed),
      ("bad-profile.invalid", .profileFetchFailed)
    ] {
      let session = session(host)
      defer { session.invalidateAndCancel() }
      let target = LichessOAuthContract(baseURL: URL(string: "https://\(host)")!, clientID: contract.clientID, redirectURI: contract.redirectURI)
      do {
        _ = try await target.signIn(verifier: verifier, challenge: { _ in self.challenge }, state: "fixture-state", session: session) { _ in
          URL(string: "fixture-client://oauth-callback?state=fixture-state&code=some%2Bcode")!
        }
        XCTFail("Expected \(host) to reject sign-in")
      } catch let error as LichessOAuthError {
        XCTAssertEqual(error.errorDescription, expected.errorDescription)
      }
    }
  }

  #if canImport(AuthenticationServices)
  func testNativeS256MatchesRFC7636Example() {
    XCTAssertEqual(PKCE.codeChallenge(for: verifier), challenge)
  }
  #endif

  private func session(_ host: String) -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [OAuthFixtureTransport.self]
    configuration.httpAdditionalHeaders = ["X-Expected-Fixture-Host": host]
    return URLSession(configuration: configuration)
  }
}

private final class OAuthFixtureTransport: URLProtocol {
  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  private func requestBodyData() -> Data {
    if let body = request.httpBody { return body }
    guard let stream = request.httpBodyStream else { return Data() }
    stream.open()
    defer { stream.close() }
    var data = Data()
    var buffer = [UInt8](repeating: 0, count: 4096)
    while stream.hasBytesAvailable {
      let count = stream.read(&buffer, maxLength: buffer.count)
      if count <= 0 { break }
      data.append(buffer, count: count)
    }
    return data
  }

  override func startLoading() {
    guard let url = request.url, let host = url.host, host.hasSuffix(".invalid") else {
      client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
      return
    }
    guard request.value(forHTTPHeaderField: "X-Expected-Fixture-Host") != "no-call.invalid" else {
      XCTFail("Rejected callbacks must not enter the HTTP transport")
      client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
      return
    }
    switch (request.httpMethod, url.path) {
    case ("POST", "/api/token"):
      XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
      XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/x-www-form-urlencoded")
      let body = String(decoding: requestBodyData(), as: UTF8.self)
      XCTAssertTrue(body.contains("code=some%2Bcode"))
      XCTAssertTrue(body.contains("code_verifier=dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"))
      XCTAssertTrue(body.contains("grant_type=authorization_code"))
      if host == "token-fails.invalid" {
        respond(url, 400, #"{"error":"invalid_grant"}"#)
      } else {
        respond(url, 200, #"{"access_token":"fixture-token"}"#)
      }
    case ("GET", "/api/account"):
      XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer fixture-token")
      XCTAssertNotEqual(host, "token-fails.invalid")
      switch host {
      case "profile-fails.invalid": respond(url, 401, #"{"error":"unauthorized"}"#)
      case "bad-profile.invalid": respond(url, 200, #"{"name":"Owner"}"#)
      default: respond(url, 200, #"{"username":"FixtureUser"}"#)
      }
    case ("DELETE", "/api/token"):
      XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer fixture-token")
      respond(url, 204, "")
    default:
      client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
    }
  }

  override func stopLoading() {}

  private func respond(_ url: URL, _ status: Int, _ body: String) {
    let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: Data(body.utf8))
    client?.urlProtocolDidFinishLoading(self)
  }
}
