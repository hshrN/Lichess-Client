#!/usr/bin/env python3
"""Compare the compiled Swift token declarations with the immutable design source.

Run without arguments from any directory. --emit prints the matching Swift
source instead; review and commit changes deliberately. No network access.
"""
import argparse
import difflib
import hashlib
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PIN = "81d89cc94bb64c78bb98ed9ccc8fe46dd56f447e"
DESIGN_PATH = "design/handoff/tokens/tokens.json"
BLOB = "13ba43ae5e1518bc1e89b07e6040663b23e96de1"
THEME = ROOT / "App" / "Theme"
FIXTURE = THEME / "Reference" / "tokens.json"
SWIFT = THEME / "TactileTokens.swift"


class FixtureError(ValueError):
    """A token document cannot be read as the supported handoff format."""


def reference():
    # Shallow checkouts and source archives use a byte-for-byte pinned fixture.
    data = FIXTURE.read_bytes()
    try:
        document = json.loads(data.decode("utf-8"))
    except json.JSONDecodeError as err:
        raise FixtureError(f"{FIXTURE}: invalid JSON at line {err.lineno}, "
                           f"column {err.colno}: {err.msg}") from err
    except UnicodeDecodeError as err:
        raise FixtureError(f"{FIXTURE}: invalid UTF-8 at byte {err.start}") from err
    blob = hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest()
    if blob != BLOB:
        raise ValueError(f"{FIXTURE}: expected git blob {BLOB}, got {blob}")
    try:
        full = subprocess.run(["git", "show", f"{PIN}:{DESIGN_PATH}"],
                              cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    except FileNotFoundError:
        full = None
    if full is not None and full.returncode == 0 and full.stdout != data:
        raise FixtureError(f"{FIXTURE} differs from {PIN}:{DESIGN_PATH}")
    return document


def upper(key):
    return key[:1].upper() + key[1:]


def scope(name, statements):
    lines = "\n".join(statements).splitlines()
    return "enum " + name + " {\n" + "\n".join("    " + s if s else "" for s in lines) + "\n}"


def rgba(value):
    if not isinstance(value, str):
        raise FixtureError(f"expected a colour string, got {type(value).__name__}")
    if re.fullmatch(r"#[A-Fa-f0-9]{6}", value):
        return f"TactileSRGB(0x{value[1:]})"
    match = re.fullmatch(r"rgba\((\d+),(\d+),(\d+),(\d+(?:\.\d+)?)\)", value)
    if not match:
        raise ValueError(f"unknown colour {value}")
    r, g, b, alpha = match.groups()
    if any(int(c) > 255 for c in (r, g, b)) or not 0 <= float(alpha) <= 1:
        raise FixtureError(f"out-of-range colour {value}")
    return f"TactileSRGB(0x{int(r):02X}{int(g):02X}{int(b):02X}, opacity: {alpha})"


def adaptive(group):
    if group["light"].keys() != group["dark"].keys():
        raise FixtureError("light/dark role mismatch")
    return [f"static let {key} = TactilePair(light: {rgba(light)}, dark: {rgba(group['dark'][key])})"
            for key, light in group["light"].items()]


def metrics(group):
    for key, value in group.items():
        if isinstance(value, dict):
            yield scope(upper(key), metrics(value))
        elif type(value) in (int, float):
            name = "s" + key if key.isdecimal() else key
            yield f"static let {name}: CGFloat = {value}"
        elif isinstance(value, list):
            if key != "knob" or len(value) != 2 or not all(type(v) in (int, float) for v in value):
                raise FixtureError(f"{key}: expected a numeric knob width and height")
            yield f"static let knob = CGSize(width: {value[0]}, height: {value[1]})"
        elif key == "label":
            yield f"static let label = TypeScale.{value}"
        else:
            raise ValueError(f"unknown metric {key}: {value}")


def number_expr(s):
    s = s.removesuffix("px")
    if re.fullmatch(r"-?\d+(?:\.\d+)?", s):
        return s
    match = re.fullmatch(r"\{(d|slabDepth)((?:[+*-]\d+)*)\}", s)
    if not match:
        raise ValueError(f"unknown depth expression: {s}")
    return match[1] + re.sub(r"([+*-])", r" \1 ", match[2])


def depth_colour(role, primary):
    if role.startswith("rgba("):
        return rgba(role) + ".color"
    role = role.removeprefix("{").removesuffix("}")
    if primary and role.startswith("key"):
        role = "primary" + role[3:]
    return f"Colors.{role}(scheme)"


def layer(css, primary=False):
    if css.startswith("slab offset "):
        _, _, y, _, role = css.split()
        return f".init(.slab, y: {number_expr(y)}, color: {depth_colour(role, primary)})"
    parts = css.split()
    if not parts:
        raise FixtureError("empty depth layer")
    inset = parts[0] == "inset"
    if inset:
        parts.pop(0)
    if len(parts) not in (4, 5):
        raise FixtureError(f"invalid depth layer: {css}")
    color = depth_colour(parts.pop(), primary)
    x, y, blur, *spread = map(number_expr, parts)
    args = [(key, val) for key, val in zip(("x", "y", "blur", "spread"), (x, y, blur, *spread))
            if val != "0"]
    return ".init(" + ", ".join([".inset" if inset else ".outer"]
                                + [f"{k}: {v}" for k, v in args] + [f"color: {color}"]) + ")"


def recipe(name, layers, primary=False):
    has_d = name in ("keyUp", "keyDown", "primaryUp", "primaryDown")
    args = "_ d: CGFloat, " if has_d else ""
    prefix = "    let slabDepth = Geometry.slabDepth\n    return" if name == "boardSlab" else "   "
    result = f"static func {name}({args}scheme: ColorScheme) -> [TactileLayer] {{\n{prefix} [\n"
    return result + ",\n".join("        " + layer(v, primary) for v in layers) + "\n    ]\n}"


def declarations(t):
    sections = [scope("Colors", adaptive(t["color"]))]
    board = t["board"]
    alternatives = [scope(upper(k), [f"static let {p} = {rgba(c)}" for p, c in palette.items()])
                    for k, palette in board["alternatives"].items()]
    sections.append(scope("Board", adaptive(board) + alternatives))
    sections.append(scope("Geometry", metrics(board["geometry"])))
    face = t["type"]
    relative = {"display": "largeTitle", "mode": "largeTitle", "result": "largeTitle",
                "pageTitle": "largeTitle", "title": "title2", "headline": "headline",
                "body": "body", "label": "body", "labelSmall": "subheadline", "caption": "caption",
                "overline": "caption", "clock": "title", "move": "subheadline", "coord": "caption2"}
    weights = {400: "regular", 500: "medium", 600: "semibold", 700: "bold"}
    styles = [f'static let family = "{face["family"]}"',
              'static let postScriptName = "Geist-Regular"',
              'static let variableFontFile = "Geist-Variable.ttf"']
    for k, s in face["styles"].items():
        styles.append(f"static let {k} = TactileType(size: {s['size']}, line: {s['line']}, "
                      f"weight: .{weights[s['weight']]}, tracking: {s['tracking']}, "
                      f"relativeTo: .{relative[k]})")
    sections += [scope("TypeScale", styles), scope("Space", metrics(t["space"])),
                 scope("Radius", metrics(t["radius"])), scope("Size", metrics(t["size"]))]
    depth = t["depth"]
    recipes = depth["recipes"]
    if recipes["primary"] != "same as keyUp with primary* colours":
        raise FixtureError("unsupported depth.recipes.primary")
    rules = [scope("Key", metrics(depth["key"])),
             "enum Tier { case " + ", ".join(depth["tiers"]) + " }",
             "static func pressedOffset(_ d: CGFloat) -> CGFloat { "
             + number_expr(recipes["keyDown"]["translateY"]) + " }"]
    for key, val in recipes.items():
        if key == "primary":
            rules += [recipe("primaryUp", recipes["keyUp"], True),
                      recipe("primaryDown", recipes["keyDown"]["layers"], True)]
        else:
            rules.append(recipe(key, val["layers"] if key == "keyDown" else val))
    sections.append(scope("Depth", rules))
    motion = []
    for key, m in t["motion"].items():
        if key == "reduceMotion":
            match = re.search(r"(\d+)ms opacity fade", m)
            if not match:
                raise FixtureError("motion.reduceMotion: expected a millisecond opacity fade")
            ms = match[1]
            motion.append(f"static let reducedFade = TactileTiming(milliseconds: {ms}, curve: .linear)")
            continue
        easing = m.get("easing")
        curve = "linear"
        if easing == "ease-out":
            curve = "easeOut"
        elif easing:
            point = r"-?\d+(?:\.\d+)?"
            match = re.fullmatch(rf"cubic-bezier\(({point}),({point}),({point}),({point})\)", easing)
            if not match:
                raise FixtureError(f"motion.{key}.easing: unsupported curve {easing!r}")
            points = match.groups()
            curve = "bezier(" + ", ".join(points) + ")"
        motion.append(f"static let {key} = TactileTiming(milliseconds: {m['duration']}, curve: .{curve})")
        if "autoHideMs" in m:
            motion.append(f"static let {key}AutoHideMilliseconds = {m['autoHideMs']}")
    sections.append(scope("Motion", motion))
    return ("// Derived from the pinned Tactile handoff; see Tests/check_theme_tokens_parity.py.\n"
            + "import SwiftUI\n\n" + scope("TactileTheme", "\n\n".join(sections).splitlines()) + "\n")


def checked_declarations(tokens):
    # The fixture is pinned; check the shape consumed by this generator, not an
    # independent copy of the entire design schema.
    if not isinstance(tokens, dict):
        raise FixtureError("expected an object at the document root")
    for key in ("color", "board", "type", "space", "radius", "size", "depth", "motion"):
        if key not in tokens:
            raise FixtureError(f"missing token section {key!r}")
        if not isinstance(tokens[key], dict):
            raise FixtureError(f"{key}: expected an object")
    try:
        return declarations(tokens)
    except KeyError as err:
        raise FixtureError(f"missing token field or unsupported key: {err}") from err
    except (TypeError, AttributeError, IndexError) as err:
        raise FixtureError(f"unexpected token shape: {err}") from err


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--emit", action="store_true", help="print expected Swift declarations")
    args = parser.parse_args(argv)
    try:
        expected = checked_declarations(reference())
        if args.emit:
            sys.stdout.write(expected)
            return 0
        actual = SWIFT.read_text(encoding="utf-8")
        if expected != actual:
            print(f"theme parity: {SWIFT.name} differs from the pinned declarations", file=sys.stderr)
            for line in difflib.unified_diff(actual.splitlines(True), expected.splitlines(True),
                                             fromfile=SWIFT.name, tofile="pinned token declarations"):
                sys.stderr.write(line)
                if not line.endswith("\n"):
                    sys.stderr.write("\n\\ No newline at end of file\n")
            return 1
    except (ValueError, OSError) as err:
        print(f"theme parity: {err}", file=sys.stderr)
        return 1
    print(f"Theme parity OK: all keyed declarations match {PIN}:{DESIGN_PATH}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
