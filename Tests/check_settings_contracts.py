"""Source contracts for Settings. Reads Swift text only; runs nothing."""
from pathlib import Path
import re
import sys


APP = Path(__file__).resolve().parents[1] / "App"
FILES = ["ConnectionSettingsView.swift", "BoardAppearanceView.swift", "AboutView.swift",
         "DeveloperToolsView.swift", "Components/SettingsRows.swift"]


def compact(source):
    return " ".join(re.sub(r"(?m)^\s*//[^\n]*", "", source).split())


def contract(sources):
    settings = compact(sources["ConnectionSettingsView.swift"])
    everything = " ".join(compact(s) for s in sources.values())
    errors = []
    if re.search(r"accessToken|loadSession|LichessAuthStore|LichessOAuth", everything):
        errors.append("settings screens must not read tokens or the stored session")
    if everything.count("signOut()") != 1 or not re.search(
            r'\.alert\("Sign out\?".{0,200}?role: \.destructive\) \{ Task \{ await model\.signOut\(\) \}', settings):
        errors.append("sign out must happen only from its confirmation")
    if 'Button("Sign out") { confirmsSignOut = true }' not in settings:
        errors.append("the Sign out key must only ask")
    if everything.count("signIn(") != 1:
        errors.append("there must be exactly one sign-in entry, with no extra scopes")
    if not re.search(r"if devToolsEnabled \{ NavigationLink \{ DeveloperToolsView", settings):
        errors.append("developer tools must stay behind their switch")
    for key in ["soundEnabledKey", "autoPromoteToQueenKey", "boardStyleKey", "pieceThemeKey"]:
        if f"@AppStorage(AppPreferences.{key})" not in settings:
            errors.append(f"settings must bind the stored preference {key}")
    return errors


def main():
    sources = {name: (APP / name).read_text(encoding="utf-8") for name in FILES}
    errors = contract(sources)
    # Each rule must notice its own break.
    original = sources["ConnectionSettingsView.swift"]
    breaks = [
        ('confirmsSignOut = true }', 'Task { await model.signOut() } }'),
        ('if devToolsEnabled {', 'if true {'),
        ('model.accountLabel', 'model.accessToken'),
        ('await model.signIn()', 'await model.signIn(includePuzzleScope: true); await model.signIn()'),
    ]
    for old, new in breaks:
        if old not in original or not contract({**sources, "ConnectionSettingsView.swift": original.replace(old, new, 1)}):
            errors.append(f"negative control not rejected: {old}")
    if errors:
        print("\n".join("FAIL: " + error for error in errors), file=sys.stderr)
        return 1
    print(f"Settings contract passed; {len(breaks)} negative controls rejected.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
