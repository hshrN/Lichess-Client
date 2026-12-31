# Lichess Board: from seek to first move

**Source revision:** `1bcb86398aea63245f8215189a47f39f3629d37e`. [Open the offline visual brief](index.html). This is a native SwiftUI client for rapid play through the official Board API. Source inspection establishes the structure below; it is not a live-game test.

| Surface | What exists at this revision | Evidence |
| --- | --- | --- |
| Home | A preview board, three rapid presets and a Play action. 10+5 and 15+10 are casual, 25+10 is rated, all with random colour. Search can be canceled. A pending challenge offers Accept and Decline. | [App/ContentView.swift](../../App/ContentView.swift) 8–28; [App/RapidHomeView.swift](../../App/RapidHomeView.swift) 12–30, 56–155; [App/LichessModels.swift](../../App/LichessModels.swift) 249–264 |
| Play a friend | A followed-player component filters usernames and can send a direct 10+5 challenge or cancel it. It has no SwiftUI call site at this revision. This is different from Home’s incoming challenge row. | [App/FollowingChallengeView.swift](../../App/FollowingChallengeView.swift) 35–79; [App/LichessClientModel.swift](../../App/LichessClientModel.swift) 466–475, 983–1068; Home sources above |
| Open invites | The helper posts an unrated open challenge and returns an ID and general, white and black URLs. There is no wired copy/share/expiry screen. | [App/LichessBoardAPI.swift](../../App/LichessBoardAPI.swift) 134–138; [App/LichessClientModel.swift](../../App/LichessClientModel.swift) 427–430; [App/LichessModels.swift](../../App/LichessModels.swift) 290–295 |
| Live board | A game-start event switches to the board and starts the per-game stream. Input waits for the full game state. An opponent clock sits above the grid, the player clock below; actions, presence and chat follow. | [App/LichessClientModel.swift](../../App/LichessClientModel.swift) 894–928, 1222–1250; [App/LiveBoardView.swift](../../App/LiveBoardView.swift) 6–24, 213–222 |
| FEN and PGN | FEN seeds the board (standard fallback); the builder replays UCI move history, retaining the initial position across updates. Daily-puzzle data can carry PGN; no user-facing PGN import/export surface was found. | [App/LichessBoardPositionBuilder.swift](../../App/LichessBoardPositionBuilder.swift) 11–35; [App/LichessModels.swift](../../App/LichessModels.swift) 343–356; [Tests/LichessParsingTests.swift](../../Tests/LichessParsingTests.swift) 72–100, 243 onward; [README.md](../../README.md), “Chess Library Research” |

## Why the streams stay separate

The request builder constructs requests. The finite client runs them one at a time, in submission order; on HTTP 429 it waits 60 seconds before one retry. The event and game streams bypass the queue so a persistent connection cannot hold up a short request. ChessKit is used for reconstruction and legality, not move recommendations. See [AGENTS.md](../../AGENTS.md), “Architecture map” and “Fair-play hard rules”; [App/LichessAPIClient.swift](../../App/LichessAPIClient.swift) 57–63, 96–123, 168–177; [Tests/LichessAPIClientTests.swift](../../Tests/LichessAPIClientTests.swift) 20–100.

## Visuals and verification limits

**CONCEPT / ARCHITECTURE DIAGRAM (from source)** applies to every product visual below. The board grid is a layout diagram, not a recorded position. There are **no REAL APP RENDER images**. PNG diagrams were rasterized locally using the GdkPixbuf SVG loader. Desktop/mobile images are offline first-page previews of the HTML brief, typeset at two widths by PyMuPDF Story, not Chromium screenshots or SwiftUI captures.

- [Board and clocks PNG](renders/diagram-board.png) · [SVG source](renders/diagram-board.svg)
- [Challenge paths PNG](renders/diagram-challenges.png) · [SVG source](renders/diagram-challenges.svg)
- [Transport and reconstruction PNG](renders/diagram-streams.png) · [SVG source](renders/diagram-streams.svg)
- [Wide brief preview](renders/brief-desktop.png) · [Narrow brief preview](renders/brief-mobile.png)

## Three proposed milestones

1. **Trust after reconnect:** starting from a nonstandard FEN, verify the first full state restores board and clocks before accepting input. See [Tests/LichessParsingTests.swift](../../Tests/LichessParsingTests.swift) and the [README manual QA checklist](../../README.md).
2. **Invite discoverability:** trace the followed-player row, waiting/cancel and game-start paths from Home. Decide how open-link sharing should surface before treating it as a feature. See the Home and challenge sources above.
3. **Android readiness:** verify ChessKit, secure storage and OAuth callback behavior on Android before claiming support. [SKIP.md](../../SKIP.md) 163–186 distinguishes scaffold from build.

The brief did not run Xcode, XCTest, an iOS/Android simulator, a physical device, an account sign-in or the live Board API. Platform typography, interaction, clocks, reconnect and native accessibility remain unverified.
