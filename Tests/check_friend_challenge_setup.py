"""Portable source contract for the friend challenge sheet (no network).

Adapted from the C-0187 checker (330b768) to the tactile screens.
"""

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FILES = {
    "list": "App/FriendsView.swift",
    "detail": "App/FriendDetailView.swift",
    "strip": "App/Components/HomeFriendsStrip.swift",
    "home": "App/ContentView.swift",
    "setup": "App/FriendChallengeSetupView.swift",
    "draft": "App/FriendState.swift",
    "model": "App/LichessClientModel.swift",
}


def require(pattern, source, message):
    if not re.search(pattern, source, re.DOTALL):
        raise ValueError(message)


def check(src):
    src = {key: re.sub(r"(?m)^\s*//[^\n]*", "", text) for key, text in src.items()}
    for key in ("list", "detail", "strip", "home"):
        if "model.challenge(" in src[key] or '"10+5"' in src[key]:
            raise ValueError(f"{key} must open setup, never send a challenge itself.")
    require(r'Button\("Play"\) \{ challenged = player \}', src["list"], "Play must open setup.")
    require(r'\.sheet\(item: \$challenged\) \{ player in\s*FriendChallengeSheet\(model: model, player: player\)',
            src["list"], "The list sheet must target the tapped player.")
    require(r'showingSetup = true.*?FriendChallengeSheet\(model: model, player: player\)',
            src["detail"], "The detail key must open setup.")
    require(r'Button \{ challengeFriend\(friend\) \}', src["strip"], "A friend chip must open setup.")
    require(r'\.sheet\(item: \$challengedFriend\) \{ player in\s*FriendChallengeSheet\(model: model, player: player\)',
            src["home"], "Home must present setup for the tapped friend.")
    setup = src["setup"]
    if setup.count("model.challenge(") != 1 or setup.count('"Send challenge"') != 1:
        raise ValueError("There must be one explicit send route.")
    require(r'Button\("Send challenge", action: send\).*?\.disabled\([^\n]*model\.isSendingDirectChallenge[^\n]*isSending\)',
            setup, "Send must be a key that is off while a challenge is pending.")
    require(r'private func send\(\) \{\s*guard !isSending else \{ return \}\s*isSending = true\s*'
            r'let preset = draft\.preset.*?await model\.challenge\(player, preset: preset\)',
            setup, "Send must consume the reviewed draft once.")
    require(r'textButton\("Cancel"\) \{ dismiss\(\) \}', setup, "Pre-send cancel must be local.")
    require(r'Button\("Cancel challenge"\).*?await model\.cancelPendingDirectChallenge\(\)', setup,
            "A sent challenge must be cancellable.")
    for binding in ("draft.timeControl = control", "selection: $draft.rated", "SeekColorControl(color: $draft.color)"):
        if binding not in setup:
            raise ValueError("Missing setup control: " + binding)
    require(r'\\\(player\.username\) · \\\(draft\.summary\)', setup, "Opponent and choices must be reviewable.")
    require(r'HomeState\.seekPreset\(timeControl, rated: rated, color: color\)', src["draft"],
            "Use the selected clock, mode and color together.")
    challenge = src["model"].partition("func challenge(_ player: LichessFollowedPlayer")[2].split("\n  func ", 1)[0]
    require(r'guard isConfigured else.*?await sendChallenge\(username: player\.username,'
            r'.*?preset: preset,.*?kind: \.player\)', challenge,
            "Keep the existing configured player-send path and the caller's preset.")


def main():
    src = {key: (ROOT / path).read_text(encoding="utf-8") for key, path in FILES.items()}
    check(src)
    mutations = (
        ("list", "challenged = player }", "Task { await model.challenge(player) } }"),
        ("strip", "challengeFriend(friend) }", "showFriends() }"),
        ("home", "challengedFriend = $0", 'challengedFriend = $0; _ = "10+5"'),
        ("detail", "showingSetup = true", "confirmRemoval = true"),
        ("setup", "guard !isSending else { return }", ""),
        ("setup", "let preset = draft.preset", "let preset = SeekPreset.defaults[0]"),
        ("setup", "model.isSendingDirectChallenge || ", ""),
        ("setup", 'textButton("Cancel") { dismiss() }', 'textButton("Cancel") { send() }'),
        ("setup", "await model.cancelPendingDirectChallenge()", "dismiss()"),
        ("setup", "selection: $draft.rated", "selection: .constant(true)"),
        ("draft", "rated: rated, color: color", "rated: false, color: .random"),
        ("model", "preset: preset, icon: \"paperplane\"", "preset: SeekPreset.defaults[0], icon: \"paperplane\""),
    )
    for key, old, new in mutations:
        if old not in src[key]:
            raise ValueError(f"Mutation target missing: {old}")
        try:
            check({**src, key: src[key].replace(old, new)})
        except ValueError:
            continue
        raise ValueError(f"Mutation was not rejected: {old}")
    print(f"Friend challenge setup contract passed; {len(mutations)} negative controls rejected.")


if __name__ == "__main__":
    try:
        main()
    except ValueError as exc:
        raise SystemExit(str(exc))
