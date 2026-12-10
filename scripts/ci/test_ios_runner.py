"""Portable tests for the runner; these do not execute the iOS app."""
import io
import json
from contextlib import redirect_stdout
import tempfile
import unittest
from pathlib import Path

import ios_tests as runner


class RunnerTests(unittest.TestCase):
    def test_derived_spec_preserves_app_and_package(self):
        original = json.loads((runner.ROOT / "Project.json").read_text())
        with tempfile.TemporaryDirectory() as tmp:
            tree = Path(tmp)
            self.assertGreaterEqual(runner.prepare_project(tree), 39)
            result = json.loads((tree / "CI.json").read_text())
            self.assertEqual(result["targets"][runner.APP], original["targets"][runner.APP])
            self.assertEqual(result["packages"], original["packages"])
            self.assertEqual(result["schemes"][runner.SCHEME]["test"]["targets"], [runner.TESTS])
            self.assertTrue(any((tree / "Tests").glob("*.swift")))

    def test_runtime_uses_valid_iphone_for_selected_xcode(self):
        ios = "com.apple.CoreSimulator.SimRuntime.iOS-"
        types = "com.apple.CoreSimulator.SimDeviceType."
        def device(name, available=True):
            return {"deviceTypeIdentifier": types + name, "isAvailable": available}
        entries = {ios+"25-0": [device("iPhone-14")], ios+"27-0": [device("iPhone-18")],
                   ios+"26-0": [device("iPhone-16")],
                   ios+"26-5": [device("iPad-Air"), device("iPhone-17-Pro", False), device("iPhone-17")]}
        self.assertEqual(runner.simulator_template(entries, (26, 5)), (types+"iPhone-17", ios+"26-5"))
        with self.assertRaises(ValueError):
            runner.simulator_template({ios+"26-5": [device("iPad-Air")]}, (26, 5))

    def test_xcresult_refuses_empty_skipped_failed_partial_or_missing_execution(self):
        passed = {"result": "Passed", "totalTestCount": 39, "passedTests": 39}
        with redirect_stdout(io.StringIO()):
            runner.check_counts(passed, 39)
        for changes in ({"passedTests": 38}, {"totalTestCount": 38, "passedTests": 38},
                        {"result": "Failed"}, {"passedTests": 0, "totalTestCount": 0}):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                runner.check_counts({**passed, **changes}, 39)
        with self.assertRaises(ValueError):
            runner.check_counts({}, 39)
