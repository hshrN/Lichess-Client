# Lichess Board

Lichess Board is a minimal native iOS client for playing rapid Lichess games through the Board API. It is designed for normal Lichess accounts and must not provide engine analysis, hints, evaluations, opening assistance, or any other outside help during games.

## Current App Slice

The app currently includes:

- A richer iOS dashboard with play controls, following challenges, challenge inbox, activity, and Lichess account status.
- A live board UI backed by ChessKit and updated from Lichess game streams.
- A reusable themed chessboard component with image piece themes, board styles, coordinates, selected/legal/last-move/check highlights, flipping, and a preview view.
- Rapid-only seek presets that map to Lichess Board API seeks.
- Following list and direct challenge UI for players the user follows.
- Challenge inbox preview for incoming/outgoing challenge state.
- A board screen that appears only after a search/game starts.
- Player and spectator chat UI.
- Native Lichess OAuth sign-in using the authorization code flow with PKCE and Keychain-backed session storage.
- Appearance setting for System, Light, and Dark modes.
- Board style, piece theme, and sound preferences.
- `THIRD_PARTY_NOTICES.md` for dependency license tracking.
- `ASSET_CREDITS.md` for board piece and sound resource attribution.
- A `LichessBoardAPI` request builder for core Board API endpoints.
- A first XCTest target covering Lichess request construction without making live network calls.
- Pure parsing/reconstruction helpers for Lichess player NDJSON and board state.

The app now has a mixed state:

- Live OAuth sign-in and token revocation
- Live event stream
- Live public seek requests
- Live public seek connection lifecycle, including seek-open and seek-close handling
- Live direct challenges to followed players
- Direct challenges now use their own pending state, separate from public rapid seek
- Live challenge accept and decline requests
- Live per-game board stream with clock, status, chat-line, and move-list updates
- Game-state updates preserve the `gameFull.initialFen` when replaying later `gameState` move lists.
- Opponent-away game stream updates are surfaced with claim win/draw affordances when Lichess reports they are available.
- Live move submission
- Live chat submission
- Live abort, resign, draw offer, takeback request, claim victory, claim draw, and berserk actions
- Request builders for draw offers, takeback offers, claim victory, claim draw, and berserk.
- Seek timeout after 90 seconds if no public match is found
- Challenge declined/canceled handling from the Lichess event stream
- Board interaction is gated until `gameFull` has loaded and the live board state is ready
- Public seek now force-refreshes the event stream before posting the seek, so `gameStart` events are less likely to be missed
- Public seek omits `color` when the selected color is random, matching Lichess guidance to leave it empty
- Short-lived Board API requests use a FIFO single-flight client with a full 60-second 429 cooldown and one retry.
- Event and game streams reconnect with deterministic backoff; a reconnected game stream resyncs from the server's replayed `gameFull` event.
- Bot Match Test and Rules Lab are hidden behind the opt-in internal developer-tools flag.
- Outgoing direct challenges can be canceled and expire automatically after 60 seconds.

Some flows are still incomplete, especially draw/takeback/claim actions, promotion choice UI, and stronger seek/challenge UX.

## Tactile design: first slice

The signed-out screen is now the Welcome screen from the design handoff (`design/handoff` at `81d89cc`, screen A1): a static preview board, sign-in and create-account keys, and a note that the password is only entered on lichess.org. The "…" button opens account and settings. While sign-in is in progress the primary key stays held with a spinner, and a failed sign-in shows a notice. "Create a free Lichess account" opens `https://lichess.org/signup` in the browser.

New installs default to the blue tactile board with Porcelain pieces; saved board and piece choices are kept. Text on the new screen uses the bundled Geist font. Theme values live in `App/Theme` (see `docs/TactileTheme.md`), shared keys and wells in `App/Components`.

### Rapid Home (W4)

Signed in, the app opens the handoff's Rapid Home: account row, Friends strip, one slot card (incoming challenge, then your own pending challenge, then your last finished game), the 10+5, 15+10 and 25+10 keys, and Casual/Rated and colour controls that are passed to the seek. Seeking holds the chosen key down with elapsed time and Cancel. While the event stream is reconnecting, the keys are off. Home loads the follow list and the last game once each time it appears; it does not poll. A login token without `follow:read` shows the existing one-time lichess.org permission prompt at that point.

"See all" opens the friends list, and tapping a friend on Home opens challenge setup (see below).

Not available yet, and therefore not shown: your own rating, friends' playing or last-seen status, rating change and time on the last game, rematch, Classical, Correspondence and Computer modes, and declining with a reason.

`Tests/RapidHomeFixtureTests.swift` mounts the real `ContentView` with local sample data for screenshots; it never signs in or reaches the network.

### Friends, challenges and invites (W5)

The friends list filters your follow list (online first), with empty, loading, failed and permission states. A friend's page shows the head-to-head score, up to three finished games, a challenge key and "Remove friend" (confirmed first). Challenge setup picks the clock, Casual or Rated, and colour; nothing is sent until "Send challenge". While waiting it offers Cancel, and reports a declined or expired challenge from the model's own status. The invite screen keeps the existing open-challenge behaviour: QR code, copy, share, side links, 24-hour expiry and explicit cancel.

Not available, and therefore not shown: finding players who aren't followed (no search request exists), playing or last-seen status, Watch, Classical ratings, game dates, the reason a challenge was declined, and a "your link was opened" banner (the game simply starts).

**Settings and About:** Settings holds the account card (signing out asks first), board colours, piece sets with an offline preview board, sounds, always-promote-to-queen, appearance, and the developer tools switch. About lists the fair-play rule, sign-in permissions and every bundled licence, readable offline. There are no settings for vibration, correspondence move confirmation, chat, coordinates, legal-move dots or puzzles, because nothing in the client reads them. `Tests/check_settings_contracts.py` guards sign-out, token privacy and the developer gate.

**Live game screen:** the game shows names, colours, the move list, the board and both clocks. Between server messages the running clock is an on-screen estimate counted down on the device's monotonic clock from the last `wtime`/`btime`; every `gameFull` or `gameState` replaces it. It starts only after both sides have moved in a started, timed game, stops while the game stream is reconnecting or once the game is over, and never calls a flag. Correspondence clocks stay as reported, untimed or missing clocks show no time, and a move being sent does not switch clocks until Lichess confirms it. A connection that dies without an error is not noticed, so the estimate keeps counting until the stream fails. Clocks are coloured amber at 60 seconds and red at 20 for the side to move. Resign, draw, abort, berserk and leaving a running game each ask first. A winner is named only when Lichess reports one or the board shows checkmate. An opponent's draw offer or takeback request, taken from the latest game state, shows Decline and Accept; nothing is answered automatically, and the card is withdrawn while the stream reconnects. AI and anonymous opponents are named as such, without a rating. Signing out clears the game and account from the screen at once and leaves the game untouched on Lichess. Not shown because the client doesn't support them: ratings and captured pieces, dragging, quick chat, stepping back through moves, and rematch. `Tests/check_board_move_feedback.py` guards tap routing and feedback; `Tests/GameFixtureTests.swift` renders the screens from made-up positions.

**Command safety:** a queued command is dropped, never sent late, if you sign out, leave or reopen the game, the game stream drops, or the position, result or offer it answers has changed. A request already sent cannot be recalled. A rate-limit reply pauses finite requests for a full minute and a command is never resent automatically. If a reply is lost the app says the outcome is unknown and waits for Lichess. A finished game stays finished, and a second live game is offered rather than taking over the board. Requests identify the app as `LichessBoard/<version> (iOS)`. What has been proven and tested, and what has not, is in `docs/BoardAPIFormalVerification.md`.

**Challenge direction:** a challenge event is treated as incoming only when the event's `direction` says so, or, when Lichess omits it, when the recipient is the signed-in account (names compare case-insensitively). Accept and decline are offered for incoming challenges alone, and the stored opponent and rating are always the other player's. Events that do not settle the side, or that name no opponent (such as your own open link), are not listed. `Tests/ChallengerNameRegressionTests.swift` covers these cases with locally answered streams.

Not yet redesigned: the game screen (W6), Watch (W7) and settings (W8).

## Android (Skip)

Android readiness is staged for a future Skip conversion: the platform-sensitive seams are guarded or documented while `App/` and the XcodeGen project remain the iOS source of truth; see the [Skip conversion runbook](SKIP.md) for the prepared scaffolding, dependency risks, and remaining macOS work.

## Authentication

The app now uses Lichess OAuth instead of manual token entry.

- Authorization endpoint: `https://lichess.org/oauth`
- Token endpoint: `https://lichess.org/api/token`
- Flow: authorization code with PKCE (`S256`)
- Redirect URI: `app.bitrig.new.f3424c4c-db54-418d-aa5d-426ff1c3f9a7://oauth-callback`
- Scopes currently requested: `board:play`, `challenge:read`, `challenge:write`

This follows the public-client guidance used by the official Lichess API demo app.
The OAuth session is now stored in the iOS Keychain. Older `UserDefaults` sessions are migrated once and then cleared.

## Lichess Board API Constraints

This app must use the official Lichess Board API for playing moves. Lichess warns that clients not using the official Board API for board-style play can put accounts at risk.

Supported Board API time controls:

- Rapid
- Classical
- Correspondence
- Blitz only for direct challenges, games vs AI, or bulk pairing challenges

Not supported for normal public Board API seeking:

- Bullet
- UltraBullet
- General blitz pool seeking

Fair-play constraints:

- Real-time Board API games must not show engines, opening explorers, opening books, endgame tablebases, advice, evaluations, best moves, or hints.
- Correspondence Board API games may use opening books/databases and Lichess opening explorer, but not engines, tablebases, outside advice, or move recommendations.
- Programmatic moves are allowed only through the official Board API or Bot API, not browser automation.
- API clients should make one request at a time and wait a full minute after HTTP `429` before resuming.

Reference pages:

- https://lichess.org/page/eboards
- https://lichess.org/page/fair-play
- https://lichess.org/page/api-tips
- https://lichess-org.github.io/api/

Dependency notices are tracked in `THIRD_PARTY_NOTICES.md`.

## Lichess Board API Scope

Primary endpoints planned for the app:

- `GET /api/stream/event`
- `POST /api/board/seek`
- `GET /api/board/game/stream/{gameId}`
- `POST /api/board/game/{gameId}/move/{move}`
- `POST /api/board/game/{gameId}/chat`
- `GET /api/board/game/{gameId}/chat`
- `POST /api/board/game/{gameId}/abort`
- `POST /api/board/game/{gameId}/resign`
- `POST /api/board/game/{gameId}/draw/{accept}`
- `POST /api/board/game/{gameId}/takeback/{accept}`
- `POST /api/board/game/{gameId}/claim-victory`
- `POST /api/board/game/{gameId}/claim-draw`
- `GET /api/rel/following`
- `GET /api/challenge`
- `POST /api/challenge/{username}`
- `POST /api/challenge/{challengeId}/accept`
- `POST /api/challenge/{challengeId}/decline`
- `POST /api/challenge/{challengeId}/cancel`

The global event stream should be opened before creating real-time seeks so the app does not miss a fast game-start event.
The app now opens the event stream and transitions into a game screen on `gameStart`, then opens the per-game stream and rebuilds the board from `initialFen` plus UCI move history.

## Chess Library Research

The app should not hand-roll chess rules. We need a rules library for board state, local move validation, FEN parsing, promotion, castling, en passant, check state, and game-end state. This is not engine assistance as long as it is only used to validate and render the user’s own legal moves.

Recommended option:

- `chesskit-app/chesskit-swift`
- URL: https://github.com/chesskit-app/chesskit-swift
- Swift Package Manager compatible.
- MIT license.
- Distribution allowed, including commercial distribution, as long as the MIT copyright and permission notice are included with substantial copies of the software.
- Swift-native.
- Supports board representation, legal move validation, making moves, FEN parsing, PGN parsing, SAN parsing, promotion, castling, en passant, check, stalemate, checkmate, and draws.
- Does not require bundling Stockfish or an evaluation engine.

Secondary option:

- `aperechnev/ChessKit`
- URL: https://github.com/aperechnev/ChessKit
- Swift Package Manager compatible.
- Lightweight Swift chess framework.
- Appears useful for legal moves and FEN/PGN basics, but needs deeper API review before choosing it over `chesskit-app/chesskit-swift`.

UI-adjacent option:

- `rohanrhu/ChessboardKit`
- URL: https://github.com/rohanrhu/ChessboardKit
- SwiftUI chessboard package built around ChessKit.
- Could accelerate board interaction, but we should be careful: the app needs a custom native Lichess feel, so a full board UI dependency may be less valuable than using ChessKit for rules and keeping our own board view.

Recommended path:

1. Add `chesskit-app/chesskit-swift`. Done.
2. Replace the current static board array with a `ChessKit` position initialized from Lichess `initialFen`. Started with a standard `Board()`.
3. Replay Lichess UCI moves from `gameState.moves`.
4. Use legal moves only to drive tap targets and reject impossible input. Started.
5. Send the selected legal move to Lichess as UCI.
6. Never expose engine evaluation, best-move ranking, opening-book help, or analysis during active games.

## Board Component

The reusable board rendering layer is split into:

- `ChessBoardView`: isolated SwiftUI board renderer.
- `ChessBoardState`: small adapter state object for pieces, legal targets, selected square, last move, checked king, and flip state.
- `ChessBoardAppearance`: board styles, piece themes, sound preferences, and preference keys.
- `ChessAssetImage`: local image loader for bundled piece PNGs.
- `ChessSoundPlayer`: optional AVFoundation-backed move/capture/check sounds.
- `ChessBoardPreviewView`: reusable board preview component.

The full standalone `ChessGame` / Maia engine model from the source snippet was not ported. This app keeps Lichess networking and game state in `LichessClientModel`, then adapts that state into `ChessBoardState`.

Required bundled resources are documented in `App/Resources/README.md`. The board falls back to Unicode chess symbols if image assets are missing, but production builds should include the PNG piece themes and MP3 sound files listed there.

## Architecture

The current implementation is split into:

- `LichessClientModel`: app state, OAuth session handling, live Lichess networking, and stream reconciliation.
- `LichessModels`: strongly typed app models and enums.
- `LichessBoardAPI`: authenticated URL request construction for Board API calls and challenge flows.
- `LichessAPIClient`: FIFO single-flight execution for short-lived Board API requests, including 429 cooldown and retry handling.
- `LichessPlayerParser`: pure parser for followed-player NDJSON rows, with bot parsing support kept off the main rapid flow.
- `LichessBoardPositionBuilder`: pure board reconstruction from `initialFen` plus Lichess UCI move history.
- `LichessStreamEvents`: typed decoders for event-stream and game-stream JSON rows.
- Challenge/following request builders for `GET /api/rel/following`, `GET /api/challenge`, direct challenge creation, accept, decline, and cancel.
- Reusable board files for themed rendering, asset loading, preview, and sounds.
- SwiftUI screen files for the board, pairing, challenges, settings, and header.

Recommended next architectural additions:

- `LichessAuthStore`: Keychain-backed OAuth session storage.
- A dedicated stream client abstraction to separate `URLSession.AsyncBytes` handling from UI state.
- Stronger event decoding for the full Lichess event surface, including validation and error reporting.
- A separate game-state reducer to keep stream parsing and UI state mutation isolated.
- `ChessPosition`: derive board position from `initialFen` plus UCI move list.

## Testing

The project now includes a `Lichess Board Tests` XCTest target.

Current coverage:

- Board event stream request construction.
- Per-game stream request construction.
- Public rapid seek form encoding, including omitting `color` for random seeks.
- Public seek and direct-challenge flows are intentionally separated in UI state.
- Direct challenge form encoding for followed players.
- Move submission, chat submission, abort, resign, challenge accept, and challenge decline request construction.
- Draw, takeback, claim-victory, claim-draw, and berserk request construction.
- Followed-player parsing.
- Event-stream and game-stream payload decoding for game start, full game state, chat, opponent presence, and challenges.
- Board reconstruction from `startpos`, custom FEN, UCI move history, and promotion moves.
- Regression coverage for preserving non-standard initial positions during game stream updates.
- API queue serialization, 429 cooldown/retry behavior, HTTP failures, reconnect backoff, and direct-challenge cancel request construction.

These tests intentionally do not call the live Lichess API. Live pairing, challenges, and move submission can create real games and depend on account state, opponent availability, rate limits, and Lichess stream timing. Integration tests for those flows should use a dedicated test account and be kept separate from the default unit test suite.

## Implementation Milestones

1. Add draw, takeback, claim, and berserk actions to the live game UI. Done for action submission; offer-state UI can be improved later.
2. Add promotion choice UI instead of defaulting promotions to queen.
3. Improve rapid seek and player challenge UX.
4. Improve event/game stream reconnect behavior and cancellation semantics. Done with run-ID-guarded backoff loops and `gameFull` resync.
5. Replace the remaining ad hoc JSON parsing with stronger typed decoding.
6. Add focused unit tests for request construction, NDJSON parsing, and game-state reduction. Request construction, stream decoding, player parsing, board reconstruction, API queue/cooldown, and reconnect-backoff tests are covered.
7. Add a single-flight API client with 429 cooldown. Done.
8. Add stream reconnect with backoff and gameFull resync. Done.
9. Dev-flag the test views. Done.
10. Add direct-challenge cancel and timeout handling. Done.

## Fair Play Requirements

The app must remain a Board API client only. Do not add:

- Chess engine integration.
- Evaluation bars.
- Best-move hints.
- Opening book suggestions.
- Blunder detection during live games.
- Analysis overlays while a game is active.

Post-game review can be considered later only if it is clearly separated from active play and follows Lichess rules.

## Manual QA Checklist

- Launches on iPhone without layout clipping.
- Lichess sign-in opens OAuth and returns to the app.
- Signing in starts the event stream without manual token entry.
- Appearance picker switches between System, Light, and Dark.
- Home screen starts with Play, not a chessboard.
- Rapid seek preset buttons create real seek requests and can be canceled.
- Public seeks stop after 90 seconds and show a failure event if no match is found.
- Public seeks also report when the Lichess seek stream closes before a game starts.
- Starting a public seek restarts the event stream first, then opens the seek stream.
- Following challenge buttons create real challenge requests.
- Declined and canceled challenges update from the Lichess event stream.
- A `gameStart` event opens the game screen.
- `gameFull` and `gameState` update the board, clocks, and status.
- The board stays in a syncing state until `gameFull` arrives, which prevents early local taps from being mistaken for real server moves.
- Tapping a legal move sends a real move request to Lichess.
- Chat composer sends real player/spectator chat messages.
- Abort and resign buttons send real game actions.
