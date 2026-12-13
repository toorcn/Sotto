#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export PATH="$HOME/.local/bin:/opt/homebrew/bin:$PATH"
if [[ "$(uname -s)" != Darwin || "$(uname -m)" != arm64 ]]; then
  echo "Sotto requires an Apple Silicon Mac running a native arm64 session."
  exit 1
fi
for tool in swiftc uv ffmpeg; do
  if ! command -v "$tool" >/dev/null; then
    echo "Missing $tool. See the prerequisites in README.md."
    exit 1
  fi
done
echo "Sotto builds locally and fetches research-only models and example clips."
echo "See NOTICES.md for terms. Allow several GB of free space."
./Scripts/setup.sh
echo "Ready. Open Sotto.app in this folder."
