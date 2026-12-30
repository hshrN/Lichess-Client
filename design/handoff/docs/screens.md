# Screens
Generated from `handoff-src/screens.py`. Each screen's HTML is in `screens/`, its renders in `renders/`.
Tiers: **Core** ships in v1. **Optional, phase 2** and **phase 3** can be cut without changing any core screen. **Debug** never ships in store builds.
## Navigation

```
A1 Welcome -> A2 Signing in -> A3 Home first run | B1 Home  (A4 on failure)
B1 Home: swipe B1 Rapid <-> B5 Classical <-> B6 Correspondence <-> B7 Computer   (G6 Practice after Rapid, phase 3)
B1 time key -> B4 Seeking -> D1 Game (gameStart) ; cancel -> B1
B1 slot: B2 friend waiting -> D1 ; B3 your move -> D15 ; last game Rematch -> C6
B1 Friends strip / See all -> C1 Friends -> C4 Friend -> C5 Challenge -> C6 Waiting -> D1 | C8 Declined
C1 Invite -> C7 Invite link -> C9 Link opened -> D1
D1/D2 game -> D6 More, D7 Resign, D8 Chat, D4 Promotion, D5 Draw ; end -> D11/D12 -> B1 or rematch
C1/C4 Watch -> E1 -> E2
B1 gear -> F1 Settings -> F2 Pieces and board, F3 About (sign out -> A1)
Phase 2: B1 streak tag -> G3 Progress ; puzzle icon -> G1 -> G2.  Phase 3: G3 -> G4 Tactics, G5 Openings ; G6 -> G7 -> G8
```

## Start

### A1-welcome · Welcome

*Core* · [HTML](../screens/A1-welcome.html) · [light](../renders/A1-welcome-light.png) · [dark](../renders/A1-welcome-dark.png)

First launch. Sign in opens lichess.org in ASWebAuthenticationSession (iOS) or a Custom Tab (Android). Create account opens lichess.org/signup in the same browser, then returns to sign in.

Lichess API:
- `OAuth 2 PKCE: GET https://lichess.org/oauth (authorize, in the system browser)`
- `POST /api/token`

Goes to: A2-signing-in, A3-first-home or B1-home

### A2-signing-in · Signing in

*Core* · [HTML](../screens/A2-signing-in.html) · [light](../renders/A2-signing-in-light.png) · [dark](../renders/A2-signing-in-dark.png)

Loading state while the browser is open or the token is exchanged. Primary key is held down with a spinner.

Lichess API:
- `POST /api/token`
- `GET /api/account`

Goes to: A3-first-home, B1-home, A4-signin-error

### A4-signin-error · Sign-in didn't finish

*Core* · [HTML](../screens/A4-signin-error.html) · [light](../renders/A4-signin-error-light.png) · [dark](../renders/A4-signin-error-dark.png)

Error state: user cancelled the browser, denied scopes, or the token call failed. Show once; retry starts over.

Goes to: A2-signing-in

### A3-first-home · Home, first run

*Core* · [HTML](../screens/A3-first-home.html) · [light](../renders/A3-first-home-light.png) · [dark](../renders/A3-first-home-dark.png)

Empty state for Home: no friends, no last game. The slot explains the time keys.

Lichess API:
- `GET /api/rel/following (empty)`
- `GET /api/account`

Goes to: C7-invite, C3-friends-search, B4-home-seeking

## Home

### B1-home · Home

*Core* · [HTML](../screens/B1-home.html) · [light](../renders/B1-home-light.png) · [dark](../renders/B1-home-dark.png)

The default screen. One slot card under Friends, by priority: friend waiting > your correspondence move > last game with Rematch. Swipe the mode title (or anywhere below Friends) to change Rapid / Classical / Correspondence / Computer.

Lichess API:
- `GET /api/account`
- `GET /api/rel/following`
- `GET /api/users/status?ids=…&withGameIds=true (poll 30s while Home is visible)`
- `GET /api/games/user/{me}?max=1 (last game for the slot)`
- `GET /api/stream/event`

Goes to: B4-home-seeking, C1-friends, C4-friend, F1-settings, D11-game-over-won (tap last game), swipe: B5, B6, B7

### B2-home-friend-waiting · Home, friend waiting

*Core* · [HTML](../screens/B2-home-friend-waiting.html) · [light](../renders/B2-home-friend-waiting-light.png) · [dark](../renders/B2-home-friend-waiting-dark.png)

Slot when an incoming challenge exists. Tinted well. Play accepts; × declines with reason 'later'.

Lichess API:
- `GET /api/stream/event (type challenge)`
- `POST /api/challenge/{id}/accept`
- `POST /api/challenge/{id}/decline`

Goes to: D1-game-your-move, B1-home

### B3-home-your-turn · Home, your correspondence move

*Core* · [HTML](../screens/B3-home-your-turn.html) · [light](../renders/B3-home-your-turn-light.png) · [dark](../renders/B3-home-your-turn-dark.png)

Slot when a correspondence game waits on you (isMyTurn). Mini board shows the position.

Lichess API:
- `GET /api/account/playing`

Goes to: D15-game-corr

### B4-home-seeking · Finding an opponent

*Core* · [HTML](../screens/B4-home-seeking.html) · [light](../renders/B4-home-seeking-light.png) · [dark](../renders/B4-home-seeking-dark.png)

Tapped key stays held down with elapsed time and a moving line. Cancel closes the seek stream. Other keys and controls are off. Game starts on gameStart.

Lichess API:
- `GET /api/stream/event (open first)`
- `POST /api/board/seek (rated, time, increment; keep the stream open)`

Goes to: D1-game-your-move, B1-home (cancel)

### B5-home-classical · Home, Classical

*Core* · [HTML](../screens/B5-home-classical.html) · [light](../renders/B5-home-classical-light.png) · [dark](../renders/B5-home-classical-dark.png)

Same layout, Classical times. The previous mode title peeks at the left edge.

Lichess API:
- `POST /api/board/seek (time 30/45, increment 0/20/45)`

Goes to: B4-home-seeking

### B6-home-correspondence · Home, Correspondence

*Core* · [HTML](../screens/B6-home-correspondence.html) · [light](../renders/B6-home-correspondence-light.png) · [dark](../renders/B6-home-correspondence-dark.png)

Correspondence seeks don't stream: after tapping, show a toast 'Seek posted, we'll show the game on Home when someone joins' and return to idle.

Lichess API:
- `POST /api/board/seek (days 1/3/7; returns at once with seek id)`

Goes to: B1-home

### B7-home-computer · Home, Computer

*Core* · [HTML](../screens/B7-home-computer.html) · [light](../renders/B7-home-computer-light.png) · [dark](../renders/B7-home-computer-dark.png)

Level tiles act like a segmented control (one held down). Stockfish games are always casual.

Lichess API:
- `POST /api/challenge/ai (level 1-8, optional clock.limit/clock.increment, color)`

Goes to: D16-game-computer

### B8-home-offline · Home, offline

*Core* · [HTML](../screens/B8-home-offline.html) · [light](../renders/B8-home-offline-light.png) · [dark](../renders/B8-home-offline-dark.png)

Error state for no network. Cached friends and last game stay visible but dim; play keys are off.

Goes to: B1-home

### E3-banner-challenge · Challenge while in the app

*Core* · [HTML](../screens/E3-banner-challenge.html) · [light](../renders/E3-banner-challenge-light.png) · [dark](../renders/E3-banner-challenge-dark.png)

In-app banner from the top for an incoming challenge on any screen except a running game (see D14). Auto-hides after 6s into the Home slot.

Lichess API:
- `GET /api/stream/event (challenge)`

Goes to: D1-game-your-move

## Friends

### C1-friends · Friends

*Core* · [HTML](../screens/C1-friends.html) · [light](../renders/C1-friends-light.png) · [dark](../renders/C1-friends-dark.png)

'Friends' in the UI is the Lichess follow list. Online first, then offline by last seen. Score is your head-to-head.

Lichess API:
- `GET /api/rel/following`
- `GET /api/users/status?ids=…`
- `GET /api/crosstable/{me}/{friend}`

Goes to: C5-challenge, C4-friend, E1-watch, C7-invite

### C2-friends-empty · Friends, empty

*Core* · [HTML](../screens/C2-friends-empty.html) · [light](../renders/C2-friends-empty-light.png) · [dark](../renders/C2-friends-empty-dark.png)

Empty state.

Goes to: C7-invite, C3-friends-search

### C3-friends-search · Find a player

*Core* · [HTML](../screens/C3-friends-search.html) · [light](../renders/C3-friends-search-light.png) · [dark](../renders/C3-friends-search-dark.png)

Search as you type (debounce 250 ms, min 3 letters). Add follows the player.

Lichess API:
- `GET /api/player/autocomplete?term=…&object=true&friend=…`
- `POST /api/rel/follow/{username}`

Goes to: C4-friend

### C4-friend · A friend's page

*Core* · [HTML](../screens/C4-friend.html) · [light](../renders/C4-friend-light.png) · [dark](../renders/C4-friend-dark.png)

Watch is enabled only while the friend is playing.

Lichess API:
- `GET /api/user/{username}`
- `GET /api/crosstable/{me}/{username}`
- `GET /api/games/user/{me}?vs={username}&max=3`
- `POST /api/rel/unfollow/{username}`

Goes to: C5-challenge, E1-watch

### C5-challenge · Challenge a friend

*Core* · [HTML](../screens/C5-challenge.html) · [light](../renders/C5-challenge-light.png) · [dark](../renders/C5-challenge-dark.png)

Bottom sheet. Rapid times by default; the caption link opens Classical, Correspondence and Blitz (Blitz is allowed for direct challenges).

Lichess API:
- `POST /api/challenge/{username} (clock.limit, clock.increment, rated, color, keepAliveStream=true)`

Goes to: C6-challenge-sent

### C6-challenge-sent · Waiting for a friend

*Core* · [HTML](../screens/C6-challenge-sent.html) · [light](../renders/C6-challenge-sent-light.png) · [dark](../renders/C6-challenge-sent-dark.png)

Loading state. Game starts on gameStart; challengeDeclined goes to C8.

Lichess API:
- `(same keepAliveStream request stays open)`
- `POST /api/challenge/{id}/cancel`

Goes to: D1-game-your-move, C8-declined

### C7-invite · Invite link

*Core* · [HTML](../screens/C7-invite.html) · [light](../renders/C7-invite-light.png) · [dark](../renders/C7-invite-dark.png)

Open challenge link, shareable and scannable. Expires after 24h. The app watches the event stream for the game start.

Lichess API:
- `POST /api/challenge/open (clock, rated=false, name)`
- `POST /api/challenge/{id}/cancel`

Goes to: D1-game-your-move

### C8-declined · Friend declined

*Core* · [HTML](../screens/C8-declined.html) · [light](../renders/C8-declined-light.png) · [dark](../renders/C8-declined-dark.png)

Shows Lichess's decline reason in plain words and offers the nearest alternative.

Lichess API:
- `GET /api/stream/event (challengeDeclined, declineReason)`

Goes to: C5-challenge

### C9-link-opened · Your friend opens the link

*Core* · [HTML](../screens/C9-link-opened.html) · [light](../renders/C9-link-opened-light.png) · [dark](../renders/C9-link-opened-dark.png)

Banner while the game is being opened, then the game screen.

Lichess API:
- `GET /api/stream/event (gameStart)`

Goes to: D1-game-your-move

## Game

### D1-game-your-move · Your move

*Core* · [HTML](../screens/D1-game-your-move.html) · [light](../renders/D1-game-your-move-light.png) · [dark](../renders/D1-game-your-move-dark.png)

Tap a piece: it lifts, legal moves show as dots (rings on captures). Tap or drag to move. Only the side to move has a coloured clock. Opponent's latest chat line shows as a bubble under their name for 6 s.

Lichess API:
- `GET /api/board/game/stream/{id}`
- `POST /api/board/game/{id}/move/{uci}`
- `POST /api/board/game/{id}/chat`

Goes to: D6-game-more, D7-game-resign, D8-game-chat, D4-game-promotion

### D2-game-their-move · Their move

*Core* · [HTML](../screens/D2-game-their-move.html) · [light](../renders/D2-game-their-move-light.png) · [dark](../renders/D2-game-their-move-dark.png)

Premove is out of scope for v1.

Lichess API:
- `GET /api/board/game/stream/{id} (gameState)`

Goes to: D1-game-your-move

### D3-game-low-time · Low time (under 1 minute)

*Core* · [HTML](../screens/D3-game-low-time.html) · [light](../renders/D3-game-low-time-light.png) · [dark](../renders/D3-game-low-time-dark.png)

Clock well turns amber under 60 s (Rapid/Classical) and red under 20 s. One soft tick sound per second under 10 s if sounds are on.

Lichess API:
- `(game stream)`

### D3b-game-critical · Critical time, in check

*Core* · [HTML](../screens/D3b-game-critical.html) · [light](../renders/D3b-game-critical-light.png) · [dark](../renders/D3b-game-critical-dark.png)

Red clock under 20 s; king in check gets the red glow under it.

Lichess API:
- `(game stream)`

### D4-game-promotion · Promotion

*Core* · [HTML](../screens/D4-game-promotion.html) · [light](../renders/D4-game-promotion-light.png) · [dark](../renders/D4-game-promotion-dark.png)

Board dims; the four pieces stand as raised keys on the promotion file. Skipped when 'Always promote to queen' is on.

Lichess API:
- `POST /api/board/game/{id}/move/{uci}{q|r|b|n}`

Goes to: D1-game-your-move

### D5-game-draw-offer · Draw offered

*Core* · [HTML](../screens/D5-game-draw-offer.html) · [light](../renders/D5-game-draw-offer-light.png) · [dark](../renders/D5-game-draw-offer-dark.png)

Bar above the action keys. Making a move declines.

Lichess API:
- `gameState wdraw/bdraw`
- `POST /api/board/game/{id}/draw/yes|no`

### D6-game-more · More

*Core* · [HTML](../screens/D6-game-more.html) · [light](../renders/D6-game-more-light.png) · [dark](../renders/D6-game-more-dark.png)

Sheet. Abort is enabled only before each side's first move.

Lichess API:
- `POST /api/board/game/{id}/takeback/yes`
- `POST /api/board/game/{id}/abort`

### D7-game-resign · Resign

*Core* · [HTML](../screens/D7-game-resign.html) · [light](../renders/D7-game-resign-light.png) · [dark](../renders/D7-game-resign-dark.png)

Confirmation sheet; the one place the danger key appears.

Lichess API:
- `POST /api/board/game/{id}/resign`

Goes to: D12-game-over-lost

### D8-game-chat · Quick chat

*Core* · [HTML](../screens/D8-game-chat.html) · [light](../renders/D8-game-chat-light.png) · [dark](../renders/D8-game-chat-dark.png)

Friend games only, quick replies only (no free text in v1). Off switch hides incoming lines too.

Lichess API:
- `POST /api/board/game/{id}/chat (room=player)`
- `chatLine in game stream`

### D9-game-reconnecting · Reconnecting

*Core* · [HTML](../screens/D9-game-reconnecting.html) · [light](../renders/D9-game-reconnecting-light.png) · [dark](../renders/D9-game-reconnecting-dark.png)

Error/loading state: clocks stop counting locally (stale), board dims, moves are blocked until gameFull arrives again.

Lichess API:
- `re-open GET /api/board/game/stream/{id} with backoff 1s, 2s, 4s, max 8s`

### D10-game-opponent-left · Opponent left

*Core* · [HTML](../screens/D10-game-opponent-left.html) · [light](../renders/D10-game-opponent-left-light.png) · [dark](../renders/D10-game-opponent-left-dark.png)

Card appears when claimWinInSeconds reaches 0; before that the caption counts down.

Lichess API:
- `opponentGone {gone, claimWinInSeconds}`
- `POST /api/board/game/{id}/claim-victory`
- `POST /api/board/game/{id}/claim-draw`

### D11-game-over-won · Game over, won

*Core* · [HTML](../screens/D11-game-over-won.html) · [light](../renders/D11-game-over-won-light.png) · [dark](../renders/D11-game-over-won-dark.png)

Result replaces the action keys. Board stays for review (swipe the move strip).

Lichess API:
- `gameState status`
- `POST /api/challenge/{opponent} (rematch: same settings, colours swapped)`

Goes to: B1-home, C6-challenge-sent

### D12-game-over-lost · Game over, lost

*Core* · [HTML](../screens/D12-game-over-lost.html) · [light](../renders/D12-game-over-lost-light.png) · [dark](../renders/D12-game-over-lost-dark.png)

Random-opponent game: 'New 10+5' seeks again at once.

Lichess API:
- `GET /api/account (new rating)`
- `POST /api/board/seek`

Goes to: B4-home-seeking

### D13-game-rematch-in · Rematch asked

*Core* · [HTML](../screens/D13-game-rematch-in.html) · [light](../renders/D13-game-rematch-in-light.png) · [dark](../renders/D13-game-rematch-in-dark.png)

Incoming rematch shows as a banner above the result.

Lichess API:
- `GET /api/stream/event (challenge with rematchOf)`
- `POST /api/challenge/{id}/accept`

Goes to: D1-game-your-move

### D14-game-challenge-in · Challenge during a game

*Core* · [HTML](../screens/D14-game-challenge-in.html) · [light](../renders/D14-game-challenge-in-light.png) · [dark](../renders/D14-game-challenge-in-dark.png)

Never interrupts the board: banner offers Decline only; the challenge waits in the Home slot until this game ends.

Lichess API:
- `GET /api/stream/event (challenge)`

### D15-game-corr · Correspondence game

*Core* · [HTML](../screens/D15-game-corr.html) · [light](../renders/D15-game-corr-light.png) · [dark](../renders/D15-game-corr-dark.png)

Clocks show days left. Moves wait for Send when 'Confirm correspondence moves' is on.

Lichess API:
- `GET /api/board/game/stream/{id}`
- `POST /api/board/game/{id}/move/{uci}`

### D16-game-computer · Game against Stockfish

*Core* · [HTML](../screens/D16-game-computer.html) · [light](../renders/D16-game-computer-light.png) · [dark](../renders/D16-game-computer-dark.png)

No chat, no draw. Takeback is the first action.

Lichess API:
- `GET /api/board/game/stream/{id}`
- `POST /api/board/game/{id}/takeback/yes`

## Watch

### E1-watch · Watching a friend

*Core* · [HTML](../screens/E1-watch.html) · [light](../renders/E1-watch-light.png) · [dark](../renders/E1-watch-dark.png)

Read-only board. Both clocks shown; the side to move is coloured.

Lichess API:
- `GET /api/stream/game/{id} (gameId from users/status withGameIds)`

Goes to: E2-watch-ended

### E2-watch-ended · Watched game ends

*Core* · [HTML](../screens/E2-watch-ended.html) · [light](../renders/E2-watch-ended-light.png) · [dark](../renders/E2-watch-ended-dark.png)



Lichess API:
- `(stream closes with final state)`

Goes to: C5-challenge

## Settings

### F1-settings · Settings

*Core* · [HTML](../screens/F1-settings.html) · [light](../renders/F1-settings-light.png) · [dark](../renders/F1-settings-dark.png)

All settings are local to the phone. 'Streak and daily puzzle' row exists only when the optional features ship.

Lichess API:
- `GET /api/account`

Goes to: F2-settings-board, F3-about, A1-welcome (sign out)

### F2-settings-board · Pieces and board

*Core* · [HTML](../screens/F2-settings-board.html) · [light](../renders/F2-settings-board-light.png) · [dark](../renders/F2-settings-board-dark.png)

Live preview board.

### F3-about · About and licences

*Core* · [HTML](../screens/F3-about.html) · [light](../renders/F3-about-light.png) · [dark](../renders/F3-about-dark.png)

Holds the required credit lines. Sign out revokes the token.

Lichess API:
- `DELETE /api/token (sign out)`

Goes to: A1-welcome

### F4-dev-tools · Developer tools

*Debug builds only* · [HTML](../screens/F4-dev-tools.html) · [light](../renders/F4-dev-tools-light.png) · [dark](../renders/F4-dev-tools-dark.png)

Debug builds only.

Lichess API:
- `GET /api/token/test`

## Optional

### G0-home-extras · Home with streak and puzzle

*Optional, phase 2* · [HTML](../screens/G0-home-extras.html) · [light](../renders/G0-home-extras-light.png) · [dark](../renders/G0-home-extras-dark.png)

Streak tag (local count) and puzzle icon with a dot until today's puzzle is solved. Also shows Practice next to Rapid in the mode swipe (p3).

Lichess API:
- `GET /api/puzzle/daily`
- `GET /api/games/user/{me}?since=… (streak)`

Goes to: G1-puzzle, G3-progress

### G1-puzzle · Daily puzzle

*Optional, phase 2* · [HTML](../screens/G1-puzzle.html) · [light](../renders/G1-puzzle-light.png) · [dark](../renders/G1-puzzle-dark.png)

Lichess's public daily puzzle. Solved state is stored locally (Lichess has no endpoint to record a daily-puzzle solve for a Board API app).

Lichess API:
- `GET /api/puzzle/daily`

Goes to: G2-puzzle-solved

### G2-puzzle-solved · Puzzle solved

*Optional, phase 2* · [HTML](../screens/G2-puzzle-solved.html) · [light](../renders/G2-puzzle-solved-light.png) · [dark](../renders/G2-puzzle-solved-dark.png)

See on Lichess opens lichess.org/training/{id}.

Goes to: B1-home

### G3-progress · Progress

*Optional, phase 2* · [HTML](../screens/G3-progress.html) · [light](../renders/G3-progress-light.png) · [dark](../renders/G3-progress-dark.png)

Opened from the streak tag. Streak = days with a finished game or the daily puzzle, counted on the phone.

Lichess API:
- `GET /api/user/{me}/rating-history`
- `GET /api/games/user/{me}?perfType=rapid&max=100`

Goes to: G4-tactics, G5-openings

### G4-tactics · Tactics

*Optional, phase 3* · [HTML](../screens/G4-tactics.html) · [light](../renders/G4-tactics-light.png) · [dark](../renders/G4-tactics-dark.png)

Web of puzzle themes from the Lichess dashboard.

Lichess API:
- `GET /api/puzzle/dashboard/30 (scope puzzle:read)`

### G5-openings · Openings

*Optional, phase 3* · [HTML](../screens/G5-openings.html) · [light](../renders/G5-openings-light.png) · [dark](../renders/G5-openings-dark.png)

Grouped on the phone by opening family.

Lichess API:
- `GET /api/games/user/{me}?perfType=rapid&max=100&opening=true`

### G6-practice · Home, Practice

*Optional, phase 3* · [HTML](../screens/G6-practice.html) · [light](../renders/G6-practice-light.png) · [dark](../renders/G6-practice-dark.png)

Practice sits one swipe from Rapid. Maia runs on device; no Lichess call.

Goes to: G7-practice-download, G8-practice-game

### G7-practice-download · Download Maia

*Optional, phase 3* · [HTML](../screens/G7-practice-download.html) · [light](../renders/G7-practice-download-light.png) · [dark](../renders/G7-practice-download-dark.png)

First use only. Maia is AGPL-3.0, so it's downloaded, never bundled. Show progress in the primary key.

Lichess API:
- `Hugging Face: bqrio/maia3-onnx (23M fp16 model, about 46 MB)`

Goes to: G8-practice-game

### G8-practice-game · Practice game

*Optional, phase 3* · [HTML](../screens/G8-practice-game.html) · [light](../renders/G8-practice-game-light.png) · [dark](../renders/G8-practice-game-dark.png)

Local game, no clock. Hint shows Maia's own top move.
