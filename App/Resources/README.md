# Board Resources

Add bundled chessboard resources here. The XcodeGen application target sources `App/`. Source paths here are not necessarily the paths inside the built bundle.

Expected piece image paths use this pattern for each theme:

- `App/Resources/Pieces/Rhosgfx/rhosgfx_wK.png`
- `App/Resources/Pieces/Staunton/staunton_wK.png`
- `App/Resources/Pieces/Fantasy/fantasy_wK.png`
- `App/Resources/Pieces/Spatial/spatial_wK.png`
- `App/Resources/Pieces/Celtic/celtic_wK.png`
- `App/Resources/Pieces/Sashite/sashite_wK.png`

Each theme includes `wK`, `wQ`, `wR`, `wB`, `wN`, `wP`, `bK`, `bQ`, `bR`, `bB`, `bN`, and `bP`.

Optional custom sounds (not shipped in the current checkout):

- `App/Resources/Sounds/move.mp3`
- `App/Resources/Sounds/capture.mp3`
- `App/Resources/Sounds/check.mp3`

The board falls back to Unicode chess symbols when piece image files are missing.

On iOS, missing or undecodable MP3s fall back to system sounds; platforms without AudioToolbox may be silent. The current app does not bundle custom fonts.

Run `python3 scripts/resources/check.py` from the repository root to check the names and PNG headers of all 72 piece images and report missing optional audio. Use `--require-audio` when assessing a build intended to ship the three custom clips. This is a source inventory, not proof of playback or successful decoding. When running the iOS test target, `PieceResourceTests` checks every live theme and piece kind against the actual app loader in the built host.
