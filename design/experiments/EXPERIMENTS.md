# Lichess Rapid: design experiments

Twelve experiments for the Rapid-first client, built on the same Tactile plus tokens, blue board and Cburnett pieces as the implementation handoff (`design/handoff/`). Nothing here is in the handoff's core scope. Each one is a working HTML prototype you can open, play and judge before anyone writes Swift or Kotlin for it.

Open `prototypes/index.html` in a browser. Every prototype has scenes down the left, a Replay button and a light/dark switch. Scenes marked "play" are interactive: you can move pieces against a simple stand-in opponent.

What was dropped from earlier rounds, on purpose: skins and per-piece XP, the wild metaphor screens, true 3D boards, and anything that looked retro. What stayed is the board as a tactile 2D object with shaded pieces, and the clock frame.

## Which to try first

**E02 Move feel.** It changes every move of every game, it needs no new screen, and it is the cheapest to build: a lift height, a drop curve, a capture beat and a short haptic table. If it feels right in your hand, the whole app feels better. E01 Clock frame is the close second, because you already liked it.

## How each one plugs in

Every experiment uses only what the handoff already defines: `tokens.css` (raised keys, sunk wells, the slab board), the game layout, and the Home layout. Where an experiment needs something new, its brief says what, and it is always one of three kinds:

- a **token or CSS attribute** (E11 board finishes, E04 lift height),
- a **component** that sits in an existing slot (E01 rails, E05 queue bar, E10 slot cards), or
- a **screen** reached from an existing key (E07 Practice, E08 Daily puzzle, E09 Progress).

---

## E01 Clock frame

**Problem.** In Rapid you glance at the clock dozens of times a game. Two small numbers above and below the board make you read, not glance.

**What it does.** Two sunk rails run along the top and bottom edge of the board. The lit fill is the time left. Only the clock that is running is coloured, blue while there is time and red when it is low, which matches the rule you set in December. The increment lands as a small "+5" chip that rises out of your rail.

**What to test.** Can you tell whose move it is and roughly how much time is left without reading a number? Does the red state make you rush, or just warn you? Is the once-a-second beat under a minute helpful or stressful?

**Open questions.** Where the low threshold sits (a fixed minute, as here, or 10% of the base time). Under 10 seconds the number shows tenths. Whether the rail should show the increment as ticks.

**Plugs in as.** A component around the existing game board. The rows and numbers stay where the handoff puts them; the rails replace the plain clock wells.

## E02 Move feel

**Problem.** Moving a piece is the thing you do most, and in most apps it feels like dragging an icon.

**What it does.** Pieces behave like the raised keys around them. Picked up, a piece grows 15%, rises off the tile and its shadow spreads; the square under your finger gets a pressed-in ring, but only when the move is legal. It lands with a short settle. A captured piece does not vanish: it darkens and sinks into its tile while the capturing piece arrives. Check is the only red on the board, a glow under the king that pulses once, with a double-tap haptic when it is your king. A drop on an illegal square slides back. The prototype has a ¼ speed switch so you can see each step, and a log of the haptic you would feel at each moment.

**What to test.** Play ten moves at full speed. Does it feel faster or slower than an instant move? Are the haptics too many? Is the capture beat satisfying or a delay?

**Open questions.** Whether the drop settle should be skipped when the clock is under 30 seconds. Android haptic support differs a lot between phones; the table gives a fallback for each.

**Plugs in as.** Board motion values and a haptic table (the "spec" scene). No layout change.

## E03 Start and end of a game

**Problem.** The moments around a game, waiting for an opponent, the first move, the result, decide whether you play another one.

**What it does.** You tap a time on Home, the key turns into the search state the handoff already defines, and when someone is found the key fills blue with their name and colour. The board rises from the slab, the pieces drop in rank by rank and the clocks fill. A gentle pill counts down the time to make the first move. At the end, a sheet shows the result, counts your rating up, and puts Rematch and New opponent where your thumb already is, with waiting and incoming-rematch states.

**What to test.** Does the board arriving feel quick (it is under a second) or showy? Does the result sheet make you want another game without pushing you?

**Open questions.** The handoff shows the result inline under the board; this tries a sheet. Pick one. Whether to skip the arrival animation for the second game in a row.

**Plugs in as.** Uses the handoff Home and game screens unchanged; adds the arrival motion and an optional result sheet.

## E04 Thumb reach

**Problem.** On a big phone, the top of the board and the top of the screen are hard to reach with one hand, and your finger hides the piece you are moving.

**What it does.** When you drag, the piece rides 44 points above your finger, so you can see it and the square under it. A pill at the top says the move in words ("Nf3 Knight to f3") while you drag. A "low" layout moves the whole board down into the easy thumb zone and puts Draw, Resign and Chat behind one More key beside your clock. A heat map scene shows which parts of the screen are easy, a stretch, or need a change of grip.

**What to test.** One-handed play on your biggest phone. Is the lifted piece better, or does it feel detached from your finger? Does the low layout feel cramped at the top?

**Open questions.** Whether the low layout is a setting or the default on tall phones. Lift height may need to scale with screen size.

**Plugs in as.** The lift is one value on the board's input (`liftY`). The low layout is a variant of the game screen with the bar removed.

## E05 Premoves and correspondence send

**Problem.** In Rapid, premoves save time but are easy to lose track of. In correspondence, a mistaken tap sends a move you cannot take back.

**What it does.** Premoves show as numbered arrows with grey squares, and a bar above the board says "3 premoves waiting" with Clear. If the opponent's move makes a premove illegal, the queue clears with a haptic and a toast that says why in plain words. For correspondence, a move is staged first, with the old square ghosted, and only leaves when you press "Send Nbd2". Undo is beside it.

**What to test.** Queue three premoves in a fast game. Can you see what will happen? Is the drop toast clear? Does staging a correspondence move feel safe, or slow?

**Open questions.** Maximum queue length (three here). Whether staging should also be an option for Rapid.

**Plugs in as.** A queue bar component above the board and a staged state for the correspondence game screen. Premove squares use the existing `--sq-pre-*` tokens.

## E06 Look back

**Problem.** Looking at an earlier move during a live game is risky: you can forget you are not on the live position.

**What it does.** Tap any move in the strip and the board shows that position with its colours drained, so it never looks live. A pill says "Move 9 · 5 moves ago" with step keys and "Back to live". If the opponent moves while you look, the pill says so and Back to live gets a dot.

**What to test.** Look back during a game, then try to make a move. Is it obvious you are in the past? Is getting back one tap?

**Open questions.** Whether to allow looking back in fast games at all, or only when you have more than a minute.

**Plugs in as.** A `past` state on the board (desaturated tiles and slab) and a pill that sits in the strip's place.

## E07 Practice against Maia

**Problem.** A plain engine plays like a machine. Maia is trained on human games and plays like a person at a chosen rating, which makes it good practice for Rapid.

**What it does.** A Practice screen picks a strength (1100 to 1900), your colour and an optional clock. The model downloads on first use in three sizes, with the licence note, because Maia's code is AGPL and should not ship inside the app. In the game, the bar has Take back, Hint, Restart and More. Hint shows Maia's top three ideas as numbered arrows. After the game, a "what people play here" view shows how often players at your level chose each move.

**What to test.** Would you use this over playing a real person when you have ten minutes? Is the download step acceptable?

**Open questions.** Which model to use (maia3 ONNX is the one I suggested in December; not yet confirmed). Whether "what people play" needs the Lichess opening explorer, which is a separate API. The percentages in the prototype are sample numbers.

**Plugs in as.** A new screen behind a Practice key on Home, and the existing game layout with a different bar. Hints, Maia's ideas and the "what people play here" view exist only in Practice and after a game, never in a live Lichess game, as the repo's fair-play rules require.

## E08 Daily puzzle and streak

**Problem.** You asked for gamification that is intentional and careful. A daily puzzle gives a reason to open the app without nagging.

**What it does.** A small tag in the corner of Home shows your streak and a blue dot until today's puzzle is solved. The puzzle screen is one position with one line of instruction. A wrong move shakes and says "Not this one. Try again." Solving shows the time, the theme and the week. A streak sheet explains the rules, including one rest day a week so a single missed day does not break it, and has toggles to hide the streak from Home and to turn the reminder on.

**What to test.** Does the tag pull you in without feeling like an obligation? Is the rest day enough forgiveness?

**Open questions.** The Lichess daily puzzle API gives the puzzle; the streak would be kept on the device, since there is no server. That means it does not follow you between phones.

**Plugs in as.** A tag in the Home header, just left of the gear, and one new screen.

## E09 Progress maps

**Problem.** Rating alone does not tell you what to work on.

**What it does.** A Progress screen with three cards: your Rapid rating over 30 days, a tactics web that shows which puzzle themes you get right and wrong, and an opening map of the lines you play with your score in each. Tapping a weak line shows the position where your games go wrong and what you usually play there, with "Practise it" against Maia.

**What to test.** Does any card tell you something you did not know? Is the radar readable, or would a ranked list be clearer?

**Open questions.** All numbers are sample data. The real ones come from `/api/puzzle/dashboard/30` and your games export with opening names (`/api/games/user/{you}?opening=true`), computed on the device.

**Plugs in as.** A new screen behind your profile row on Home.

## E10 Home slot, pushed further

**Problem.** The handoff gives Home one slot card for the most important thing. A few situations need more than a static card.

**What it does.** Four ideas. If you leave a live game, the slot becomes a blue key with the position and your running clock, and it outranks everything. A friend's challenge has a ring that drains as it expires. When several things wait, the cards stack with dots and you swipe through them. A correspondence move shows the board as a thumbnail.

**What to test.** Does the blue "back to your game" key feel urgent enough without alarming you? Is swiping a stack discoverable?

**Open questions.** Order of the stack (friend waiting, your move, last game here).

**Plugs in as.** Variants of the handoff's slot card. Same position and size on Home.

## E11 Board finish

**Problem.** The board is what you look at most, and the enamel finish is one choice among several that keep the same colours.

**What it does.** Five finishes on the same blue: enamel (today's), matte clay with a fine grain, linen with stitched seams, brushed metal with a sheen, and flat with no depth at all. A Settings › Board picker shows a live preview, and each finish is shown in a real game.

**What to test.** Play a game on each. Which one is easiest on your eyes after twenty minutes, in daylight and at night?

**Open questions.** Whether to offer more than one at all, or just pick. Flat uses the unshaded Cburnett pieces; the others use the shaded set.

**Plugs in as.** One attribute on the board (`data-finish`) and a few CSS rules per finish. No new colours.

## E12 App icon

**Problem.** The earlier icons used the Lichess logo, which the app is not allowed to use.

**What it does.** Your idea, the knight riding a wave, drawn with the Cburnett knight from the board so the icon and the pieces are one family. One drawing gives blue (default), light, dark and the single-colour tinted version that iOS and Android ask for. It is shown at every size down to 20 points, in a notification, and on an iPhone and an Android Home Screen with invented apps around it.

**What to test.** Can you find it on your own Home Screen in under a second? Does it still read at 29 points?

**Open questions.** The app's name. "Rapid" is a placeholder; whether "Lichess" can be in the name is a question for Lichess.

**Plugs in as.** An SVG source (`e12-app-icon.html`, function `icon()`), exported to the platform icon sizes.
