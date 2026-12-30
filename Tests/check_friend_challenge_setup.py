"""Portable source contract for the followed-player challenge sheet (no network)."""

import re
from pathlib import Path


def require(pattern, source, message):
    if not re.search(pattern, source, re.DOTALL):
        raise ValueError(message)


def check(following, setup, model):
    # This is intentionally a source check, not a substitute for a SwiftUI test.
    following, setup, model = (re.sub(r"(?m)^\s*//[^\n]*", "", text)
                               for text in (following, setup, model))
    row, sheet, send = following.partition(".sheet(item: $setupPlayer)")
    if not sheet or "model.challenge(" in row or '"10+5"' in row:
        raise ValueError("The followed-player row must open setup, never send a fixed challenge.")
    require(r'if isPending\s*\{\s*Task\s*\{\s*await model\.cancelPendingDirectChallenge\(\)'
            r'\s*\}\s*\}\s*else if model\.isConfigured\s*\{\s*setupPlayer = player'
            r'\s*\}\s*else\s*\{\s*showSettings\(\)', row,
            "Pending cancel, signed-in setup and signed-out settings must remain separate.")
    require(r'\{\s*player in\s*FriendChallengeSetupView\(\s*player: player,', send,
            "The sheet must target the tapped player.")
    require(r'onSend:\s*\{\s*preset in\s*guard setupPlayer\?\.id == player\.id else'
            r'\s*\{\s*return\s*\}\s*setupPlayer = nil\s*Task\s*\{\s*await model\.challenge'
            r'\(player, preset: preset\)\s*\}\s*\},\s*onCancel:\s*\{\s*setupPlayer = nil\s*\}', send,
            "Send must consume the current draft once; local Cancel must only dismiss.")
    if following.count("model.challenge(") != 1 or setup.count("onSend(") != 1:
        raise ValueError("There must be one explicit send route.")
    for binding, options, tag in (("timeControl", "SeekPreset.defaults", "control"),
                                  ("color", "SeekColor.allCases", "color")):
        require(r'Picker\("[^"]+", selection: \$draft\.' + binding + r'\)\s*\{\s*ForEach\('
                + re.escape(options) + r'\)\s*\{\s*' + tag + r' in\s*Text\(' + tag
                + r'\.title\)\.tag\(' + tag + r'\)', setup,
                "Missing picker bound to draft." + binding)
    require(r'var result = timeControl\s+result\.color = color\s+return result', setup,
            "Use the selected clock and color together.")
    require(r'Button\("Send challenge"\)\s*\{\s*onSend\(draft\.preset\)\s*\}\s*'
            r'\.disabled\(!canSend\)', setup, "Send must use the reviewed draft.")
    require(r'Button\("Cancel", role: \.cancel, action: onCancel\)', setup,
            "Pre-send cancellation must be local.")
    for field in ("player.username", "draft.preset.title", "draft.preset.color.title"):
        require(r'LabeledContent\("[^"]+", value: ' + re.escape(field) + r'\)', setup,
                "Missing review field: " + field)
    challenge = model.partition("func challenge(_ player: LichessFollowedPlayer")[2].split("\n  func ", 1)[0]
    require(r'guard isConfigured else.*?await sendChallenge\(username: player.username,'
            r'.*?preset: preset,.*?kind: \.player\)', challenge,
            "Keep the existing configured player-send path and the caller's preset.")


if __name__ == "__main__":
    app = Path(__file__).resolve().parents[1] / "App"
    try:
        check(*((app / name).read_text(encoding="utf-8")
                for name in ("FollowingChallengeView.swift", "FriendChallengeSetupView.swift",
                             "LichessClientModel.swift")))
    except ValueError as exc:
        raise SystemExit(str(exc))
    print("Friend challenge setup contract passed.")
