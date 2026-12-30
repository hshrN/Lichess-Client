# Components

Every value is a token in `tokens/tokens.json` (and `tokens.css` for the HTML). Sizes are points on iOS and dp on Android; 1 CSS px in the HTML = 1 pt/dp. The reference CSS is `css/components.css`; class names below match it.

## The one rule: three tiers, one light from above

| Tier | What | How it looks |
|---|---|---|
| **Raised** | Anything you press: keys, segmented knobs, round friend keys, promotion pieces, the board slab | Flat face + solid side below it (the "depth"), 1 px ring, faint top highlight, soft contact + ambient shadow |
| **Sunk** | Anything that shows a value or holds content: clocks, search field, tags, segmented tracks, cards, the Home slot, the move chip | Fill a step darker than the page, inner shade from the top, 1 px lip of light on the bottom edge |
| **Flat** | Text, icons, list rows, separators, plain avatars | No depth at all |

Never mix: a sunk thing is never pressable on its own (put a key inside it), and a raised thing never shows live data. This is what keeps the look consistent.

## Keys (raised)

| Variant | Class | Height | Radius | Depth | Label |
|---|---|---|---|---|---|
| Large | `.key` | 52 | 14 | 5 | label 16/500 |
| Block (full width) | `.key--block` | 52 | 14 | 5 | label |
| Small | `.key--sm` | 36 (touch 44) | 18 | 4 | labelSmall 14/500 |
| Tile (level, time) | `.key--tile` | 64 | 14 | 5 | 24/500 tabular |
| Hero (Home times) | `.key--hero` | 84 | 18 | 5 | display 44/500, arrow at right |
| Round (friend) | `.key--round` | 56 (small 36) | circle | 5 | letter 22/600 |
| Action (game bar) | `.key--action` | 64 | 14 | 5 | icon 22 + caption 13 |

Colour roles: default (`keyFace`/`keySide`), `--primary` (blue face, white label; one per screen), `--danger` (only in the resign sheet), `--chosen` (a selected tile or held key: pale blue face, blue label).

States (all keys):
- **Rest:** face sits `depth` above its side.
- **Pressed** (`:active`, `.is-down`): face moves down `depth − 1`, side shrinks to 1, shadows tighten. 70 ms in, 140 ms out. Haptic: light impact on iOS, `KEYBOARD_TAP` on Android.
- **Chosen / held** (`aria-pressed=true`): stays pressed, chosen colours. Used for the seeking key and selected tiles.
- **Disabled** (`.is-off`, `disabled`): 45% opacity, no shadow change on press, not focusable.
- **Focus** (keyboard, switch access): 2 px accent ring 3 px outside the face.
- **Badge** (`.badge-dot`): 8 px accent dot, top right, for unread chat.

Seeking key (B4): chosen + pressed, shows the time, "Finding an opponent · 0:07", "Cancel" at right and a 2 px line moving along the bottom edge (static under Reduce Motion). Tapping it again cancels.

## Wells (sunk)

| Use | Class | Fill |
|---|---|---|
| Page well | `.well` | `well` |
| Well on a sheet | `.well.on-sheet` | `wellOnSheet` |
| Tinted info | `.well--accent` | `wellAccent`, text `wellAccentInk` |
| Warning | `.well--warn` | `wellWarn`, text `warn` |
| Error | `.well--danger` | `wellDanger`, text `danger` |

Recipe: `inset 0 3px 7px wellShade, inset 0 0 0 1px wellEdge, 0 1px 0 wellLip`.

- **Card** `.card`: radius 16, padding 14–16. **Slot card** `.card--slot`: avatar 40 + two lines + one small key, min height 72.
- **Field** `.field`: height 44, radius 12, search icon 20, placeholder ink2, caret accent.
- **Tag** `.tag`: height 28, radius 14, labelSmall.
- **Notice** `.notice`: well + icon 20 + caption text; warn for offline/reconnecting, danger for errors.

## Segmented control and switch

- **Segmented** `.seg`: sunk track 36 high, radius 18; the chosen option is a raised knob (depth 2, inset 4). `.seg--fill` stretches options evenly. Colour picker `.seg--colour`: three 22 px discs (white, half, black).
- **Switch** `.switch`: 46 × 28 sunk track; knob is a raised 24 px disc. On: track `primaryFace`. Touch target is the whole row.

## Clock

`.clock`: sunk, height 42, min width 92, radius 12, clock 26/600 tabular, right-aligned in the player row. **Only the side to move is coloured**:

| State | When | Look |
|---|---|---|
| idle | not your turn | plain well, ink2 |
| running | side to move, > 60 s | `wellAccent`, `wellAccentInk` |
| low | side to move, ≤ 60 s (Rapid/Classical) | `wellWarn`, `warn` |
| critical | side to move, ≤ 20 s | `wellDanger`, `danger`, fades 100→80% once a second (off with Reduce Motion) |
| stale | reconnecting or game over | 55% opacity |
| days | correspondence | shows "3 days", "5 h" under a day |

Format: `m:ss` above 10 s, `s.d` (tenths) below 10 s, `h:mm:ss` over an hour.

## Board

- Inset 8 from the screen edges, radius 12, square.
- **Slab:** the board is a raised slab, 5 px side in `boardEdge` plus a soft shadow.
- **Tiles:** enamel squares with radius 4, separated by 1.6 px **grout** (white in light, `#B7C2D4` in dark). Each tile has a faint top highlight and bottom shade.
- **Pieces:** porcelain (default) or classic Cburnett. 100% of the square, soft contact shadow ellipse under each.
- **Selected piece:** square takes `sel` colour and sinks; piece lifts 6 px and scales 1.08 with a wider shadow (90 ms).
- **Legal moves:** 27% dot in `moveDot` on empty squares, ring on captures.
- **Last move:** both squares in `last` colour. **Check:** red radial glow under the king.
- **Coordinates:** rank numbers top-left of the a-file, file letters bottom-right of rank 1, coord 10/600 in `coordOnLight/Dark`.
- **Promotion:** board dims with `promoScrim`; four raised piece keys stack on the promotion file from the promotion edge.
- **Dim** (`.is-dim`): reconnecting; desaturate 40%.
- **Mini board** (`.board-mini`): 56 px, radius 6, no coords, for the Home slot.
- Move: tap-tap or drag. Drag shows the piece 1.3× under the finger, offset up 24 pt so the finger doesn't hide it.
- Board themes (Settings): Blue (default), Brown, Green, Grey; same tile and grout treatment.

## Lists and rows (flat)

- `.lrow`: height 64 (compact 52), page margin 20, avatar 44, title headline 17/600 (rating ink2 400 after it), subtitle caption, trailing key or chevron 18. Separators inset to the text (`--inset`).
- `.list-label`: overline 13/500 ink2, 24 above, 8 below.
- Friend chip in the Home strip `.friend`: round key 56, presence dot 12 (green online, blue playing), name 15/500, status 13 ink2, 70 wide, strip scrolls sideways. Away friends at 55%.

## Player row and move strip

- `.player`: height 60; avatar 40 with presence; name headline + rating; meta line 18 high (captured pieces 20 px overlapped by 6, then "+2" material); clock at right.
- `.bubble`: latest chat line from that player, tinted well, 6 s then fades.
- `.moves`: one line, 15/500, move numbers ink3, latest move in a sunk chip; left edge fades; swipe to step back through the game (board follows, a "Back to live" chip appears).

## Sheets, banners, top bar

- **Sheet** `.sheet`: from the bottom, radius 24 top corners, grab handle 36 × 5, padding 20, scrim `scrim`. In 280 ms, out 200 ms. Swipe down or tap the scrim to close (not for the resign sheet's danger key).
- **Banner** `.banner`: card from the top under the status bar, avatar 44 + two lines + up to two small keys. In 240 ms, auto-hides after 6 s into the Home slot. Never covers the board's squares during your own move for more than its slide-in; during a game it offers Decline only.
- **Top bar** `.topbar`: 44 high, back at left (chevron on iOS, arrow on Android), centred title 17/600 + subtitle caption.
- **Page head**: large title 34/700 under the top bar on pushed pages.

## Home mode switcher

`.modes`: the mode title in `mode` 40/700, the next mode peeking at the right in ink3, page dots under it. Swipe anywhere in the lower half to change mode; the three keys cross-fade (300 ms). Order: Rapid, (Practice, phase 3), Classical, Correspondence, Computer. The app remembers the last mode.

## Icons

`assets/icons/*.svg`: 24 grid, 1.6 stroke, round caps and joins, `currentColor`. Use at 20–24. SF Symbols / Material Symbols may replace them if you'd rather match the platform, but keep one family across the app.

## Motion summary

press 70 ms, release 140, piece move 160, piece lift 90, sheet 280/200, banner 240, mode swipe 300. Under Reduce Motion every slide or scale becomes a 120 ms fade; keys still change colour on press; no pulses or moving lines.
