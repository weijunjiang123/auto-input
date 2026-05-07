#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APPCAST_STAGE_DIR="$ROOT_DIR/.build/appcast"
DMG_PATH="${DMG_PATH:-}"
PRIVATE_KEY_FILE="${PRIVATE_KEY_FILE:-}"
DOWNLOAD_URL_PREFIX="${DOWNLOAD_URL_PREFIX:-}"

if [[ -z "$DMG_PATH" ]]; then
  echo "DMG_PATH is required." >&2
  exit 1
fi

if [[ ! -f "$DMG_PATH" ]]; then
  echo "Missing DMG: $DMG_PATH" >&2
  exit 1
fi

if [[ -z "${SPARKLE_PRIVATE_KEY:-}" && -z "$PRIVATE_KEY_FILE" ]]; then
  echo "SPARKLE_PRIVATE_KEY or PRIVATE_KEY_FILE is required." >&2
  exit 1
fi

GENERATE_APPCAST="$(
  find "$ROOT_DIR/.build" -path "*/Sparkle/bin/generate_appcast" -type f 2>/dev/null | head -n 1
)"

if [[ -z "$GENERATE_APPCAST" ]]; then
  echo "Could not find Sparkle generate_appcast under .build." >&2
  echo "Run swift build first so SwiftPM downloads Sparkle's artifact bundle." >&2
  exit 1
fi

rm -rf "$APPCAST_STAGE_DIR"
mkdir -p "$APPCAST_STAGE_DIR" "$DIST_DIR"
cp "$DMG_PATH" "$APPCAST_STAGE_DIR/$(basename "$DMG_PATH")"

if [[ -z "$PRIVATE_KEY_FILE" ]]; then
  PRIVATE_KEY_FILE="$ROOT_DIR/.build/sparkle_ed_private_key"
  printf "%s" "$SPARKLE_PRIVATE_KEY" > "$PRIVATE_KEY_FILE"
  chmod 600 "$PRIVATE_KEY_FILE"
fi

GENERATE_ARGS=(--ed-key-file "$PRIVATE_KEY_FILE")
if [[ -n "$DOWNLOAD_URL_PREFIX" ]]; then
  GENERATE_ARGS+=(--download-url-prefix "$DOWNLOAD_URL_PREFIX")
fi

"$GENERATE_APPCAST" "${GENERATE_ARGS[@]}" "$APPCAST_STAGE_DIR"
cp "$APPCAST_STAGE_DIR/appcast.xml" "$DIST_DIR/appcast.xml"
echo "$DIST_DIR/appcast.xml"
