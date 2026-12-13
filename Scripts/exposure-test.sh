#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build
for c in black white; do
  ffmpeg -v error -y -f lavfi -i "color=$c:s=320x240:r=25:d=2.4" -an ".build/$c.mp4"
done
ffmpeg -v error -y -i Models/short.mp4 -vf "trim=end_frame=1,tpad=stop_mode=clone:stop_duration=2.6" -an .build/rest.mp4
swiftc -swift-version 5 -O -module-cache-path .build/modules Sources/{Guidance,Timeline,Video}.swift ThirdParty/SilentFlow/*.swift Tests/Exposure.swift -o .build/exposure
.build/exposure
