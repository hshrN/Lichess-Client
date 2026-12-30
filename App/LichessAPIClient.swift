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

actor LichessAPIClient {
  private struct QueuedRequest {
    let id: UUID
    let request: URLRequest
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

  init(
    session: URLSession = .shared,
    cooldown: TimeInterval = 60,
    sleeper: @escaping (TimeInterval) async -> Void = { try? await Task.sleep(for: .seconds($0)) }
  ) {
    self.session = session
    self.cooldown = cooldown
    self.sleeper = sleeper
  }

  func data(for request: URLRequest) async throws -> Data {
    let id = UUID()

    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        enqueue(QueuedRequest(id: id, request: request, continuation: continuation))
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
    let task = Task { [session, cooldown, sleeper] in
      try await Self.perform(request: request.request, session: session, cooldown: cooldown, sleeper: sleeper)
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

  private nonisolated static func perform(
    request: URLRequest,
    session: URLSession,
    cooldown: TimeInterval,
    sleeper: @escaping (TimeInterval) async -> Void
  ) async throws -> Data {
    for attempt in 0...1 {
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

        await sleeper(cooldown)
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
