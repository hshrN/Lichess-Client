# Licences and credits

Everything in this folder can ship in a closed or open-source store app, as long as the credits below appear in the app (screen F3 About) and this file travels with the source.

## Chess pieces

`assets/pieces/cburnett/` are the Cburnett pieces, unchanged.
`assets/pieces/porcelain-svg/` and `assets/pieces/porcelain-png/` are the same outlines with our own porcelain shading added.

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

`assets/fonts/Geist-Variable.ttf` and `.woff2`: Geist by Vercel, SIL Open Font License 1.1. Full text in `assets/fonts/OFL.txt`. Bundle the font with the app and keep OFL.txt in the app's open-source licences screen.

## Icons

`assets/icons/` are drawn for this project (24 px grid, 1.6 stroke). The settings gear follows the shape of the Feather "settings" icon (MIT licence, Cole Bemis). Keep this line in the open-source licences screen:

> Settings icon based on Feather Icons by Cole Bemis, MIT licence.

## Not included, on purpose

- **No Lichess logo** anywhere, including the app icon. Lichess does not allow its logo in third-party apps.
- **No lila code.** Lichess's server and web client are AGPL-3.0. Nothing here is copied from them; the app talks to Lichess only through its public API (https://lichess.org/api).
- **Maia (phase 3, optional)** is AGPL-3.0 (University of Toronto CSSLab, model weights via Hugging Face `bqrio/maia3-onnx`). It must be **downloaded at first use, never bundled**, and credited on the About screen. If that's not acceptable for the store build, drop the Practice feature.
- The app says it is **not made by or affiliated with Lichess** (screen F3). Whether "Lichess" can appear in the app's name is worth asking Lichess before publishing.
