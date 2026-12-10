"""Check the source asset inventory without installing Xcode or contacting Lichess."""
import argparse
from pathlib import Path
import struct
import sys

# Existing shipping themes; discovering directories alone would miss a deleted theme.
# The app-hosted PieceResourceTests separately use every live PieceTheme case.
THEMES = ("Celtic", "Fantasy", "Rhosgfx", "Sashite", "Spatial", "Staunton")
SOUNDS = ("move", "capture", "check")
PNG_HEADER = b"\x89PNG\r\n\x1a\n"


def png_header_ok(path):
    with path.open("rb") as stream:
        header = stream.read(24)
    return (len(header) == 24 and header[:16] == PNG_HEADER + b"\0\0\0\rIHDR"
            and all(struct.unpack(">II", header[16:])))


def audit(resources, require_audio=False):
    errors, missing_audio = [], []
    found = 0
    for theme in THEMES:
        directory = resources / "Pieces" / theme
        # Compare names verbatim even on a case-insensitive Mac volume.
        observed = {p.name: p for p in directory.glob("*") if p.is_file()}
        for color in "wb":
            for kind in "KQRBNP":
                name = f"{theme.lower()}_{color}{kind}.png"
                path = observed.get(name)
                if path is None:
                    errors.append(f"missing Pieces/{theme}/{name}")
                elif not png_header_ok(path):
                    errors.append(f"invalid PNG header: Pieces/{theme}/{name}")
                else:
                    found += 1
    audio = {p.name: p for p in (resources / "Sounds").glob("*") if p.is_file()}
    for sound in SOUNDS:
        name = sound + ".mp3"
        if name not in audio:
            missing_audio.append(name)
            if require_audio:
                errors.append(f"missing Sounds/{name}")
        elif audio[name].stat().st_size == 0:
            errors.append(f"empty Sounds/{name}")
    return found, missing_audio, errors


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--require-audio", action="store_true",
                        help="require all three custom MP3 files (release audit)")
    args = parser.parse_args()
    resources = Path(__file__).resolve().parents[2] / "App" / "Resources"
    found, absent, errors = audit(resources, args.require_audio)
    print(f"{found}/{len(THEMES) * 12} piece PNG headers found")
    if absent:
        print("Using platform fallback for absent custom audio: " + ", ".join(absent))
    for error in errors:
        print(error, file=sys.stderr)
    sys.exit(bool(errors))
