import Foundation
import ChessKit

@Observable
@MainActor
final class LichessClientModel {
  enum PendingDirectChallengeKind {
    case player
    case bot
  }

  struct SessionDependencies {
    let store: AuthTokenStoring
    let revoke: @MainActor (String) async throws -> Void
    static let live = Self(store: LichessAuthStore.store, revoke: LichessOAuth.revoke(token:))
  }

  /// The FEN distinguishes custom boards; the history distinguishes transpositions.
  fileprivate struct MovePosition: Equatable {
    let moves: [String]
    let fen: String
  }

  private struct MoveSubmission {
    let id: UUID
    let origin: MovePosition
    let intent: LichessRequestIntent
    let response: Task<Void, Never>
  }

  struct PendingPromotion {
    let start: Square
    let end: Square
    let color: Piece.Color
    fileprivate let gameID: String
    fileprivate let origin: MovePosition
  }

  var accessToken = "" {
    didSet {
      guard accessToken != oldValue else { return }
      socialSessionID = UUID()
      following = []
      onlineBots = []
      playerSearchText = ""
    }
  }
  var accountUsername = ""
  var streamState = StreamConnectionState.disconnected
  var activeGame = LichessGame.sample
  var isInGame = false
  var hasLoadedGameState = false
  var isSearching = false
  var isAuthenticating = false
  var authError: String?
  var challenges: [LichessChallenge] = []
  var following: [LichessFollowedPlayer] = []
  var onlineBots: [LichessBotPlayer] = []
  var playerSearchText = ""
  var selectedSeekPreset = SeekPreset.defaults[0]
  var events = LichessEvent.samples
  var selectedRoom = ChatRoom.player
  var draftMessage = ""
  var selectedSquare: BoardSquare?
  var isBoardFlipped = false
  var board = Board()
  var pendingMoveResponse: Task<Void, Never>? { moveSubmission?.response }
  var isSubmittingMove: Bool { pendingMoveResponse != nil }
  var isSendingChat = false
  var isSubmittingGameAction = false
  var isSubmittingChallengeAction = false
  var isSendingDirectChallenge = false
  var isCancellingDirectChallenge = false
  var pendingDirectChallengeOpponent: String?
  var pendingDirectChallengeLabel: String?
  var pendingDirectChallengeKind: PendingDirectChallengeKind?
  var pendingDirectChallengeID: String?
  var opponentPresenceMessage: String?
  var canClaimVictory = false
  var canClaimDraw = false
  var pendingPromotion: PendingPromotion?
  private var activeInitialFEN: String?
  private var replayCache = LichessReplayCache()
  private var moveSubmission: MoveSubmission?
  private var movePosition: MovePosition {
    MovePosition(moves: activeGame.moves, fen: board.position.fen)
  }
  private var awaitingEchoOrigin: MovePosition?
  private var eventStreamTask: Task<Void, Never>?
  private var seekTask: Task<Void, Never>?
  private var gameStreamTask: Task<Void, Never>?
  private var seekTimeoutTask: Task<Void, Never>?
  private var directChallengeIntent: LichessRequestIntent?
  private var directChallengeTimeoutTask: Task<Void, Never>?
  private var socialSessionID = UUID()
  private var eventStreamRunID = UUID()
  private var gameStreamRunID = UUID()
  private let accountSession: SessionDependencies
  private let urlSession: URLSession
  private let apiClient: LichessAPIClient
  private let playMoveSound: @MainActor (Move) -> Void

  init(
    restoreSession: Bool = true,
    session: URLSession = .shared,
    apiClient: LichessAPIClient? = nil,
    accountSession: SessionDependencies = .live,
    playMoveSound: @escaping @MainActor (Move) -> Void = { ChessSoundPlayer.shared.play(for: $0) }
  ) {
    self.accountSession = accountSession
    self.urlSession = session
    self.apiClient = apiClient ?? LichessAPIClient(session: session)
    self.playMoveSound = playMoveSound
    if restoreSession, let session = accountSession.store.loadSession() {
      accessToken = session.accessToken
      accountUsername = session.username
      streamState = .connected
      startEventStreamIfNeeded()
    }
  }

  var isConfigured: Bool {
    !accessToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  var accountLabel: String {
    accountUsername.isEmpty ? "Not signed in" : accountUsername
  }

  var chessBoardState: ChessBoardState {
    ChessBoardState(
      board: board,
      selectedSquare: selectedSquare.map(chessSquare),
      legalTargets: selectedSquare.map { Set(board.legalMoves(forPieceAt: chessSquare($0))) } ?? [],
      lastMove: activeGame.lastMove.count >= 4 ? ChessBoardMoveHighlight(
        start: Square(String(activeGame.lastMove.prefix(2))),
        end: Square(String(activeGame.lastMove.dropFirst(2).prefix(2)))
      ) : nil,
      checkedKingSquare: checkedKingSquare,
      isFlipped: isBoardFlipped
    )
  }

  var checkedKingSquare: Square? {
    switch board.state {
    case .check(let color), .checkmate(let color):
      board.position.pieces.first { $0.kind == .king && $0.color == color }?.square
    case .active, .draw, .promotion:
      nil
    }
  }

  var pendingPromotionColor: Piece.Color? {
    pendingPromotion?.color
  }

  func signIn() async {
    guard !isAuthenticating else {
      return
    }

    isAuthenticating = true
    authError = nil

    do {
      let session = try await LichessOAuth.signIn()
      accessToken = session.accessToken
      accountUsername = session.username
      accountSession.store.saveSession(accessToken: session.accessToken, username: session.username)
      streamState = .connected
      events.insert(
        LichessEvent(title: "Signed in", detail: session.username, systemImage: "person.crop.circle.badge.checkmark"),
        at: 0
      )
      startEventStreamIfNeeded()
    } catch {
      authError = error.localizedDescription
      events.insert(
        LichessEvent(title: "Sign-in failed", detail: error.localizedDescription, systemImage: "exclamationmark.triangle"),
        at: 0
      )
    }

    isAuthenticating = false
  }

  func signOut() async {
    let token = accessToken
    // Finish local teardown before revocation suspends. An account stream cannot
    // reopen the board or admit another move with the departing credential.
    returnHome()
    eventStreamTask?.cancel()
    eventStreamTask = nil
    eventStreamRunID = UUID()
    authError = nil
    accessToken = ""
    accountUsername = ""
    accountSession.store.clearSession()
    seekTask?.cancel()
    seekTask = nil
    seekTimeoutTask?.cancel()
    seekTimeoutTask = nil
    streamState = .disconnected
    isSearching = false
    events.insert(
      LichessEvent(title: "Signed out", detail: "Local session cleared.", systemImage: "person.crop.circle.badge.xmark"),
      at: 0
    )

    guard !token.isEmpty else { return }
    do {
      try await accountSession.revoke(token)
    } catch {
      // Do not overwrite a different account's state if sign-in finished meanwhile.
      if accessToken.isEmpty { authError = error.localizedDescription }
    }
  }

  func refreshMockStream() {
    guard isConfigured else {
      streamState = .preview
      return
    }

    startEventStreamIfNeeded(forceRestart: true)
    if isInGame, activeGame.status == "started", !activeGame.id.isEmpty {
      startGameStream(gameID: activeGame.id, allowFinalHandoff: true)
    }
    events.insert(
      LichessEvent(
        title: "Stream ready",
        detail: "Event and game streams can be opened.",
        systemImage: "antenna.radiowaves.left.and.right"
      ),
      at: 0
    )
  }

  func seek(_ preset: SeekPreset) async {
    guard isConfigured else {
      streamState = .disconnected
      events.insert(
        LichessEvent(title: "Sign-in required", detail: "Sign in with Lichess before searching.", systemImage: "person.crop.circle"),
        at: 0
      )
      return
    }

    guard !isSendingDirectChallenge else {
      events.insert(
        LichessEvent(title: "Challenge pending", detail: pendingDirectChallengeLabel ?? "Wait for the current challenge to resolve.", systemImage: "clock"),
        at: 0
      )
      return
    }

    selectedSeekPreset = preset
    seekTask?.cancel()
    seekTimeoutTask?.cancel()
    startEventStreamIfNeeded()
    isSearching = true
    streamState = .connected
    events.insert(
      LichessEvent(
        title: "Searching rapid",
        detail: "\(preset.title), \(preset.rated ? "rated" : "casual").",
        systemImage: "scope"
      ),
      at: 0
    )

    let request = api.seekRequest(preset: preset)
    seekTask = Task { [weak self] in
      guard let self else { return }
      do {
        let (bytes, response) = try await self.urlSession.bytes(for: request)
        guard let http = response as? HTTPURLResponse else { return }
        if !(200..<300).contains(http.statusCode) {
          await self.handleSeekFailure(message: "Seek failed with status \(http.statusCode).")
          return
        }

        await self.recordEvent(title: "Seek opened", detail: preset.title, icon: "scope")
        for try await _ in bytes.lines {
          guard !Task.isCancelled else { return }
        }

        guard !Task.isCancelled else { return }
        await self.handleSeekClosure()
      } catch is CancellationError {
        return
      } catch {
        let message = if let urlError = error as? URLError {
          urlError.localizedDescription
        } else {
          error.localizedDescription
        }
        await self.handleSeekFailure(message: message)
      }
    }
    seekTimeoutTask = Task { [weak self] in
      guard let self else { return }
      do {
        try await Task.sleep(for: .seconds(90))
        guard !Task.isCancelled else { return }
        await self.handleSeekFailure(message: "No match found after 90 seconds. Try again or use a direct challenge.")
      } catch is CancellationError {
        return
      } catch {
        return
      }
    }
  }

  func cancelSeek() {
    seekTask?.cancel()
    seekTask = nil
    seekTimeoutTask?.cancel()
    seekTimeoutTask = nil
    isSearching = false
    events.insert(
      LichessEvent(title: "Seek canceled", detail: selectedSeekPreset.title, systemImage: "xmark.circle"),
      at: 0
    )
  }

  func refreshFollowing() async {
    guard isConfigured else {
      events.insert(
        LichessEvent(title: "Sign-in required", detail: "Sign in with Lichess to load following.", systemImage: "person.crop.circle"),
        at: 0
      )
      return
    }

    let sessionID = socialSessionID
    do {
      let data = try await apiClient.data(for: api.followingRequest())
      guard socialSessionID == sessionID else { return }
      let body = String(decoding: data, as: UTF8.self)
      var loadedPlayers: [LichessFollowedPlayer] = []
      for line in body.split(whereSeparator: \.isNewline) {
        let lineData = Data(line.utf8)
        if let player = try? LichessPlayerParser.parseFollowedPlayer(from: lineData) {
          loadedPlayers.append(player)
        }
      }

      guard !loadedPlayers.isEmpty || body.allSatisfy(\.isWhitespace) else {
        throw LichessAPIError.invalidResponse
      }
      following = loadedPlayers
      events.insert(
        LichessEvent(title: "Following updated", detail: "\(following.count) players", systemImage: "person.2"),
        at: 0
      )
    } catch {
      guard socialSessionID == sessionID else { return }
      events.insert(
        LichessEvent(title: "Following refresh failed", detail: error.localizedDescription, systemImage: "exclamationmark.triangle"),
        at: 0
      )
    }
  }

  func selectSeekPreset(_ preset: SeekPreset) {
    selectedSeekPreset = preset
  }

  func challenge(_ player: LichessFollowedPlayer, preset: SeekPreset = SeekPreset.defaults[0]) async {
    guard isConfigured else {
      events.insert(
        LichessEvent(title: "Sign-in required", detail: "Sign in with Lichess before challenging \(player.username).", systemImage: "person.crop.circle"),
        at: 0
      )
      return
    }

    await sendChallenge(username: player.username, rating: player.rapidRating ?? 1500, preset: preset, icon: "paperplane", kind: .player)
  }

  func refreshOnlineBots() async {
    guard isConfigured else {
      events.insert(
        LichessEvent(title: "Sign-in required", detail: "Sign in with Lichess to load online bots.", systemImage: "person.crop.circle"),
        at: 0
      )
      return
    }

    let sessionID = socialSessionID
    do {
      let data = try await apiClient.data(for: api.onlineBotsRequest())
      guard socialSessionID == sessionID else { return }
      let body = String(decoding: data, as: UTF8.self)
      var loadedBots: [LichessBotPlayer] = []
      for line in body.split(whereSeparator: \.isNewline) {
        let lineData = Data(line.utf8)
        if let bot = try? LichessPlayerParser.parseBotPlayer(from: lineData) {
          loadedBots.append(bot)
        }
      }

      guard !loadedBots.isEmpty || body.allSatisfy(\.isWhitespace) else {
        throw LichessAPIError.invalidResponse
      }
      onlineBots = loadedBots
      events.insert(
        LichessEvent(title: "Online bots updated", detail: "\(onlineBots.count) bots", systemImage: "cpu"),
        at: 0
      )
    } catch {
      guard socialSessionID == sessionID else { return }
      events.insert(
        LichessEvent(title: "Bot list refresh failed", detail: error.localizedDescription, systemImage: "exclamationmark.triangle"),
        at: 0
      )
    }
  }

  func challengeBot(_ bot: LichessBotPlayer, preset: SeekPreset? = nil) async {
    guard isConfigured else {
      events.insert(
        LichessEvent(title: "Sign-in required", detail: "Sign in with Lichess before challenging \(bot.username).", systemImage: "person.crop.circle"),
        at: 0
      )
      return
    }

    let chosenPreset = preset ?? selectedSeekPreset
    await sendChallenge(username: bot.username, rating: bot.rating ?? 1500, preset: chosenPreset, icon: "cpu", kind: .bot)
  }

  func openPreviewGame() {
    isSearching = false
    isInGame = true
    hasLoadedGameState = true
    activeGame.status = "started"
    isBoardFlipped = false
  }

  func returnHome() {
    clearPendingDirectChallenge()
    gameStreamTask?.cancel()
    gameStreamTask = nil
    gameStreamRunID = UUID()
    isInGame = false
    hasLoadedGameState = false
    isSearching = false
    selectedSquare = nil
    activeInitialFEN = nil
    replayCache = LichessReplayCache()
    opponentPresenceMessage = nil
    canClaimVictory = false
    canClaimDraw = false
    abandonMoveSubmission()
    isBoardFlipped = false
    pendingPromotion = nil
  }

  func flipBoard() {
    isBoardFlipped.toggle()
  }

  func accept(_ challenge: LichessChallenge) {
    submitChallengeDecision(
      challenge,
      title: "Challenge accepted",
      status: .accepted,
      icon: "checkmark.circle",
      request: api.acceptChallengeRequest(challengeId: challenge.id)
    )
  }

  func decline(_ challenge: LichessChallenge) {
    submitChallengeDecision(
      challenge,
      title: "Challenge declined",
      status: .declined,
      icon: "xmark.circle",
      request: api.declineChallengeRequest(challengeId: challenge.id)
    )
  }

  func playMove(to square: BoardSquare) {
    guard hasLoadedGameState else {
      events.insert(
        LichessEvent(title: "Board syncing", detail: "Wait for the live game state before making a move.", systemImage: "hourglass"),
        at: 0
      )
      return
    }

    guard activeGame.status == "started" else {
      events.insert(
        LichessEvent(title: "Move blocked", detail: "This game is not currently active.", systemImage: "exclamationmark.triangle"),
        at: 0
      )
      return
    }

    guard activeGame.isMyTurn else {
      events.insert(
        LichessEvent(title: "Move blocked", detail: "It is not your turn.", systemImage: "hand.raised"),
        at: 0
      )
      return
    }

    guard let selectedSquare else {
      if pieceSymbol(at: square) != nil {
        self.selectedSquare = square
      }
      return
    }

    defer { self.selectedSquare = nil }

    guard selectedSquare != square else {
      return
    }

    guard !isSubmittingMove else {
      return
    }

    let start = Square(selectedSquare.uci)
    let end = Square(square.uci)
    if LichessBoardPositionBuilder.requiresPromotion(from: start, to: end, on: board),
       !AppPreferences.autoPromoteToQueen {
      pendingPromotion = PendingPromotion(
        start: start,
        end: end,
        color: board.position.sideToMove,
        gameID: activeGame.id,
        origin: movePosition
      )
      return
    }

    guard let move = LichessBoardPositionBuilder.outgoingMoveUCI(
      from: start,
      to: end,
      on: board,
      promotion: .queen
    ) else {
      events.insert(
        LichessEvent(title: "Illegal move", detail: "\(selectedSquare.uci)\(square.uci)", systemImage: "exclamationmark.triangle"),
        at: 0
      )
      return
    }

    submitMove(move)
  }

  private func isCurrentPromotion(_ choice: PendingPromotion) -> Bool {
    isInGame && hasLoadedGameState && activeGame.status == "started" && activeGame.isMyTurn &&
      activeGame.id == choice.gameID && board.position.sideToMove == choice.color &&
      movePosition == choice.origin &&
      LichessBoardPositionBuilder.requiresPromotion(from: choice.start, to: choice.end, on: board)
  }

  func choosePromotion(_ option: PromotionPieceOption) {
    guard let pendingPromotion else { return }
    guard isCurrentPromotion(pendingPromotion) else {
      self.pendingPromotion = nil
      return
    }

    guard let move = LichessBoardPositionBuilder.outgoingMoveUCI(
      from: pendingPromotion.start,
      to: pendingPromotion.end,
      on: board,
      promotion: option.kind
    ) else {
      self.pendingPromotion = nil
      events.insert(
        LichessEvent(title: "Illegal move", detail: "\(pendingPromotion.start.notation)\(pendingPromotion.end.notation)", systemImage: "exclamationmark.triangle"),
        at: 0
      )
      return
    }

    self.pendingPromotion = nil
    submitMove(move)
  }

  func cancelPromotion() {
    pendingPromotion = nil
  }

  private func submitMove(_ move: String) {
    guard isConfigured else { return }
    guard !activeGame.id.isEmpty else {
      events.insert(
        LichessEvent(title: "Move blocked", detail: "No live game is connected.", systemImage: "exclamationmark.triangle"),
        at: 0
      )
      return
    }

    pendingPromotion = nil
    // Capture both the destination game and the board the player moved on.
    let request = api.moveRequest(gameId: activeGame.id, move: move)
    let id = UUID()
    let origin = movePosition
    let intent = LichessRequestIntent()
    events.insert(
      LichessEvent(title: "Sending move", detail: move, systemImage: "arrow.up.right.square"),
      at: 0
    )

    let response = Task<Void, Never> { [weak self, apiClient] in
      do {
        _ = try await apiClient.data(for: request, moveIntent: intent)
        self?.finishMove(id: id, move: move, error: nil)
      } catch {
        self?.finishMove(id: id, move: move, error: error)
      }
    }
    moveSubmission = MoveSubmission(id: id, origin: origin, intent: intent, response: response)
  }

  private func finishMove(id: UUID, move: String, error: Error?) {
    guard let submission = moveSubmission, submission.id == id else { return }
    moveSubmission = nil
    guard !submission.intent.isCancelled, isInGame, activeGame.status == "started",
          movePosition == submission.origin else { return }

    if let error {
      recordEvent(title: "Move failed", detail: error.localizedDescription, icon: "exclamationmark.triangle")
    } else {
      applyConfirmedLocalMove(move)
    }
  }

  private func cancelPendingMove() {
    guard let submission = moveSubmission else { return }
    submission.intent.cancel()
    moveSubmission = nil
    submission.response.cancel()
  }

  private func abandonMoveSubmission() {
    cancelPendingMove()
    awaitingEchoOrigin = nil
  }

  func selectBoardSquare(_ square: Square) {
    playMove(to: boardSquare(square))
  }

  func legalDestinations(for square: BoardSquare) -> Set<BoardSquare> {
    Set(
      board.legalMoves(forPieceAt: Square(square.uci)).map {
        BoardSquare(file: $0.file.number - 1, rank: $0.rank.value - 1)
      }
    )
  }

  func pieceSymbol(at square: BoardSquare) -> String? {
    guard let piece = board.position.piece(at: Square(square.uci)) else {
      return nil
    }

    return switch (piece.color, piece.kind) {
    case (.white, .king): "♔"
    case (.white, .queen): "♕"
    case (.white, .rook): "♖"
    case (.white, .bishop): "♗"
    case (.white, .knight): "♘"
    case (.white, .pawn): "♙"
    case (.black, .king): "♚"
    case (.black, .queen): "♛"
    case (.black, .rook): "♜"
    case (.black, .bishop): "♝"
    case (.black, .knight): "♞"
    case (.black, .pawn): "♟"
    }
  }

  func sendChat() {
    guard isConfigured else { return }
    let text = draftMessage.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else {
      return
    }

    guard !activeGame.id.isEmpty, !isSendingChat else {
      return
    }

    isSendingChat = true
    let room = selectedRoom
    draftMessage = ""
    Task { [weak self] in
      guard let self else { return }
      do {
        _ = try await self.apiClient.data(for: self.api.chatRequest(gameId: self.activeGame.id, room: room, text: text))
        await self.recordEvent(title: "Chat sent", detail: text, icon: "paperplane")
        await MainActor.run {
          self.isSendingChat = false
        }
      } catch {
        await self.recordEvent(title: "Chat failed", detail: error.localizedDescription, icon: "exclamationmark.triangle")
        await MainActor.run {
          self.draftMessage = text
          self.isSendingChat = false
        }
      }
    }
  }

  func resign() {
    submitGameAction(title: "Resign", icon: "flag", request: api.resignRequest(gameId: activeGame.id))
  }

  func abort() {
    submitGameAction(title: "Abort", icon: "stop.circle", request: api.abortRequest(gameId: activeGame.id))
  }

  func offerDraw() {
    submitGameAction(title: "Draw offer", icon: "equal.circle", request: api.drawRequest(gameId: activeGame.id, accept: true))
  }

  func requestTakeback() {
    submitGameAction(title: "Takeback", icon: "arrow.uturn.backward.circle", request: api.takebackRequest(gameId: activeGame.id, accept: true))
  }

  func claimVictory() {
    submitGameAction(title: "Claim victory", icon: "crown", request: api.claimVictoryRequest(gameId: activeGame.id))
  }

  func claimDraw() {
    submitGameAction(title: "Claim draw", icon: "equal.square", request: api.claimDrawRequest(gameId: activeGame.id))
  }

  func berserk() {
    submitGameAction(title: "Berserk", icon: "bolt", request: api.berserkRequest(gameId: activeGame.id))
  }

  private func updateChallenge(_ challenge: LichessChallenge, status: ChallengeStatus) {
    guard let index = challenges.firstIndex(where: { $0.id == challenge.id }) else {
      return
    }

    challenges[index].status = status
  }

  private var api: LichessBoardAPI {
    LichessBoardAPI(accessToken: accessToken)
  }

  private func startEventStreamIfNeeded(forceRestart: Bool = false) {
    guard isConfigured else { return }
    if forceRestart {
      eventStreamTask?.cancel()
      eventStreamTask = nil
      eventStreamRunID = UUID()
    }
    guard eventStreamTask == nil else { return }

    let runID = UUID()
    eventStreamRunID = runID
    eventStreamTask = Task { [weak self] in
      guard let self else { return }
      defer {
        Task { @MainActor in
          if self.eventStreamRunID == runID {
            self.eventStreamTask = nil
          }
        }
      }

      await self.runEventStream(runID: runID)
    }
  }

  private func runEventStream(runID: UUID) async {
    var backoff = ReconnectBackoff()
    var reconnectEventRecorded = false

    while eventStreamRunID == runID, isConfigured, !Task.isCancelled {
      var disconnectDetail = "The event stream ended."

      do {
        let (bytes, response) = try await self.urlSession.bytes(for: api.eventStreamRequest())
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse else {
          throw LichessAPIError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
          throw LichessAPIError.http(statusCode: http.statusCode, body: nil)
        }

        streamState = .connected
        backoff.reset()
        reconnectEventRecorded = false
        recordEvent(title: "Event stream open", detail: "Waiting for game and challenge events.", icon: "antenna.radiowaves.left.and.right")

        for try await line in bytes.lines {
          try Task.checkCancellation()
          guard let data = line.data(using: .utf8), !line.isEmpty else { continue }
          handleEventStreamLine(data)
        }
      } catch is CancellationError {
        return
      } catch {
        disconnectDetail = error.localizedDescription
      }

      guard eventStreamRunID == runID, isConfigured, !Task.isCancelled else { return }

      streamState = .reconnecting
      if !reconnectEventRecorded {
        recordEvent(title: "Event stream reconnecting", detail: disconnectDetail, icon: "arrow.triangle.2.circlepath")
        reconnectEventRecorded = true
      }

      do {
        try await Task.sleep(for: .seconds(backoff.nextDelay()))
      } catch is CancellationError {
        return
      } catch {
        return
      }
    }
  }

  func handleEventStreamLine(_ data: Data) {
    guard let envelope = try? JSONDecoder().decode(EventEnvelope.self, from: data) else { return }
    switch envelope.type {
    case "gameStart":
      guard let event = try? JSONDecoder().decode(GameStartEvent.self, from: data) else { return }
      // The account stream can replay a start after reconnect. This game already
      // owns a board stream (or has finished); do not reset its known state.
      guard !isInGame || activeGame.id != event.game.gameId else { return }
      isSearching = false
      if let pendingDirectChallengeID {
        updateChallengeStatus(id: pendingDirectChallengeID, status: .accepted)
      }
      clearPendingDirectChallenge()
      seekTask?.cancel()
      seekTask = nil
      seekTimeoutTask?.cancel()
      seekTimeoutTask = nil
      streamState = .connected
      activeGame = LichessGame(
        id: event.game.gameId,
        opponent: event.game.opponent.username ?? event.game.opponent.id ?? "Opponent",
        opponentRating: event.game.opponent.rating ?? 1500,
        myColor: event.game.color.capitalized,
        speed: event.game.speed.capitalized,
        status: event.game.status?.name ?? "started",
        whiteTime: formatSeconds(event.game.secondsLeft ?? 0),
        blackTime: formatSeconds(event.game.secondsLeft ?? 0),
        isMyTurn: event.game.isMyTurn,
        lastMove: event.game.lastMove ?? "",
        moves: event.game.lastMove.map { $0.isEmpty ? [] : [$0] } ?? [],
        chat: []
      )
      isBoardFlipped = event.game.color.lowercased() == "black"
      isInGame = true
      hasLoadedGameState = false
      activeInitialFEN = nil
      replayCache = LichessReplayCache()
      opponentPresenceMessage = nil
      canClaimVictory = false
      canClaimDraw = false
      pendingPromotion = nil
      abandonMoveSubmission()
      startGameStream(gameID: event.game.gameId)
      events.insert(
        LichessEvent(title: "Game started", detail: "\((event.game.opponent.username ?? event.game.opponent.id) ?? "Opponent") • \(event.game.speed.capitalized)", systemImage: "play.circle"),
        at: 0
      )
    case "challenge":
      guard let event = try? JSONDecoder().decode(ChallengeEvent.self, from: data) else { return }
      let newChallenge = LichessChallenge(
        id: event.challenge.id,
        opponent: event.challenge.destUser?.name ?? event.challenge.challenger.name,
        rating: event.challenge.challenger.rating ?? 1500,
        control: event.challenge.timeControl?.show ?? "Challenge",
        rated: event.challenge.rated,
        status: .pending
      )
      challenges.removeAll { $0.id == newChallenge.id }
      challenges.insert(newChallenge, at: 0)
      events.insert(
        LichessEvent(title: "Challenge received", detail: newChallenge.opponent, systemImage: "tray"),
        at: 0
      )
    case "challengeDeclined":
      guard let event = try? JSONDecoder().decode(ChallengeEvent.self, from: data) else { return }
      updateChallengeStatus(id: event.challenge.id, status: .declined)
      if isPendingDirectChallenge(event.challenge) {
        clearPendingDirectChallenge()
      }
      events.insert(
        LichessEvent(title: "Challenge declined", detail: event.challenge.destUser?.name ?? event.challenge.challenger.name, systemImage: "xmark.circle"),
        at: 0
      )
    case "challengeCanceled":
      guard let event = try? JSONDecoder().decode(ChallengeEvent.self, from: data) else { return }
      updateChallengeStatus(id: event.challenge.id, status: .canceled)
      if isPendingDirectChallenge(event.challenge) {
        clearPendingDirectChallenge()
      }
      events.insert(
        LichessEvent(title: "Challenge canceled", detail: event.challenge.destUser?.name ?? event.challenge.challenger.name, systemImage: "xmark.circle"),
        at: 0
      )
    case "gameFinish":
      guard let event = try? JSONDecoder().decode(GameFinishEvent.self, from: data) else { return }
      if isInGame, activeGame.id == event.game.gameId, Self.isPlayingStatus(activeGame.status) {
        activeGame.status = "finished"
        cancelPendingMove()
        pendingPromotion = nil
      }
      events.insert(
        LichessEvent(title: "Game finished", detail: event.game.gameId, systemImage: "flag.checkered"),
        at: 0
      )
    default:
      break
    }
  }

  private func sendChallenge(
    username: String,
    rating: Int,
    preset: SeekPreset,
    icon: String,
    kind: PendingDirectChallengeKind
  ) async {
    guard !isSendingDirectChallenge else {
      events.insert(
        LichessEvent(title: "Challenge pending", detail: pendingDirectChallengeLabel ?? "Wait for the current challenge to resolve.", systemImage: "clock"),
        at: 0
      )
      return
    }

    let intent = LichessRequestIntent()
    directChallengeIntent = intent
    isSendingDirectChallenge = true
    pendingDirectChallengeID = nil
    pendingDirectChallengeOpponent = username
    pendingDirectChallengeLabel = "\(username) • \(preset.title)"
    pendingDirectChallengeKind = kind

    do {
      let data = try await apiClient.data(for: api.challengeRequest(username: username, preset: preset), moveIntent: intent)
      guard directChallengeIntent === intent else { return }
      let challengeID = try JSONDecoder().decode(ChallengeCreateResponse.self, from: data).id
      pendingDirectChallengeID = challengeID
      challenges.removeAll { $0.id == challengeID }
      challenges.insert(
        LichessChallenge(
          id: challengeID,
          opponent: username,
          rating: rating,
          control: preset.title,
          rated: preset.rated,
          status: .pending
        ),
        at: 0
      )
      startDirectChallengeTimeout(for: challengeID)
      events.insert(
        LichessEvent(title: "Challenge sent", detail: "\(username) • \(preset.title)", systemImage: icon),
        at: 0
      )
    } catch {
      guard directChallengeIntent === intent else { return }
      clearPendingDirectChallenge()
      events.insert(
        LichessEvent(title: "Challenge failed", detail: error.localizedDescription, systemImage: "exclamationmark.triangle"),
        at: 0
      )
    }
  }

  func cancelPendingDirectChallenge() async {
    guard isConfigured,
          !isCancellingDirectChallenge,
          let challengeID = pendingDirectChallengeID else {
      return
    }

    let intent = LichessRequestIntent()
    directChallengeIntent = intent
    isCancellingDirectChallenge = true
    defer {
      if directChallengeIntent === intent { isCancellingDirectChallenge = false }
    }

    do {
      _ = try await apiClient.data(for: api.cancelChallengeRequest(challengeId: challengeID), moveIntent: intent)
      guard directChallengeIntent === intent else { return }
      updateChallengeStatus(id: challengeID, status: .canceled)
      let detail = pendingDirectChallengeLabel ?? challengeID
      clearPendingDirectChallenge()
      events.insert(
        LichessEvent(title: "Challenge canceled", detail: detail, systemImage: "xmark.circle"),
        at: 0
      )
    } catch {
      guard directChallengeIntent === intent else { return }
      events.insert(
        LichessEvent(title: "Challenge cancel failed", detail: error.localizedDescription, systemImage: "exclamationmark.triangle"),
        at: 0
      )
    }
  }

  private func startDirectChallengeTimeout(for challengeID: String) {
    directChallengeTimeoutTask?.cancel()
    directChallengeTimeoutTask = Task { [weak self] in
      guard let self else { return }
      do {
        try await Task.sleep(for: .seconds(60))
        guard !Task.isCancelled else { return }
        guard self.pendingDirectChallengeID == challengeID, self.isSendingDirectChallenge else { return }

        self.updateChallengeStatus(id: challengeID, status: .canceled)
        let detail = self.pendingDirectChallengeLabel ?? challengeID
        self.clearPendingDirectChallenge()
        self.events.insert(
          LichessEvent(title: "Challenge expired", detail: detail, systemImage: "clock.badge.exclamationmark"),
          at: 0
        )
      } catch is CancellationError {
        return
      } catch {
        return
      }
    }
  }

  private func clearPendingDirectChallenge() {
    directChallengeIntent?.cancel()
    directChallengeIntent = nil
    isCancellingDirectChallenge = false
    directChallengeTimeoutTask?.cancel()
    directChallengeTimeoutTask = nil
    isSendingDirectChallenge = false
    pendingDirectChallengeOpponent = nil
    pendingDirectChallengeLabel = nil
    pendingDirectChallengeKind = nil
    pendingDirectChallengeID = nil
  }

  private func isPendingDirectChallenge(_ challenge: IncomingChallenge) -> Bool {
    guard isSendingDirectChallenge else { return false }
    if let pendingDirectChallengeID { return pendingDirectChallengeID == challenge.id }
    guard let opponent = pendingDirectChallengeOpponent else { return false }
    return opponent == challenge.destUser?.name || opponent == challenge.challenger.name
  }

  private func handleSeekFailure(message: String) {
    isSearching = false
    seekTask = nil
    seekTimeoutTask?.cancel()
    seekTimeoutTask = nil
    events.insert(
      LichessEvent(title: "Seek ended", detail: message, systemImage: "exclamationmark.triangle"),
      at: 0
    )
  }

  private func handleSeekClosure() async {
    seekTask = nil

    do {
      try await Task.sleep(for: .seconds(3))
    } catch is CancellationError {
      return
    } catch {
      return
    }

    guard isSearching, !isInGame else {
      return
    }
    handleSeekFailure(message: "Seek closed before a gameStart event arrived. Try again or challenge a player directly.")
  }

  private func recordEvent(title: String, detail: String, icon: String) {
    events.insert(
      LichessEvent(title: title, detail: detail, systemImage: icon),
      at: 0
    )
  }

  private func formatSeconds(_ seconds: Int) -> String {
    let minutes = seconds / 60
    let remainder = seconds % 60
    return String(format: "%02d:%02d", minutes, remainder)
  }

  private func startGameStream(gameID: String, allowFinalHandoff: Bool = false) {
    gameStreamTask?.cancel()
    gameStreamRunID = UUID()
    let runID = gameStreamRunID
    gameStreamTask = Task { [weak self] in
      guard let self else { return }
      defer {
        Task { @MainActor in
          if self.gameStreamRunID == runID {
            self.gameStreamTask = nil
          }
        }
      }

      await self.runGameStream(gameID: gameID, runID: runID, allowFinalHandoff: allowFinalHandoff)
    }
  }

  private func runGameStream(gameID: String, runID: UUID, allowFinalHandoff: Bool) async {
    var firstAttempt = true
    var awaitingRefreshSnapshot = allowFinalHandoff
    var backoff = ReconnectBackoff()
    var reconnectEventRecorded = false

    while gameStreamRunID == runID,
          isInGame,
          activeGame.id == gameID,
          !Task.isCancelled {
      let openForFinal = awaitingRefreshSnapshot && firstAttempt && activeGame.status == "finished"
      guard activeGame.status == "started" || openForFinal else { return }
      firstAttempt = false
      var disconnectDetail = "The game stream ended."

      do {
        let (bytes, response) = try await self.urlSession.bytes(for: api.gameStreamRequest(gameId: gameID))
        defer { if awaitingRefreshSnapshot { bytes.task.cancel() } }
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse else {
          throw LichessAPIError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
          throw LichessAPIError.http(statusCode: http.statusCode, body: nil)
        }

        backoff.reset()
        reconnectEventRecorded = false

        for try await line in bytes.lines {
          try Task.checkCancellation()
          if awaitingRefreshSnapshot, hasExactBoardResult { return }
          guard let data = line.data(using: .utf8), !line.isEmpty else { continue }
          let appliedFull = handleGameStreamLine(data)
          if awaitingRefreshSnapshot {
            if hasExactBoardResult { return }
            if appliedFull, Self.isPlayingStatus(activeGame.status) { awaitingRefreshSnapshot = false }
          }
        }
      } catch is CancellationError {
        return
      } catch {
        disconnectDetail = error.localizedDescription
      }

      guard !openForFinal, gameStreamRunID == runID,
            isInGame,
            activeGame.id == gameID,
            activeGame.status == "started",
            !Task.isCancelled else {
        return
      }

      if !reconnectEventRecorded {
        recordEvent(title: "Game stream reconnecting", detail: disconnectDetail, icon: "arrow.triangle.2.circlepath")
        reconnectEventRecorded = true
      }

      do {
        try await Task.sleep(for: .seconds(backoff.nextDelay()))
      } catch is CancellationError {
        return
      } catch {
        return
      }
    }
  }

  // The two streams are independently ordered. An account finish is final but
  // generic; a terminal board snapshot is authoritative for the exact result.
  private static func isPlayingStatus(_ status: String) -> Bool {
    status == "created" || status == "started"
  }

  private var hasExactBoardResult: Bool {
    activeGame.status != "finished" && !Self.isPlayingStatus(activeGame.status)
  }

  private func canApplyBoardStatus(_ incoming: String) -> Bool {
    Self.isPlayingStatus(activeGame.status) || !Self.isPlayingStatus(incoming)
  }

  @discardableResult
  func handleGameStreamLine(_ data: Data) -> Bool {
    guard let envelope = try? JSONDecoder().decode(EventEnvelope.self, from: data) else { return false }

    switch envelope.type {
    case "gameFull":
      guard let event = try? JSONDecoder().decode(GameFullEvent.self, from: data),
            event.id == activeGame.id else { return false }
      let acceptsStatus = canApplyBoardStatus(event.state.status)
      // Finish can beat even the first snapshot. Keep that first FEN so a
      // later terminal move list can still be replayed on a custom board.
      guard acceptsStatus || (!hasLoadedGameState && activeGame.status == "finished") else { return false }
      let myColor = activeGame.myColor.lowercased() == "white" ? "white" : "black"
      let meIsWhite = myColor == "white"
      let opponentPlayer = meIsWhite ? event.black : event.white

      activeGame.opponent = opponentPlayer.name
      activeGame.opponentRating = opponentPlayer.rating ?? activeGame.opponentRating
      activeGame.speed = gameSpeedLabel(speed: event.speed, clock: event.clock, daysPerTurn: event.daysPerTurn)
      if acceptsStatus { activeGame.status = event.state.status }
      awaitingEchoOrigin = nil
      activeInitialFEN = event.initialFen
      updateBoardState(initialFEN: event.initialFen, movesString: event.state.moves)
      updateClockState(
        state: event.state,
        meIsWhite: meIsWhite,
        fallbackInitial: event.clock?.initial ?? 0
      )
      hasLoadedGameState = true
      events.insert(
        LichessEvent(title: "Board ready", detail: "Live game state loaded.", systemImage: "checkmark.circle"),
        at: 0
      )
      return true
    case "gameState":
      guard let event = try? JSONDecoder().decode(GameStateEvent.self, from: data),
            canApplyBoardStatus(event.status) else { return false }
      let meIsWhite = activeGame.myColor.lowercased() == "white"
      let previousStatus = activeGame.status
      activeGame.status = event.status
      updateBoardState(initialFEN: activeInitialFEN, movesString: event.moves)
      updateClockState(state: event, meIsWhite: meIsWhite, fallbackInitial: 0)
      if event.status != "started" {
        pendingPromotion = nil
      }
      if previousStatus != event.status, event.status != "started" {
        events.insert(
          LichessEvent(title: "Game status", detail: event.status.capitalized, systemImage: "info.circle"),
          at: 0
        )
      }
    case "chatLine":
      guard let line = try? JSONDecoder().decode(ChatLineEvent.self, from: data) else { return false }
      let room = line.room == "spectator" ? ChatRoom.spectator : .player
      activeGame.chat.insert(ChatLine(user: line.username, text: line.text, room: room), at: 0)
    case "opponentGone":
      guard let event = try? JSONDecoder().decode(OpponentGoneEvent.self, from: data) else { return false }
      let detail: String
      if event.gone {
        let winText = event.claimWinInSeconds.map { $0 <= 0 ? "Win can be claimed." : "Win in \($0)s." }
        let drawText = event.claimDrawInSeconds.map { $0 <= 0 ? "Draw can be claimed." : "Draw in \($0)s." }
        let claimDetail = [winText, drawText].compactMap(\.self).joined(separator: " ")
        detail = claimDetail.isEmpty ? "Opponent left the game." : claimDetail
        opponentPresenceMessage = detail
        canClaimVictory = (event.claimWinInSeconds ?? Int.max) <= 0
        canClaimDraw = (event.claimDrawInSeconds ?? Int.max) <= 0
      } else {
        detail = "Opponent returned."
        opponentPresenceMessage = nil
        canClaimVictory = false
        canClaimDraw = false
      }
      events.insert(
        LichessEvent(title: "Presence update", detail: detail, systemImage: "person.crop.circle.badge.exclamationmark"),
        at: 0
      )
    default:
      break
    }
    return false
  }

  private func updateBoardState(initialFEN: String?, movesString: String) {
    let result = replayCache.resolve(gameID: activeGame.id, initialFEN: initialFEN, movesString: movesString)
    if let origin = awaitingEchoOrigin, activeGame.status == "started",
       result.moves == origin.moves, result.board.position.fen == origin.fen {
      return
    }
    awaitingEchoOrigin = nil
    let previousMoveCount = activeGame.moves.count

    board = result.board
    activeGame.moves = result.moves
    activeGame.lastMove = result.lastMove
    activeGame.isMyTurn = board.position.sideToMove == (activeGame.myColor.lowercased() == "white" ? .white : .black)
    if let pendingPromotion, !isCurrentPromotion(pendingPromotion) {
      self.pendingPromotion = nil
    }

    if let submission = moveSubmission, activeGame.status != "started" || movePosition != submission.origin {
      // Supersede unsent work as well as its reply, including a queued 429 retry.
      cancelPendingMove()
    }

    if hasLoadedGameState,
       result.moves.count > previousMoveCount,
       let lastAppliedMove = result.lastAppliedMove {
      playMoveSound(lastAppliedMove)
    }
  }

  private func updateClockState(state: GameStateEvent, meIsWhite: Bool, fallbackInitial: Int) {
    let whiteMillis = state.wtime ?? fallbackInitial
    let blackMillis = state.btime ?? fallbackInitial
    activeGame.whiteTime = formatMilliseconds(whiteMillis)
    activeGame.blackTime = formatMilliseconds(blackMillis)
    activeGame.isMyTurn = board.position.sideToMove == (meIsWhite ? .white : .black)
  }

  private func gameSpeedLabel(speed: String, clock: GameClock?, daysPerTurn: Int?) -> String {
    if let daysPerTurn {
      return "Correspondence \(daysPerTurn)d"
    }
    if let clock {
      let minutes = clock.initial / 60000
      return "\(speed.capitalized) \(minutes)+\(clock.increment)"
    }
    return speed.capitalized
  }

  private func formatMilliseconds(_ milliseconds: Int) -> String {
    formatSeconds(max(milliseconds / 1000, 0))
  }

  func applyConfirmedLocalMoveForTesting(_ move: String) {
    applyConfirmedLocalMove(move)
  }

  private func applyConfirmedLocalMove(_ move: String) {
    guard hasLoadedGameState else {
      return
    }

    var confirmedBoard = board
    guard let appliedMove = LichessBoardPositionBuilder.apply(uciMove: move, to: &confirmedBoard) else {
      return
    }

    awaitingEchoOrigin = movePosition
    board = confirmedBoard
    activeGame.moves.append(move)
    activeGame.lastMove = move
    activeGame.isMyTurn = board.position.sideToMove == (activeGame.myColor.lowercased() == "white" ? .white : .black)
    playMoveSound(appliedMove)
  }

  private func chessSquare(_ square: BoardSquare) -> Square {
    Square(square.uci)
  }

  private func boardSquare(_ square: Square) -> BoardSquare {
    BoardSquare(file: square.file.number - 1, rank: square.rank.value - 1)
  }

  private func submitGameAction(title: String, icon: String, request: URLRequest) {
    guard isConfigured else { return }
    guard !activeGame.id.isEmpty, !isSubmittingGameAction else {
      return
    }

    isSubmittingGameAction = true
    events.insert(
      LichessEvent(title: "\(title) requested", detail: activeGame.id, systemImage: icon),
      at: 0
    )

    Task { [weak self] in
      guard let self else { return }
      defer {
        Task { @MainActor in
          self.isSubmittingGameAction = false
        }
      }

      do {
        _ = try await self.apiClient.data(for: request)
        await self.recordEvent(title: "\(title) sent", detail: activeGame.id, icon: icon)
      } catch {
        await self.recordEvent(title: "\(title) failed", detail: error.localizedDescription, icon: "exclamationmark.triangle")
      }
    }
  }

  private func submitChallengeDecision(
    _ challenge: LichessChallenge,
    title: String,
    status: ChallengeStatus,
    icon: String,
    request: URLRequest
  ) {
    guard isConfigured else {
      events.insert(
        LichessEvent(title: "Sign-in required", detail: "Sign in with Lichess before responding.", systemImage: "person.crop.circle"),
        at: 0
      )
      return
    }

    guard !isSubmittingChallengeAction else {
      return
    }

    isSubmittingChallengeAction = true
    events.insert(
      LichessEvent(title: "\(title) requested", detail: challenge.opponent, systemImage: icon),
      at: 0
    )

    Task { [weak self] in
      guard let self else { return }
      defer {
        Task { @MainActor in
          self.isSubmittingChallengeAction = false
        }
      }

      do {
        _ = try await self.apiClient.data(for: request)
        await MainActor.run {
          self.updateChallenge(challenge, status: status)
        }
        await self.recordEvent(title: title, detail: challenge.opponent, icon: icon)
      } catch {
        await self.recordEvent(title: "Challenge response failed", detail: error.localizedDescription, icon: "exclamationmark.triangle")
      }
    }
  }

  private func updateChallengeStatus(id: String, status: ChallengeStatus) {
    guard let index = challenges.firstIndex(where: { $0.id == id }) else {
      return
    }
    challenges[index].status = status
  }
}
