import Foundation

enum LichessAPIError: Error {
  case http(statusCode: Int, body: String?)
  case rateLimited
  case invalidResponse
  /// The command no longer matched what the player meant, so it was never sent.
  case superseded
}

extension LichessAPIError: LocalizedError {
  var errorDescription: String? {
    switch self {
    case let .http(statusCode, body):
      if let body, !body.isEmpty {
        return "Lichess request failed with status \(statusCode): \(body)"
      }
      return "Lichess request failed with status \(statusCode)."
    case .rateLimited:
      return "Lichess rate limited the request twice. Please try again later."
    case .invalidResponse:
      return "Lichess returned an invalid response."
    case .superseded:
      return "Not sent because the game or account changed first."
    }
  }
}

struct ReconnectBackoff {
  private var delay: TimeInterval = 1

  init() {}

  mutating func nextDelay() -> TimeInterval {
    let current = delay
    delay = min(delay * 2, 30)
    return current
  }

  mutating func reset() {
    delay = 1
  }
}

actor LichessAPIClient {
  private struct QueuedRequest {
    let id: UUID
    let request: URLRequest
    let stillWanted: (@Sendable () async -> Bool)?
    let continuation: CheckedContinuation<Data, Error>
  }

  private struct ActiveRequest {
    let id: UUID
    let continuation: CheckedContinuation<Data, Error>
    let task: Task<Data, Error>
  }

  private let session: URLSession
  private let cooldown: TimeInterval
  private let sleeper: (TimeInterval) async -> Void
  private var queue: [QueuedRequest] = []
  private var activeRequest: ActiveRequest?
  /// Set after a 429 that has not yet been followed by its full wait.
  private var owesCooldown = false

  init(
    session: URLSession = .shared,
    cooldown: TimeInterval = 60,
    sleeper: @escaping (TimeInterval) async -> Void = { try? await Task.sleep(for: .seconds($0)) }
  ) {
    self.session = session
    self.cooldown = cooldown
    self.sleeper = sleeper
  }

  /// `stillWanted` is asked just before every transmission, including the retry after a 429.
  /// It cannot recall a request once it has been handed to the network.
  func data(for request: URLRequest, stillWanted: (@Sendable () async -> Bool)? = nil) async throws -> Data {
    let id = UUID()

    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        enqueue(QueuedRequest(id: id, request: request, stillWanted: stillWanted, continuation: continuation))
      }
    } onCancel: {
      Task {
        await self.cancel(id: id)
      }
    }
  }

  // Finite responses only. Decode after the existing FIFO/cooldown transport completes.
  func decoded<Value: Decodable & Sendable>(_ type: Value.Type, for request: URLRequest) async throws -> Value {
    let body = try await data(for: request)
    return try JSONDecoder().decode(type, from: body)
  }

  func decodedLines<Value: Decodable & Sendable>(_ type: Value.Type, for request: URLRequest) async throws -> [Value] {
    let body = try await data(for: request)
    let decoder = JSONDecoder()
    return try body.split(separator: UInt8(0x0A)).map { try decoder.decode(type, from: Data($0)) }
  }

  /// A long-lived stream was rate limited; finite requests wait too.
  func noteRateLimited() {
    owesCooldown = true
  }

  /// Fails everything queued and cancels the request in progress.
  func cancelAll() {
    let waiting = queue
    queue = []
    for request in waiting { request.continuation.resume(throwing: CancellationError()) }
    activeRequest?.task.cancel()
  }

  private func enqueue(_ request: QueuedRequest) {
    guard !Task.isCancelled else {
      request.continuation.resume(throwing: CancellationError())
      return
    }

    queue.append(request)
    startNextIfNeeded()
  }

  private func cancel(id: UUID) {
    if let index = queue.firstIndex(where: { $0.id == id }) {
      let request = queue.remove(at: index)
      request.continuation.resume(throwing: CancellationError())
      return
    }

    guard activeRequest?.id == id else { return }
    activeRequest?.task.cancel()
  }

  private func startNextIfNeeded() {
    guard activeRequest == nil, !queue.isEmpty else { return }

    let request = queue.removeFirst()
    let waitFirst = owesCooldown
    owesCooldown = false
    let task = Task { [session, cooldown, sleeper] in
      if waitFirst { await Self.wait(cooldown, sleeper: sleeper) }
      return try await Self.perform(
        request: request.request, stillWanted: request.stillWanted, session: session, cooldown: cooldown,
        sleeper: sleeper)
    }
    activeRequest = ActiveRequest(id: request.id, continuation: request.continuation, task: task)

    Task { [weak self] in
      do {
        let data = try await task.value
        await self?.finish(id: request.id, result: .success(data))
      } catch {
        await self?.finish(id: request.id, result: .failure(error))
      }
    }
  }

  private func finish(id: UUID, result: Result<Data, Error>) {
    guard let activeRequest, activeRequest.id == id else { return }

    self.activeRequest = nil
    // The retry was limited as well: wait again before anything else goes out.
    if case .failure(let error) = result, case LichessAPIError.rateLimited = error { owesCooldown = true }
    activeRequest.continuation.resume(with: result)
    startNextIfNeeded()
  }

  /// Cancelling the request must not shorten the wait Lichess asked for.
  private nonisolated static func wait(
    _ seconds: TimeInterval, sleeper: @escaping (TimeInterval) async -> Void
  ) async {
    await Task.detached { await sleeper(seconds) }.value
  }

  private nonisolated static func perform(
    request: URLRequest,
    stillWanted: (@Sendable () async -> Bool)?,
    session: URLSession,
    cooldown: TimeInterval,
    sleeper: @escaping (TimeInterval) async -> Void
  ) async throws -> Data {
    for attempt in 0...1 {
      if let stillWanted, await !stillWanted() { throw LichessAPIError.superseded }
      try Task.checkCancellation()
      let data: Data
      let response: URLResponse
      do {
        (data, response) = try await session.data(for: request)
      } catch {
        if Task.isCancelled {
          throw CancellationError()
        }
        throw error
      }
      try Task.checkCancellation()

      guard let httpResponse = response as? HTTPURLResponse else {
        throw LichessAPIError.invalidResponse
      }

      if httpResponse.statusCode == 429 {
        if attempt == 1 {
          throw LichessAPIError.rateLimited
        }

        await wait(cooldown, sleeper: sleeper)
        try Task.checkCancellation()
        continue
      }

      guard (200..<300).contains(httpResponse.statusCode) else {
        let body = String(data: data, encoding: .utf8)
        throw LichessAPIError.http(statusCode: httpResponse.statusCode, body: body)
      }

      return data
    }

    throw LichessAPIError.invalidResponse
  }
}
