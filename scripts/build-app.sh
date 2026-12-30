#!/bin/zsh
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
"$root/scripts/build-tinyasr.sh"
mkdir -p "$root/.build"
cd "$root"
swiftc -O -parse-as-library \
  Sources/FnASR/*.swift \
  -I Sources/CTinyASR/include \
  -L Vendor/tinyasr/target/release -ltinyasr -lc++ \
  -framework AppKit -framework AVFoundation -framework ApplicationServices -framework Carbon -framework Accelerate \
  -o .build/FnASR
app="$root/.build/FnASR.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp .build/FnASR "$app/Contents/MacOS/FnASR"
codesign --force --sign - "$app"
echo "built $app"
