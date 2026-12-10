# Asset Credits

Last updated: 2026-05-28

## Chess Piece Themes

### Rhosgfx

- Source: https://github.com/lichess-org/lila/tree/master/public/piece/rhosgfx
- Upstream author: RhosGFX
- License: CC0 1.0
- License confirmation:
  - https://raw.githubusercontent.com/lichess-org/lila/master/COPYING.md
  - https://rhosgfx.itch.io/vector-chess-pieces

### Sashite

- Source: https://sashite.dev/assets/chess/
- Upstream author: Cyril Kato / Sashite
- License: CC0 1.0
- License confirmation:
  - https://sashite.dev/assets/chess/
  - https://creativecommons.org/publicdomain/zero/1.0/

### Staunton

- Source: https://github.com/clarkerubber/Staunton-Pieces/tree/master/Renders/Basic/Scaled
- Upstream author: James Clarke
- License: MIT
- License confirmation:
  - https://github.com/clarkerubber/Staunton-Pieces/blob/master/LICENSE
  - https://raw.githubusercontent.com/lichess-org/lila/master/COPYING.md

### Fantasy

- Source: https://github.com/lichess-org/lila/tree/master/public/piece/fantasy
- Upstream author: Maurizio Monge
- License: MIT
- License confirmation:
  - https://github.com/maurimo/chess-art/blob/main/LICENSE
  - https://raw.githubusercontent.com/lichess-org/lila/master/COPYING.md

### Spatial

- Source: https://github.com/lichess-org/lila/tree/master/public/piece/spatial
- Upstream author: Maurizio Monge
- License: MIT
- License confirmation:
  - https://github.com/maurimo/chess-art/blob/main/LICENSE
  - https://raw.githubusercontent.com/lichess-org/lila/master/COPYING.md

### Celtic

- Source: https://github.com/lichess-org/lila/tree/master/public/piece/celtic
- Upstream author: Maurizio Monge
- License: MIT
- License confirmation:
  - https://github.com/maurimo/chess-art/blob/main/LICENSE
  - https://raw.githubusercontent.com/lichess-org/lila/master/COPYING.md

## Optional sound effects

These references identify the intended sources; the three MP3s are not included in this checkout. iOS uses system sounds when the clips are unavailable.

### Move

- Name: Piece Placement
- Source page: https://soundspool.com/sounds/piece-placement
- Upstream source: https://freesound.org/people/el_boss/sounds/546119/
- Intended destination: `App/Resources/Sounds/move.mp3`
- License: CC0 / Public Domain

### Capture

- Name: Piece Capture
- Source page: https://soundspool.com/sounds/piece-capture
- Upstream source: https://freesound.org/people/el_boss/sounds/546120/
- Intended destination: `App/Resources/Sounds/capture.mp3`
- License: CC0 / Public Domain

### Check

- Name: Board Start
- Source page: https://soundspool.com/sounds/board-start
- Upstream source: https://freesound.org/people/el_boss/sounds/546121/
- Intended destination: `App/Resources/Sounds/check.mp3`
- License: CC0 / Public Domain

## Notes

- Board colors and framing are implemented directly in SwiftUI.
- The app expects local image and sound resources to be bundled under `App/Resources`.
