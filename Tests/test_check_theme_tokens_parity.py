"""Offline regression tests for the theme parity command (no Swift build)."""
from contextlib import redirect_stderr, redirect_stdout
import hashlib
import io
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import check_theme_tokens_parity as parity


class ThemeParityTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.fixture = Path(tmp.name) / "tokens.json"
        self.swift = Path(tmp.name) / "TactileTokens.swift"
        self.source = parity.FIXTURE.read_bytes()
        self.generated = parity.SWIFT.read_text(encoding="utf-8")
        self.fixture.write_bytes(self.source)
        self.swift.write_text(self.generated, encoding="utf-8")
        paths = patch.multiple(parity, ROOT=Path(tmp.name), FIXTURE=self.fixture, SWIFT=self.swift)
        paths.start()
        self.addCleanup(paths.stop)
        # Source archive: no local design object. Exercise the available-object
        # path separately, without depending on the developer's git history.
        lookup = patch.object(parity.subprocess, "run",
                              return_value=subprocess.CompletedProcess([], 128, stdout=b""))
        self.lookup = lookup.start()
        self.addCleanup(lookup.stop)

    def invoke(self, *args):
        out, err = io.StringIO(), io.StringIO()
        with redirect_stdout(out), redirect_stderr(err):
            rc = parity.main(list(args))
        return rc, out.getvalue(), err.getvalue()

    def fails(self, *args):
        rc, out, err = self.invoke(*args)
        self.assertEqual(rc, 1)
        self.assertEqual(out, "")
        self.assertTrue(err.startswith("theme parity:"))
        self.assertNotIn("Traceback", err)
        return err

    def test_pinned_fallback_and_emit(self):
        rc, out, err = self.invoke()
        self.assertEqual((rc, err), (0, ""))
        self.assertIn(parity.PIN, out)
        self.swift.unlink()  # --emit must not require or write the Swift file.
        self.assertEqual(self.invoke("--emit"), (0, self.generated, ""))
        self.assertFalse(self.swift.exists())

    def test_invalid_json_and_encoding(self):
        self.fixture.write_bytes(b'{\n  "color": }\n')
        self.assertIn("invalid JSON at line 2, column", self.fails("--emit"))
        self.fixture.write_bytes(b"\xff")
        self.assertIn("invalid UTF-8", self.fails())

    def test_invalid_shape_and_missing_fields(self):
        for mutate, reason in (
            (lambda t: [], "object at the document root"),
            (lambda t: {k: v for k, v in t.items() if k != "board"}, "'board'"),
            (lambda t: dict(t, motion=[]), "motion: expected an object"),
            (lambda t: dict(t, color={"light": {}}), "'dark'"),
            (lambda t: dict(t, motion={"press": {"easing": "bounce"}}), "motion.press.easing"),
            (lambda t: dict(t, motion={"reduceMotion": "none"}), "motion.reduceMotion"),
        ):
            with self.subTest(reason=reason):
                data = json.dumps(mutate(json.loads(self.source))).encode()
                self.fixture.write_bytes(data)
                # Simulate a newly pinned but malformed handoff without
                # disabling the production check or modifying tracked files.
                digest = hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest()
                with patch.object(parity, "BLOB", digest):
                    self.assertIn(reason, self.fails("--emit"))

    def test_valid_json_with_wrong_blob(self):
        self.fixture.write_bytes(self.source + b"\n")
        err = self.fails("--emit")
        self.assertIn(f"expected git blob {parity.BLOB}, got", err)
        self.lookup.assert_not_called()

    def test_available_reference_must_match(self):
        self.lookup.return_value = subprocess.CompletedProcess([], 0, stdout=self.source)
        self.assertEqual(self.invoke("--emit"), (0, self.generated, ""))
        self.assertEqual(self.lookup.call_args.args[0],
                         ["git", "show", f"{parity.PIN}:{parity.DESIGN_PATH}"])
        self.lookup.return_value = subprocess.CompletedProcess([], 0, stdout=self.source + b" ")
        self.assertIn(f"differs from {parity.PIN}:{parity.DESIGN_PATH}", self.fails("--emit"))

    def test_parity_diff_shows_actual_and_expected_declarations(self):
        self.assertIn("0xE9EEF8", self.generated)
        changed = self.generated.replace("0xE9EEF8", "0x010203", 1)
        self.swift.write_text(changed, encoding="utf-8")
        diff = self.fails()
        self.assertIn("--- TactileTokens.swift", diff)
        self.assertIn("+++ pinned token declarations", diff)
        self.assertRegex(diff, r"(?m)^-.*0x010203")
        self.assertRegex(diff, r"(?m)^\+.*0xE9EEF8")
        self.assertEqual(self.swift.read_text(encoding="utf-8"), changed)

    def test_missing_final_newline_is_an_actionable_diff(self):
        self.swift.write_text(self.generated.rstrip("\n"), encoding="utf-8")
        self.assertIn(r"\ No newline at end of file", self.fails())


if __name__ == "__main__":
    unittest.main()
