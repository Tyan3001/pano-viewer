#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUTPUT_ZIP="${1:-pano-viewer-deploy.zip}"

cd "$ROOT_DIR"
rm -f "$OUTPUT_ZIP"

zip -r "$OUTPUT_ZIP" \
  index.html \
  webxr.html \
  scenes.json \
  images \
  machine-descriptions \
  -x "*/.DS_Store" ".DS_Store" "__MACOSX/*"

echo "Created $OUTPUT_ZIP"
