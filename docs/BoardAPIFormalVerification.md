# Board API conformance and formal verification

Scope: two bounded passes (2026-12-31): the first on top of `591b60f`, the second (transport,
ordering and outcomes) on top of `515f9af`. **The client is not "formally verified".** A Dafny model of its safety rules is proven; the Swift code is checked against that
model by tests, not by proof. Nothing here has run against a real Lichess account or game.

## Sources

- OpenAPI source: <https://github.com/lichess-org/api>, commit
  `96cb4b27d944fe006f2f9043a127c6af7901c4c9` (2026-12-28), under `doc/specs/`. It is the source of
  <https://lichess.org/api>. Paths below are relative to `doc/specs/`.
- <https://lichess.org/page/fair-play>, <https://lichess.org/page/api-tips> and
  <https://lichess.org/page/eboards>: automated fetching of the first two returned HTTP 403 to the
  implementing worker, which **did not read them**. Dot, the independent reviewer, reports viewing
  all three: the official Board API is permitted and assistance is not; make one finite request at a
  time and wait at least a minute after a 429; rapid, classical and correspondence (blitz only
  through the permitted direct, AI and bulk flows).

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
| Challenge, follow and account operations | see below | | | Queue; dropped on sign-out | |
| `oauth`, `apiToken` | GET `/oauth`, POST `/api/token` | – | PKCE `S256`, `state` checked, form body | System web session | Conforms by reading; never exercised |
| `apiTokenDelete` | DELETE `/api/token` | any | – | After local sign-out | Conforms |

### Challenges, follows and reads, field by field

Requested scopes: `board:play challenge:read challenge:write follow:read follow:write`, and
`puzzle:read` only with the wider consent. Forms are `application/x-www-form-urlencoded` with `+`
sent as `%2B`.

| Operation (ID) | Method and path | Documented scope | Fields the client sends | Documented success / errors | Note |
|---|---|---|---|---|---|
| `challengeCreate` | POST `/api/challenge/{username}` | `challenge:write`, `bot:play`, `board:play` | form `rated`, `variant=standard`, `color` (unless random), `clock.limit` (s) + `clock.increment`, or `days` | 200 `ChallengeJson` at the root; 400 | **Fixed:** the client expected `{"challenge":…}` and reported a sent challenge as failed. Root `id` is read; the wrapped form is still accepted |
| `challengeOpen` | POST `/api/challenge/open` | – | `rated=false`, `name?`, clock or `days` | 200 `ChallengeOpenJson` (root `id`, `url`, `urlWhite`, `urlBlack`); 400 | Conforms |
| `challengeAi` | POST `/api/challenge/ai` | `challenge:write`, `bot:play`, `board:play` | `level` 1–8, `color`, clock or `days` | 201 | Conforms. A casual game against Lichess's AI opponent, not assistance |
| `challengeAccept` | POST `/api/challenge/{id}/accept` | as create | none (`color` query not used) | 200 `Ok`; 404 | Conforms |
| `challengeDecline` | POST `/api/challenge/{id}/decline` | as create | form `reason` (the documented enum; `generic` by default) | 200 `Ok`; 404 | Conforms |
| `challengeCancel` | POST `/api/challenge/{id}/cancel` | as create | none (`opponentToken` not used) | 200 `Ok`; 404 | Conforms |
| `challengeList` | GET `/api/challenge` | `challenge:read` | – | 200 `{in, out}` | Conforms |
| `apiUserFollowing` | GET `/api/rel/following` | `follow:read` | – | 200 NDJSON `UserExtended` | Conforms |
| `followUser`, `unfollowUser` | POST `/api/rel/{follow,unfollow}/{username}` | `follow:write` | none; username checked to `A–Z a–z 0–9 _ -` | 200 `Ok` | Conforms |
| `apiAccountPlaying` | GET `/api/account/playing` | signed in | – | 200 | Read; retried once after 429 |
| `apiUsersStatus` | GET `/api/users/status` | – | `ids` (1–100), `withGameIds` | 200 | Read |
| `apiGamesUser` | GET `/api/games/user/{username}` | signed in (optional) | `max`, `moves=false`, `ongoing=false`, `vs?` | 200 NDJSON | Finished games only |
| `apiCrosstable` | GET `/api/crosstable/{user1}/{user2}` | – | – | 200 | Read |
| `apiPuzzleDaily`, `apiPuzzleDashboard` | GET `/api/puzzle/{daily,dashboard/{days}}` | – / `puzzle:read` | – | 200 | Not used during a game |
| `apiBotOnline` | GET `/api/bot/online` | – | `nb` | 200 NDJSON | Read |

`Challenge…` answers are not schema-validated beyond the fields the app reads.

General rules (`lichess-api.yaml`, "Rate limiting", "User-Agent header"):

| Rule | Client |
|---|---|
| "Only make one request at a time" | Finite requests: yes. Seek and the two streams are concurrent long-lived connections. OAuth and revoke bypass the queue |
| On 429 wait a minute; "some limits may require longer" | Every 429 (queue, streams, seek) is recorded; nothing finite is submitted until 60 s has been waited after the latest one, including one arriving during another wait. A `GET` is retried once; a write (`POST`, `DELETE`) is **not** resent. No longer or adaptive back-off |
| Requests MUST include an identifying `User-Agent` (application name, website or email) | `LichessBoard/<version> (iOS)` on every queue, stream, seek, token, profile and revoke request (wire-tested with mocks for streams, a move and revoke). No account or personal data. The system sign-in web view sends its own browser `User-Agent`, which the app cannot set |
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

Also from the second pass, each red on `515f9af` first:

10. A move invalidated between the last check and `URLSession` submission was still sent.
11. A stream's 429 arriving during a wait did not extend it.
12. A rate-limited write was resent automatically.
13. A lost reply was reported as "Move failed" although it may have been delivered.
14. A reconnect's `gameFull`, or a replayed `gameStart`, revived a finished game.
15. A second real-time game took over the live board.
16. No identifying `User-Agent`.
17. A documented `challengeCreate` reply was not recognised.

## Behaviour after the second pass

- **Handoff.** The gate, the cancellation and rate-limit checks and `URLSessionTask.resume()` run in
  one synchronous section on the main actor, where the game state is owned. No state change can fall
  between them; no lock is held across a suspension; the continuation is resumed only by the task's
  completion handler (or before a task exists). After `resume()` the request cannot be recalled, and
  the server's state may already differ from what the app has been told.
- **Outcomes.** Not submitted: "not sent". HTTP 4xx: "rejected". 429: "rate limited, not resent".
  Anything else (timeout, lost or unreadable reply, 5xx): "outcome unknown; awaiting authoritative
  state". Moves are then locked and the game stream reopened until the server's state arrives. No
  move is replayed and no result assumed. Chat and challenge writes are likewise labelled "outcome
  unknown" rather than "failed", and are not resent.
- **Finished games** stay finished until sign-out: a later `gameStart` or non-terminal snapshot is
  ignored; a later terminal one may correct the result.
- **A second live game** is offered with "Switch to that game"; nothing moves until tapped. Its clock
  runs meanwhile. A real-time game still takes over from a correspondence board.

## What is proven (`formal/BoardClient.dfy`)

`dafny verify formal/BoardClient.dfy` (Dafny 4.11.0, Z3 5.3.3): 34 verified, 0 errors; no `assume`,
axioms or `{:verify false}`. For **every** finite sequence of model events:

- Every transmission satisfied `SafeToSend` when it left: same account and board generation, not on
  a finished game, unchanged position, the pending move, offer still pending, claim still open, and
  outside a 429 wait.
- One finite request in flight; a pending move blocks another; a 429 costs at least 60 s and a
  cooldown never shortens.
- No command is transmitted twice; a rate-limited or lost write is not requeued; no new move while
  an outcome is unknown; a lost reply changes neither board nor result.
- A game known to be over is never running on the board again (until sign-out), and another game's
  announcement cannot take a live board.
- A reply moves the board only from the position the move was sent for.
- A finished game stays finished within a board generation.
- The clock estimate never exceeds the server value, never increases with elapsed time, and is
  unchanged when stopped.

`formal/check_mutants.py` weakens one guard at a time in disposable copies; all 17 mutants are
rejected. The first run let "second pending move" survive: the property was missing and was added.
Non-vacuity lemmas show a move sent and acknowledged, an accept sent, a withdrawn one refused, a
limited write dropped with the next one going after the wait, and a finished game and a lost reply
being reached.

`SafeToSend` is our statement of the requirement, close in shape to the gate. The proof shows the
gate and transitions keep it over all orderings; it cannot show that it is the right requirement.

## Refinement mapping (model to Swift)

| Model | Swift |
|---|---|
| `session`, `generation` | `signOutCount`, `gameGeneration` (bumped on enter, leave, stream drop or restart) |
| `finished`, `awaiting` | `finishedGameIDs`, `isAwaitingState` |
| `Announce`, `Enter` | `gameStart` handling, `openGame` / `openOtherGame` |
| `Reply429`, `ReplyLost` | `perform` (no write retry), `writeFailed` |
| `inGame`, `game`, `over` | `isInGame`, `activeGame.id`, `GameState.isOver(activeGame.status)` |
| `shown`, `revision` | `activeGame.moves`, `serverRevision` |
| `pending` | `pendingMoveID` / `isSubmittingMove` |
| `drawOffered`, `takebackOffered`, `canClaim…` | `incomingOffers`, `canClaimVictory`, `canClaimDraw` |
| `Allowed` | `stillInThisGame`, `stillInThisPosition`, each command's `stillWanted` |
| `Transmit`, one in flight | `LichessAPIClient.startNextIfNeeded`, `perform` and `submit` |
| `coolUntil` | `RateLimitLedger`, `wait(…)`, `StreamRetry.delay` |
| `SignOut` clearing the queue | `apiClient.cancelAll()` |
| `Project` | `GameClockSnapshot.millis` |

`BoardSendGateTests` drives the real model and queue through 13 commands × 10 disruptions (130
cases) and compares each with the table form of `Allowed`. `TransportRefinementTests` covers the
handoff, cancellation, cooldown, ordering, identification and outcome rules. Both are finite tests,
not proofs. A negative control (a copy of the client with a suspension inserted between gate and
`resume()`) fails the handoff test.

Known differences: the model's one-step `Transmit` matches the handoff by inspection and test, not
proof, and the proof says nothing about `URLSession`, the server or the network; `Submit` does not
model the UI's preconditions for resign, offers or claims; `shown` is a move list, not a board;
`gameFull` is folded into `ServerState`; reads and their retry, queue order under `cancelAll`, and
the other-game notice are not modelled; the clock model does not prove when a side is running; time
is whole seconds.

## Residual risks (no rated games while these are unaccepted)

- **Sent is sent.** A resumed request cannot be recalled, and the server can change state before the
  app hears of it.
- **Conditional answers are not atomic.** `draw/yes` or `takeback/yes` that arrives after the offer
  was withdrawn is treated by Lichess as your own offer. The API has no conditional form; the offer
  card says so, and the choice stays with the player. Never retried.
- **Silent disconnect.** A quiet game stream looks the same as a long think; the stream documents no
  keep-alive (the event stream's is an empty line every 7 s). Detection relies on `URLSession`'s
  idle timeout (60 s by default); until then the clock estimate and offers may be stale. No
  keep-alive is invented and nothing is polled.
- **Unknown outcomes** stay unknown until the game stream answers; offline, the board stays locked
  for moves.
- **Rate limits** longer than a minute are not anticipated.
- **Stream drop cancels queued commands**, including a resignation; the player must repeat it.
- **Finished-game memory** is per launch; after a relaunch the server is the only authority.
- **Not verified:** OAuth, Keychain, real server ordering and errors, device networking,
  backgrounding, VoiceOver on a device.
