#!/bin/zsh
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
"$root/scripts/build-app.sh"
pkill -x FnASR 2>/dev/null || true
rm -rf /Applications/FnASR.app
cp -R "$root/.build/FnASR.app" /Applications/FnASR.app
open /Applications/FnASR.app
echo "installed /Applications/FnASR.app"
