# Reconciling the account and board streams

Events within one connection are ordered. A message on the account stream need not arrive before or after a related message on the board stream.

For the displayed game, `gameFinish` is enough to disable play; only the board stream supplies a specific outcome (for example, `resign`) and final moves. Do not downgrade a known outcome to `finished`. A delayed `started` row must not reopen a finished board. A repeated account `gameStart` for the same displayed game must not erase the board, chat, or its independently reconnecting stream.

One exception concerns **position**, not status. If `gameFinish` beats the very first `gameFull`, accept the initial board and FEN from that game's first full snapshot while keeping its status terminal. Otherwise a later terminal move list from a custom starting position could be replayed incorrectly from the standard board.

## Offline replay

Run the iOS unit-test target **Lichess Board Tests**, specifically **GameFinishReconciliationTests**. The tests construct a model without restoring an OAuth session. They feed JSON through the same handlers used by the real stream loops; no credentials, account, or live game are needed.

| Replay | Expected outcome |
| --- | --- |
| Started snapshot → account finish → stale started delta/full → terminal delta → repeated finish | No reopening or stale move/clock rollback; specific result retained |
| Account finish → started snapshot with custom FEN → terminal delta | Finishing stays final; the custom board is used |
| Unrelated account finish and full snapshot | Displayed game remains unchanged |
| Terminal snapshot → repeated account start for same game | Position and result survive; no new start event |

These cover event reconciliation, not transport, disconnect timing or simulator/device sign-off.
