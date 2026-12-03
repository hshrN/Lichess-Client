# Lichess Board: Skip conversion runbook

This repository is currently an XcodeGen iOS app. The conversion below is a macOS owner task: this environment does not have Xcode, the Swift Android SDK, Android Studio, or a Swift toolchain, so no Android build is claimed here.

The goal is to keep the existing iOS app behavior and add an Android build through Skip. The official Skip documentation is the authority for CLI flags and generated project layout because those details can change: [Getting Started](https://skip.dev/docs/gettingstarted/), [Project Types](https://skip.dev/docs/project-types/), and [Lite and Fuse Modes](https://skip.dev/docs/modes/).

## 1. Prerequisites and checks

On the Mac that will perform the conversion, install or update:

- Xcode and its command-line tools.
- Skip. The requested installation command is:

  ```sh
  brew install skiptools/skip/skip
  ```

- Android Studio, an Android SDK, and an Android Virtual Device.
- JDK 17, selected in Android Studio and available to Gradle/Skip.

Run the environment checks before changing the project:

```sh
skip doctor
skip checkup
```

For the recommended Fuse path, also install and validate the Swift Android SDK:

```sh
skip android sdk install
skip checkup --native
```

If the installed Skip release reports a renamed or unavailable command, use `skip --help` and the current Skip documentation, then record the chosen command in the conversion notes. Do not silently assume that a successful iOS Xcode build proves Android readiness.

## 2. Choose Skip Fuse or Skip Lite

Skip Lite transpiles Swift into Kotlin and maps SwiftUI to Jetpack Compose. Skip Fuse compiles Swift natively for Android, generates the Swift/Kotlin bridge, and also maps SwiftUI through SkipUI/Compose. The terms are easy to conflate: current Skip documentation does not describe Fuse as transpiled Kotlin.

Recommend **Skip Fuse** for this app. The app has a non-trivial Swift model, uses `@Observable`, and depends on the pure-Swift ChessKit package. Fuse gives the conversion the best chance of preserving the Swift language and ChessKit model with fewer transpilation constraints, at the cost of a larger Android binary and slower native builds. If the owner's hard requirement is generated Kotlin that can be ejected and maintained independently, choose Skip Lite instead and expect more source/dependency work.

ChessKit is the main conversion risk. It is a pure-Swift library, not a Skip framework. Verify its actual Android support and the APIs used by this app during the first Fuse build. If Skip reports unsupported APIs or the package cannot compile for Android, the fallback choices are:

1. Keep ChessKit on iOS only and provide a Kotlin chess-rules implementation for Android.
2. Provide a reduced Android move-validation implementation that uses the Lichess server as the source of truth, while keeping local validation limited to rendering and rejecting obviously invalid input.

Do not add engine analysis, evaluations, opening assistance, tablebases, advice, or move hints to either fallback. The existing fair-play rules still apply.

## 3. Create or restructure the Skip project

Do not replace the current XcodeGen project in place on the first attempt. Generate a Skip project beside it so the iOS app remains a reference and rollback point. From the parent directory, use a confirmed reverse-DNS id and a distinct generated folder name:

```sh
skip init \
  --native-app \
  --appid=com.example.confirmed.lichessboard \
  lichess-board-skip \
  LichessBoard \
  --no-build
```

The application id above is a placeholder. Confirm the final bundle/application id with the owner before running the command. The generated Fuse project should have the conventional `Darwin/`, `Android/`, `Sources/`, `Package.swift`, and `Skip.env` layout. Its app module should be named `LichessBoard`; move or copy the shared Swift sources into the generated module only after the generated project opens and its sample app builds.

The alternative is to restructure this repository into that same Skip layout and make the XcodeGen project a Darwin-specific target. Whichever route is chosen:

- Keep `App/` as the iOS reference until parity is established.
- Put the final module configuration at `Sources/LichessBoard/Skip/skip.yml`; the root `Skip/` folder in this repository is staging documentation, not a live Skip target.
- Add Skip dependencies in the generated `Package.swift`, not through Xcode's package UI. Use the `skipstone` plugin on each converted target.
- Copy the app resources into the generated module's resource layout only after checking Skip's asset/resource conversion. Do not change the current `App/Assets.xcassets` or `App/Resources` during this preparation task.
- Keep the existing `Project.json` iOS target unchanged until the new layout is verified.

### Wire the prepared seams

The following source changes are already staged in this repository:

- `LichessAuthStore.swift` defines `AuthTokenStoring`, keeps `LichessAuthStore`'s static facade, and confines the iOS Security implementation to `#if canImport(Security)`. The non-Security path is deliberately only a compile-time placeholder.
- `ChessSoundPlayer.swift` confines AVFoundation/AudioToolbox playback to conditional code and has a no-op path when those frameworks are unavailable.
- `ChessAssetImage.swift` isolates the UIKit image loader and documents the Android `painterResource`/SkipUI replacement point.
- `LichessOAuth.swift` documents the Android replacement point without changing the iOS `ASWebAuthenticationSession` implementation.

For Android, replace the placeholder auth store with Skip's cross-platform secure storage before shipping. The [SkipKeychain module](https://skip.dev/docs/modules/skip-keychain/) uses Keychain on Apple platforms and encrypted shared preferences on Android. Add its SwiftPM dependency to the generated package, then implement `KeychainAuthTokenStore` (or a new Android store) through that API while preserving the `AuthTokenStoring` operations and the existing legacy-session migration policy. Never store the OAuth token in ordinary unencrypted preferences.

For sound, either use SkipAV/ExoPlayer or a small Android sound implementation after verifying that the bundled MP3 resources are copied into the Android project. The current no-op fallback is suitable for compilation, not a feature-complete Android audio implementation.

For OAuth, keep the same Lichess authorization URL, redirect URI policy, PKCE `S256` verifier/challenge, and state validation. Replace only the iOS presentation runner with Chrome Custom Tabs through the Skip Android/process helper available in the selected Skip release, or implement a manual browser/deep-link flow. Register the final Android intent-filter for the callback scheme and test cancellation, an invalid state, and a successful callback. Do not weaken state or PKCE checks to make the callback work.

## 4. Build and verify on Android

After the generated project contains the app sources and the three Android integrations above, create or start an emulator:

```sh
skip android emulator create
skip android emulator launch
```

Then build the Android app:

```sh
skip android build
```

Install/run it using the generated Skip project workflow (for example, the generated Xcode scheme's Android launch step or the current `skip app launch` command shown by `skip --help`). Keep Android Studio's Logcat open. If the build fails, fix the first unsupported framework or package error before treating downstream Kotlin/Gradle errors as independent problems.

Run the existing unit tests and, where supported by the generated project, parity tests on both platforms. Tests must remain offline and must not create real Lichess games. Then apply the README manual QA checklist to Android:

- The app launches without clipping on a phone-sized emulator.
- Lichess sign-in opens the browser/custom tab, returns through the registered callback, and persists the session securely.
- Signing in starts the event stream without manual token entry.
- System, Light, and Dark appearance choices work or have a documented SkipUI limitation.
- The home screen starts with Play, not a chessboard game screen.
- Rapid seek presets create and cancel real Board API seeks; the 90-second timeout and seek-stream-close states are visible.
- The event stream is restarted before a public seek, and a `gameStart` opens the game screen.
- `gameFull` and `gameState` update the board, clocks, status, and non-standard initial positions.
- The board remains in syncing state until `gameFull`; legal taps send only the selected legal move.
- Player and spectator chat send through the Board API.
- Abort and resign send their real game actions.
- Challenge inbox, followed-player challenges, accept/decline/cancel, reconnect behavior, and sign-out work.
- No engine, opening, evaluation, tablebase, advice, best-move, or hint UI appears during a real-time game.

## 5. Cross-platform audit of `App/*.swift`

This table is exhaustive for the current 33 Swift files under `App/`. Category (a) means there is no Apple-only framework import; files that import ChessKit are cross-platform candidates but remain conditional on ChessKit's Android/Fuse support. Category (b) is one of the seams prepared in this brief. Category (c) is intentionally retained as an iOS-only implementation and needs an Android replacement during conversion.

| File | Category | Imports / reason |
| --- | --- | --- |
| `App/App.swift` | (a) | `SwiftUI` only. |
| `App/BotMatchTestView.swift` | (a) | `SwiftUI` only; developer test UI remains gated by the existing flag. |
| `App/ChallengesView.swift` | (a) | `SwiftUI` only. |
| `App/ChessAssetImage.swift` | (b) | `SwiftUI`, `UIKit`; the `UIImage` loader is isolated and needs a Compose painter/resource replacement. |
| `App/ChessBoardAppearance.swift` | (a) | `ChessKit`, `SwiftUI`; no Apple-only framework, but ChessKit support must be verified. |
| `App/ChessBoardPreviewView.swift` | (a) | `SwiftUI` only. |
| `App/ChessBoardState.swift` | (a) | `ChessKit`, `Foundation`; pure model candidate, subject to ChessKit support. |
| `App/ChessBoardView.swift` | (a) | `ChessKit`, `SwiftUI`; pure model/UI candidate, subject to ChessKit and SkipUI support. |
| `App/ChessPreviewGameModel.swift` | (a) | `ChessKit`, `Foundation`; pure model candidate, subject to ChessKit support. |
| `App/ChessRulesLabView.swift` | (a) | `SwiftUI` only; developer lab UI remains gated by the existing flag. |
| `App/ChessRulesScenario.swift` | (a) | `ChessKit`, `Foundation`; pure model candidate, subject to ChessKit support. |
| `App/ChessSoundPlayer.swift` | (b) | `AVFoundation`, `AudioToolbox`, `ChessKit`, `Foundation`; playback is conditionally guarded with a no-op fallback. |
| `App/ConnectionSettingsView.swift` | (a) | `SwiftUI` only. |
| `App/ContentView.swift` | (a) | `SwiftUI` only. |
| `App/DevFlags.swift` | (a) | `Foundation` only. |
| `App/FollowingChallengeView.swift` | (a) | `SwiftUI` only. |
| `App/HeaderPanel.swift` | (a) | `SwiftUI` only. |
| `App/LichessAPIClient.swift` | (a) | `Foundation` only; networking/concurrency APIs still need Skip verification. |
| `App/LichessAuthStore.swift` | (b) | `Foundation`, `Security`; Keychain code is conditional and the Android store must use secure storage. |
| `App/LichessBoardAPI.swift` | (a) | `Foundation` only. |
| `App/LichessBoardPositionBuilder.swift` | (a) | `ChessKit`, `Foundation`; pure model candidate, subject to ChessKit support. |
| `App/LichessClientModel.swift` | (a) | `Foundation`, `ChessKit`; no Apple-only import, but Fuse/`@Observable` wiring and ChessKit support require validation. |
| `App/LichessModels.swift` | (a) | `Foundation` only. |
| `App/LichessOAuth.swift` | (c) | `AuthenticationServices`, `UIKit`, `CryptoKit`, `Foundation`; `ASWebAuthenticationSession`/presentation anchor are iOS-only and must be replaced on Android. |
| `App/LichessPlayerParser.swift` | (a) | `Foundation` only. |
| `App/LichessStreamEvents.swift` | (a) | `Foundation` only. |
| `App/LiveBoardView.swift` | (a) | `SwiftUI` only; verify each used SkipUI component. |
| `App/PairingView.swift` | (a) | `SwiftUI` only. |
| `App/PromotionPickerView.swift` | (a) | `ChessKit`, `SwiftUI`; no Apple-only framework, subject to ChessKit/SkipUI support. |
| `App/PromotionPieceOption.swift` | (a) | `ChessKit`, `Foundation`; pure model candidate, subject to ChessKit support. |
| `App/RapidHeaderView.swift` | (a) | `SwiftUI` only. |
| `App/RapidHomeView.swift` | (a) | `SwiftUI` only. |
| `App/RapidPairingStrip.swift` | (a) | `SwiftUI` only. |

The audit does not mean every category (a) file is already Android-buildable. SkipUI component coverage, Swift concurrency/Observation support, image resources, and ChessKit compatibility still need a real macOS build.

## 6. Prepared versus still manual

Prepared in this repository:

- Conditional Security, AVFoundation, and AudioToolbox seams preserve the current iOS paths.
- Auth storage now has an injectable protocol boundary and a static facade that keeps `LichessClientModel` call sites unchanged.
- UIKit piece loading has a documented replacement point.
- OAuth has an Android-path note without changing iOS OAuth behavior or PKCE parameters.
- `Skip/README.md`, `Skip/skip.yml`, and `Skip/Package.swift.template` provide staging guidance without adding dependencies to `Project.json`.
- This runbook records the mode decision, conversion layout, secure-storage/OAuth work, exhaustive source audit, and Android QA checklist.
- `README.md` links to this runbook.

Still manual on the owner's Mac:

- Install and validate Xcode, Skip, Android Studio, JDK 17, Android SDK/API levels, and the Swift Android SDK.
- Generate or restructure the actual Skip project and its `Package.swift`, `Darwin/`, `Android/`, `Sources/`, `Skip.env`, resources, and application identifiers.
- Verify or replace ChessKit; this is the primary conversion risk.
- Add `SkipKeychain`-backed Android secure storage and migrate the current auth-store seam.
- Replace OAuth presentation with Chrome Custom Tabs/deep-link handling and configure Android callback metadata.
- Decide whether to keep sound as a no-op, use SkipAV, or implement native Android playback.
- Resolve unsupported SwiftUI/SkipUI APIs, `@Observable` Fuse imports/bridging, assets, and any Android lifecycle differences.
- Run `skip android build`, emulator QA, offline unit/parity tests, and the full real-account manual checklist without violating the fair-play rules.

No Android build or Xcode verification was performed in this environment.
