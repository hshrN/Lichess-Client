#!/usr/bin/env bash
set -euo pipefail
if [ "$#" -ne 5 ]; then
  printf 'Usage: bash %s RUST_SOURCE RUST_BIN CACHED_CARGO_HOME TARGET_DIR NEW_TEST_COPY\n' "$0" >&2
  exit 2
fi

here=$(cd "$(dirname "$0")" && pwd -P)
source=$(cd "$1" && pwd -P)
export PATH="$(cd "$2" && pwd -P):$PATH"
export CARGO_HOME="$(cd "$3" && pwd -P)"
target="$4"
copy="$5"
mkdir -p "$target"
export CARGO_TARGET_DIR="$(cd "$target" && pwd -P)"
export CARGO_BUILD_JOBS=2
mkdir "$copy"
copy=$(cd "$copy" && pwd -P)
cp -R "$source/Cargo.toml" "$source/Cargo.lock" "$source/src" "$source/compat" "$copy/"
mkdir -p "$copy/tests/fixtures"
cp "$here"/rust_contract.rs "$copy/tests/shared_pgn_contract.rs"
cp "$here"/*.pgn "$copy/tests/fixtures/"
python3 "$here/generate.py" --check-swift --rust-output "$copy/tests/shared_pgn_cases.inc"
(
  cd "$copy"
  sha256sum Cargo.toml Cargo.lock src/pgn.rs src/lib.rs src/save.rs
  rustc --version
  cargo test --locked --offline --no-default-features --lib --test shared_pgn_contract -- --nocapture
)
