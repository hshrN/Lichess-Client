# Move acknowledgement and board echo

A move has two confirmations: the HTTP response to the move request, and the board-stream snapshot that contains the move (the echo). They travel on separate connections, so either can arrive first.

## Which board can the response change?

The request belongs to one game, one submission, and the exact board the player moved on. The model remembers the full move list and the board's FEN. Two boards can look identical after different moves, and custom starting positions can have identical move lists.

- **HTTP first, position unchanged:** Apply the move and play its sound. Its exact stream echo is silent. An identical clock-only snapshot does not invalidate the request.
- **Echo first:** The stream applies and sounds the move. The HTTP response cannot apply it again or report it as failed, even if a takeback removes the move before the response arrives.
- **Takeback or rewrite before the echo:** Keep the server's board. The old response cannot apply a move to that board, even if the move is legal there. Returning to the original move list does not revive the request.
- **Game ends, the player leaves or signs out, or another game opens:** Abandon the old submission. It cannot send from the queue, retry, update the board, log a move failure or unlock a newer submission.
- **Rejection on the unchanged board:** Log **Move failed**, leave the board silent and unchanged, and allow a retry.

Input stays disabled while a submission belongs to the displayed board. An authoritative change releases it; a new move still has to be legal and on the player's turn. An echo containing an opponent's reply sounds the latest move. If an older snapshot arrives after a successful response but before the matching echo, the older board is still displayed temporarily; the echo restores the move without a second sound. A different history that ends in the same move at the same ply is not that echo.

## Queue, retries and the send boundary

Every short API request shares one FIFO. Immediately before each attempt, including a retry, the client checks the move's cancellation flag under the same lock used to hand the suspended URLSession task to the transport. A takeback, a new game, a terminal status, leaving the board or starting sign-out invalidates that flag. An unchanged position does not.

Before handoff the app can prevent the POST. **After handoff it cannot recall it**: the transfer may already have reached Lichess, so the FIFO waits for its response or timeout and any 429 still counts. A stale response never changes the board. A 429 puts the whole FIFO on a 60-second cooldown independent of that move's lifetime. A still-current request gets at most one retry. Dropping the move, or getting a second 429, does not let another request skip the cooldown.

## Offline replay

Run **MoveAcknowledgementTests** and **SignOutTransportIsolationTests** in the iOS target **Lichess Board Tests** (see [ios-xctest.md](ios-xctest.md)). The tests select squares through the live board's model entry point and deliver game snapshots and HTTP responses independently. A local URLProtocol captures requests, the sound callback records moves and assertions wait for the model's actual response task. Queue fixtures hold another transfer or manually release the simulated 60-second cooldown. They check the order and number of requests handed off, not just the final board. No real game or sign-in is required.

| Replay | Expected outcome |
| --- | --- |
| Response then echo, or echo then response | One move, one sound |
| Response then a snapshot with an opponent reply | Both moves; the opponent's reply sounds |
| Response, older snapshot, exact echo | Restored without a second sound |
| Response, different history, same move at the same ply | The genuinely different move sounds |
| Echo, takeback, response | Move stays taken back |
| Submit e2e4 after Nf3 Nf6; rewind both plies before the response | Initial board stays intact although e2e4 is still legal |
| Knights transpose to the same FEN, then the original line returns | No late move is applied |
| Change the initial FEN without changing the move list | No late move is applied |
| Repeated identical position while waiting | Current response can still apply |
| Echo, takeback, or game switch followed by old HTTP failure | No misleading failure in the event feed |
| Genuine rejection on unchanged board | No sound; retry works |
| New game before the move task starts | Only the new game's move reaches the transport |
| New game after the move is handed off | Old transfer may finish; new board and submission remain independent |
| Two-ply rewind while a different request holds the FIFO | Old move is removed; unrelated next request still runs |
| Switch game during a move's 429 cooldown | No retry; unrelated request waits for the original cooldown |
| Clock-only snapshot during a move's 429 cooldown | Fresh move retries once and applies once |
| Original move and its only retry both return 429 | Move fails once. A request already queued and one added during the second cooldown stay out of URLSession until that separate 60-second wait ends, then run in order; no third move POST. |
| Abandoned transfer later returns 429 | No stale retry; unrelated request still waits |
| Leave game or receive game finish before the response | No late board change |
| Sign out after handoff; old POST returns 200 or 400 while revocation is held | Local credentials and pending move are already cleared; no board change, sound or failure event |

These replays do not verify audible playback, haptics, real network timing, or device behaviour.

### Sign-out while a move is pending

The sign-out fixture holds an actual move POST inside a local URL protocol and holds token revocation on a separate gate. It submits through the board model, signs out, then checks the account, credential store and pending move **before** allowing revocation to finish. It delivers the old HTTP result and waits for the move task to drain while the revoker is still suspended. A fake 200 and a fake 400 must both leave the board and event feed unchanged and play no sound.

The fixture supplies its own in-memory credential store, synthetic token and revoker. The model's production defaults remain the same Keychain-backed store and OAuth revoker; `restoreSession: false` alone is not a substitute for replacing them. For a hosted iOS run, use the [fresh simulator runner](ios-xctest.md), not a simulator or device with an existing account.

**Verification (2026-12-10):** The new fixture and all 23 move-acknowledgement tests passed in a temporary macOS XCTest host using this model and cached ChessKit 0.17.0. Outbound IP was blocked and the host's default Keychain, OAuth and audio implementations were replaced by traps. This was not an iOS simulator, hardware or live-service test.
