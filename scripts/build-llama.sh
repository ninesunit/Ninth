#!/usr/bin/env bash
# Builds llama.xcframework (iOS device + iOS simulator slices) from source at the
# pinned tag in scripts/llama-version.txt, into Vendor/llama.xcframework.
#
# Why from source: the prebuilt release zip only ships macOS + iOS device slices,
# so the app could not be built for the simulator to run unit tests in CI.
# CI caches the result by tag, so this only runs when the tag changes.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TAG="$(tr -d '[:space:]' < "$ROOT/scripts/llama-version.txt")"
OUT="$ROOT/Vendor/llama.xcframework"

if [[ -d "$OUT" && -f "$ROOT/Vendor/llama.tag" && "$(cat "$ROOT/Vendor/llama.tag")" == "$TAG" ]]; then
  echo "llama.xcframework $TAG already present, skipping build."
  exit 0
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "Cloning llama.cpp $TAG..."
git clone --depth 1 --branch "$TAG" https://github.com/ggml-org/llama.cpp "$WORK/llama.cpp"

cd "$WORK/llama.cpp"
# Only the two slices we need (iOS device + simulator); upstream defaults otherwise.
./build-xcframework.sh ios-sim ios-device

rm -rf "$OUT"
mkdir -p "$ROOT/Vendor"
cp -R build-apple/llama.xcframework "$OUT"
echo "$TAG" > "$ROOT/Vendor/llama.tag"
echo "Built $OUT"
ls -la "$OUT"
