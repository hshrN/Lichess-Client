# Licences and credits

Everything in this package can be used in the app, open or closed source, as long as these credits travel with it.

## Chess pieces

`assets/pieces/cburnett/` are the Cburnett pieces, unchanged. `assets/pieces/porcelain/` are the same outlines with our own porcelain shading added. The app icon in E12 uses the Cburnett knight, recoloured.

Credit line to show in the app, word for word:

> Chess pieces by Colin M.L. Burnett (Cburnett), from Wikimedia Commons, used under the BSD licence.

Source: https://commons.wikimedia.org/wiki/Category:SVG_chess_pieces (Cburnett set). The author offers them under GFDL, BSD and GPL; this project uses the BSD option:

```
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

## Typeface

`assets/fonts/geist-latin.woff2` (also embedded in `kit/font.css`): Geist by Vercel, SIL Open Font License 1.1. Full text in `assets/fonts/OFL.txt`.

## Code used by the prototypes

- `kit/chess.js` is chess.js 1.0.0 by Jeff Hlywa, BSD 2-Clause licence (`licenses/chess.js-BSD-2-Clause.txt`). It only runs the prototypes; the app does not need it.
- `kit/kit.js`, `kit/home.js`, `kit/tokens.css` and the prototypes are written for this project.
- The settings gear icon follows the shape of the Feather "settings" icon (MIT licence, Cole Bemis): "Settings icon based on Feather Icons by Cole Bemis, MIT licence."

## Not included, on purpose

- **No Lichess logo** anywhere, including the app icon experiment.
- **No lila code.** Lichess's server and web client are AGPL-3.0; nothing here is copied from them. Every experiment that needs data names the public Lichess API endpoint it would use.
- **Maia (E07)** is AGPL-3.0 (University of Toronto CSSLab). If the app uses it, the model must be downloaded at first use, never bundled, and credited in the app. The prototype only simulates it.
- Sample data (ratings, puzzle themes, opening scores, Maia percentages) is invented and labelled "sample data" on screen.
