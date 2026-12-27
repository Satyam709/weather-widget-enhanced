#!/bin/sh
# Builds the installable package:
#   dist/weather-widget-enhanced-<version>.plasmoid   (versioned, for releases)
#   dist/weather-widget-enhanced.plasmoid             (stable name for .../releases/latest/download/)
#   weather.widget.plus.plasmoid                      (kept in the repo root for existing links)
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["KPlugin"]["Version"])' "$ROOT/weather.widget.plus/metadata.json")"
mkdir -p "$ROOT/dist"
OUT="$ROOT/dist/weather-widget-enhanced-$VERSION.plasmoid"
rm -f "$OUT"
( cd "$ROOT/weather.widget.plus" && zip -q -r -X "$OUT" . -x '*.swp' -x '*~' )
cp "$OUT" "$ROOT/dist/weather-widget-enhanced.plasmoid"
cp "$OUT" "$ROOT/weather.widget.plus.plasmoid"
# Sanity check: the package must be readable by kpackagetool6.
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
( cd "$TMP" && unzip -q "$OUT" && test -f metadata.json && test -f contents/ui/main.qml )
echo "built $OUT ($(du -h "$OUT" | cut -f1))"
