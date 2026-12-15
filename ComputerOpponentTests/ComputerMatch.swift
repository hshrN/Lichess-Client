import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import BoardProtocol

enum MatchFailure: Error, Equatable {
  case rateLimited
  case rejected(Int)
  case unexpectedGame
  case missingAcknowledgement
  case unexpectedStream
  case noReply
  case transport
  case cleanupRequired

  static func check(_ code: Int, expected: Int) throws {
    if code == 429 { throw MatchFailure.rateLimited }
    guard code == expected else { throw MatchFailure.rejected(code) }
  }
}

protocol MatchTransport {
  func post(_ request: URLRequest, expected: Int) async throws -> Data
  func waitForReply(_ request: URLRequest, gameID: String) async throws
}

struct ComputerMatch {
  let transport: MatchTransport

  private struct CreatedGame: Decodable {
    struct Variant: Decodable { let key: String }
    let id: String
    let player: String
    let turns: Int
    let source: String
    let variant: Variant
    let status: Status
    let rated: Bool
  }

  private struct Acknowledgement: Decodable { let ok: Bool }

  func run(enabled: Bool, credential: () -> String?) async throws -> Bool {
    guard enabled, let token = credential(), !token.isEmpty,
          token.utf8.allSatisfy({ (33...126).contains($0) }) else { return false }

    let board = LichessBoardAPI(accessToken: token)
    var challenge = URLRequest(url: board.baseURL.appending(path: "/api/challenge/ai"))
    challenge.httpMethod = "POST"
    challenge.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    challenge.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
    challenge.setValue("application/json", forHTTPHeaderField: "Accept")
    challenge.httpBody = Data("level=1&color=white&variant=standard&clock.limit=600&clock.increment=0".utf8)

    let data = try await transport.post(challenge, expected: 201)
    guard let game = try? JSONDecoder().decode(CreatedGame.self, from: data),
          game.source == "ai", !game.rated, game.player == "white", game.turns == 0,
          game.variant.key == "standard", game.status.name == "started",
          game.id.utf8.count == 8, game.id.utf8.allSatisfy({
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0)
          }) else { throw MatchFailure.unexpectedGame }

    var accepted = false
    do {
      try await acknowledge(board.moveRequest(gameId: game.id, move: "e2e4"))
      accepted = true
      try await transport.waitForReply(board.gameStreamRequest(gameId: game.id), gameID: game.id)
    } catch MatchFailure.rateLimited {
      throw MatchFailure.rateLimited
    } catch {
      let cleanup = accepted ? board.resignRequest(gameId: game.id) : board.abortRequest(gameId: game.id)
      try await finish(cleanup)
      throw error
    }
    try await finish(board.resignRequest(gameId: game.id))
    return true
  }

  private func finish(_ request: URLRequest) async throws {
    do {
      try await acknowledge(request)
    } catch MatchFailure.rateLimited {
      throw MatchFailure.rateLimited
    } catch {
      throw MatchFailure.cleanupRequired
    }
  }

  private func acknowledge(_ request: URLRequest) async throws {
    var request = request
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    let data = try await transport.post(request, expected: 200)
    guard (try? JSONDecoder().decode(Acknowledgement.self, from: data))?.ok == true else {
      throw MatchFailure.missingAcknowledgement
    }
  }
}

struct ComputerReply {
  private struct Snapshot: Decodable {
    struct Opponent: Decodable { let aiLevel: Int }
    let id: String
    let rated: Bool
    let black: Opponent
    let state: GameStateEvent
  }

  private static let legalReplies = Set("abcdefgh".flatMap { ["\($0)7\($0)6", "\($0)7\($0)5"] } + ["b8a6", "b8c6", "g8f6", "g8h6"])

  let gameID: String
  private var receivedSnapshot = false

  init(gameID: String) {
    self.gameID = gameID
  }

  mutating func consume(_ line: String) throws -> Bool {
    if line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return false }
    let data = Data(line.utf8)
    let decoder = JSONDecoder()
    guard let event = try? decoder.decode(EventEnvelope.self, from: data) else {
      throw MatchFailure.unexpectedStream
    }
    let state: GameStateEvent
    if !receivedSnapshot {
      guard event.type == "gameFull", let full = try? decoder.decode(Snapshot.self, from: data),
            full.id == gameID, full.black.aiLevel == 1, !full.rated else {
        throw MatchFailure.unexpectedStream
      }
      receivedSnapshot = true
      state = full.state
    } else {
      if event.type == "chatLine" || event.type == "opponentGone" { return false }
      guard event.type == "gameState", let next = try? decoder.decode(GameStateEvent.self, from: data) else {
        throw MatchFailure.unexpectedStream
      }
      state = next
    }
    guard state.status == "started" else { throw MatchFailure.unexpectedStream }
    let moves = state.moves.split(separator: " ")
    if moves.isEmpty || moves == ["e2e4"] { return false }
    guard moves.count == 2, moves.first == "e2e4",
          Self.legalReplies.contains(String(moves[1])) else {
      throw MatchFailure.unexpectedStream
    }
    return true
  }
}
