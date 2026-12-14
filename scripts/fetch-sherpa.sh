#!/usr/bin/env bash
# Downloads the prebuilt sherpa-onnx + onnxruntime iOS static xcframeworks into Packages/SherpaKit/Frameworks.
# Versions + SHA-256 checksums are pinned (same values as sherpa-onnx v1.13.8's Package.swift).
set -euo pipefail
cd "$(dirname "$0")/../Packages/SherpaKit/Frameworks"
fetch() { # url sha256 expected-dir
  local url=$1 sum=$2 dir=$3
  if [ -d "$dir" ]; then echo "$dir already present"; return; fi
  curl -fsSL --retry 4 -o pkg.zip "$url"
  echo "$sum  pkg.zip" | shasum -a 256 -c -
  unzip -q pkg.zip && rm pkg.zip
  test -d "$dir" || { echo "expected $dir after unzip:"; ls -la; exit 1; }
}
fetch https://github.com/k2-fsa/sherpa-onnx/releases/download/xcframework/sherpa-onnx-v1.13.8-ios-static.xcframework.zip \
  6b8e769cb153343270fdccbe92e3b3db0d1c421d67fa0989ab01fdf5b2fcf2de sherpa-onnx.xcframework
fetch https://github.com/csukuangfj/onnxruntime-libs/releases/download/v1.28.2/onnxruntime-ios-static-xcframework-1.28.2.xcframework.zip \
  2c2299acbb461d26d4bac4bc85985d40e7c7177ed6072703ae0846d88b0b4599 onnxruntime.xcframework
find . -maxdepth 3 | head -30
