# Accessibility

Target: WCAG 2.2 AA on both platforms, plus each platform's own guidance.

## Contrast (measured from tokens)

| Pair | Light | Dark | Use |
|---|---|---|---|
| ink on bg | 16.2 | 17.3 | all primary text |
| ink2 on bg | 5.3 | 7.8 | secondary text, captions |
| ink2 on well | 4.7 | 8.0 | captions inside cards |
| accent on bg | 7.0 | 8.3 | links, "See all" |
| white on primary key | 5.8 | 5.0 | primary key labels |
| white on danger key | 4.6 | 5.2 | Resign key |
| wellAccentInk on wellAccent | 6.4 | 7.5 | running clock, tinted cards |
| warn on wellWarn | 5.0 | 8.5 | low clock, offline notice |
| danger on wellDanger | 4.9 | 6.5 | critical clock, errors |
| positive on bg | 4.6 | 10.1 | "Online", "+6" |
| ink3 on bg | 2.2 | 3.2 | **decorative only**: the "+" in 10+5, move numbers, peeking mode title. Never use ink3 for information that isn't also shown another way. |

Coordinates use the opposite square colour (`coordOnLight/Dark`), about 2.3:1. That is below the text guideline, as on most chess boards; they are a secondary aid, can be turned off, and screen readers name every square. If you want them to pass 3:1, darken `coordOnLight` in light mode and lighten `coordOnDark` in dark mode. Last-move and selected colours differ from the base squares in lightness, not only hue, so they work for colour-blind players.

State is never shown by colour alone: the running clock is also the only coloured one and is announced; online/playing presence also appears as text ("Online", "Playing"); legal moves are dots/rings (shape), not tints.

## Touch targets

- Minimum 44 × 44 pt (iOS) / 48 × 48 dp (Android). Small keys are 36 high but their hit area extends to 44/48.
- Board squares are 47 pt on a 393 pt phone (inset 8) and stay ≥ 40 on a 375 pt phone. Tap-tap moving is always available as well as drag.
- Icon buttons (back, gear, puzzle) are 44 pt boxes around a 24 icon.
- Leave 8 pt between adjacent keys; the action bar uses 12.

## Dynamic Type / font scale

- Support iOS Dynamic Type up to AX1 and Android font scale up to 1.3 without truncating names, buttons or clocks.
- Home time keys (44 pt display) and clocks don't need to grow; everything else scales.
- At large sizes, slot card and banner switch their trailing key below the text; list rows grow in height.

## Reduce Motion / Remove animations

When iOS Reduce Motion or Android "Remove animations" is on:
- Slides and scales (sheets, banners, mode swipe, piece lift) become a 120 ms fade.
- No critical-clock pulse, no moving line on the seeking key.
- Piece moves jump; the last-move highlight still shows the move.
- Keys still change colour when pressed so presses stay visible.

## Screen readers (VoiceOver, TalkBack)

- **Board:** each square is an element: "e4, white pawn", "d5, empty, legal move", "f7, black king, in check". Selected piece: "f3, white knight, selected, 6 moves". Rotor/actions: "Move to…" lists legal targets. After every move announce it in words: "mary played knight to f6". Your move is announced as "Your move".
- **Clocks:** "Your clock, 12 minutes 8 seconds, running". Announce at 60 s, 20 s and 10 s left, not every second.
- **Hero keys:** "Play Rapid, 10 minutes plus 5 seconds". Seeking: "Finding an opponent, 7 seconds. Double tap to cancel."
- **Friend chips:** "mary, online. Double tap to play."
- **Slot card:** read as one element with its key as a custom action.
- **Segmented controls:** buttons with selected state; colour picker labels "Play white", "Random colour", "Play black".
- **Banners:** posted as an announcement; they don't steal focus. Challenges also land in the Home slot so nothing is lost if the banner hides.
- **Move strip:** "Moves. Last move: queen to d7". Swiping back announces each move.

## Other

- Sounds: move, capture, check, low time (10 s ticks), game end. Each can be off. Never sound-only: every sound has a visible change.
- Haptics: light tap on key press, success at game start, warning at 10 s left. Respect system haptics setting.
- Dark mode follows the system unless set in Settings.
- Landscape: not supported on phones in v1 (portrait lock). Tablets: centre the phone layout at 440 pt wide, board up to 560.
