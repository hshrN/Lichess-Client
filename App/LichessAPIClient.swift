import Foundation

enum LichessAPIError: Error {
  case http(statusCode: Int, body: String?)
  case rateLimited
  case invalidResponse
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

/// Invalidating a move and handing an HTTP attempt to URLSession share one
/// lock. An already-resumed task may reach the server and cannot be recalled.
final class LichessRequestIntent: @unchecked Sendable {
  private let lock = NSLock()
  private var cancelled = false

  var isCancelled: Bool { lock.withLock { cancelled } }

  func cancel() { lock.withLock { cancelled = true } }

  fileprivate func resumeIfCurrent(_ task: URLSessionDataTask) -> Bool {
    lock.withLock {
      guard !cancelled else { return false }
      task.resume()
      return true
    }
  }
}

actor LichessAPIClient {
  private struct QueuedRequest {
    let id: UUID
    let request: URLRequest
    let intent: LichessRequestIntent
    let finishSentMove: Bool
    let continuation: CheckedContinuation<Data, Error>
    var isRetry = false
  }

  private struct ActiveRequest {
    let entry: QueuedRequest
    let transfer: URLSessionDataTask
  }

  private let session: URLSession
  private let cooldown: TimeInterval
  private let sleeper: @Sendable (TimeInterval) async -> Void
  // Optional offline observer: true means this enqueue handed off immediately.
  private let didSchedule: (@Sendable (URLRequest, Bool) -> Void)?
  private var queue: [QueuedRequest] = []
  private var activeRequest: ActiveRequest?
  // The server's limit belongs to the entire FIFO, not to the cancelled move.
  private var cooldownTask: Task<Void, Never>?

  init(
    session: URLSession = .shared,
    cooldown: TimeInterval = 60,
    didSchedule: (@Sendable (URLRequest, Bool) -> Void)? = nil,
    sleeper: @escaping @Sendable (TimeInterval) async -> Void = { try? await Task.sleep(for: .seconds($0)) }
  ) {
    self.session = session
    self.cooldown = cooldown
    self.didSchedule = didSchedule
    self.sleeper = sleeper
  }

  func data(for request: URLRequest, moveIntent: LichessRequestIntent? = nil) async throws -> Data {
    let id = UUID()
    let intent = moveIntent ?? LichessRequestIntent()
    return try await withTaskCancellationHandler {
      try Task.checkCancellation()
      return try await withCheckedThrowingContinuation { continuation in
        guard !intent.isCancelled else {
          continuation.resume(throwing: CancellationError())
          return
        }
        queue.append(QueuedRequest(id: id, request: request, intent: intent,
                                   finishSentMove: moveIntent != nil, continuation: continuation))
        startNextIfNeeded()
        didSchedule?(request, activeRequest?.entry.id == id)
      }
    } onCancel: {
      intent.cancel()
      Task { await self.cancel(id: id) }
    }
  }

  private func cancel(id: UUID) {
    if let index = queue.firstIndex(where: { $0.id == id }) {
      queue.remove(at: index).continuation.resume(throwing: CancellationError())
      return
    }
    // Drain a move already handed to URLSession: it could have been accepted
    // or rate-limited. Its owner no longer applies the result. Other callers
    // retain ordinary URLSession transfer cancellation.
    if let activeRequest, activeRequest.entry.id == id, !activeRequest.entry.finishSentMove {
      activeRequest.transfer.cancel()
    }
  }

  private func startNextIfNeeded() {
    guard activeRequest == nil, cooldownTask == nil else { return }
    while !queue.isEmpty {
      let entry = queue.removeFirst()
      if entry.intent.isCancelled {
        entry.continuation.resume(throwing: CancellationError())
        continue
      }
      let id = entry.id
      let transfer = session.dataTask(with: entry.request) { [weak self] data, response, error in
        Task { await self?.finish(id: id, data: data, response: response, error: error) }
      }
      guard entry.intent.resumeIfCurrent(transfer) else {
        // An unresumed task never starts network I/O. Its cancellation callback
        // has no matching active request and cannot complete this continuation.
        transfer.cancel()
        entry.continuation.resume(throwing: CancellationError())
        continue
      }
      activeRequest = ActiveRequest(entry: entry, transfer: transfer)
      return
    }
  }

  private func finish(id: UUID, data: Data?, response: URLResponse?, error: Error?) {
    guard let activeRequest, activeRequest.entry.id == id else { return }
    self.activeRequest = nil
    var entry = activeRequest.entry
    let http = response as? HTTPURLResponse
    if http?.statusCode == 429 {
      // Even a cancelled move or a second 429 must protect the next caller.
      startCooldown()
    }

    if entry.intent.isCancelled {
      entry.continuation.resume(throwing: CancellationError())
    } else if let error {
      entry.continuation.resume(throwing: error)
    } else if let http {
      if http.statusCode == 429 {
        if entry.isRetry {
          entry.continuation.resume(throwing: LichessAPIError.rateLimited)
        } else {
          entry.isRetry = true
          queue.insert(entry, at: 0)
        }
      } else if (200..<300).contains(http.statusCode) {
        entry.continuation.resume(returning: data ?? Data())
      } else {
        let body = data.flatMap { String(data: $0, encoding: .utf8) }
        entry.continuation.resume(throwing: LichessAPIError.http(statusCode: http.statusCode, body: body))
      }
    } else {
      entry.continuation.resume(throwing: LichessAPIError.invalidResponse)
    }
    startNextIfNeeded()
  }

  private func startCooldown() {
    cooldownTask = Task { [weak self, cooldown, sleeper] in
      await sleeper(cooldown)
      await self?.endCooldown()
    }
  }

  private func endCooldown() {
    cooldownTask = nil
    startNextIfNeeded()
  }
}
