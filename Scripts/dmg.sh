#!/bin/bash
# Package only the reader, runtime and notices. No research data or local profiles.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/modules .build/release
stage=$(mktemp -d "$PWD/.build/disk.XXXXXXXX")
app="$stage/Sotto.app"
dir="$app/Contents"
runtime="$dir/Resources/Local"
mkdir -p "$dir/MacOS" "$runtime/Python/bin" "$runtime/Python/lib"
swiftc -swift-version 5 -O -whole-module-optimization -target arm64-apple-macosx15.0 -module-cache-path .build/modules Sources/*.swift ThirdParty/SilentFlow/*.swift -o "$dir/MacOS/Sotto"
cp Resources/Info.plist "$dir/"
cp Resources/Sotto.icns "$dir/Resources/"
base=$(.venv/bin/python -I -B -c 'import sys;print(sys.base_prefix)')
cp "$base/bin/python3.14" "$runtime/Python/bin/"
rsync -a --exclude='__pycache__' --exclude='*.pyc' --exclude='site-packages' "$base/lib/python3.14" "$runtime/Python/lib/"
rsync -a --exclude='__pycache__' --exclude='*.pyc' --exclude='torch/include' .venv/lib/python3.14/site-packages "$runtime/Python/lib/python3.14/"
git archive --format=tar HEAD Engine ThirdParty NOTICES.md | tar -xf - -C "$runtime"
if find "$runtime" \( -name '*.pth.tar' -o -name '*.pt' -o -name 'model.pth' -o -name '*.mp4' -o -name '*.env' -o -type l \) | grep .; then exit 1; fi
"$runtime/Python/bin/python3.14" -I -B -c 'import sys,torch,numpy; assert "/Sotto.app/" in torch.__file__ and "/Sotto.app/" in sys.prefix'
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict "$app"
ln -s /Applications "$stage/Applications"
cp Docs/Install.txt "$stage/Install.txt"
dmg=".build/release/Sotto-$(plutil -extract CFBundleShortVersionString raw "$dir/Info.plist")-macOS-arm64.dmg"
hdiutil create -ov -srcfolder "$stage" -volname "Sotto" -fs HFS+ -format UDZO "$dmg"
hdiutil verify "$dmg"
