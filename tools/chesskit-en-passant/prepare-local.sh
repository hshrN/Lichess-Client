#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -ne 3 ]; then
  printf 'Usage: bash %s APP_CHECKOUT CHESSKIT_CHECKOUT NEW_OUTPUT_DIR\n' "$0" >&2
  exit 2
fi

app=$(cd "$1" && pwd -P)
chesskit=$(cd "$2" && pwd -P)
tool=$(cd "$(dirname "$0")" && pwd -P)
output="$3"
revision=44ef7a1aa9da25bf0a9606a8960591a4dde3fad2

git -C "$chesskit" cat-file -e "$revision^{commit}"
git -C "$app" cat-file -e HEAD:Tests/ChessOfflineRuleContractTests.swift
git -C "$app" cat-file -e HEAD:tools/chesskit-en-passant/ChessKit-0.17.0-en-passant.patch
mkdir "$output"
output=$(cd "$output" && pwd -P)
git -C "$app" archive --format=tar HEAD | tar -xf - -C "$output"
dep="$output/Vendor/ChessKit"
mkdir -p "$dep"
git -C "$chesskit" archive --format=tar "$revision" | tar -xf - -C "$dep"
test -f "$dep/LICENSE"
test -f "$dep/Package.swift"

(
  cd "$dep"
  export GIT_CEILING_DIRECTORIES="$(dirname "$dep")"
  git apply --check "$tool/ChessKit-0.17.0-en-passant.patch"
  git apply "$tool/ChessKit-0.17.0-en-passant.patch"
)

python3 - "$output/Project.json" <<'PY'
import json
from pathlib import Path
import sys

path = Path(sys.argv[1])
project = json.loads(path.read_text())
packages = project["packages"]
assert "chesskit-app/chesskit-swift" in packages["ChessKit"]["url"]
packages["ChessKit"] = {"path": "Vendor/ChessKit"}
path.write_text(json.dumps(project, indent=2) + "\n")
PY

printf 'Prepared a patched build copy: %s\nRun the normal XcodeGen/Bitrig test flow there. No original checkout changed.\n' "$output"
