# Tactile theme (W0)

Use the shared definitions in `TactileTheme` for new components. W0 does not change any existing screen, add a font resource, or enable a different appearance setting.

```swift
@Environment(\.colorScheme) private var scheme

var body: some View {
    Text("12:08")
        .tactileType(TactileTheme.TypeScale.clock, tabular: true)
        .foregroundStyle(TactileTheme.Colors.wellAccentInk(scheme))
        .padding(TactileTheme.Space.s3)
        .background(TactileTheme.Colors.wellAccent(scheme))
}
```

| Handoff group | Swift API | Units / usage |
| --- | --- | --- |
| `color.light/dark` | `Colors.<role>(scheme)` | Explicit sRGB and unrounded alpha. Use `ink3` only for decoration; never communicate state by colour alone. |
| `board` | `Board.<role>(scheme)`, `Board.Brown`, `Board.Green`, `Board.Grey`, `Geometry` | Alternate themes replace only the two squares and grout. `Geometry` includes radius, slab depth, move/capture ratios and lift. |
| `type.styles` | `TypeScale` and `.tactileType(_:geistAvailable:tabular:)` | Base points, weight, line-height multiplier and em tracking. The modifier scales once relative to the text role and scales tracking with it. `lineHeight(at:)` is the intended line-box height, not extra SwiftUI line spacing. Allow multiline content to grow. Use tabular digits for clocks, ratings, scores and times. |
| `space`, `radius`, `size` | `Space`, `Radius`, `Size` | 1 design pixel = 1 pt/dp. Numbered spaces are `s1`, `s2`, etc. Nested metrics use namespaces, e.g. `Size.KeySmall.minTouch`. Small visible keys need at least 44 pt on iOS or 48 dp on Android. Reference phone sizes are not runtime breakpoints. |
| `depth` | `Depth.Tier`, `Depth.Key`, ordered layer recipes | Raised controls, sunk readouts, flat content. Recipes expose inset/outer/slab geometry, spread and resolved colour in front-to-back order. `pressedOffset` is the face travel, not its remaining depth. No platform blur materials are required. |
| `motion` | `Motion.press.animation`, etc. | Exact ms and easing. The component should substitute `Motion.reducedFade` for translations/scales under Reduce Motion, skip pulse/search motion and jump pieces. Preserve visible pressed state. |

## Font and portability

The handoff TTF's name table identifies the family as **Geist** and regular PostScript face as **Geist-Regular**. The theme defaults to the system font; it never tries to load an unbundled file. At integration, add the licensed `design/handoff/assets/fonts/Geist-Variable.ttf` to the host's font resources, register it (iOS: bundle filename under `UIAppFonts`; Android: register it with the selected Skip/Compose font integration), and include `OFL.txt`. Pass `geistAvailable: true` only in a host that registered it. Leave it false otherwise. System fallback uses the platform sans with the same role metrics and weight.

The theme contains SwiftUI values, not UIKit colour/blur/material or SF Symbol dependencies. A Bitrig Swift build, iOS previews at light/dark and large Dynamic Type, weight selection in the registered font, and an actual Skip Android build/font-scale check are still required. Matching source numbers does not verify rasterized colours, font metrics, contrast in a composed screen, animation timing or hit areas.

## Source and offline check

`Reference/tokens.json` is an unmodified test fixture, **not** a runtime resource dependency: `design/handoff/tokens/tokens.json` at commit `81d89cc94bb64c78bb98ed9ccc8fe46dd56f447e` (git blob `13ba43ae5e1518bc1e89b07e6040663b23e96de1`). The checker authenticates the fixture and compares with the original if the pinned object is available locally. It translates the named roles and recipes, then compares the full executable Swift declarations, including role-to-appearance assignment. A value appearing elsewhere in a comment or another role cannot satisfy the check.

From the repository root:

```sh
python3 Tests/check_theme_tokens_parity.py
```

A parity mismatch exits 1 and prints a unified diff to stderr: removed lines are the current Swift source, added lines the expected declarations. Invalid JSON, token shape, or a reference mismatch also exits 1; `--emit` does not bypass fixture checks. Run the offline regression suite with `python3 -m unittest discover -s Tests -p 'test_*.py'`.

For an explicitly approved token revision, review the new design first, update the pin, blob and fixture together, then regenerate with `python3 Tests/check_theme_tokens_parity.py --emit > App/Theme/TactileTokens.swift`. Type and animation adapters are hand-written in `TactileValues.swift`. The design experiments are not app source.

## About and open-source credits

Carry the handoff's full `LICENCES.md` with the source and full BSD notice/OFL and MIT terms in the appropriate distribution materials. About / licences wording from that handoff:

> Chess pieces by Colin M.L. Burnett (Cburnett), from Wikimedia Commons, used under the BSD licence.

> Geist by Vercel, SIL Open Font License 1.1.

> Settings icon based on Feather Icons by Cole Bemis, MIT licence.

State that the app is **not made by or affiliated with Lichess**. **No Lichess logo** anywhere, including the app icon. This work does not copy lila code or introduce game analysis or assistance.
