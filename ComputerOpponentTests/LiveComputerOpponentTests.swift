#if os(macOS)
import Foundation
import LocalAuthentication
import Security
import XCTest

private final class RejectRedirects: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }
}

private final class LichessTransport: MatchTransport {
  private let session: URLSession

  init() {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.timeoutIntervalForRequest = 10
    configuration.timeoutIntervalForResource = 20
    configuration.urlCredentialStorage = nil
    configuration.httpCookieStorage = nil
    configuration.httpShouldSetCookies = false
    configuration.urlCache = nil
    configuration.httpAdditionalHeaders = [
      "User-Agent": "Lichess-Client-Computer-Test/1.0 (https://github.com/hshrN/Lichess-Client)"
    ]
    session = URLSession(configuration: configuration, delegate: RejectRedirects(), delegateQueue: nil)
  }

  deinit {
    session.invalidateAndCancel()
  }

  private func open(_ request: URLRequest, expected: Int) async throws -> URLSession.AsyncBytes {
    guard let url = request.url, url.scheme == "https", url.host == "lichess.org",
          url.user == nil, url.password == nil, url.port == nil,
          url.path.hasPrefix("/api/") else { throw MatchFailure.transport }
    let (bytes, response) = try await session.bytes(for: request)
    do {
      guard let http = response as? HTTPURLResponse else { throw MatchFailure.transport }
      try MatchFailure.check(http.statusCode, expected: expected)
      return bytes
    } catch {
      bytes.task.cancel()
      throw error
    }
  }

  func post(_ request: URLRequest, expected: Int) async throws -> Data {
    let bytes = try await open(request, expected: expected)
    defer { bytes.task.cancel() }
    var body = Data()
    for try await byte in bytes {
      guard body.count < 65_536 else { throw MatchFailure.transport }
      body.append(byte)
    }
    return body
  }

  func waitForReply(_ request: URLRequest, gameID: String) async throws {
    let bytes = try await open(request, expected: 200)
    defer { bytes.task.cancel() }
    var parser = ComputerReply(gameID: gameID)
    var line = Data()
    for try await byte in bytes {
      if byte == 10 {
        guard let text = String(data: line, encoding: .utf8) else { throw MatchFailure.unexpectedStream }
        if try parser.consume(text) { return }
        line.removeAll(keepingCapacity: true)
      } else {
        guard line.count < 65_536 else { throw MatchFailure.unexpectedStream }
        line.append(byte)
      }
    }
    throw MatchFailure.noReply
  }
}

final class LiveComputerOpponentTests: XCTestCase {
  private func keychainCredential() -> String? {
    let context = LAContext()
    context.interactionNotAllowed = true
    let query: [CFString: Any] = [
      kSecClass: kSecClassGenericPassword,
      kSecAttrService: "lichess-test-token",
      kSecUseAuthenticationContext: context,
      kSecReturnData: true,
      kSecMatchLimit: kSecMatchLimitOne
    ]
    var value: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &value) == errSecSuccess,
          let data = value as? Data else { return nil }
    return String(data: data, encoding: .utf8)
  }

  func testPlayOneMoveAgainstLichessComputer() async throws {
    let environment = ProcessInfo.processInfo.environment
    guard environment["LICHESS_RUN_AI_TEST"] == "1", environment["CI"] == nil else {
      throw XCTSkip("Real games are off by default. Only opt in locally with a dedicated test account.")
    }
    let ran: Bool
    do {
      ran = try await ComputerMatch(transport: LichessTransport()).run(enabled: true, credential: keychainCredential)
    } catch MatchFailure.rateLimited {
      XCTFail("Rate limited. Wait at least one minute before retrying. Check for a remaining computer game.")
      return
    } catch let failure as MatchFailure {
      XCTFail("Computer check failed: \(failure). Check for a remaining computer game.")
      return
    } catch {
      XCTFail("Computer check interrupted. Check for a remaining computer game before retrying.")
      return
    }
    if !ran { throw XCTSkip("No usable local Keychain item for lichess-test-token.") }
  }
}
#endif
