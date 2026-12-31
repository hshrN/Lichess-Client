"""Source contract for tap-only feedback. Does not exercise SwiftUI or device haptics."""
from pathlib import Path
import re
import sys


APP = Path(__file__).resolve().parents[1] / "App"


def contract(board, live):
    # Ignore line comments and layout, so a comment cannot satisfy a hook.
    def compact(source):
        return " ".join(re.sub(r"//[^\n]*", "", source).split())

    board, live = compact(board), compact(live)
    errors = []

    def require(description, *parts, source=board):
        if not all(part in source for part in parts):
            errors.append(description)

    if "DragGesture" in board:
        errors.append("board must remain tap-only")
    require("live board selection must still be owned by the model",
            "onSelectSquare: model.selectBoardSquare", source=live)
    require("respect the live interaction gate", ".allowsHitTesting(isInteractionEnabled)")
    action = re.search(r"return Button \{ (.*?) \} label: \{", board)
    callback = "onSelectSquare(square)"
    body = action[1] if action else ""
    prefix, found, suffix = body.partition(callback)
    if (not found or suffix or prefix.count("{") != prefix.count("}")
            or board.count(callback) != 1 or re.search(r"\b(?:guard|return|throw)\b", prefix)):
        errors.append("every native square button must forward its tap exactly once")

    require("keep square and legal-target VoiceOver labels",
            ".accessibilityLabel(accessibilityLabel(square: square, piece: piece, isTarget: isTarget))",
            'return "\\(piece.color.description) \\(piece.kind.description), \\(square.notation)"',
            'return "Legal move, \\(square.notation)"', "return square.notation")
    require("press only model-supplied legal destinations",
            "let isTarget = state.legalTargets.contains(square)",
            ".buttonStyle(LegalTargetPressStyle(isTarget: isTarget))",
            "configuration.label.overlay { if isTarget && configuration.isPressed {")
    require("lift pieces without moving the button hit area",
            "let lifted = isSelected && !reduceMotion", "pieceImage(piece) .scaleEffect(lifted ?",
            ".offset(y: lifted ? -length", ".contentShape(.rect)")
    lift = re.search(r"\.scaleEffect\(lifted \? ([\d.]+) :", board)
    if not lift or float(lift[1]) <= 1:
        errors.append("selection should enlarge the piece")
    require("play a landing only for the confirmed tapped move",
            "if isTarget, let start = state.selectedSquare",
            "ChessBoardMoveHighlight(start: start, end: square)",
            ".onChange(of: state.lastMove)", "move == pendingTap.move else",
            "LandingBeat(square: move.end, isCapture: state.board.position.pieces.count < pendingTap.pieceCount)")
    require("clear the transient destination beat and distinguish captures",
            "let isLanding = landing?.square == square", "if isLanding, landing?.isCapture == true",
            ".task(id: landing)", "try await Task.sleep(", "landing == beat else",
            "isLanding && !reduceMotion")
    require("distinguish selection, quiet landing and capture haptics",
            ".sensoryFeedback(.selection, trigger: state.selectedSquare)",
            ".sensoryFeedback(trigger: landing)", "guard let beat else { return nil }",
            "beat.isCapture ? .impact(weight: .medium,", ": .impact(weight: .light,")
    require("read the system Reduce Motion setting", r"@Environment(\.accessibilityReduceMotion)")
    animations = re.findall(r"(?:\.animation|withAnimation)\(([^)]*)", board)
    if not animations or not all(a.startswith("reduceMotion ? nil :") for a in animations):
        errors.append("board feedback animations must respect Reduce Motion")
    return errors


def main():
    errors = contract((APP / "ChessBoardView.swift").read_text(encoding="utf-8"),
                      (APP / "LiveBoardView.swift").read_text(encoding="utf-8"))
    if errors:
        print("\n".join("FAIL: " + error for error in errors), file=sys.stderr)
        return 1
    print("PASS: tap routing, feedback, Reduce Motion and square label source contracts")
    return 0


if __name__ == "__main__":
    sys.exit(main())
