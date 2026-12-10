# Run the offline iOS tests

On a Mac with Xcode 26 or newer, select an Xcode with an installed iOS 26+ simulator runtime and at least one iPhone listed by `xcrun simctl list devices available`. Install XcodeGen (`brew install xcodegen`), then run from the checkout:

```sh
python3 scripts/ci/ios_tests.py "$HOME/Desktop/lichess-results-$(date +%Y%m%d-%H%M%S)"
```

Use a new results directory each time. The runner copies App and Tests into a temporary directory, adds a shared **Offline Tests** scheme to a copy of the existing XcodeGen Project.json, and runs the project's **Lichess Board Tests** bundle on a fresh iPhone simulator. It deletes only that temporary simulator. No credentials, real game, or existing signed-in simulator are needed. Package resolution needs network access on first use.

Open `Tests.xcresult` in Xcode to inspect failures, or read `summary.json`. A green run requires every counted test to pass with no skips, and at least as many executed cases as declared `func test…` XCTest methods. Baseline 440be42 declares 39 across seven suites; that number is an inventory, not a test result. A launch of the signed-out app alone is not test evidence. The runner saves the resolved package versions when available; upstream dependency ranges remain unchanged.

**GitHub:** Code and runner changes in pull requests execute **Offline iOS tests**. Once the workflow is on the default branch it can also be launched manually from Actions. It uses a read-only checkout, needs no repository secrets, and retains available results (including failed runs) for seven days. A failed build may not produce test results. These checks do not verify live play, hardware, VoiceOver, or Android.
