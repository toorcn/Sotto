#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -swift-version 5 -O -module-cache-path .build/modules Sources/Timeline.swift Sources/Guidance.swift Sources/Bindings.swift Sources/WordScore.swift Tests/TimeTests.swift -o .build/time-tests
.build/time-tests
.venv/bin/python -I -B Tests/test_worker.py
if [[ "${1:-}" == --full ]]; then
  Scripts/probe.sh Models/{short,outcome,walk,hour,example}.mp4
  .venv/bin/python -I -B Tests/Training.py
fi
