import pathlib, subprocess, sys, tempfile
src = pathlib.Path(sys.argv[1]).read_text()
mutants = {
  "no-generation-check": ("w.session == v.session && w.generation == v.generation && v.inGame && w.game == v.game\n  }", "w.session == v.session && v.inGame && w.game == v.game\n  }"),
  "no-account-check": ("w.session == v.session && w.generation == v.generation && v.inGame && w.game == v.game\n  }", "w.generation == v.generation && v.inGame && w.game == v.game\n  }"),
  "no-position-check": ("!v.over && w.position == v.shown", "!v.over"),
  "late-accept-allowed": ("case AcceptDraw => InThisPosition(w, v) && v.drawOffered", "case AcceptDraw => InThisPosition(w, v)"),
  "move-without-pending": ("case Move => v.pending == Some(w.moveId) && InThisPosition(w, v)", "case Move => InThisPosition(w, v)"),
  "second-pending-move": ("if v.pending.Some? || v.over", "if v.over"),
  "no-cooldown": ("|| v.now < v.coolUntil then s", "then s"),
  "two-in-flight": ("if s.inflight.Some? || |s.queue| == 0", "if |s.queue| == 0"),
  "short-cooldown": ("var cooled := v.(coolUntil := Max(v.coolUntil, v.now + 60));", "var cooled := v.(coolUntil := Max(v.coolUntil, v.now + 1));"),
  "replay-overtaken-move": ("if ok && w.revision == v.revision then", "if ok then"),
  "finished-game-revived": ("if !v.inGame || (v.over && !over) then s", "if !v.inGame then s"),
  "signout-keeps-queue": ("queue := [], inflight := None)", "inflight := None)"),
  "limited-write-resent": ("s.(v := cleared, inflight := None)\n    case ReplyLost", "s.(v := cleared, inflight := None, queue := [w] + s.queue)\n    case ReplyLost"),
  "finished-game-reopened": ("if game in v.finished then v\n", "if false then v\n"),
  "second-game-takes-board": ("if v.inGame && !v.over && game != v.game then s else s.(v := Open(v, game))", "s.(v := Open(v, game))"),
  "move-while-outcome-unknown": ("|| v.over || v.awaiting ||", "|| v.over ||"),
  "gate-never-sends": ("if Allowed(w, v) then\n", "if false then\n"),
}
bad = 0
for name, (old, new) in mutants.items():
    assert src.count(old) == 1, name
    d = pathlib.Path(tempfile.mkdtemp(prefix="mutant-")); f = d / "BoardClient.dfy"
    f.write_text(src.replace(old, new))
    r = subprocess.run(["/opt/homebrew/bin/dafny", "verify", str(f)], capture_output=True, text=True, timeout=120)
    tail = [l for l in r.stdout.splitlines() if "program verifier finished" in l]
    rejected = r.returncode != 0 and bool(tail) and " 0 errors" not in tail[-1]
    bad += not rejected
    print(f"{name}: {'rejected' if rejected else 'NOT REJECTED'} (exit {r.returncode}) {tail[-1] if tail else r.stdout[-300:]}")
sys.exit(1 if bad else 0)
