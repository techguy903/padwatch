#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="${1:-$ROOT/dist}"
ZIP_NAME="liftoff-tv-roku.zip"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

mkdir -p "$OUT_DIR"
cp "$ROOT/manifest" "$STAGE/"
cp -R "$ROOT/source" "$STAGE/source"
cp -R "$ROOT/components" "$STAGE/components"
cp -R "$ROOT/images" "$STAGE/images"

# Sideloadable packages keep channel files at the ZIP root.
(
  cd "$STAGE"
  rm -f "$OUT_DIR/$ZIP_NAME"
  zip -r -9 "$OUT_DIR/$ZIP_NAME" manifest source components images
)

ARTIFACT_DIR="/opt/cursor/artifacts"
if [[ -d "$ARTIFACT_DIR" ]]; then
  cp "$OUT_DIR/$ZIP_NAME" "$ARTIFACT_DIR/$ZIP_NAME"
fi

echo "Wrote $OUT_DIR/$ZIP_NAME"
if [[ -f "$ARTIFACT_DIR/$ZIP_NAME" ]]; then
  echo "Copied $ARTIFACT_DIR/$ZIP_NAME"
fi
