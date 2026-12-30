#!/bin/zsh
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
rev="$(tr -d '[:space:]' < "$root/Vendor/tinyasr.rev")"
dest="$root/Vendor/tinyasr"
if [[ -d "$dest/.git" ]]; then
  git -C "$dest" fetch --depth 1 origin "$rev"
  git -C "$dest" checkout --force "$rev"
else
  rm -rf "$dest"
  git clone --filter=blob:none --sparse https://github.com/dkaraush/tinyasr.git "$dest"
  git -C "$dest" sparse-checkout set --no-cone '/Cargo.toml' '/Cargo.lock' '/LICENSE' '/src/' '/include/'
  git -C "$dest" fetch --depth 1 origin "$rev"
  git -C "$dest" checkout --force "$rev"
fi
