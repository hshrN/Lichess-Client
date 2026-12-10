# Local board replay

The live server supplies the initial position and ordered UCI move list; the client reconstructs a standard-chess position, not a move suggestion. A replay accepts a contiguous prefix only. If a ply is rejected, later tokens are not moves from a known position: the returned board, move list and last-move highlight all stop at that same ply boundary. A later complete snapshot replays from the original starting position.

Validate coordinates before calling ChessKit: its convenient Square string initializer falls back to the a-file for an unknown file. In the previous builder, for example, `z2a4` could move the a2 pawn; a bad promotion suffix such as `a7a8x` promoted to a queen. A valid UCI ply has two exact lowercase board coordinates, and only a pawn reaching the final rank gets a required q/r/b/n suffix. The moving piece must belong to the side to move. Validation precedes mutation: a rejected promotion leaves the pawn on its original square.

Offline regression coverage is in `Tests/LichessBoardReplayIntegrityTests.swift`. Run that suite in the **Lichess Board Tests** target. No OAuth, network request or live game is needed. This change does not add variants, change ChessKit's legality rules, or define a network recovery policy.
