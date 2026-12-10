# Move acknowledgement and board echo

A move has two confirmations: the HTTP response to the move request, and a board-stream message that contains the move (the echo). They travel on separate connections, so either can arrive first.

## Rules

- **One request, one game.** The request is built when the player moves, so it targets that game even if another opens before it is sent. Leaving the game or starting another abandons the submission: its response, success or failure, no longer changes the board or the **Submitting…** state. A failure is still logged. The request itself is not cancelled.
- **HTTP first.** The response applies the move and plays its sound. The echo finds the move already there and stays silent, even if an older snapshot rewound the board in between.
- **Echo first.** The echo applies the move and plays its sound. The response then changes nothing, so it cannot restore a move that a takeback has removed in the meantime.
- **Opponent reply in the echo.** A snapshot that runs past your move is applied as usual and sounds the latest move.

Input stays disabled until the HTTP response arrives, even when the echo came first.

## Offline replay

Run **MoveAcknowledgementTests** in the iOS unit-test target **Lichess Board Tests** (see [ios-xctest.md](ios-xctest.md)). A local `URLProtocol` stub holds every request until the test responds, so no credentials, account or live game are used. Sounds are recorded through an injected callback.

| Replay | Expected outcome |
| --- | --- |
| Response → echo | One move, one sound |
| Echo → response | One move, one sound |
| Response → echo with opponent reply | Both moves, one sound each |
| Response → older snapshot → echo | Move restored without a second sound |
| Echo → takeback → response | Move stays taken back |
| Rejected move | Board unchanged, no sound, retry allowed |
| New game → old response (success or failure) | New board and its own submission unaffected |
| New game before the request is sent | Request still addresses the original game |
| Leave game → response | Ignored |

These replays do not cover audible playback, haptics, real network timing or a device run.

## Not covered

- A request that fails after its echo arrived (for example, a lost response) still logs **Move failed**, although the move was played.
- An older snapshot that arrives after the HTTP response is still displayed until the echo replaces it.
