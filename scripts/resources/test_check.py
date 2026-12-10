import struct
import tempfile
import unittest
from pathlib import Path

from check import audit, PNG_HEADER, THEMES


class SourceInventoryTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        for theme in THEMES:
            directory = self.root / "Pieces" / theme
            directory.mkdir(parents=True)
            for color in "wb":
                for kind in "KQRBNP":
                    (directory / f"{theme.lower()}_{color}{kind}.png").write_bytes(
                        PNG_HEADER + struct.pack(">I4sII", 13, b"IHDR", 1, 1))

    def test_missing_optional_audio_can_be_made_a_release_gate(self):
        count, absent, errors = audit(self.root)
        self.assertEqual((count, absent, errors), (72, ["move.mp3", "capture.mp3", "check.mp3"], []))
        self.assertEqual(audit(self.root, require_audio=True)[2],
                         [f"missing Sounds/{name}" for name in absent])

    def test_wrong_case_and_malformed_png_are_distinct(self):
        directory = self.root / "Pieces" / "Celtic"
        (directory / "celtic_wK.png").rename(directory / "celtic_wk.png")
        (directory / "celtic_bN.png").write_bytes(b"not a PNG")
        count, _, errors = audit(self.root)
        self.assertEqual(count, 70)
        self.assertEqual(set(errors), {"missing Pieces/Celtic/celtic_wK.png",
                                      "invalid PNG header: Pieces/Celtic/celtic_bN.png"})

    def test_empty_audio_is_never_silently_counted(self):
        (self.root / "Sounds").mkdir()
        (self.root / "Sounds" / "move.mp3").touch()
        self.assertEqual(audit(self.root)[2], ["empty Sounds/move.mp3"])
