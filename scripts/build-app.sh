#!/bin/zsh
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
"$root/scripts/build-tinyasr.sh"
mkdir -p "$root/.build"
cd "$root"
arch="$(uname -m)"
case "$arch" in
  arm64) target="arm64-apple-macosx14.0" ;;
  *) target="x86_64-apple-macosx14.0" ;;
esac
swiftc -O -parse-as-library -swift-version 5 -target "$target" \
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
identity="$("$root/scripts/ensure-signing-identity.sh")"
kc="$HOME/Library/Application Support/FnASR/signing.keychain-db"
codesign --force --sign "$identity" --keychain "$kc" \
  --identifier com.hamedpro.fnasr \
  --requirements '=designated => identifier "com.hamedpro.fnasr" and certificate leaf[subject.CN] = "FnASR Local Signing"' \
  "$app"
echo "built $app"
codesign -d -r- "$app" 2>&1 | tail -3
