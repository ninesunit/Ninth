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
# Upstream bug (seen at b13209): libmtmd.a needs vendor/wuffs, but the script doesn't
# add libvendor-wuffs.a to the combined library -> "Undefined symbols _wuffs_image_*".
# Add it if it's missing. No-op once upstream fixes the script.
if ! grep -q 'libvendor-wuffs.a' build-xcframework.sh; then
  echo "Patching build-xcframework.sh to link libvendor-wuffs.a"
  sed -i '' 's#^\( *\)"\${base_dir}/\${build_dir}/vendor/hash/\${release_dir}/libvendor-hash.a"#&\
\1"${base_dir}/${build_dir}/vendor/wuffs/${release_dir}/libvendor-wuffs.a"#' build-xcframework.sh
  grep -n 'libvendor-' build-xcframework.sh
fi

# Only the two slices we need (iOS device + simulator); upstream defaults otherwise.
./build-xcframework.sh ios-sim ios-device

rm -rf "$OUT"
mkdir -p "$ROOT/Vendor"
cp -R build-apple/llama.xcframework "$OUT"
echo "$TAG" > "$ROOT/Vendor/llama.tag"
echo "Built $OUT"
ls -la "$OUT"
