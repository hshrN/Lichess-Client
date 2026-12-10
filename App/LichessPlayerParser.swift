import Foundation

enum LichessPlayerParser {
  static func parseBotPlayer(from data: Data) throws -> LichessBotPlayer {
    let (json, id, username) = try identity(from: data, displayKeys: ["username", "name"])
    let title = json["title"] as? String ?? "BOT"
    let perfs = json["perfs"] as? [String: Any]
    let rapid = perfs?["rapid"] as? [String: Any]
    let rating = rapid?["rating"] as? Int
    return LichessBotPlayer(id: id, username: username, rating: rating, online: true, title: title)
  }

  static func parseFollowedPlayer(from data: Data) throws -> LichessFollowedPlayer {
    let (json, id, username) = try identity(from: data, displayKeys: ["name", "username"])
    let perfs = json["perfs"] as? [String: Any]
    let rapid = perfs?["rapid"] as? [String: Any]
    let rating = rapid?["rating"] as? Int
    let online = json["online"] as? Bool ?? false
    let url = "https://lichess.org/@/\(username)"
    return LichessFollowedPlayer(id: id, username: username, rapidRating: rating, online: online, url: url)
  }

  // A keepalive, malformed record or unrelated JSON object is not a player.
  // A display name without an id still has a stable Lichess handle across refreshes.
  private static func identity(from data: Data, displayKeys: [String]) throws -> ([String: Any], String, String) {
    guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      throw PlayerRecordError.missingIdentity
    }
    func handle(_ key: String) -> String? {
      guard let text = object[key] as? String else { return nil }
      let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
      return value.isEmpty ? nil : value
    }
    let id = handle("id")
    let name = displayKeys.compactMap { handle($0) }.first
    guard let username = name ?? id else { throw PlayerRecordError.missingIdentity }
    return (object, id ?? username.lowercased(), username)
  }

  private enum PlayerRecordError: Error { case missingIdentity }
}
