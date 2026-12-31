import Foundation

/// Lichess asks every request to name its application. Nothing about the player is included.
enum LichessUserAgent {
  static let value: String = {
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    return "LichessBoard/\(version ?? "1.0") (iOS)"
  }()
}

struct LichessBoardAPI {
  var baseURL = URL(string: "https://lichess.org")!
  var accessToken: String

  func eventStreamRequest() -> URLRequest {
    authenticatedRequest(path: "/api/stream/event")
  }

  func gameStreamRequest(gameId: String) -> URLRequest {
    authenticatedRequest(path: "/api/board/game/stream/\(gameId)")
  }

  func moveRequest(gameId: String, move: String, offeringDraw: Bool = false) -> URLRequest {
    var components = URLComponents(url: baseURL.appending(path: "/api/board/game/\(gameId)/move/\(move)"), resolvingAgainstBaseURL: false)!
    components.queryItems = [URLQueryItem(name: "offeringDraw", value: offeringDraw ? "true" : "false")]
    var request = URLRequest(url: components.url!)
    request.httpMethod = "POST"
    applyAuth(to: &request)
    return request
  }

  func chatRequest(gameId: String, room: ChatRoom, text: String) -> URLRequest {
    var request = authenticatedRequest(path: "/api/board/game/\(gameId)/chat")
    request.httpMethod = "POST"
    request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.httpBody = formBody(
      for: [
        URLQueryItem(name: "room", value: room.rawValue),
        URLQueryItem(name: "text", value: text)
      ]
    )
    return request
  }

  func abortRequest(gameId: String) -> URLRequest {
    postRequest(path: "/api/board/game/\(gameId)/abort")
  }

  func resignRequest(gameId: String) -> URLRequest {
    postRequest(path: "/api/board/game/\(gameId)/resign")
  }

  func drawRequest(gameId: String, accept: Bool) -> URLRequest {
    postRequest(path: "/api/board/game/\(gameId)/draw/\(accept ? "yes" : "no")")
  }

  func takebackRequest(gameId: String, accept: Bool) -> URLRequest {
    postRequest(path: "/api/board/game/\(gameId)/takeback/\(accept ? "yes" : "no")")
  }

  func claimVictoryRequest(gameId: String) -> URLRequest {
    postRequest(path: "/api/board/game/\(gameId)/claim-victory")
  }

  func claimDrawRequest(gameId: String) -> URLRequest {
    postRequest(path: "/api/board/game/\(gameId)/claim-draw")
  }

  func berserkRequest(gameId: String) -> URLRequest {
    postRequest(path: "/api/board/game/\(gameId)/berserk")
  }

  func seekRequest(preset: SeekPreset) -> URLRequest {
    var request = authenticatedRequest(path: "/api/board/seek")
    request.httpMethod = "POST"
    request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
    request.httpBody = formBody(for: seekItems(preset: preset))
    return request
  }

  func followingRequest() -> URLRequest {
    authenticatedRequest(path: "/api/rel/following")
  }

  enum InputError: Error {
    case invalidUsername, invalidStatusIDs, invalidLevel, invalidClock, invalidDays
  }

  private func userID(_ value: String) throws -> String {
    guard !value.isEmpty, value.utf8.allSatisfy({
      (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 95
    }) else { throw InputError.invalidUsername }
    return value
  }

  private func readRequest(_ path: String, query: [URLQueryItem] = [], ndjson: Bool = false) -> URLRequest {
    var request = authenticatedRequest(path: path)
    if !query.isEmpty {
      var parts = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!
      parts.queryItems = query
      request.url = parts.url!
    }
    request.setValue(ndjson ? "application/x-ndjson" : "application/json", forHTTPHeaderField: "Accept")
    return request
  }

  func usersStatusRequest(ids: [String], withGameIDs: Bool = true) throws -> URLRequest {
    guard (1...100).contains(ids.count) else { throw InputError.invalidStatusIDs }
    let names = try ids.map(userID).joined(separator: ",")
    return readRequest("/api/users/status", query: [
      URLQueryItem(name: "ids", value: names),
      URLQueryItem(name: "withGameIds", value: withGameIDs ? "true" : "false")
    ])
  }

  func followRequest(username: String) throws -> URLRequest {
    postRequest(path: "/api/rel/follow/\(try userID(username))")
  }

  func unfollowRequest(username: String) throws -> URLRequest {
    postRequest(path: "/api/rel/unfollow/\(try userID(username))")
  }

  private func challengeForm(_ path: String, preset: SeekPreset, fields: [URLQueryItem]) throws -> URLRequest {
    var items = fields
    switch (preset.time, preset.increment, preset.days) {
    case let (minutes?, increment?, nil) where (0...180).contains(minutes) && (0...60).contains(increment):
      items.append(URLQueryItem(name: "clock.limit", value: String(minutes * 60)))
      items.append(URLQueryItem(name: "clock.increment", value: String(increment)))
    case let (nil, nil, days?) where [1, 2, 3, 5, 7, 10, 14].contains(days):
      items.append(URLQueryItem(name: "days", value: String(days)))
    case (nil, nil, nil): break
    default: throw InputError.invalidClock
    }
    var request = postRequest(path: path)
    request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
    request.httpBody = formBody(for: items)
    return request
  }

  func openChallengeRequest(preset: SeekPreset, name: String? = nil) throws -> URLRequest {
    var fields = [URLQueryItem(name: "rated", value: "false")]
    if let name, !name.isEmpty { fields.append(URLQueryItem(name: "name", value: name)) }
    return try challengeForm("/api/challenge/open", preset: preset, fields: fields)
  }

  func aiChallengeRequest(level: Int, preset: SeekPreset) throws -> URLRequest {
    guard (1...8).contains(level) else { throw InputError.invalidLevel }
    return try challengeForm("/api/challenge/ai", preset: preset, fields: [
      URLQueryItem(name: "level", value: String(level)), URLQueryItem(name: "color", value: preset.color.rawValue)
    ])
  }

  func accountPlayingRequest() -> URLRequest { readRequest("/api/account/playing") }

  // Only finished games, newest first; no move list, analysis or opening information.
  func recentGamesRequest(username: String, opponent: String? = nil, limit: Int = 1) throws -> URLRequest {
    var items = [URLQueryItem(name: "max", value: String(min(100, max(1, limit)))),
                 URLQueryItem(name: "moves", value: "false"), URLQueryItem(name: "ongoing", value: "false")]
    if let opponent { items.append(URLQueryItem(name: "vs", value: try userID(opponent))) }
    return readRequest("/api/games/user/\(try userID(username))", query: items, ndjson: true)
  }

  func crosstableRequest(first: String, second: String) throws -> URLRequest {
    readRequest("/api/crosstable/\(try userID(first))/\(try userID(second))")
  }

  func dailyPuzzleRequest() -> URLRequest { readRequest("/api/puzzle/daily") }

  func puzzleDashboardRequest(days: Int = 30) throws -> URLRequest {
    guard days >= 1 else { throw InputError.invalidDays }
    return readRequest("/api/puzzle/dashboard/\(days)")
  }

  func challengesRequest() -> URLRequest {
    var request = authenticatedRequest(path: "/api/challenge")
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    return request
  }

  func challengeRequest(username: String, preset: SeekPreset) -> URLRequest {
    var request = authenticatedRequest(path: "/api/challenge/\(username)")
    request.httpMethod = "POST"
    request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.httpBody = formBody(for: challengeItems(preset: preset))
    return request
  }

  func onlineBotsRequest(limit: Int = 20) -> URLRequest {
    var components = URLComponents(url: baseURL.appending(path: "/api/bot/online"), resolvingAgainstBaseURL: false)!
    components.queryItems = [URLQueryItem(name: "nb", value: "\(limit)")]
    var request = URLRequest(url: components.url!)
    request.setValue("application/x-ndjson", forHTTPHeaderField: "Accept")
    applyAuth(to: &request)
    return request
  }

  func acceptChallengeRequest(challengeId: String) -> URLRequest {
    postRequest(path: "/api/challenge/\(challengeId)/accept")
  }

  func declineChallengeRequest(challengeId: String, reason: ChallengeDeclineReason = .generic) -> URLRequest {
    var request = postRequest(path: "/api/challenge/\(challengeId)/decline")
    request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
    request.httpBody = formBody(for: [URLQueryItem(name: "reason", value: reason.rawValue)])
    return request
  }

  func cancelChallengeRequest(challengeId: String) -> URLRequest {
    postRequest(path: "/api/challenge/\(challengeId)/cancel")
  }

  private func authenticatedRequest(path: String) -> URLRequest {
    var request = URLRequest(url: baseURL.appending(path: path))
    request.setValue("application/x-ndjson", forHTTPHeaderField: "Accept")
    applyAuth(to: &request)
    return request
  }

  private func postRequest(path: String) -> URLRequest {
    var request = authenticatedRequest(path: path)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    return request
  }

  private func applyAuth(to request: inout URLRequest) {
    request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
    request.setValue(LichessUserAgent.value, forHTTPHeaderField: "User-Agent")
  }

  private func seekItems(preset: SeekPreset) -> [URLQueryItem] {
    var items = commonChallengeItems(preset: preset)

    if let time = preset.time, let increment = preset.increment {
      items.append(URLQueryItem(name: "time", value: "\(time)"))
      items.append(URLQueryItem(name: "increment", value: "\(increment)"))
    }

    if let days = preset.days {
      items.append(URLQueryItem(name: "days", value: "\(days)"))
    }

    return items
  }

  private func challengeItems(preset: SeekPreset) -> [URLQueryItem] {
    var items = commonChallengeItems(preset: preset)

    if let time = preset.time, let increment = preset.increment {
      items.append(URLQueryItem(name: "clock.limit", value: "\(time * 60)"))
      items.append(URLQueryItem(name: "clock.increment", value: "\(increment)"))
    }

    if let days = preset.days {
      items.append(URLQueryItem(name: "days", value: "\(days)"))
    }

    return items
  }

  private func commonChallengeItems(preset: SeekPreset) -> [URLQueryItem] {
    var items = [
      URLQueryItem(name: "rated", value: preset.rated ? "true" : "false"),
      URLQueryItem(name: "variant", value: "standard")
    ]

    if preset.color != .random {
      items.append(URLQueryItem(name: "color", value: preset.color.rawValue))
    }

    return items
  }

  private func formBody(for items: [URLQueryItem]) -> Data? {
    var body = URLComponents()
    body.queryItems = items
    return body.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: String.Encoding.utf8)
  }
}
