import Foundation
import ChessKit

@Observable
@MainActor
final class LichessClientModel {
  enum PendingDirectChallengeKind {
    case player
    case bot
  }

  struct GameOffer: Hashable {
    enum Kind: CaseIterable { case draw, takeback }
    var kind: Kind
    var color: Piece.Color
  }

  struct PendingPromotion {
    var start: Square
    var end: Square
    var color: Piece.Color
  }

  var accessToken = ""
  var accountUsername = ""
  var streamState = StreamConnectionState.disconnected
  var activeGame = LichessGame.sample
  var isInGame = false
  var hasLoadedGameState = false
  var isSearching = false
  var isAuthenticating = false
  var authError: String?
  var challenges: [LichessChallenge] = []
  enum FollowingAccess: Equatable { case available, authorizing, needsSignIn }
  // A replacement token may still lack follow:read. Only explicit sign-in
  // starts a fresh consent cycle, never a second 403 or a cancelled prompt.
  struct FollowConsent {
    private(set) var access = FollowingAccess.available
    private(set) var includesPuzzles = false
    private var attempted = false

    mutating func beginUpgrade() -> Bool {
      guard access == .available else { return false }
      guard !attempted else {
        access = .needsSignIn
        return false
      }
      attempted = true
      access = .authorizing
      return true
    }

    mutating func authorized(includePuzzles: Bool, forUpgrade: Bool) {
      includesPuzzles = includePuzzles
      access = .available
      if !forUpgrade { attempted = false }
    }

    mutating func requireExplicitSignIn() { access = .needsSignIn }
  }

  private var followConsent = FollowConsent()
  var followingAccess: FollowingAccess { followConsent.access }
  private var sessionGeneration = UUID()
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
  var isSubmittingMove = false
  var isSendingChat = false
  var isSubmittingGameAction = false
  var isSubmittingChallengeAction = false
  var isSendingDirectChallenge = false
  var isCancellingDirectChallenge = false
  var pendingDirectChallengeOpponent: String?
  var pendingDirectChallengeLabel: String?
  var pendingDirectChallengeKind: PendingDirectChallengeKind?
  var pendingDirectChallengeID: String?

  struct OpenInvite {
    let challenge: LichessResponse.OpenChallenge
    let expiresAt: Date
    let clock: String
  }
  private(set) var openInvite: OpenInvite?
  private(set) var openInviteError: String?
  private var openInviteOperation: UUID?
  var isUpdatingOpenInvite: Bool { openInviteOperation != nil }
  var opponentPresenceMessage: String?
  var canClaimVictory = false
  var canClaimDraw = false
  var pendingPromotion: PendingPromotion?
  private var activeInitialFEN: String?
  /// The winner Lichess reported for the game on screen.
  private(set) var winner: Piece.Color?
  private var offers: Set<GameOffer> = []
  /// Changes on sign-out, so replies to earlier requests are dropped.
  private var signOutCount = 0
  /// Changes whenever a board is entered or left, or its stream drops or restarts.
  /// The same game ID reopened is a different generation.
  private var gameGeneration = 0
  /// Identifies the one move awaiting a reply; cleared when its game is left or replaced.
  private var pendingMoveID: UUID?
  /// Counts server positions, so a late reply can tell it has been overtaken.
  private var serverRevision = 0
  /// Games known to be over. Nothing later may reopen one.
  private var finishedGameIDs: Set<String> = []
  /// Another live game Lichess announced while this board was in use.
  private(set) var otherGame: StartedGame?
  /// A write's reply was lost: the board waits for the server to say what happened.
  private(set) var isAwaitingState = false
  private var pendingSubmittedMove: String?
  /// Display only; see `GameClockSnapshot`.
  private(set) var clockSnapshot: GameClockSnapshot?
  private var clockControl: GameClockSnapshot.Control?
  private var isBoardComplete = false
  private let monotonicNow: @MainActor () -> ContinuousClock.Instant
  private var eventStreamTask: Task<Void, Never>?
  private var seekTask: Task<Void, Never>?
  private var gameStreamTask: Task<Void, Never>?
  private var seekTimeoutTask: Task<Void, Never>?
  private var directChallengeTimeoutTask: Task<Void, Never>?
  private var eventStreamRunID = UUID()
  private var gameStreamRunID = UUID()
  private let apiClient: LichessAPIClient
  private let authorize: @MainActor (Bool) async throws -> LichessOAuthSession

  init(
    apiClient: LichessAPIClient = LichessAPIClient(),
    restoreSession: Bool = true,
    authorize: @escaping @MainActor (Bool) async throws -> LichessOAuthSession = { try await LichessOAuth.signIn(includePuzzleScope: $0) },
    monotonicNow: @escaping @MainActor () -> ContinuousClock.Instant = { ContinuousClock.now }
  ) {
    self.monotonicNow = monotonicNow
    self.apiClient = apiClient
    self.authorize = authorize
    if restoreSession, let session = LichessAuthStore.loadSession() {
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
    await signIn(includePuzzleScope: false)
  }

  func signIn(includePuzzleScope: Bool) async {
    await authenticate(includePuzzleScope: includePuzzleScope, forFollowUpgrade: false)
  }

  private func authenticate(includePuzzleScope: Bool, forFollowUpgrade: Bool) async {
    guard !isAuthenticating else {
      return
    }

    let generation = sessionGeneration
    isAuthenticating = true
    defer { isAuthenticating = false }
    authError = nil

    do {
      let session = try await authorize(includePuzzleScope)
      guard generation == sessionGeneration else { return }
      if forFollowUpgrade, session.username.caseInsensitiveCompare(accountUsername) != .orderedSame {
        // Scope consent must not silently switch the player or their live game.
        followConsent.requireExplicitSignIn()
        return
      }
      let tokenChanged = !accessToken.isEmpty && session.accessToken != accessToken
      if session.username.caseInsensitiveCompare(accountUsername) != .orderedSame { clearOpenInvite() }
      sessionGeneration = UUID()
      followConsent.authorized(includePuzzles: includePuzzleScope, forUpgrade: forFollowUpgrade)
      accessToken = session.accessToken
      accountUsername = session.username
      LichessAuthStore.saveSession(accessToken: session.accessToken, username: session.username)
      streamState = .connected
      events.insert(
        LichessEvent(title: "Signed in", detail: session.username, systemImage: "person.crop.circle.badge.checkmark"),
        at: 0
      )
      startEventStreamIfNeeded(forceRestart: tokenChanged)
      if tokenChanged, gameStreamTask != nil, isInGame, activeGame.status == "started" {
        startGameStream(gameID: activeGame.id)
      }
    } catch {
      guard generation == sessionGeneration else { return }
      if forFollowUpgrade {
        followConsent.requireExplicitSignIn()
        return
      }
      authError = error.localizedDescription
      events.insert(
        LichessEvent(title: "Sign-in failed", detail: error.localizedDescription, systemImage: "exclamationmark.triangle"),
        at: 0
      )
    }
  }

  /// Forgets the account and everything on screen before revoking, so nothing stays usable
  /// while Lichess answers. A running game is left as it is on Lichess.
  func signOut() async {
    let token = accessToken
    sessionGeneration = UUID()
    let generation = sessionGeneration
    signOutCount += 1
    followConsent = FollowConsent()
    following = []
    authError = nil
    accessToken = ""
    accountUsername = ""
    LichessAuthStore.clearSession()
    clearOpenInvite()
    seekTask?.cancel()
    seekTask = nil
    seekTimeoutTask?.cancel()
    seekTimeoutTask = nil
    eventStreamTask?.cancel()
    eventStreamTask = nil
    eventStreamRunID = UUID()
    returnHome()
    activeGame = .sample
    board = Board()
    finishedGameIDs = []
    otherGame = nil
    challenges = []
    draftMessage = ""
    isSubmittingGameAction = false
    isSubmittingChallengeAction = false
    isSendingChat = false
    streamState = .disconnected
    events = [
      LichessEvent(title: "Signed out", detail: "Lichess authorization removed.", systemImage: "person.crop.circle.badge.xmark")
    ]

    await apiClient.cancelAll()
    guard !token.isEmpty else { return }
    do {
      try await LichessOAuth.revoke(token: token)
    } catch {
      if generation == sessionGeneration { authError = error.localizedDescription }
    }
  }

  func refreshMockStream() {
    guard isConfigured else {
      streamState = .preview
      return
    }

    startEventStreamIfNeeded(forceRestart: true)
    // A replayed `gameStart` no longer restarts the board's own stream, so do it here.
    if isInGame, activeGame.status == "started", gameStreamTask != nil {
      startGameStream(gameID: activeGame.id)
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
        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard !Task.isCancelled, let http = response as? HTTPURLResponse else { return }
        if !(200..<300).contains(http.statusCode) {
          if http.statusCode == 429 { self.apiClient.noteRateLimited() }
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
        // A cancelled URLSession request throws `URLError`, not `CancellationError`.
        guard !Task.isCancelled else { return }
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

    guard followingAccess == .available else { return }
    let generation = sessionGeneration
    do {
      let data = try await apiClient.data(for: api.followingRequest())
      guard generation == sessionGeneration else { return }
      var loadedPlayers: [LichessFollowedPlayer] = []
      for line in String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline) {
        let lineData = Data(line.utf8)
        if let player = try? LichessPlayerParser.parseFollowedPlayer(from: lineData) {
          loadedPlayers.append(player)
        }
      }

      following = loadedPlayers
      // Keep the list if presence is temporarily unavailable. Only a 403 from
      // /api/rel/following itself is a scope-upgrade signal.
      if !loadedPlayers.isEmpty {
        do {
          let statuses = try await userStatuses(ids: loadedPlayers.map(\.id))
          guard generation == sessionGeneration else { return }
          var onlineByID: [String: Bool] = [:]
          for status in statuses { onlineByID[status.id] = status.online ?? false }
          for i in loadedPlayers.indices {
            if let online = onlineByID[loadedPlayers[i].id] { loadedPlayers[i].online = online }
          }
          following = loadedPlayers
        } catch {
          guard generation == sessionGeneration else { return }
        }
      }
      events.insert(
        LichessEvent(title: "Following updated", detail: "\(following.count) players", systemImage: "person.2"),
        at: 0
      )
    } catch LichessAPIError.http(statusCode: 403, body: _) {
      guard generation == sessionGeneration, followingAccess == .available, !isAuthenticating else { return }
      guard followConsent.beginUpgrade() else { return }
      await authenticate(includePuzzleScope: followConsent.includesPuzzles, forFollowUpgrade: true)
    } catch {
      guard generation == sessionGeneration else { return }
      events.insert(
        LichessEvent(title: "Following refresh failed", detail: error.localizedDescription, systemImage: "exclamationmark.triangle"),
        at: 0
      )
    }
  }

  func userStatuses(ids: [String]) async throws -> [LichessResponse.UserStatus] {
    guard !ids.isEmpty else { return [] }
    var result: [LichessResponse.UserStatus] = []
    // Keep all pages bound to the account that requested them.
    let source = api
    let generation = sessionGeneration
    // The status endpoint accepts at most 100 IDs per request.
    for start in stride(from: 0, to: ids.count, by: 100) {
      let page = Array(ids[start..<min(start + 100, ids.count)])
      let request = try source.usersStatusRequest(ids: page)
      result += try await apiClient.decoded([LichessResponse.UserStatus].self, for: request)
      guard generation == sessionGeneration else { throw CancellationError() }
    }
    return result
  }

  func setFollowing(_ following: Bool, username: String) async throws {
    let request = following ? try api.followRequest(username: username) : try api.unfollowRequest(username: username)
    _ = try await apiClient.data(for: request)
  }

  func createOpenChallenge(preset: SeekPreset, name: String? = nil) async throws -> LichessResponse.OpenChallenge {
    let request = try api.openChallengeRequest(preset: preset, name: name)
    // Some responses omit a side-specific URL. Keep the existing response type;
    // a general URL in a side slot means there is no distinct link to offer.
    struct Links: Decodable, Sendable {
      let id: String
      let url: URL
      let urlWhite: URL?
      let urlBlack: URL?
    }
    let links = try await apiClient.decoded(Links.self, for: request)
    return LichessResponse.OpenChallenge(id: links.id, url: links.url,
                                        urlWhite: links.urlWhite ?? links.url,
                                        urlBlack: links.urlBlack ?? links.url)
  }

  func prepareOpenInvite(preset: SeekPreset) async {
    guard isConfigured, !isInGame, openInvite == nil, !isUpdatingOpenInvite else { return }
    let operation = UUID()
    openInviteOperation = operation
    openInviteError = nil
    defer { if openInviteOperation == operation { openInviteOperation = nil } }
    do {
      let challenge = try await createOpenChallenge(preset: preset)
      // A gameStart or sign-out may have arrived while the POST was in flight.
      guard openInviteOperation == operation, activeGame.id != challenge.id else { return }
      openInvite = OpenInvite(challenge: challenge, expiresAt: Date().addingTimeInterval(24 * 60 * 60),
                              clock: preset.title)
    } catch {
      if openInviteOperation == operation { openInviteError = error.localizedDescription }
    }
  }

  func cancelOpenInvite() async {
    guard isConfigured, let invite = openInvite, !isUpdatingOpenInvite else { return }
    let operation = UUID()
    openInviteOperation = operation
    openInviteError = nil
    defer { if openInviteOperation == operation { openInviteOperation = nil } }
    do {
      _ = try await apiClient.data(for: api.cancelChallengeRequest(challengeId: invite.challenge.id))
      if openInviteOperation == operation { clearOpenInvite() }
    } catch {
      // Keep the links and cancellation control available when the server did not confirm.
      if openInviteOperation == operation { openInviteError = error.localizedDescription }
    }
  }

  func discardExpiredOpenInvite(at time: Date = Date()) {
    guard let invite = openInvite, time >= invite.expiresAt, !isUpdatingOpenInvite else { return }
    clearOpenInvite()
  }

  func finishOpenInviteIfMatching(gameID: String) {
    guard openInvite?.challenge.id == gameID else { return }
    clearOpenInvite()
  }

  private func clearOpenInvite() {
    openInviteOperation = nil
    openInvite = nil
    openInviteError = nil
  }

  func challengeAI(level: Int, preset: SeekPreset) async throws -> LichessResponse.AIGame {
    let request = try api.aiChallengeRequest(level: level, preset: preset)
    return try await apiClient.decoded(LichessResponse.AIGame.self, for: request)
  }

  func playingGames() async throws -> [LichessResponse.Playing.Game] {
    let response = try await apiClient.decoded(LichessResponse.Playing.self, for: api.accountPlayingRequest())
    return response.nowPlaying
  }

  func recentGames(username: String, opponent: String? = nil, limit: Int = 1) async throws -> [LichessResponse.RecentGame] {
    let request = try api.recentGamesRequest(username: username, opponent: opponent, limit: limit)
    return try await apiClient.decodedLines(LichessResponse.RecentGame.self, for: request)
  }

  func crosstable(first: String, second: String) async throws -> LichessResponse.Crosstable {
    let request = try api.crosstableRequest(first: first, second: second)
    return try await apiClient.decoded(LichessResponse.Crosstable.self, for: request)
  }

  func dailyPuzzle() async throws -> LichessResponse.DailyPuzzle {
    try await apiClient.decoded(LichessResponse.DailyPuzzle.self, for: api.dailyPuzzleRequest())
  }

  func puzzleDashboard(days: Int = 30) async throws -> LichessResponse.PuzzleDashboard {
    let request = try api.puzzleDashboardRequest(days: days)
    return try await apiClient.decoded(LichessResponse.PuzzleDashboard.self, for: request)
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

    do {
      let data = try await apiClient.data(for: api.onlineBotsRequest())
      var loadedBots: [LichessBotPlayer] = []
      for line in String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline) {
        let lineData = Data(line.utf8)
        if let bot = try? LichessPlayerParser.parseBotPlayer(from: lineData) {
          loadedBots.append(bot)
        }
      }

      if !loadedBots.isEmpty {
        onlineBots = loadedBots
      }
      events.insert(
        LichessEvent(title: "Online bots updated", detail: "\(onlineBots.count) bots", systemImage: "cpu"),
        at: 0
      )
    } catch {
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
    gameGeneration += 1
    isAwaitingState = false
    clearPendingMove()
    clearVerdict()
    clearClock()
  }

  func returnHome() {
    directChallengeTimeoutTask?.cancel()
    directChallengeTimeoutTask = nil
    gameStreamTask?.cancel()
    gameStreamTask = nil
    gameStreamRunID = UUID()
    isInGame = false
    hasLoadedGameState = false
    isSearching = false
    isSendingDirectChallenge = false
    isCancellingDirectChallenge = false
    pendingDirectChallengeOpponent = nil
    pendingDirectChallengeLabel = nil
    pendingDirectChallengeKind = nil
    pendingDirectChallengeID = nil
    selectedSquare = nil
    activeInitialFEN = nil
    opponentPresenceMessage = nil
    canClaimVictory = false
    canClaimDraw = false
    pendingSubmittedMove = nil
    isBoardFlipped = false
    pendingPromotion = nil
    gameGeneration += 1
    isAwaitingState = false
    clearPendingMove()
    clearVerdict()
    clearClock()
  }

  func flipBoard() {
    isBoardFlipped.toggle()
  }

  func accept(_ challenge: LichessChallenge) {
    guard challenge.direction == .incoming else { return }
    submitChallengeDecision(
      challenge,
      title: "Challenge accepted",
      status: .accepted,
      icon: "checkmark.circle",
      request: api.acceptChallengeRequest(challengeId: challenge.id)
    )
  }

  func decline(_ challenge: LichessChallenge) {
    guard challenge.direction == .incoming else { return }
    submitChallengeDecision(
      challenge,
      title: "Challenge declined",
      status: .declined,
      icon: "xmark.circle",
      request: api.declineChallengeRequest(challengeId: challenge.id)
    )
  }

  func playMove(to square: BoardSquare) {
    guard hasLoadedGameState, !isAwaitingState else {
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
        color: activeGame.myColor.lowercased() == "white" ? .white : .black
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

  func choosePromotion(_ option: PromotionPieceOption) {
    guard let pendingPromotion else {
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
    guard !activeGame.id.isEmpty else {
      events.insert(
        LichessEvent(title: "Move blocked", detail: "No live game is connected.", systemImage: "exclamationmark.triangle"),
        at: 0
      )
      return
    }

    pendingPromotion = nil
    isSubmittingMove = true
    events.insert(
      LichessEvent(title: "Sending move", detail: move, systemImage: "arrow.up.right.square"),
      at: 0
    )

    let id = UUID()
    pendingMoveID = id
    let revision = serverRevision
    let request = api.moveRequest(gameId: activeGame.id, move: move)
    let inPosition = stillInThisPosition()
    Task { [weak self] in
      guard let self else { return }
      do {
        _ = try await self.apiClient.data(for: request) { [weak self] in
          self?.pendingMoveID == id && inPosition()
        }
        guard self.pendingMoveID == id else { return }
        self.clearPendingMove()
        // A newer server position already says what happened, including a takeback.
        if revision == self.serverRevision { self.applyConfirmedLocalMove(move) }
      } catch {
        guard self.pendingMoveID == id else { return }
        self.clearPendingMove()
        self.writeFailed("Move", error)
      }
    }
  }

  /// "failed" only when the write is known not to have happened.
  private func failureTitle(_ title: String, _ error: Error) -> String {
    let unknown: Bool
    switch error {
    case is URLError, is DecodingError, LichessAPIError.invalidResponse: unknown = true
    case LichessAPIError.http(let status, _): unknown = !(400..<500).contains(status)
    default: unknown = false
    }
    return "\(title) \(unknown ? "outcome unknown" : "failed")"
  }

  /// Says only what is known. A lost or unreadable reply leaves the outcome open, so the board's
  /// stream is reopened and nothing is resent or assumed.
  private func writeFailed(_ title: String, _ error: Error) {
    let outcome: String
    switch error {
    case LichessAPIError.superseded, is CancellationError: outcome = "not sent"
    case LichessAPIError.rateLimited: outcome = "rate limited, not resent"
    case LichessAPIError.http(let status, _) where (400..<500).contains(status): outcome = "rejected"
    default:
      recordEvent(
        title: "\(title) outcome unknown", detail: "Awaiting authoritative state.", icon: "questionmark.circle")
      if isInGame, activeGame.status == "started" {
        isAwaitingState = true
        startGameStream(gameID: activeGame.id)
      }
      return
    }
    recordEvent(title: "\(title) \(outcome)", detail: error.localizedDescription, icon: "exclamationmark.triangle")
  }

  private func clearPendingMove() {
    pendingMoveID = nil
    isSubmittingMove = false
  }

  // MARK: Send gates

  private func stillInThisGame() -> SendGate {
    let session = signOutCount
    let generation = gameGeneration
    let gameID = activeGame.id
    return { [weak self] in
      guard let self else { return false }
      return self.signOutCount == session && self.gameGeneration == generation
        && self.isInGame && self.activeGame.id == gameID
    }
  }

  private func stillInThisPosition() -> SendGate {
    let game = stillInThisGame()
    let moves = activeGame.moves
    return { [weak self] in
      guard let self else { return false }
      return game() && self.activeGame.status == "started" && self.activeGame.moves == moves
    }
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
    let session = signOutCount
    let request = api.chatRequest(gameId: activeGame.id, room: room, text: text)
    let inGame = stillInThisGame()
    Task { [weak self] in
      guard let self else { return }
      do {
        _ = try await self.apiClient.data(for: request) { inGame() }
        guard session == self.signOutCount else { return }
        await self.recordEvent(title: "Chat sent", detail: text, icon: "paperplane")
        await MainActor.run {
          self.isSendingChat = false
        }
      } catch {
        guard session == self.signOutCount else { return }
        await self.recordEvent(title: self.failureTitle("Chat", error), detail: error.localizedDescription, icon: "exclamationmark.triangle")
        await MainActor.run {
          self.draftMessage = text
          self.isSendingChat = false
        }
      }
    }
  }

  func resign() {
    let inGame = stillInThisGame()
    submitGameAction(
      title: "Resign", icon: "flag", request: api.resignRequest(gameId: activeGame.id),
      stillWanted: { [weak self] in inGame() && self?.activeGame.status == "started" })
  }

  func abort() {
    submitGameAction(
      title: "Abort", icon: "stop.circle", request: api.abortRequest(gameId: activeGame.id), stillWanted: stillInThisPosition())
  }

  func offerDraw() {
    submitGameAction(
      title: "Draw offer", icon: "equal.circle", request: api.drawRequest(gameId: activeGame.id, accept: true), stillWanted: stillInThisPosition())
  }

  func requestTakeback() {
    submitGameAction(
      title: "Takeback", icon: "arrow.uturn.backward.circle", request: api.takebackRequest(gameId: activeGame.id, accept: true), stillWanted: stillInThisPosition())
  }

  func claimVictory() {
    let inPosition = stillInThisPosition()
    submitGameAction(
      title: "Claim victory", icon: "crown", request: api.claimVictoryRequest(gameId: activeGame.id),
      stillWanted: { [weak self] in inPosition() && self?.canClaimVictory == true })
  }

  func claimDraw() {
    let inPosition = stillInThisPosition()
    submitGameAction(
      title: "Claim draw", icon: "equal.square", request: api.claimDrawRequest(gameId: activeGame.id),
      stillWanted: { [weak self] in inPosition() && self?.canClaimDraw == true })
  }

  func berserk() {
    submitGameAction(
      title: "Berserk", icon: "bolt", request: api.berserkRequest(gameId: activeGame.id), stillWanted: stillInThisPosition())
  }

  // MARK: Offers

  /// The opponent's offers in the latest server state of a running game.
  var incomingOffers: [GameOffer.Kind] { pendingOffers(mine: false) }
  var outgoingOffers: [GameOffer.Kind] { pendingOffers(mine: true) }

  private func pendingOffers(mine: Bool) -> [GameOffer.Kind] {
    guard activeGame.status == "started" else { return [] }
    let color: Piece.Color = (activeGame.myColor.lowercased() == "white") == mine ? .white : .black
    return GameOffer.Kind.allCases.filter { offers.contains(GameOffer(kind: $0, color: color)) }
  }

  /// Accepts or declines an offer the server is currently showing. Never sent on its own.
  func answerOffer(_ kind: GameOffer.Kind, accept: Bool) {
    // With nothing pending, `yes` would make a new offer instead.
    guard incomingOffers.contains(kind) else { return }
    let request = switch kind {
    case .draw: api.drawRequest(gameId: activeGame.id, accept: accept)
    case .takeback: api.takebackRequest(gameId: activeGame.id, accept: accept)
    }
    let name = kind == .draw ? "draw" : "takeback"
    let color: Piece.Color = activeGame.myColor.lowercased() == "white" ? .black : .white
    let inPosition = stillInThisPosition()
    submitGameAction(
      title: "\(accept ? "Accept" : "Decline") \(name)", icon: accept ? "checkmark" : "xmark", request: request,
      // With the offer gone, `yes` would make a new one.
      stillWanted: { [weak self] in inPosition() && self?.incomingOffers.contains(kind) == true }
    ) { [weak self] in
      // A decline may not be followed by a new state, so the accepted reply clears it.
      self?.offers.remove(GameOffer(kind: kind, color: color))
    }
  }

  private func updateVerdict(_ state: GameStateEvent) {
    isAwaitingState = false
    if GameState.isOver(state.status) { finishedGameIDs.insert(activeGame.id) }
    winner = switch state.winner {
    case "white": .white
    case "black": .black
    default: nil
    }
    let flags: [(Bool?, GameOffer)] = [
      (state.wdraw, GameOffer(kind: .draw, color: .white)),
      (state.bdraw, GameOffer(kind: .draw, color: .black)),
      (state.wtakeback, GameOffer(kind: .takeback, color: .white)),
      (state.btakeback, GameOffer(kind: .takeback, color: .black)),
    ]
    offers = Set(flags.filter { $0.0 == true }.map(\.1))
  }

  private func clearVerdict() {
    winner = nil
    offers = []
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
      var statusCode: Int?

      do {
        let (bytes, response) = try await URLSession.shared.bytes(for: api.eventStreamRequest())
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse else {
          throw LichessAPIError.invalidResponse
        }
        statusCode = http.statusCode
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

      if statusCode == 429 { apiClient.noteRateLimited() }
      do {
        try await Task.sleep(for: .seconds(StreamRetry.delay(backoff: backoff.nextDelay(), statusCode: statusCode)))
      } catch is CancellationError {
        return
      } catch {
        return
      }
    }
  }

  private func opponentName(of game: StartedGame) -> String {
    game.opponent.username ?? game.opponent.id ?? "Opponent"
  }

  /// The player's explicit move to the other live game. The one on screen keeps running.
  func openOtherGame() {
    guard let game = otherGame, !finishedGameIDs.contains(game.gameId) else { return }
    openGame(game)
  }

  private func openGame(_ game: StartedGame) {
    activeGame = LichessGame(
      id: game.gameId,
      opponent: opponentName(of: game),
      opponentRating: game.opponent.rating,
      myColor: game.color.capitalized,
      speed: game.speed.capitalized,
      status: game.status?.name ?? "started",
      whiteTime: formatSeconds(game.secondsLeft ?? 0),
      blackTime: formatSeconds(game.secondsLeft ?? 0),
      isMyTurn: game.isMyTurn,
      lastMove: game.lastMove ?? "",
      moves: game.lastMove.map { $0.isEmpty ? [] : [$0] } ?? [],
      chat: []
    )
    otherGame = nil
    isBoardFlipped = game.color.lowercased() == "black"
    isInGame = true
    hasLoadedGameState = false
    isAwaitingState = false
    activeInitialFEN = nil
    opponentPresenceMessage = nil
    canClaimVictory = false
    canClaimDraw = false
    pendingPromotion = nil
    clearPendingMove()
    clearVerdict()
    clearClock()
    startGameStream(gameID: game.gameId)
    recordEvent(title: "Game started", detail: "\(opponentName(of: game)) • \(game.speed.capitalized)", icon: "play.circle")
  }

  private func handleEventStreamLine(_ data: Data) {
    guard let envelope = try? JSONDecoder().decode(EventEnvelope.self, from: data) else { return }
    switch envelope.type {
    case "gameStart":
      guard let event = try? JSONDecoder().decode(GameStartEvent.self, from: data) else { return }
      let id = event.game.gameId
      guard !finishedGameIDs.contains(id) else { return }
      // Lichess sends every ongoing game again each time the event stream opens.
      let isLive = isInGame && activeGame.status == "started"
      let isCorrespondenceBoard = activeGame.speed.lowercased().hasPrefix("correspondence")
      if isLive {
        if id == activeGame.id, gameStreamTask != nil { return }
        if event.game.speed == "correspondence", !isCorrespondenceBoard { return }
      }
      finishOpenInviteIfMatching(gameID: event.game.gameId)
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
      if isLive, id != activeGame.id, !isCorrespondenceBoard {
        // The player switches when they choose to.
        otherGame = event.game
        recordEvent(title: "Another game started", detail: opponentName(of: event.game), icon: "rectangle.on.rectangle")
        return
      }
      openGame(event.game)
    case "challenge":
      guard let event = try? JSONDecoder().decode(ChallengeEvent.self, from: data) else { return }
      // Without a settled side and a named opponent there is nothing truthful to list.
      guard let side = event.challenge.side(for: accountUsername),
            let opponent = event.challenge.opponent(on: side) else { return }
      let newChallenge = LichessChallenge(
        id: event.challenge.id,
        direction: side,
        opponent: opponent.name,
        rating: opponent.rating,
        control: event.challenge.timeControl?.show ?? "Challenge",
        rated: event.challenge.rated,
        status: .pending
      )
      challenges.removeAll { $0.id == newChallenge.id }
      challenges.insert(newChallenge, at: 0)
      if side == .incoming {
        events.insert(
          LichessEvent(title: "Challenge received", detail: newChallenge.opponent, systemImage: "tray"),
          at: 0
        )
      }
    case "challengeDeclined":
      guard let event = try? JSONDecoder().decode(ChallengeEvent.self, from: data) else { return }
      updateChallengeStatus(id: event.challenge.id, status: .declined)
      if isPendingDirectChallenge(event.challenge) {
        clearPendingDirectChallenge()
      }
      events.insert(
        LichessEvent(title: "Challenge declined", detail: counterpartName(of: event.challenge), systemImage: "xmark.circle"),
        at: 0
      )
    case "challengeCanceled":
      guard let event = try? JSONDecoder().decode(ChallengeEvent.self, from: data) else { return }
      updateChallengeStatus(id: event.challenge.id, status: .canceled)
      if isPendingDirectChallenge(event.challenge) {
        clearPendingDirectChallenge()
      }
      events.insert(
        LichessEvent(title: "Challenge canceled", detail: counterpartName(of: event.challenge), systemImage: "xmark.circle"),
        at: 0
      )
    case "gameFinish":
      guard let event = try? JSONDecoder().decode(GameFinishEvent.self, from: data) else { return }
      finishedGameIDs.insert(event.game.gameId)
      if otherGame?.gameId == event.game.gameId { otherGame = nil }
      if activeGame.id == event.game.gameId {
        isAwaitingState = false
        // The game stream may already have said how it ended.
        if !GameState.isOver(activeGame.status) { activeGame.status = "finished" }
        offers = []
        holdClock()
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

    let session = signOutCount
    isSendingDirectChallenge = true
    pendingDirectChallengeID = nil
    pendingDirectChallengeOpponent = username
    pendingDirectChallengeLabel = "\(username) • \(preset.title)"
    pendingDirectChallengeKind = kind

    do {
      let data = try await apiClient.data(for: api.challengeRequest(username: username, preset: preset))
      let challengeID = try JSONDecoder().decode(ChallengeCreateResponse.self, from: data).challenge.id
      guard session == signOutCount else { return }
      pendingDirectChallengeID = challengeID
      challenges.removeAll { $0.id == challengeID }
      challenges.insert(
        LichessChallenge(
          id: challengeID,
          direction: .outgoing,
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
      guard session == signOutCount else { return }
      clearPendingDirectChallenge()
      events.insert(
        LichessEvent(title: failureTitle("Challenge", error), detail: error.localizedDescription, systemImage: "exclamationmark.triangle"),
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

    let session = signOutCount
    isCancellingDirectChallenge = true
    defer { isCancellingDirectChallenge = false }

    do {
      _ = try await apiClient.data(for: api.cancelChallengeRequest(challengeId: challengeID))
      guard session == signOutCount else { return }
      updateChallengeStatus(id: challengeID, status: .canceled)
      let detail = pendingDirectChallengeLabel ?? challengeID
      clearPendingDirectChallenge()
      events.insert(
        LichessEvent(title: "Challenge canceled", detail: detail, systemImage: "xmark.circle"),
        at: 0
      )
    } catch {
      guard session == signOutCount else { return }
      events.insert(
        LichessEvent(title: failureTitle("Challenge cancel", error), detail: error.localizedDescription, systemImage: "exclamationmark.triangle"),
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
    directChallengeTimeoutTask?.cancel()
    directChallengeTimeoutTask = nil
    isSendingDirectChallenge = false
    pendingDirectChallengeOpponent = nil
    pendingDirectChallengeLabel = nil
    pendingDirectChallengeKind = nil
    pendingDirectChallengeID = nil
  }

  private func isPendingDirectChallenge(_ challenge: IncomingChallenge) -> Bool {
    if let pendingDirectChallengeID { return pendingDirectChallengeID == challenge.id }
    // Still waiting for the ID: only our own challenge to that player can match.
    guard let pendingDirectChallengeOpponent, challenge.side(for: accountUsername) == .outgoing else {
      return false
    }
    return challenge.destUser?.name.caseInsensitiveCompare(pendingDirectChallengeOpponent) == .orderedSame
  }

  /// The other player for the activity list, or the challenge ID when the event does not say.
  private func counterpartName(of challenge: IncomingChallenge) -> String {
    challenge.side(for: accountUsername).flatMap { challenge.opponent(on: $0)?.name }
      ?? challenges.first { $0.id == challenge.id }?.opponent
      ?? challenge.id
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

  private func startGameStream(gameID: String) {
    gameStreamTask?.cancel()
    gameGeneration += 1
    offers = []
    holdClock()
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

      await self.runGameStream(gameID: gameID, runID: runID)
    }
  }

  private func runGameStream(gameID: String, runID: UUID) async {
    var backoff = ReconnectBackoff()
    var reconnectEventRecorded = false

    while gameStreamRunID == runID,
          isInGame,
          activeGame.id == gameID,
          activeGame.status == "started",
          !Task.isCancelled {
      var disconnectDetail = "The game stream ended."
      var statusCode: Int?

      do {
        let (bytes, response) = try await URLSession.shared.bytes(for: api.gameStreamRequest(gameId: gameID))
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse else {
          throw LichessAPIError.invalidResponse
        }
        statusCode = http.statusCode
        guard (200..<300).contains(http.statusCode) else {
          throw LichessAPIError.http(statusCode: http.statusCode, body: nil)
        }

        backoff.reset()
        reconnectEventRecorded = false

        for try await line in bytes.lines {
          try Task.checkCancellation()
          guard let data = line.data(using: .utf8), !line.isEmpty else { continue }
          handleGameStreamLine(data)
        }
      } catch is CancellationError {
        return
      } catch {
        disconnectDetail = error.localizedDescription
      }

      guard gameStreamRunID == runID,
            isInGame,
            activeGame.id == gameID,
            activeGame.status == "started",
            !Task.isCancelled else {
        return
      }

      // No time passes on screen until a fresh `gameFull` says where the clocks stand.
      holdClock()
      offers = []
      gameGeneration += 1

      if !reconnectEventRecorded {
        recordEvent(title: "Game stream reconnecting", detail: disconnectDetail, icon: "arrow.triangle.2.circlepath")
        reconnectEventRecorded = true
      }

      if statusCode == 429 { apiClient.noteRateLimited() }
      do {
        try await Task.sleep(for: .seconds(StreamRetry.delay(backoff: backoff.nextDelay(), statusCode: statusCode)))
      } catch is CancellationError {
        return
      } catch {
        return
      }
    }
  }

  private func handleGameStreamLine(_ data: Data) {
    guard let envelope = try? JSONDecoder().decode(EventEnvelope.self, from: data) else { return }

    switch envelope.type {
    case "gameFull":
      guard let event = try? JSONDecoder().decode(GameFullEvent.self, from: data) else { return }
      // A reconnect's snapshot may be older than the finish already reported.
      if finishedGameIDs.contains(event.id), !GameState.isOver(event.state.status) { return }
      let myColor = activeGame.myColor.lowercased() == "white" ? "white" : "black"
      let meIsWhite = myColor == "white"
      let opponentPlayer = meIsWhite ? event.black : event.white

      activeGame.id = event.id
      activeGame.opponent = opponentPlayer.displayName
      activeGame.opponentRating = opponentPlayer.rating
      activeGame.speed = gameSpeedLabel(speed: event.speed, clock: event.clock, daysPerTurn: event.daysPerTurn)
      activeGame.status = event.state.status
      activeInitialFEN = event.initialFen
      clockControl = event.daysPerTurn != nil ? .correspondence : event.clock != nil ? .realtime : .untimed
      updateBoardState(initialFEN: event.initialFen, movesString: event.state.moves)
      updateVerdict(event.state)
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
    case "gameState":
      guard let event = try? JSONDecoder().decode(GameStateEvent.self, from: data) else { return }
      // The two streams aren't ordered: `gameFinish` can overtake an earlier state.
      if GameState.isOver(activeGame.status), !GameState.isOver(event.status) { return }
      let meIsWhite = activeGame.myColor.lowercased() == "white"
      let previousStatus = activeGame.status
      activeGame.status = event.status
      updateBoardState(initialFEN: activeInitialFEN, movesString: event.moves)
      updateVerdict(event)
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
      guard let line = try? JSONDecoder().decode(ChatLineEvent.self, from: data) else { return }
      let room = line.room == "spectator" ? ChatRoom.spectator : .player
      activeGame.chat.insert(ChatLine(user: line.username, text: line.text, room: room), at: 0)
    case "opponentGone":
      guard let event = try? JSONDecoder().decode(OpponentGoneEvent.self, from: data) else { return }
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
  }

  private func updateBoardState(initialFEN: String?, movesString: String) {
    let result = LichessBoardPositionBuilder.build(initialFEN: initialFEN, movesString: movesString)
    let previousMoveCount = activeGame.moves.count

    if result.moves != activeGame.moves { serverRevision += 1 }
    board = result.board
    isBoardComplete = result.isComplete
    activeGame.moves = result.moves
    activeGame.lastMove = result.lastMove
    activeGame.isMyTurn = board.position.sideToMove == (activeGame.myColor.lowercased() == "white" ? .white : .black)
    pendingPromotion = nil
    if pendingSubmittedMove == result.lastMove {
      pendingSubmittedMove = nil
    }

    if hasLoadedGameState,
       result.moves.count > previousMoveCount,
       let lastAppliedMove = result.lastAppliedMove,
       pendingSubmittedMove != result.lastMove {
      ChessSoundPlayer.shared.play(for: lastAppliedMove)
    }
  }

  private func updateClockState(state: GameStateEvent, meIsWhite: Bool, fallbackInitial: Int) {
    let whiteMillis = state.wtime ?? fallbackInitial
    let blackMillis = state.btime ?? fallbackInitial
    activeGame.whiteTime = formatMilliseconds(whiteMillis)
    activeGame.blackTime = formatMilliseconds(blackMillis)
    activeGame.isMyTurn = board.position.sideToMove == (meIsWhite ? .white : .black)

    // Every message re-anchors the estimate, even one that repeats the same times.
    clockSnapshot = clockControl.map {
      GameClockSnapshot(
        gameID: activeGame.id, control: $0, state: state,
        sideToMove: isBoardComplete ? board.position.sideToMove : nil,
        plies: activeGame.moves.count, receivedAt: monotonicNow())
    }
  }

  // MARK: Clock display

  /// `nil` when there is no server snapshot for the game on screen.
  func clockReading(for color: Piece.Color) -> ClockReading? {
    guard let clockSnapshot, clockSnapshot.gameID == activeGame.id else { return nil }
    return ClockReading(
      seconds: clockSnapshot.millis(for: color, at: monotonicNow()).map { $0 / 1000 },
      isRunning: clockSnapshot.running == color && clockSnapshot.heldAt == nil,
      isHeld: clockSnapshot.heldAt != nil)
  }

  func clockDelayUntilNextChange(for color: Piece.Color) -> Duration? {
    clockSnapshot?.delayUntilNextChange(for: color, at: monotonicNow())
  }

  private func holdClock() {
    clockSnapshot?.hold(at: monotonicNow())
  }

  private func clearClock() {
    clockSnapshot = nil
    clockControl = nil
  }

  private func gameSpeedLabel(speed: String, clock: GameClock?, daysPerTurn: Int?) -> String {
    if let daysPerTurn {
      return "Correspondence \(daysPerTurn)d"
    }
    if let clock {
      // Both arrive in milliseconds; the usual notation is minutes plus seconds.
      let minutes = String(format: "%g", Double(clock.initial) / 60_000)
      let seconds = String(format: "%g", Double(clock.increment) / 1_000)
      return "\(speed.capitalized) \(minutes)+\(seconds)"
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
    guard LichessBoardPositionBuilder.apply(uciMove: move, to: &confirmedBoard) != nil else {
      return
    }

    pendingSubmittedMove = move
    board = confirmedBoard
    activeGame.moves.append(move)
    activeGame.lastMove = move
    activeGame.isMyTurn = board.position.sideToMove == (activeGame.myColor.lowercased() == "white" ? .white : .black)
  }

  private func chessSquare(_ square: BoardSquare) -> Square {
    Square(square.uci)
  }

  private func boardSquare(_ square: Square) -> BoardSquare {
    BoardSquare(file: square.file.number - 1, rank: square.rank.value - 1)
  }

  private func submitGameAction(
    title: String, icon: String, request: URLRequest, stillWanted: @escaping SendGate,
    onSuccess: @escaping @MainActor () -> Void = {}
  ) {
    guard !activeGame.id.isEmpty, !isSubmittingGameAction else {
      return
    }

    isSubmittingGameAction = true
    events.insert(
      LichessEvent(title: "\(title) requested", detail: activeGame.id, systemImage: icon),
      at: 0
    )

    let session = signOutCount
    let gameID = activeGame.id
    Task { [weak self] in
      guard let self else { return }
      defer {
        Task { @MainActor in
          if session == self.signOutCount { self.isSubmittingGameAction = false }
        }
      }

      do {
        _ = try await self.apiClient.data(for: request) { stillWanted() }
        guard session == self.signOutCount else { return }
        if gameID == self.activeGame.id { onSuccess() }
        await self.recordEvent(title: "\(title) sent", detail: activeGame.id, icon: icon)
      } catch {
        guard session == self.signOutCount else { return }
        if gameID == self.activeGame.id {
          self.writeFailed(title, error)
        } else {
          await self.recordEvent(title: "\(title) not confirmed", detail: error.localizedDescription, icon: "exclamationmark.triangle")
        }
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

    let session = signOutCount
    Task { [weak self] in
      guard let self else { return }
      defer {
        Task { @MainActor in
          if session == self.signOutCount { self.isSubmittingChallengeAction = false }
        }
      }

      do {
        _ = try await self.apiClient.data(for: request)
        guard session == self.signOutCount else { return }
        await MainActor.run {
          self.updateChallenge(challenge, status: status)
        }
        await self.recordEvent(title: title, detail: challenge.opponent, icon: icon)
      } catch {
        guard session == self.signOutCount else { return }
        await self.recordEvent(title: self.failureTitle("Challenge response", error), detail: error.localizedDescription, icon: "exclamationmark.triangle")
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
