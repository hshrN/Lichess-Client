# Lichess Board Agent Guide

Lichess Board is a minimal native iOS client for playing rapid Lichess games through the official Board API. It uses SwiftUI for the interface, ChessKit for local legal-move validation and board reconstruction, and OAuth with Keychain-backed session storage for authentication.

## Fair-play hard rules

- Use the official Lichess Board API for real-time play. Do not automate the Lichess website.
- Never add engine analysis, evaluations, best-move rankings, opening assistance, tablebases, advice, or hints during real-time games.
- Local chess rules are allowed only to validate and render the player’s own legal moves.
- Correspondence games may have the separate allowances described in `README.md`, but this client’s real-time flows must remain free of outside assistance.

## Architecture map

- `LichessClientModel.swift` owns app state, OAuth session transitions, UI events, and reconciliation of event/game stream messages.
- `LichessBoardAPI.swift` builds authenticated Board API requests without performing network calls.
- `LichessAPIClient.swift` owns short-lived Board API requests. Its FIFO queue permits one request at a time and waits 60 seconds before retrying a 429 once.
- Event and game streams intentionally bypass `LichessAPIClient` because they are long-lived connections. They reconnect with deterministic backoff and use run IDs to prevent stale loops from updating state. A reconnected game stream receives `gameFull` and rebuilds the board from the original FEN and move history.
- `LichessModels.swift`, `LichessStreamEvents.swift`, and the pure parser/position-builder files hold typed models and deterministic transformations.
- SwiftUI screens in `App/` render pairing, challenges, the live board, and settings. Test/lab screens are protected by the `devToolsEnabled` developer flag.

## Development rules

- Keep Board API requests single-flight and preserve the full 60-second 429 cooldown rule.
- Keep test and lab views hidden unless `DevFlags.isEnabled` is true. The setting is intentionally opt-in through the internal-testing toggle.
- Keep `README.md` in sync when architecture, supported flows, or fair-play constraints change.
- Do not modify bundled resources under `App/Resources` or `App/Assets.xcassets` unless the task explicitly requires it.
