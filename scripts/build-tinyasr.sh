#!/bin/zsh
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
if [[ ! -f "$root/Vendor/tinyasr/Cargo.toml" ]]; then
  "$root/scripts/fetch-tinyasr.sh"
fi
source "$HOME/.cargo/env"
cd "$root/Vendor/tinyasr"
cargo build --release --features c-api
test -f target/release/libtinyasr.a
echo "built $root/Vendor/tinyasr/target/release/libtinyasr.a"
