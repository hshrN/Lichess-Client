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
      return "Lichess rate limited the request. Please try again later."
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

/// Every 429, from a finite request or a stream, is recorded here. Nothing finite is submitted
/// until a full cooldown has been waited after the latest one.
final class RateLimitLedger: @unchecked Sendable {
  private let lock = NSLock()
  private var noted = 0
  private var served = 0

  func note() { lock.withLock { noted += 1 } }
  /// The latest limit still to be waited for, if any.
  var due: Int? { lock.withLock { noted > served ? noted : nil } }
  func markServed(_ limit: Int) { lock.withLock { served = max(served, limit) } }
}

/// Lets a task be cancelled before or after it has been handed to `URLSession`.
private final class RequestHandle: @unchecked Sendable {
  private let lock = NSLock()
  private var task: URLSessionTask?
  private var cancelled = false

  var isCancelled: Bool { lock.withLock { cancelled } }
  func attach(_ task: URLSessionTask) {
    if lock.withLock({ self.task = task; return cancelled }) { task.cancel() }
  }
  func cancel() {
    lock.withLock { cancelled = true; return task }?.cancel()
  }
}

/// Asked on the main actor, in the same step that submits the request.
typealias SendGate = @MainActor @Sendable () -> Bool

actor LichessAPIClient {
  private struct QueuedRequest {
    let id: UUID
    let request: URLRequest
    let stillWanted: SendGate?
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
  private let rateLimits = RateLimitLedger()
  private let didSubmit: @MainActor @Sendable (URLRequest) -> Void

  init(
    session: URLSession = .shared,
    cooldown: TimeInterval = 60,
    sleeper: @escaping (TimeInterval) async -> Void = { try? await Task.sleep(for: .seconds($0)) },
    didSubmit: @escaping @MainActor @Sendable (URLRequest) -> Void = { _ in }
  ) {
    self.didSubmit = didSubmit
    self.session = session
    self.cooldown = cooldown
    self.sleeper = sleeper
  }

  /// `stillWanted` is asked for every submission. A request already resumed cannot be recalled.
  func data(for request: URLRequest, stillWanted: SendGate? = nil) async throws -> Data {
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
  nonisolated func noteRateLimited() {
    rateLimits.note()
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
    let task = Task { [session, cooldown, sleeper, rateLimits, didSubmit] in
      try await Self.perform(
        request: request.request, stillWanted: request.stillWanted, session: session, cooldown: cooldown,
        sleeper: sleeper, rateLimits: rateLimits, didSubmit: didSubmit)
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
    stillWanted: SendGate?,
    session: URLSession,
    cooldown: TimeInterval,
    sleeper: @escaping (TimeInterval) async -> Void,
    rateLimits: RateLimitLedger,
    didSubmit: @escaping @MainActor @Sendable (URLRequest) -> Void
  ) async throws -> Data {
    // Only a read is repeated. The documentation does not say a limited write was not applied.
    var retriesLeft = (request.httpMethod ?? "GET") == "GET" ? 1 : 0
    while true {
      while let limit = rateLimits.due {
        await wait(cooldown, sleeper: sleeper)
        rateLimits.markServed(limit)
      }
      try Task.checkCancellation()

      let handle = RequestHandle()
      let reply: (Data, URLResponse)?
      do {
        reply = try await withTaskCancellationHandler {
          try await submit(
            request, session: session, handle: handle, rateLimits: rateLimits, stillWanted: stillWanted,
            didSubmit: didSubmit)
        } onCancel: {
          handle.cancel()
        }
      } catch {
        if Task.isCancelled { throw CancellationError() }
        throw error
      }
      // A limit arrived between the wait and the submission: nothing was sent.
      guard let (data, response) = reply else { continue }
      try Task.checkCancellation()

      guard let httpResponse = response as? HTTPURLResponse else {
        throw LichessAPIError.invalidResponse
      }

      if httpResponse.statusCode == 429 {
        rateLimits.note()
        guard retriesLeft > 0 else { throw LichessAPIError.rateLimited }
        retriesLeft -= 1
        continue
      }

      guard (200..<300).contains(httpResponse.statusCode) else {
        let body = String(data: data, encoding: .utf8)
        throw LichessAPIError.http(statusCode: httpResponse.statusCode, body: body)
      }

      return data
    }
  }

  /// The handoff. The checks and `resume()` run without suspending on the main actor, where the
  /// game state lives, so no state change can fall between them. Returns `nil`, sending nothing,
  /// if a rate limit is still owed.
  @MainActor
  private static func submit(
    _ request: URLRequest, session: URLSession, handle: RequestHandle, rateLimits: RateLimitLedger,
    stillWanted: SendGate?, didSubmit: @MainActor (URLRequest) -> Void
  ) async throws -> (Data, URLResponse)? {
    try await withCheckedThrowingContinuation { continuation in
      if handle.isCancelled { return continuation.resume(throwing: CancellationError()) }
      if rateLimits.due != nil { return continuation.resume(returning: nil) }
      if let stillWanted, !stillWanted() { return continuation.resume(throwing: LichessAPIError.superseded) }
      // The completion handler runs exactly once for a resumed task, cancelled or not.
      let task = session.dataTask(with: request) { data, response, error in
        if let data, let response {
          continuation.resume(returning: (data, response))
        } else {
          continuation.resume(throwing: error ?? LichessAPIError.invalidResponse)
        }
      }
      handle.attach(task)
      task.resume()
      didSubmit(request)
    }
  }
}
