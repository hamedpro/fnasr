#!/bin/zsh
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
if [[ ! -f "$root/Vendor/tinyasr/Cargo.toml" ]]; then
  "$root/scripts/fetch-tinyasr.sh"
fi
export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
if ! command -v cargo >/dev/null 2>&1; then
  echo "error: cargo not found; install Rust from https://rustup.rs" >&2
  exit 1
fi
cd "$root/Vendor/tinyasr"
cargo build --release --features c-api
test -f target/release/libtinyasr.a
echo "built $root/Vendor/tinyasr/target/release/libtinyasr.a"
