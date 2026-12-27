#!/bin/sh
# End-to-end smoke test: installs a side-by-side dev copy of the widget, runs it
# inside an invisible nested KWin session as a fresh install (no places configured,
# so the default automatic "Current location" is used) and checks that it detected
# a location, named it, loaded weather and logged no QML errors. Restores the
# plasmawindowed config afterwards.
#   tests/e2e/smoke.sh [--keep]      (--keep leaves the dev package installed)
set -eu
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ID=weather.widget.plus.enhanced.dev
CFG="$HOME/.config/plasmawindowedrc"
OUT="${TMPDIR:-/tmp}/ww-e2e"
mkdir -p "$OUT"
BACKUP=""
if [ -f "$CFG" ]; then BACKUP="$OUT/plasmawindowedrc.bak"; cp "$CFG" "$BACKUP"; fi
cleanup() {
    if [ -n "$BACKUP" ]; then cp "$BACKUP" "$CFG"; else rm -f "$CFG"; fi
    # Drop the throwaway instance's weather cache section.
    python3 - "$HOME/.cache/weather.widget.plus.enhanced/cache.ini" <<'PY' || true
import re, sys, os
p = sys.argv[1]
if os.path.exists(p):
    parts = re.split(r'(?m)^(?=\[)', open(p).read())
    open(p, "w").write("".join(x for x in parts if not x.startswith("[applet-1]")))
PY
    if [ "${1:-}" != "--keep" ]; then kpackagetool6 -t Plasma/Applet -r "$ID" >/dev/null 2>&1 || true; fi
}
trap 'cleanup "${KEEP:-}"' EXIT
[ "${1:-}" = "--keep" ] && KEEP=--keep

"$ROOT/scripts/install.sh" --dev >/dev/null
cat > "$CFG" <<CONF
[Applets][1]
immutability=1
plugin=$ID

[Applets][1][Configuration]
geometry=0,0,900,560

[Applets][1][Configuration][Appearance]
desktopMode=1

[Applets][1][Configuration][Location]
debugLogging=true
CONF

"$ROOT/scripts/headless-shot.sh" "$ID" "$OUT/smoke.png" 28 >/dev/null

python3 - "$CFG" "$OUT/smoke.log" <<'PY'
import json, re, sys, configparser
cfg_path, log_path = sys.argv[1], sys.argv[2]
text = open(cfg_path).read()
log = open(log_path, errors="replace").read()
fail = []
m = re.search(r"^places=(.*)$", text, re.M)
places = json.loads(m.group(1)) if m else []
auto = [p for p in places if p.get("isCurrentLocation")]
if not auto or "latitude=" not in auto[0].get("placeIdentifier", ""):
    fail.append("current location place has no coordinates: %r" % auto)
elif not auto[0].get("placeAlias"):
    fail.append("current location has no name")
elif int(auto[0].get("timezoneID", -1)) < 0:
    fail.append("current location has no timezone")
fix = re.search(r"^lastLocationFix=(.*)$", text, re.M)
if not fix or not json.loads(fix.group(1)).get("source"):
    fail.append("no lastLocationFix stored")
for pat in ["TypeError", "ReferenceError", "is not a function", "Cannot read property", "Cannot anchor", "Error loading"]:
    hits = [l for l in log.splitlines() if pat in l]
    if hits:
        fail.append("log contains %s: %s" % (pat, hits[0][:200]))
if "saving cacheKey" not in log:
    fail.append("weather data was never loaded (no cache save)")
if fail:
    print("SMOKE TEST FAILED"); [print(" -", f) for f in fail]; sys.exit(1)
print("SMOKE TEST PASSED: %s (%s)" % (auto[0]["placeAlias"], auto[0]["placeIdentifier"]))
PY
echo "screenshot: $OUT/smoke.png"
