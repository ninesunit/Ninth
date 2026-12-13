#!/usr/bin/env bash
# Packages an unsigned .xcarchive into IPAs that FlareStore can sign.
#   $1 = path to .xcarchive
#   $2 = output IPA (with widget extension)
#   $3 = output IPA without PlugIns (fallback if signing the extension fails)
#
# The app is ad-hoc signed ("-") with its entitlements so that re-signing
# services can read the requested entitlements from the binary. FlareStore
# replaces this signature with a real one when it installs the app.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
abspath() { mkdir -p "$(dirname "$1")"; echo "$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"; }
ARCHIVE="$1"; OUT="$(abspath "$2")"; OUT_LITE="$(abspath "$3")"
APP="$ARCHIVE/Products/Applications/Ninth.app"
[[ -d "$APP" ]] || { echo "No app at $APP"; exit 1; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

make_ipa() {
  local app_src="$1" out="$2" keep_plugins="$3"
  local stage="$WORK/stage-$keep_plugins"
  rm -rf "$stage"; mkdir -p "$stage/Payload"
  cp -R "$app_src" "$stage/Payload/Ninth.app"
  local app="$stage/Payload/Ninth.app"
  if [[ "$keep_plugins" != "yes" ]]; then rm -rf "$app/PlugIns"; fi

  # Sign inside-out: frameworks, extensions, then the app.
  if [[ -d "$app/Frameworks" ]]; then
    find "$app/Frameworks" -maxdepth 1 -name "*.framework" -exec codesign -f -s - {} \;
  fi
  if [[ -d "$app/PlugIns" ]]; then
    for appex in "$app"/PlugIns/*.appex; do
      codesign -f -s - --entitlements "$ROOT/NinthWidgets/NinthWidgets.entitlements" "$appex"
    done
  fi
  codesign -f -s - --entitlements "$ROOT/Ninth/Entitlements/Ninth.entitlements" "$app"
  codesign -d --entitlements - "$app" || true

  rm -f "$out"
  (cd "$stage" && zip -qry "$out" Payload)
  echo "Wrote $out ($(du -h "$out" | cut -f1))"
}

make_ipa "$APP" "$OUT" yes
make_ipa "$APP" "$OUT_LITE" no
