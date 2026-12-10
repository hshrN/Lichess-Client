# Move acknowledgement and board echo

A move has two confirmations: the HTTP response to the move request, and the board-stream snapshot that contains the move (the echo). They travel on separate connections, so either can arrive first.

## Which board can the response change?

The request belongs to one game, one submission, and the exact board the player moved on. The model remembers the full move list and the board's FEN. Two boards can look identical after different moves, and custom starting positions can have identical move lists.

- **HTTP first, position unchanged:** Apply the move and play its sound. Its exact stream echo is silent. An identical clock-only snapshot does not invalidate the request.
- **Echo first:** The stream applies and sounds the move. The HTTP response cannot apply it again or report it as failed, even if a takeback removes the move before the response arrives.
- **Takeback or rewrite before the echo:** Keep the server's board. The old response cannot apply a move to that board, even if the move is legal there. Returning to the original move list does not revive the request.
- **Game ends, player leaves, or another game opens:** The old response cannot change the board or log a move failure. It cannot unlock a newer submission. A request already made still targets its original game; it is not cancelled.
- **Rejection on the unchanged board:** Log **Move failed**, leave the board silent and unchanged, and allow a retry.

Input stays disabled for the current submission until its HTTP response arrives. An echo containing an opponent's reply sounds the latest move. If an older snapshot arrives after a successful response but before the matching echo, the older board is still displayed temporarily; the echo restores the move without a second sound. A different history that ends in the same move at the same ply is not that echo.

## Offline replay

Run **MoveAcknowledgementTests** in the iOS target **Lichess Board Tests** (see [ios-xctest.md](ios-xctest.md)). The tests select squares through the live board's model entry point and deliver game snapshots and HTTP responses independently. A local URLProtocol captures requests, the sound callback records moves, and the assertions wait for the model's actual response task, including when a reply should have no effect. No real game or sign-in is required.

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
| New game before request starts or finishes | Request addresses old game; new submission remains independent |
| Leave game or receive game finish before the response | No late board change |

These replays do not verify audible playback, haptics, real network timing, or device behaviour.
