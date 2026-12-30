# Lichess Rapid client: UI handoff package

This folder is the finished design for the Lichess client's new UI, ready to build. It is written for an orchestrator agent that splits the work across parallel agents. Everything here is plain files: open `index.html` in a browser, no build step, no server.

The design is "Tactile plus": a calm, minimal UI where only the things you press look raised. It is Rapid-first (two taps from launch to a seek), works the same on iOS and Android, and talks to the Lichess API directly from the device. Nothing is hosted.

## What is in the package

| Path | What it is |
|---|---|
| `index.html` | Gallery of every screen, grouped by flow, with light and dark thumbnails. Start here. |
| `screens/<id>.html` | One standalone HTML file per screen (54). Toggle light/dark with **T**, iOS/Android with **P**, move between screens with **←/→**. The side panel shows the screen's notes, API calls and where it leads. Add `?theme=dark&platform=android` to the URL to open a variant directly, `&bare=1` to hide the preview chrome. |
| `renders/<id>-light.png`, `-dark.png` | iPhone renders (393×852 pt at 2×). |
| `renders/android/<id>-light.png`, `-dark.png` | Android renders (412×915 dp at 2×). |
| `tokens/tokens.json` | Every design token: colours (light and dark), board, type, spacing, radii, depth, sizes, motion. The source of truth for the theme. |
| `tokens/tokens.css` | The same tokens as CSS custom properties, used by the HTML. |
| `css/components.css` | The component styles the screens use. Read it as a precise spec of every measurement. |
| `docs/components.md` | Component spec: every component, its states and measurements. |
| `docs/screens.md` | Screen-by-screen spec: navigation map, then each screen with its tier, notes, Lichess API calls and where it goes. |
| `docs/accessibility.md` | Contrast measurements, touch targets, Dynamic Type, Reduce Motion, VoiceOver/TalkBack labels, haptics. |
| `assets/pieces/cburnett/` | Cburnett pieces, SVG (BSD licence). The plain default set. |
| `assets/pieces/porcelain-svg/` | The porcelain pieces shown in the design, SVG (built from Cburnett, same licence). They use SVG lighting filters, so ship the PNGs. |
| `assets/pieces/porcelain-png/{64,128,256}/` | The porcelain pieces as transparent PNGs. Use 128 for phones, 256 for tablets. |
| `assets/icons/` | The 36 UI icons as SVG, 24×24, 1.6 stroke, `currentColor`. |
| `assets/fonts/` | Geist (variable, TTF and WOFF2) with its OFL licence. |
| `LICENCES.md` | Credits and licences for everything bundled, and what was left out on purpose. |

## Phasing: what ships first

Every screen is marked with a tier in `docs/screens.md` and in each screen's side panel.

- **Core (v1), 44 screens.** Sign in, Home with the one-slot card and the mode swipe (Rapid, Classical, Correspondence, Computer), seeking, friends, challenges and invite links, every game state (your move, their move, low and critical time, promotion, draw offer, more menu, resign, chat, reconnecting, opponent left, won, lost, rematch, challenge during a game, correspondence, computer), watching a friend, settings, board and pieces, about.
- **Phase 2, 4 screens.** Daily puzzle and its solved state, the streak tag on Home, the Progress page.
- **Phase 3, 5 screens.** Practice against Maia (download on first use, then a local game), the tactics web and the openings map on Progress.
- **Debug, 1 screen.** Developer tools, only in debug builds (the existing `DevFlags` gate).

Phase 2 and 3 can be dropped without changing any core screen. Build core first.

## Hard rules for every agent

1. **Fair play.** No engine analysis, evaluations, best moves, opening help, tablebases or hints during a Lichess game, real-time or correspondence. Maia and its hint exist only in local Practice games (phase 3), which never touch a Lichess game. The repository's `AGENTS.md` rules still apply.
2. **Board API only.** Play through the official Lichess Board API. Never automate the website. Keep the existing single-flight request queue and the full 60-second 429 cooldown.
3. **Licences.** No Lichess logo anywhere, including the app icon. Copy no code from lila (AGPL). Pieces are Cburnett under BSD and the credit line in `LICENCES.md` must appear on the About screen. Maia (AGPL) is downloaded on first use, never bundled.
4. **Words.** The UI says "friends". Underneath it is the Lichess follow list.
5. **No servers.** The device talks to lichess.org directly. Invite links are plain Lichess challenge links. No push notifications when the app is closed.
6. **Builds.** Swift is built and tested in Bitrig on the owner's Mac, not in cloud agents and not in Xcode. Cloud agents write code, commit and push their branch; building happens there.

## OAuth scopes

The current app asks for `board:play`, `challenge:read`, `challenge:write`. The new UI needs more:

| Scope | Needed for | Tier |
|---|---|---|
| `board:play` | Seeks, playing, the game stream, challenges to the computer | Core |
| `challenge:read` | The event stream (incoming challenges, game start) | Core |
| `challenge:write` | Challenging friends, accepting and declining | Core |
| `follow:read` | The friends list (`GET /api/rel/following`) | Core, new |
| `follow:write` | Adding and removing friends | Core, new |
| `puzzle:read` | Puzzle dashboard for Progress and the tactics web | Phase 2 and 3 |

Existing signed-in users have to sign in again to grant the new scopes. Handle that once, quietly: if `/api/rel/following` returns 403, send them through sign-in with the new scope list.

## How to split the build

The workstreams below can run in parallel once W0 lands. Each one owns the files it lists, works on its own branch, and does not edit another workstream's files. Shared files (`LichessClientModel.swift`, `LichessBoardAPI.swift`) change in W3 only; UI workstreams call into them and ask W3 for anything missing.

| # | Workstream | Screens | Depends on | Owns |
|---|---|---|---|---|
| W0 | **Theme.** Turn `tokens.json` into a Swift theme (colours with light and dark, type scale with Dynamic Type, spacing, radii, depth, motion). Add Geist. | none | nothing | `App/Theme/` (new) |
| W1 | **Components.** Keys (raised, pressed, chosen, disabled, badge, seeking), wells, segmented control, switch, clocks (all states), list rows, friend avatar and status dot, player row, move strip, sheets, banners, top bar, mode switcher. Each with a SwiftUI preview in light and dark. | none | W0 | `App/Components/` (new) |
| W2 | **Board.** Restyle `ChessBoardView`: raised slab, enamel tiles with grout, porcelain pieces, selected/legal/last-move/check marks, the promotion column, coordinates, flip, move animation. | D1–D4 board area | W0 | `ChessBoardView.swift`, `ChessBoardAppearance.swift`, `PromotionPickerView.swift`, piece assets |
| W3 | **Lichess data layer.** New scopes; friends list with online status (`/api/rel/following`, `/api/users/status`); follow and unfollow; open challenge links; `challenge/ai`; `account/playing` for the Home slot; last game and crosstable; puzzle endpoints for phase 2. No UI. | none | nothing | `LichessBoardAPI.swift`, `LichessAPIClient.swift`, `LichessClientModel.swift`, `LichessModels.swift`, `LichessOAuth.swift` |
| W4 | **Start and Home.** Welcome, sign-in states, first run, Home with the slot card (friend waiting, your move, last game with Rematch), the mode swipe, seeking, offline, the incoming challenge banner. | A1–A4, B1–B8, E3 | W1, W3 | `RapidHomeView.swift`, `PairingView.swift`, new Home files |
| W5 | **Friends and challenges.** Friends list, empty, search, a friend's page, challenge sheet, waiting, declined, invite link, link opened. | C1–C9 | W1, W3 | `FollowingChallengeView.swift`, `ChallengesView.swift`, new Friends files |
| W6 | **Game.** Every game state, wired to the existing stream reconciliation. | D1–D16 | W1, W2 | `LiveBoardView.swift`, new Game files |
| W7 | **Watch.** Watching a friend's game and its end. | E1–E2 | W1, W2 | new Watch files |
| W8 | **Settings and About.** Settings, board and pieces, about with credits, developer tools behind `DevFlags`. | F1–F4 | W1 | `ConnectionSettingsView.swift`, new Settings files |
| W9 | **Phase 2.** Daily puzzle, streak tag, Progress. | G0–G3 | W1, W2, W3 | new files only |
| W10 | **Phase 3.** Maia practice (download, local game), tactics web, openings map. | G4–G8 | W9 | new files only |

Suggested order: W0 and W3 first, together. Then W1 and W2 together. Then W4 to W8 all at once. W9 and W10 only after core is in the owner's hands.

Merging: each workstream opens its branch against `main` when its screens match the HTML. W6 merges after W2. Anything that has to change a file another workstream owns goes back to the orchestrator first.

## How to check a screen is done

- Open `screens/<id>.html`, set the theme and platform, and compare with the app at the same size (iPhone 393×852, Android 412×915). Spacing, sizes and colours come from the tokens, so they should match exactly; text can wrap differently with Dynamic Type, which is fine.
- Check light and dark, and both platforms. Platform differences are small: the back icon (chevron on iOS, arrow on Android), safe-area heights, the system sign-in browser (ASWebAuthenticationSession or a Custom Tab) and haptics. `docs/components.md` covers the back icon and haptics, and the safe areas are in the tokens.
- Check the empty, loading and error states the screen spec lists.
- Check the accessibility notes for that screen's components.

## Android

The repository plans Android through Skip (see `SKIP.md`), so the SwiftUI views are the Android views too. That is why the design avoids anything iOS-only: no blur materials, one icon set for both platforms (`assets/icons/`, rather than SF Symbols on one and Material on the other), Geist instead of the system font, the same layout on both. Keep it that way: if a component needs `#if os(Android)`, flag it to the orchestrator.

## Where the design came from

The HTML is generated from Python sources kept beside this folder in the design project (`handoff-src/`: `tokens.py`, `kit.py`, `screens.py`, `build.py`). They are not needed to build the app. If the design changes, regenerate the package rather than editing HTML by hand.
