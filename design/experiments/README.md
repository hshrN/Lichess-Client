# Lichess Rapid: design experiments

Twelve working HTML prototypes for ideas beyond the implementation handoff (`design/handoff/`). They use the same Tactile plus tokens, blue board and Cburnett pieces, so anything that works here drops into the app's system.

- **Open:** `prototypes/index.html` in any browser. No server or build needed.
- **Briefs:** `EXPERIMENTS.md` (problem, what to test, open questions, how each one plugs in, and which to try first).
- **Licences:** `LICENSES.md`.

## Folders

| Folder | What is in it |
| --- | --- |
| `prototypes/` | One HTML file per experiment, plus the gallery `index.html`. Add `?scene=<id>&theme=light|dark` to open a scene directly. |
| `kit/` | The shared pieces: `tokens.css` (Tactile plus tokens and components), `kit.js` (board, motion, game layout, viewer), `home.js` (the handoff Home layout), `games.js` (real game lines), `chess.js`, the embedded font. |
| `assets/` | Cburnett and porcelain pieces, the Geist font and its licence. |
| `renders/` | Every scene in light and dark, at 2× (780 × 1688 PNG). |
| `tools/render.mjs` | Re-renders `renders/`: `npm i puppeteer`, then `node tools/render.mjs` (or `node tools/render.mjs e02` for one). |
| `licenses/` | Third-party licence texts. |

These are prototypes, not app code: nothing here should be copied into the Swift or Kotlin source as is.
