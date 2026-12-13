#!/bin/bash
# Default produces a self-contained Apple Silicon app for this Mac.
set -euo pipefail
cd "$(dirname "$0")/.."
app=Sotto.app
extra=()
case "${1:-}" in
  --verify) app=.build/Verify.app; extra=(-D VERIFY Tests/Verify.swift) ;;
  --dev) app=.build/Development.app ;;
  "") ;;
  *) echo "Usage: Scripts/build.sh [--dev|--verify]" >&2; exit 2 ;;
esac
dir="$app/Contents"
mkdir -p "$dir/MacOS" "$dir/Resources" .build/modules
swiftc -swift-version 5 -O -whole-module-optimization -target arm64-apple-macosx15.0 -module-cache-path .build/modules \
  Sources/*.swift ThirdParty/SilentFlow/*.swift ${extra[@]+"${extra[@]}"} -o "$dir/MacOS/Sotto"
cp Resources/Info.plist "$dir/Info.plist"
cp Resources/Sotto.icns "$dir/Resources/"
if [[ "$app" != "Sotto.app" ]]; then
  plutil -insert SottoLocation -string "$PWD" "$dir/Info.plist"
  plutil -replace CFBundleIdentifier -string local.sotto.Check "$dir/Info.plist"
else
  localdir="$dir/Resources/Local"
  pyroot=$(.venv/bin/python -I -B -c 'import os,sys;print(os.path.realpath(sys.base_prefix))')
  mkdir -p "$localdir"/{Python/bin,Python/lib,ThirdParty}
  # APFS clone copies make repeated builds inexpensive. No links back to the checkout.
  if [[ ! -x "$localdir/Python/bin/python3.14" || ! -d "$localdir/Python/lib/python3.14/site-packages/torch" ]]; then
    cp -c "$pyroot/bin/python3.14" "$localdir/Python/bin/"
    cp -cR "$pyroot/lib/python3.14" "$localdir/Python/lib/"
    cp -cR .venv/lib/python3.14/site-packages/. "$localdir/Python/lib/python3.14/site-packages/"
  fi
  cp -cR Engine ThirdParty Models "$localdir/"
  if [[ -f NOTICES.md ]]; then cp NOTICES.md "$localdir/"; fi
  "$localdir/Python/bin/python3.14" -I -B -c 'import sys,torch,numpy; assert "/Sotto.app/" in torch.__file__ and "/Sotto.app/" in sys.prefix'
fi
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict "$app"
echo "Built $app"
