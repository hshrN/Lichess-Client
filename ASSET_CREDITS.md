# Asset Credits

Last updated: 2026-12-31

## Chess Piece Themes

### Porcelain (default)

> Chess pieces by Colin M.L. Burnett (Cburnett), from Wikimedia Commons, used under the BSD licence.

- Source: https://commons.wikimedia.org/wiki/Category:SVG_chess_pieces
- Upstream author: Colin M.L. Burnett (Cburnett); porcelain shading from the design handoff
- License: BSD (chosen from the author's GFDL, BSD and GPL options)
- Bundled files: `App/Resources/Pieces/Porcelain/porcelain_*.png`
- Modification: rasterized to 128 px PNG with WebKit from `design/handoff/assets/pieces/porcelain-svg` at commit `81d89cc`, because the PNGs exported in that handoff contain a broken-image placeholder.

```text
Copyright (c) Colin M.L. Burnett
All rights reserved.

Redistribution and use in source and binary forms, with or without modification, are permitted
provided that the following conditions are met:
  * Redistributions of source code must retain the above copyright notice, this list of conditions
    and the following disclaimer.
  * Redistributions in binary form must reproduce the above copyright notice, this list of
    conditions and the following disclaimer in the documentation and/or other materials provided
    with the distribution.
  * Neither the name of the author nor the names of contributors may be used to endorse or promote
    products derived from this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR
IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND
FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT OWNER OR
CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER
IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF
THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```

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

## Fonts

### Geist

- Source: https://github.com/vercel/geist-font (copied from the design handoff)
- Copyright: 2026 The Geist Project Authors
- License: SIL Open Font License 1.1; full text bundled as `App/Resources/Fonts/OFL.txt`
- Bundled file: `App/Resources/Fonts/Geist-Variable.ttf`

## Sound Effects

The MP3 files listed below are not currently in the repository, so the app plays iOS system sounds and shows no sound credits.

### Move

- Name: Piece Placement
- Source page: https://soundspool.com/sounds/piece-placement
- Upstream source: https://freesound.org/people/el_boss/sounds/546119/
- Bundled file: `App/Resources/Sounds/move.mp3`
- License: CC0 / Public Domain

### Capture

- Name: Piece Capture
- Source page: https://soundspool.com/sounds/piece-capture
- Upstream source: https://freesound.org/people/el_boss/sounds/546120/
- Bundled file: `App/Resources/Sounds/capture.mp3`
- License: CC0 / Public Domain

### Check

- Name: Board Start
- Source page: https://soundspool.com/sounds/board-start
- Upstream source: https://freesound.org/people/el_boss/sounds/546121/
- Bundled file: `App/Resources/Sounds/check.mp3`
- License: CC0 / Public Domain

## Notes

- Board colors and framing are implemented directly in SwiftUI.
- The app expects local image and sound resources to be bundled under `App/Resources`.
