#!/bin/zsh
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
swiftc -parse-as-library \
  Sources/FnASR/Transcript.swift Tests/run.swift \
  -o .build/FnASRTests
.build/FnASRTests
