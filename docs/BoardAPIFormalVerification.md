# Board API conformance and formal verification

Scope: a first, bounded pass (2026-12-31) on top of `591b60f`. **The client is not "formally
verified".** A Dafny model of its safety rules is proven; the Swift code is checked against that
model by tests, not by proof. Nothing here has run against a real Lichess account or game.

## Sources

- OpenAPI source: <https://github.com/lichess-org/api>, commit
  `96cb4b27d944fe006f2f9043a127c6af7901c4c9` (2026-12-28), under `doc/specs/`. It is the source of
  <https://lichess.org/api>. Paths below are relative to `doc/specs/`.
- <https://lichess.org/page/fair-play> and <https://lichess.org/page/api-tips> returned HTTP 403 to
  automated fetching and were **not reviewed**. The fair-play statement used is the one in
  `lichess-api.yaml` (Board tag): "Engine assistance, or any kind of outside help, is forbidden".

## Conformance matrix

All requests go to `https://lichess.org` with `Authorization: Bearer`. "Queue" means
`LichessAPIClient`: one finite request at a time. Game commands answer `200 {"ok":true}`
(`schemas/Ok.yaml`) or `400 {"error":…}` (`schemas/Error.yaml`).

| Operation (ID) | Method and path | Scope | Body / query | Client behaviour | Status |
|---|---|---|---|---|---|
| `boardGameStream` | GET `/api/board/game/stream/{gameId}` | `board:play` | – | NDJSON; first line `gameFull`; reconnects with backoff, 60 s after 429; unknown types ignored | Conforms. No keep-alive is documented for this stream |
| `apiStreamEvent` | GET `/api/stream/event` | `challenge:read` / `board:play` | – | Same; blank keep-alive lines (every 7 s) skipped; replayed `gameStart` of the running game ignored (fixed) | Conforms |
| `boardGameMove` | POST `…/game/{id}/move/{move}` | `board:play` | `offeringDraw=false` | Queue, gated, one pending | Conforms |
| `boardGameDraw` | POST `…/draw/{yes\|no}` | `board:play` | – | Queue, gated. `yes` offers or accepts; `no` declines | Conforms; see residual race |
| `boardGameTakeback` | POST `…/takeback/{yes\|no}` | `board:play` | – | As draw | Conforms; same race |
| `boardGameResign`, `boardGameAbort`, `boardGameClaimVictory`, `boardGameClaimDraw`, `boardGameBerserk` | POST `…/{resign,abort,claim-victory,claim-draw,berserk}` | `board:play` | – | Queue, gated | Conforms |
| `boardGameChatPost` | POST `…/chat` | `board:play` | form `room`, `text` | Queue, gated to the same game | Conforms |
| `apiBoardSeek` | POST `/api/board/seek` | `board:play` | form `rated`, `variant`, `time` (min), `increment` (s), `color` | Long-lived; closing cancels the seek; bypasses the queue | Conforms. Rapid presets only (10+5, 15+10, 25+10) |
| `challengeCreate`, `challengeAccept`, `challengeDecline`, `challengeCancel`, `challengeOpen`, `challengeAi` | `/api/challenge/…` | `challenge:write` | form `clock.limit` (s), `clock.increment` (s), `rated` | Queue; dropped on sign-out | Methods and encoding unchanged, covered by existing tests; not re-audited field by field |
| `apiUserFollowing`, `followUser`, `unfollowUser` | `/api/rel/…` | `follow:read` / `follow:write` | – | Queue | Scopes requested |
| `apiPuzzleDashboard` | GET `/api/puzzle/dashboard/{days}` | `puzzle:read` | – | Only in the optional wider consent | Scope requested only then |
| `oauth`, `apiToken` | GET `/oauth`, POST `/api/token` | – | PKCE `S256`, `state` checked, form body | System web session | Conforms by reading; never exercised |
| `apiTokenDelete` | DELETE `/api/token` | any | – | After local sign-out | Conforms |

General rules (`lichess-api.yaml`, "Rate limiting", "User-Agent header"):

| Rule | Client |
|---|---|
| "Only make one request at a time" | Finite requests: yes. Seek and the two streams are concurrent long-lived connections. OAuth and revoke bypass the queue |
| On 429 wait a minute; "some limits may require longer" | Queue waits 60 s and retries once; a second 429, or a stream's 429, holds the next request 60 s; cancelling no longer shortens a wait. No longer or adaptive back-off. Seek does not retry |
| Requests MUST carry an identifying `User-Agent` | Not set in code; relies on the system default, which should carry the app name. **Unverified** |
| Time controls: Rapid, Classical, Correspondence (Blitz only for direct, AI, bulk) | Seeks are Rapid only |

Authoritative data: moves, `status`, `winner`, offers and `wtime`/`btime` come only from
`gameFull`/`gameState` (`schemas/GameStateEvent.yaml`). The one local exception is the board showing
your own move after Lichess accepts it, and only if no newer position has arrived. ChessKit checks
legality of your own moves only; there is no engine, evaluation or hint.
`schemas/GameStateEvent.yaml`'s first-move `expiration` is not shown.

## Defects found and fixed

Each failed a deterministic test on `591b60f` before the fix.

1. Commands waiting in the queue were still sent after sign-out (resign) or leaving the game (move).
2. A queued "Accept draw" whose offer had gone was sent, which would make a new offer.
3. A move pending while leaving a game left the next board locked (introduced in `591b60f`).
4. A late move reply replayed a move the server had since taken back.
5. A state arriving after `gameFinish` revived the finished game.
6. Leaving and reopening the same game revived a queued move and resignation.
7. A replayed `gameStart` reset the running board, allowing a second pending move.
8. A correspondence `gameStart` took over a live board.
9. Cancelling a request during its 429 wait ended the wait early.

Also changed without a prior failing app-level test: stream 429 now waits 60 s (delay rule tested).

## What is proven (`formal/BoardClient.dfy`)

`dafny verify formal/BoardClient.dfy` (Dafny 4.11.0, Z3 5.3.3): 26 verified, 0 errors; no `assume`,
axioms or `{:verify false}`. For **every** finite sequence of model events:

- Every transmission satisfied `SafeToSend` when it left: same account and board generation, not on
  a finished game, unchanged position, the pending move, offer still pending, claim still open, and
  outside a 429 wait.
- One finite request in flight; a pending move blocks another; a 429 costs at least 60 s and a
  cooldown never shortens.
- A reply moves the board only from the position the move was sent for.
- A finished game stays finished within a board generation.
- The clock estimate never exceeds the server value, never increases with elapsed time, and is
  unchanged when stopped.

`formal/check_mutants.py` weakens one guard at a time in disposable copies; all 13 mutants are
rejected. The first run let "second pending move" survive: the property was missing and was added.
Non-vacuity lemmas show a move sent and acknowledged, an accept sent, a withdrawn one refused, and a
retry after the wait.

`SafeToSend` is our statement of the requirement, close in shape to the gate. The proof shows the
gate and transitions keep it over all orderings; it cannot show that it is the right requirement.

## Refinement mapping (model to Swift)

| Model | Swift |
|---|---|
| `session`, `generation` | `signOutCount`, `gameGeneration` (bumped on enter, leave, stream drop or restart) |
| `inGame`, `game`, `over` | `isInGame`, `activeGame.id`, `GameState.isOver(activeGame.status)` |
| `shown`, `revision` | `activeGame.moves`, `serverRevision` |
| `pending` | `pendingMoveID` / `isSubmittingMove` |
| `drawOffered`, `takebackOffered`, `canClaim…` | `incomingOffers`, `canClaimVictory`, `canClaimDraw` |
| `Allowed` | `stillInThisGame`, `stillInThisPosition`, each command's `stillWanted` |
| `Transmit`, one in flight | `LichessAPIClient.startNextIfNeeded` and `perform` |
| `coolUntil` | `wait(…)`, `owesCooldown`, `StreamRetry.delay` |
| `SignOut` clearing the queue | `apiClient.cancelAll()` |
| `Project` | `GameClockSnapshot.millis` |

`BoardSendGateTests` drives the real model and queue through 6 commands × 9 disruptions (54 cases)
and compares each with the table form of `Allowed`. It is a finite differential test, not a proof,
and does not cover abort, takeback request or answers, claims or berserk individually.

Known differences: the model treats a gate check and transmission as one step; `Submit` does not
model the UI's preconditions for resign, offers or claims; `shown` is a move list, not a board;
`gameFull` is folded into `ServerState`/`Enter` (the model does not let a reconnect's `gameFull`
reopen a finished game, the app would); a queued retry's order and `cancelAll` are simplified; the
clock model does not prove when a side is considered running; time is whole seconds.

## Residual risks (block rated-game readiness until accepted)

- **Check-to-transport race.** The gate runs on the main actor and the request is then handed to
  `URLSession` from the queue actor. A sign-out or new state in that gap is not seen.
- **Sent is sent.** Cancelling cannot recall a request. A late `draw/yes` or `takeback/yes` that
  Lichess receives after the offer was withdrawn becomes a new offer. The API has no conditional form.
- **Ambiguous POSTs.** A timeout may or may not have been delivered. The app does not resend (except
  after 429) but reports "Move failed"; the next server state is the truth.
- **Silent disconnect.** Detected only by `URLSession`'s idle timeout (60 s by default); until then
  the clock estimate and offers may be stale. The game stream documents no keep-alive, so a shorter
  timeout was not chosen.
- **Stream drop cancels queued commands**, including a resignation; the player must repeat it.
- **Two real-time games** (another device): a second `gameStart` still switches the board.
- **Not verified:** OAuth, Keychain, real server ordering and errors, device networking,
  backgrounding, VoiceOver on a device, `User-Agent`, the two policy pages.
