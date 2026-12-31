// Specification of the send gate, move acknowledgement, rate-limit wait and clock estimate
// of Lichess Board. It is a MODEL of the Swift code, not a proof about it: the refinement
// mapping is in docs/BoardAPIFormalVerification.md. No `assume`, axioms or bodyless lemmas.

module BoardClient {
  datatype Option<T> = None | Some(value: T)

  datatype Kind = Move | Resign | Abort | OfferDraw | Takeback | AcceptDraw | DeclineDraw
                | AcceptTakeback | DeclineTakeback | ClaimWin | ClaimDraw | Berserk | Chat

  // What a command remembers from the moment the player asked for it.
  datatype Write = Write(
    kind: Kind, session: nat, generation: nat, game: nat, position: seq<nat>,
    mv: nat, moveId: nat, revision: nat)

  // The live facts a transmission is judged against.
  datatype View = View(
    session: nat, generation: nat, inGame: bool, game: nat, over: bool,
    shown: seq<nat>, server: seq<nat>, revision: nat, pending: Option<nat>,
    drawOffered: bool, takebackOffered: bool, canClaimWin: bool, canClaimDraw: bool,
    now: nat, coolUntil: nat, finished: set<nat>, awaiting: bool)

  datatype Sent = Sent(write: Write, at: View)

  datatype State = State(
    v: View, nextId: nat, queue: seq<Write>, inflight: Option<Write>, sent: seq<Sent>)

  datatype Event =
    | Submit(kind: Kind, mv: nat)
    | Transmit
    | Reply(ok: bool)
    | Reply429
    | ReplyLost
    | StreamLimited
    | Tick(seconds: nat)
    | ServerState(position: seq<nat>, over: bool, draw: bool, takeback: bool)
    | Claims(win: bool, draw: bool)
    | StreamDrop
    | Leave
    | Enter(game: nat)        // the player's own switch, or the first game
    | Announce(game: nat)     // gameStart from the event stream
    | SignOut

  // ---------------------------------------------------------------- Requirements
  // Stated on their own, so that weakening `Allowed` breaks the proof.

  ghost predicate SafeToSend(w: Write, v: View) {
    && w.session == v.session                                   // never for a signed-out account
    && w.generation == v.generation                             // never across leave, reopen or drop
    && v.inGame && w.game == v.game
    && (w.kind != Chat ==> !v.over)                             // no commands on a finished game
    && (w.kind !in {Chat, Resign} ==> w.position == v.shown)    // position unchanged
    && (w.kind == Move ==> v.pending == Some(w.moveId))         // only the one pending move
    && (w.kind in {AcceptDraw, DeclineDraw} ==> v.drawOffered)  // a late accept is not an offer
    && (w.kind in {AcceptTakeback, DeclineTakeback} ==> v.takebackOffered)
    && (w.kind == ClaimWin ==> v.canClaimWin)
    && (w.kind == ClaimDraw ==> v.canClaimDraw)
    && v.now >= v.coolUntil                                     // never inside a 429 wait
  }

  // ---------------------------------------------------------------- Implementation-shaped model
  // Mirrors stillInThisGame / stillInThisPosition and the per-command `stillWanted` closures.

  predicate InThisGame(w: Write, v: View) {
    w.session == v.session && w.generation == v.generation && v.inGame && w.game == v.game
  }

  predicate InThisPosition(w: Write, v: View) {
    InThisGame(w, v) && !v.over && w.position == v.shown
  }

  predicate Allowed(w: Write, v: View) {
    match w.kind
    case Chat => InThisGame(w, v)
    case Resign => InThisGame(w, v) && !v.over
    case Move => v.pending == Some(w.moveId) && InThisPosition(w, v)
    case Abort => InThisPosition(w, v)
    case OfferDraw => InThisPosition(w, v)
    case Takeback => InThisPosition(w, v)
    case Berserk => InThisPosition(w, v)
    case AcceptDraw => InThisPosition(w, v) && v.drawOffered
    case DeclineDraw => InThisPosition(w, v) && v.drawOffered
    case AcceptTakeback => InThisPosition(w, v) && v.takebackOffered
    case DeclineTakeback => InThisPosition(w, v) && v.takebackOffered
    case ClaimWin => InThisPosition(w, v) && v.canClaimWin
    case ClaimDraw => InThisPosition(w, v) && v.canClaimDraw
  }

  function Max(a: nat, b: nat): nat { if a >= b then a else b }

  function Init(): State {
    State(View(0, 0, false, 0, false, [], [], 0, None, false, false, false, false, 0, 0, {}, false), 0, [], None, [])
  }

  function Open(v: View, game: nat): View {
    if game in v.finished then v
    else
      v.(generation := v.generation + 1, inGame := true, game := game, over := false,
         shown := [], server := [], pending := None, awaiting := false,
         drawOffered := false, takebackOffered := false, canClaimWin := false, canClaimDraw := false)
  }

  function Step(s: State, e: Event): State {
    var v := s.v;
    match e
    case Submit(kind, mv) =>
      if !v.inGame then s
      else if kind == Move then
        // playMove: started, my turn (nothing optimistic on the board) and nothing pending.
        if v.pending.Some? || v.over || v.awaiting || v.shown != v.server then s
        else
          var w := Write(kind, v.session, v.generation, v.game, v.shown, mv, s.nextId, v.revision);
          s.(v := v.(pending := Some(s.nextId)), nextId := s.nextId + 1, queue := s.queue + [w])
      else
        var w := Write(kind, v.session, v.generation, v.game, v.shown, mv, s.nextId, v.revision);
        s.(nextId := s.nextId + 1, queue := s.queue + [w])
    case Transmit =>
      // One finite request at a time, and nothing during a cooldown.
      if s.inflight.Some? || |s.queue| == 0 || v.now < v.coolUntil then s
      else
        var w := s.queue[0];
        if Allowed(w, v) then
          s.(queue := s.queue[1..], inflight := Some(w), sent := s.sent + [Sent(w, v)])
        else
          var cleared := if w.kind == Move && v.pending == Some(w.moveId) then v.(pending := None) else v;
          s.(v := cleared, queue := s.queue[1..])
    case Reply(ok) =>
      if s.inflight.None? then s
      else
        var w := s.inflight.value;
        if w.kind == Move && v.pending == Some(w.moveId) then
          // Optimistic apply only if no newer server position arrived.
          var shown := if ok && w.revision == v.revision then v.shown + [w.mv] else v.shown;
          s.(v := v.(pending := None, shown := shown), inflight := None)
        else s.(inflight := None)
    case Reply429 =>
      // Every command is a write: dropped, never resent. The next request waits.
      if s.inflight.None? then s
      else
        var w := s.inflight.value;
        var cooled := v.(coolUntil := Max(v.coolUntil, v.now + 60));
        var cleared := if w.kind == Move && v.pending == Some(w.moveId) then cooled.(pending := None) else cooled;
        s.(v := cleared, inflight := None)
    case ReplyLost =>
      // Outcome unknown: reopen the stream and wait for the server.
      if s.inflight.None? then s
      else
        var w := s.inflight.value;
        var cleared := if w.kind == Move && v.pending == Some(w.moveId) then v.(pending := None) else v;
        if InThisGame(w, v) && !v.over then
          s.(v := cleared.(awaiting := true, generation := v.generation + 1,
                           drawOffered := false, takebackOffered := false), inflight := None)
        else s.(v := cleared, inflight := None)
    case StreamLimited => s.(v := v.(coolUntil := Max(v.coolUntil, v.now + 60)))
    case Tick(seconds) => s.(v := v.(now := v.now + seconds))
    case ServerState(position, over, draw, takeback) =>
      // A state older than the finish cannot revive the game.
      if !v.inGame || (v.over && !over) then s
      else
        var revision := if position != v.shown then v.revision + 1 else v.revision;
        s.(v := v.(shown := position, server := position, revision := revision, over := over,
                   drawOffered := draw, takebackOffered := takeback, awaiting := false,
                   finished := if over then v.finished + {v.game} else v.finished))
    case Claims(win, draw) => s.(v := v.(canClaimWin := win, canClaimDraw := draw))
    case StreamDrop =>
      s.(v := v.(generation := v.generation + 1, drawOffered := false, takebackOffered := false))
    case Leave =>
      s.(v := v.(generation := v.generation + 1, inGame := false, pending := None,
                 drawOffered := false, takebackOffered := false, canClaimWin := false, canClaimDraw := false))
    case Enter(game) => s.(v := Open(v, game))
    case Announce(game) =>
      // Another live game is only offered to the player.
      if v.inGame && !v.over && game != v.game then s else s.(v := Open(v, game))
    case SignOut =>
      // cancelAll: queued work is dropped. What was already handed to the network stays sent.
      s.(v := v.(session := v.session + 1, generation := v.generation + 1, inGame := false, pending := None,
                 drawOffered := false, takebackOffered := false, finished := {}, awaiting := false),
         queue := [], inflight := None)
  }

  // ---------------------------------------------------------------- Invariant

  ghost predicate Outstanding(s: State, w: Write) {
    w in s.queue || s.inflight == Some(w)
  }

  ghost predicate Inv(s: State) {
    && (s.v.pending.Some? ==> s.v.pending.value < s.nextId)
    // A pending move not yet overtaken still describes the server's position.
    && (forall w :: Outstanding(s, w) ==>
          && w.moveId < s.nextId
          && (w.kind == Move && s.v.pending == Some(w.moveId) ==>
                && w.revision <= s.v.revision
                && (w.revision == s.v.revision ==> s.v.server == w.position && s.v.shown == w.position)))
    // The board is the server position, or at most one acknowledged move ahead of it.
    && (s.v.shown == s.v.server || (exists m :: s.v.shown == s.v.server + [m]))
    && (s.v.pending.Some? ==> s.v.shown == s.v.server)
    // A game known to be over is never running on the board.
    && (s.v.inGame && s.v.game in s.v.finished ==> s.v.over)
    // Every command is transmitted at most once.
    && (forall w :: Outstanding(s, w) ==> w.moveId < s.nextId)
    && (forall i :: 0 <= i < |s.sent| ==> s.sent[i].write.moveId < s.nextId)
    && (forall i, j :: 0 <= i < j < |s.sent| ==> s.sent[i].write.moveId != s.sent[j].write.moveId)
    && (forall i, j :: 0 <= i < j < |s.queue| ==> s.queue[i].moveId != s.queue[j].moveId)
    && (forall i, j :: 0 <= i < |s.sent| && 0 <= j < |s.queue| ==> s.sent[i].write.moveId != s.queue[j].moveId)
    // Everything ever transmitted was safe at the moment it left.
    && (forall r :: r in s.sent ==> SafeToSend(r.write, r.at))
  }

  lemma InitHolds()
    ensures Inv(Init())
  {
  }

  lemma GateImpliesSafety(w: Write, v: View)
    requires Allowed(w, v) && v.now >= v.coolUntil
    ensures SafeToSend(w, v)
  {
  }

  lemma StepPreserves(s: State, e: Event)
    requires Inv(s)
    ensures Inv(Step(s, e))
  {
    var t := Step(s, e);
    match e
    case Transmit =>
      if s.inflight.None? && |s.queue| > 0 && s.v.now >= s.v.coolUntil {
        var w := s.queue[0];
        assert w in s.queue;
        assert forall x :: x in s.queue[1..] ==> x in s.queue;
        if Allowed(w, s.v) { GateImpliesSafety(w, s.v); }
      }
    case Reply(ok) =>
      if s.inflight.Some? {
        var w := s.inflight.value;
        assert Outstanding(s, w);
        if w.kind == Move && s.v.pending == Some(w.moveId) && ok && w.revision == s.v.revision {
          assert t.v.shown == t.v.server + [w.mv];
        }
      }
    case ReplyLost =>
      if s.inflight.Some? {
        var w := s.inflight.value;
        assert Outstanding(s, w);
      }
    case Reply429 =>
      if s.inflight.Some? {
        var w := s.inflight.value;
        assert Outstanding(s, w);
      }
    case ServerState(position, over, draw, takeback) =>
      forall w | Outstanding(t, w)
        ensures Outstanding(s, w)
      {
      }
    case Submit(kind, mv) =>
      forall w | Outstanding(t, w)
        ensures Outstanding(s, w) || w.moveId == s.nextId
      {
      }
    case _ =>
  }

  function Run(s: State, events: seq<Event>): State
    decreases |events|
  {
    if |events| == 0 then s else Run(Step(s, events[0]), events[1..])
  }

  // Every event sequence, of any length and order.
  lemma RunPreserves(s: State, events: seq<Event>)
    requires Inv(s)
    ensures Inv(Run(s, events))
    decreases |events|
  {
    if |events| > 0 {
      StepPreserves(s, events[0]);
      RunPreserves(Step(s, events[0]), events[1..]);
    }
  }

  lemma EveryTransmissionWasSafe(events: seq<Event>)
    ensures forall r :: r in Run(Init(), events).sent ==> SafeToSend(r.write, r.at)
  {
    InitHolds();
    RunPreserves(Init(), events);
  }

  // ---------------------------------------------------------------- Transition properties

  lemma AtMostOneSendableMove(s: State, a: Write, b: Write)
    requires a.kind == Move && b.kind == Move && Allowed(a, s.v) && Allowed(b, s.v)
    ensures a.moveId == b.moveId
  {
  }

  lemma APendingMoveBlocksAnother(s: State, mv: nat)
    requires s.v.pending.Some?
    ensures Step(s, Submit(Move, mv)) == s
  {
  }

  lemma OneRequestAtATime(s: State)
    requires s.inflight.Some?
    ensures Step(s, Transmit) == s
  {
  }

  lemma NothingLeavesDuringCooldown(s: State)
    requires s.v.now < s.v.coolUntil
    ensures Step(s, Transmit) == s
  {
  }

  lemma A429CostsAtLeastSixtySeconds(s: State)
    requires s.inflight.Some?
    ensures Step(s, Reply429).v.coolUntil >= s.v.now + 60
  {
  }

  lemma CooldownNeverShortens(s: State, e: Event)
    ensures Step(s, e).v.coolUntil >= s.v.coolUntil
  {
  }

  // A reply can only move the board forward from the position it was sent for.
  lemma NoGhostMove(s: State, ok: bool)
    requires Inv(s) && Step(s, Reply(ok)).v.shown != s.v.shown
    ensures s.inflight.Some?
    ensures s.v.server == s.inflight.value.position
    ensures Step(s, Reply(ok)).v.shown == s.v.server + [s.inflight.value.mv]
  {
    assert Outstanding(s, s.inflight.value);
  }

  lemma NeverTransmittedTwice(events: seq<Event>, i: nat, j: nat)
    requires i < j < |Run(Init(), events).sent|
    ensures Run(Init(), events).sent[i].write.moveId != Run(Init(), events).sent[j].write.moveId
  {
    InitHolds();
    RunPreserves(Init(), events);
  }

  lemma ALimitedOrLostWriteIsNotRequeued(s: State)
    ensures Step(s, Reply429).queue == s.queue && Step(s, ReplyLost).queue == s.queue
    ensures Step(s, ReplyLost).v.shown == s.v.shown && Step(s, ReplyLost).v.over == s.v.over
  {
  }

  lemma NoNewMoveWhileTheOutcomeIsUnknown(s: State, mv: nat)
    requires s.v.awaiting
    ensures Step(s, Submit(Move, mv)) == s
  {
  }

  lemma ASecondGameNeverTakesALiveBoard(s: State, game: nat)
    requires s.v.inGame && !s.v.over && game != s.v.game
    ensures Step(s, Announce(game)) == s
  {
  }

  lemma AFinishedGameIsNeverRunningAgain(events: seq<Event>)
    ensures var t := Run(Init(), events); t.v.inGame && t.v.game in t.v.finished ==> t.v.over
  {
    InitHolds();
    RunPreserves(Init(), events);
  }

  // Within a board generation, a finished game stays finished.
  lemma FinishedStaysFinished(s: State, e: Event)
    requires s.v.over && !e.Enter? && !e.Announce?
    ensures Step(s, e).v.over
  {
  }

  lemma SignOutLeavesNothingToSend(s: State)
    ensures Step(Step(s, SignOut), Transmit) == Step(s, SignOut)
  {
  }

  // ---------------------------------------------------------------- Non-vacuity
  // The guarded states are reachable: a real transmission, an acknowledged move,
  // a refused command and a cooldown all occur.

  lemma AMoveCanBeSentAndAcknowledged()
  {
    var s1 := Step(Init(), Enter(1));
    var s2 := Step(s1, Submit(Move, 7));
    var s3 := Step(s2, Transmit);
    assert |s3.sent| == 1 && s3.sent[0].write.kind == Move && s3.inflight.Some?;
    var s4 := Step(s3, Reply(true));
    assert s4.v.shown == [7] && s4.v.pending == None;
  }

  lemma AnUndisturbedAcceptIsSentAndAWithdrawnOneIsNot()
  {
    var offered := Step(Step(Init(), Enter(1)), ServerState([3, 4], false, true, false));
    var queued := Step(offered, Submit(AcceptDraw, 0));
    assert |Step(queued, Transmit).sent| == 1;
    var withdrawn := Step(queued, ServerState([3, 4], false, false, false));
    assert |Step(withdrawn, Transmit).sent| == 0;
  }

  lemma ALimitedWriteIsDroppedAndTheNextWaits()
  {
    var s1 := Step(Step(Init(), Enter(1)), Submit(Resign, 0));
    var s2 := Step(Step(s1, Transmit), Submit(Abort, 0));
    var s3 := Step(s2, Reply429);
    assert s3.v.coolUntil == 60 && |s3.queue| == 1;
    assert Step(s3, Transmit) == s3;
    var s4 := Step(Step(s3, Tick(60)), Transmit);
    assert |s4.sent| == 2 && s4.sent[1].write.kind == Abort;
  }

  lemma AFinishedGameAndALostReplyAreReachable()
  {
    var done := Step(Step(Init(), Enter(1)), ServerState([], true, false, false));
    assert 1 in done.v.finished && done.v.over;
    var sent := Step(Step(Step(Init(), Enter(1)), Submit(Move, 7)), Transmit);
    assert sent.inflight.Some? && InThisGame(sent.inflight.value, sent.v);
    assert Step(sent, ReplyLost).v.awaiting;
  }

  // ---------------------------------------------------------------- Clock estimate
  // GameClockSnapshot.millis: only the running side loses the elapsed time, never below zero.

  function Project(millis: nat, elapsed: int, running: bool): nat {
    if !running then millis
    else
      var spent := if elapsed > 0 then elapsed else 0;
      if millis > spent then millis - spent else 0
  }

  lemma ProjectionNeverExceedsTheServerValue(millis: nat, elapsed: int, running: bool)
    ensures Project(millis, elapsed, running) <= millis
  {
  }

  lemma ProjectionNeverRunsBackwards(millis: nat, early: int, late: int, running: bool)
    requires early <= late
    ensures Project(millis, late, running) <= Project(millis, early, running)
  {
  }

  lemma AStoppedClockIsUnchanged(millis: nat, elapsed: int)
    ensures Project(millis, elapsed, false) == millis
  {
  }
}
