#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -swift-version 5 -O -module-cache-path .build/modules Sources/Timeline.swift Sources/Guidance.swift Sources/Bindings.swift Sources/WordScore.swift Sources/Corrections.swift Tests/TimeTests.swift -o .build/time-tests
.build/time-tests
.venv/bin/python -I -B Tests/test_worker.py
if [[ "${1:-}" == --full ]]; then
  Scripts/probe.sh Models/{short,outcome,walk,hour,example}.mp4
  .venv/bin/python -I -B Tests/Training.py
fi
swiftc -swift-version 5 -O -module-cache-path .build/modules Sources/{WordScore,VisualLearning,Reader,ModelStore,Timeline}.swift Tests/VisualPairs.swift -o .build/visual-pairs
.build/visual-pairs
if [[ "${1:-}" == --full ]]; then
  .venv/bin/python -I -B Tests/VisualUpdate.py
  isolated=$(mktemp -d "$PWD/.build/training.XXXXXXXX")
  mkdir "$isolated/isolated-training-home"
  HOME="$isolated/isolated-training-home" .build/visual-pairs --gpu
fi
