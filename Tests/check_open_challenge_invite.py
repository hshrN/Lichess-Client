"""Offline source guard for C7. Not an XCTest, Lichess call or UI test."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FILES = {
    "model": "App/LichessClientModel.swift",
    "api": "App/LichessBoardAPI.swift",
    "view": "App/OpenChallengeInviteView.swift",
    "home": "App/ContentView.swift",
}


def between(text, start, end):
    return text.split(start, 1)[1].split(end, 1)[0]


def require(text, *pieces):
    for piece in pieces:
        if piece not in text:
            raise AssertionError(f"Missing open-invite contract: {piece}")


def check(src):
    model, api, view, home = (src[key] for key in ("model", "api", "view", "home"))
    create = between(model, "func createOpenChallenge(", "func prepareOpenInvite(")
    prepare = between(model, "func prepareOpenInvite(", "func cancelOpenInvite(")
    cancel = between(model, "func cancelOpenInvite(", "func discardExpiredOpenInvite(")
    started = between(model, 'case "gameStart":', 'case "challenge":')
    require(create, "api.openChallengeRequest(preset: preset, name: name)",
            "apiClient.decoded(", "for: request)")
    require(between(api, "func openChallengeRequest(", "func aiChallengeRequest("),
            'URLQueryItem(name: "rated", value: "false")',
            'challengeForm("/api/challenge/open", preset: preset, fields: fields)')
    require(prepare, "openInvite == nil, !isUpdatingOpenInvite",
            "try await createOpenChallenge(preset: preset)",
            "openInviteOperation == operation, activeGame.id != challenge.id",
            "expiresAt: Date().addingTimeInterval(24 * 60 * 60)")
    require(cancel, "apiClient.data(for: api.cancelChallengeRequest(challengeId: invite.challenge.id))",
            "if openInviteOperation == operation { clearOpenInvite() }")
    require(between(model, "func finishOpenInviteIfMatching(", "private func clearOpenInvite("),
            "guard openInvite?.challenge.id == gameID else { return }", "clearOpenInvite()")
    require(started, "finishOpenInviteIfMatching(gameID: event.game.gameId)", "openGame(event.game)")
    require(between(model, "private func openGame(", "private func handleEventStreamLine("),
            "isInGame = true", "startGameStream(gameID: game.gameId)")
    require(home, "showingOpenInvite = true", ".sheet(isPresented: $showingOpenInvite)",
            "OpenChallengeInviteView(model: model)", ".onChange(of: model.isInGame)",
            "showingOpenInvite = false", "LiveBoardView(model: model)")
    require(view, "model.prepareOpenInvite(preset: preset)",
            'linkSection("Either colour", url: challenge.url)',
            'if challenge.urlWhite != challenge.url { linkSection("White", url: challenge.urlWhite)',
            'if challenge.urlBlack != challenge.url { linkSection("Black", url: challenge.urlBlack)',
            "UIPasteboard.general.url = url", "ShareLink(item: url)",
            "qrCode(for: challenge.url)", "Expires after 24 hours",
            "context.date >= invite.expiresAt", "model.cancelOpenInvite()")


def main():
    src = {key: (ROOT / path).read_text(encoding="utf-8") for key, path in FILES.items()}
    check(src)
    mutations = (
        ("api", 'name: "rated", value: "false"', 'name: "rated", value: "true"'),
        ("model", "try await createOpenChallenge(preset: preset)", "missingCreate()"),
        ("model", "24 * 60 * 60", "60 * 60"),
        ("model", "api.cancelChallengeRequest(challengeId: invite.challenge.id)", "wrongRequest"),
        ("model", "finishOpenInviteIfMatching(gameID: event.game.gameId)", "clearOpenInvite()"),
        ("model", "openInvite?.challenge.id == gameID", "true"),
        ("home", "OpenChallengeInviteView(model: model)", "EmptyView()"),
        ("view", 'linkSection("White", url: challenge.urlWhite)', 'Text("White")'),
        ("view", "UIPasteboard.general.url = url", "return"),
        ("view", "ShareLink(item: url)", "Label"),
        ("view", "context.date >= invite.expiresAt", "false"),
        ("view", "await model.cancelOpenInvite()", "dismiss()"),
    )
    for key, old, new in mutations:
        if old not in src[key]:
            raise AssertionError(f"Mutation target missing: {old}")
        changed = {**src, key: src[key].replace(old, new)}
        try:
            check(changed)
        except AssertionError:
            continue
        raise AssertionError(f"Mutation was not rejected: {old}")
    print(f"Open invite contract passed; {len(mutations)} negative controls rejected.")


if __name__ == "__main__":
    main()
