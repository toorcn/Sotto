#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -swift-version 5 -O -whole-module-optimization -target arm64-apple-macosx15.0 -module-cache-path .build/modules Sources/{Video,Guidance,Timeline,ModelStore,Reader}.swift ThirdParty/SilentFlow/*.swift Tests/Probe.swift -o .build/probe
if [ "$#" = 0 ]; then set -- Models/example.mp4; fi
.build/probe "$@"
