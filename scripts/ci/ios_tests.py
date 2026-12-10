#!/usr/bin/env python3
"""Run the shipped XCTest target on a disposable iPhone; never use a signed-in simulator."""
import json
import re
import shutil
import subprocess
import sys
import tempfile
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
APP, TESTS, SCHEME = "Lichess Board", "Lichess Board Tests", "Offline Tests"


def output(*cmd):
    return subprocess.check_output(cmd, text=True).strip()


def prepare_project(tree):
    # XcodeGen writes Info.plist and .xcodeproj; never generate them in the user's checkout.
    for name in ("App", "Tests"):
        shutil.copytree(ROOT / name, tree / name)
    spec = json.loads((ROOT / "Project.json").read_text())
    if spec["targets"][TESTS]["type"] != "bundle.unit-test":
        raise ValueError("Expected the Bitrig XCTest target in Project.json")
    spec.setdefault("schemes", {})[SCHEME] = {
        "build": {"targets": {APP: "all", TESTS: ["test"]}},
        "test": {"targets": [TESTS], "config": "Debug"},
    }
    # The test bundle has no checked-in Info.plist.
    if "info" not in spec["targets"][TESTS]:
        spec["targets"][TESTS].setdefault("settings", {}).setdefault("GENERATE_INFOPLIST_FILE", "YES")
    (tree / "CI.json").write_text(json.dumps(spec))
    return sum(len(re.findall(r"^\s*func test\w*\s*\(", path.read_text(), re.M))
               for path in (tree / "Tests").rglob("*.swift"))


def simulator_template(devices, sdk):
    # Ask the active Xcode for its devices, not a hard-coded iPhone model or UUID.
    candidates = []
    for runtime, entries in devices.items():
        match = re.fullmatch(r"com\.apple\.CoreSimulator\.SimRuntime\.iOS-(\d+)-(\d+)(?:-\d+)?", runtime)
        if not match:
            continue
        version = tuple(map(int, match.groups()))
        if not (26, 0) <= version <= sdk:
            continue
        for device in entries:
            kind = device.get("deviceTypeIdentifier", "")
            if device.get("isAvailable") and kind.startswith("com.apple.CoreSimulator.SimDeviceType.iPhone-"):
                candidates.append((version, runtime, kind))
    if not candidates:
        raise ValueError("Install an iOS 26+ simulator runtime and create an iPhone in Xcode first.")
    _, runtime, kind = max(candidates)
    return kind, runtime


def check_counts(summary, expected):
    count = summary.get("totalTestCount")
    if (expected < 1 or summary.get("result") != "Passed" or type(count) is not int
            or count < expected or summary.get("passedTests") != count):
        raise ValueError(f"Expected at least {expected} XCTest passes and no skips/failures; "
                         f"got {summary.get('passedTests')}/{count} ({summary.get('result')})")
    print(f"Passed {count}/{count} tests ({expected} XCTest methods declared).")


def main():
    if len(sys.argv) != 2:
        sys.exit("Usage: python3 scripts/ci/ios_tests.py NEW_RESULTS_DIRECTORY")
    for tool in ("xcodebuild", "xcrun", "xcodegen"):
        if not shutil.which(tool):
            sys.exit(f"Missing {tool}; use a Mac with Xcode 26+ and XcodeGen.")
    result = Path(sys.argv[1]).resolve()
    result.mkdir(parents=True, exist_ok=False)
    print(f"Results: {result}", flush=True)
    sdk = tuple(map(int, output("xcrun", "--sdk", "iphonesimulator", "--show-sdk-version").split(".")[:2]))
    devices = json.loads(output("xcrun", "simctl", "list", "devices", "available", "-j"))["devices"]
    kind, runtime = simulator_template(devices, sdk)
    print(output("xcodebuild", "-version"), output("xcodegen", "--version"), kind, runtime, sep="\n")
    with tempfile.TemporaryDirectory(prefix="lichess-ci-") as tmp:
        work = Path(tmp)
        expected = prepare_project(work)
        subprocess.run(["xcodegen", "generate", "--spec", "CI.json"], cwd=work, check=True)
        device = output("xcrun", "simctl", "create", f"Lichess CI {uuid.uuid4().hex[:8]}", kind, runtime)
        project = work / f"{APP}.xcodeproj"
        bundle = result / "Tests.xcresult"
        try:
            # A single destination, no retries: one outcome for each test.
            proc = subprocess.run(["xcodebuild", "test", "-project", str(project),
                "-scheme", SCHEME, "-destination", f"platform=iOS Simulator,id={device}",
                "-derivedDataPath", str(work / "DerivedData"), "-parallel-testing-enabled", "NO",
                "-resultBundlePath", str(bundle)], cwd=work)
            lock = project / "project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
            if lock.is_file():
                shutil.copyfile(lock, result / "Package.resolved")
            if bundle.is_dir():
                summary = json.loads(output("xcrun", "xcresulttool", "get", "test-results", "summary", "--path", str(bundle)))
                (result / "summary.json").write_text(json.dumps(summary, indent=2) + "\n")
            proc.check_returncode()
            if not bundle.is_dir():
                raise ValueError("Build command succeeded without an XCTest result bundle.")
            check_counts(summary, expected)
        finally:
            subprocess.run(["xcrun", "simctl", "delete", device], check=True)


if __name__ == "__main__":
    main()
