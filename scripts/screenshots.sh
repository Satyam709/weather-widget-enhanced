#!/bin/sh
# Regenerates the README screenshots in docs/screenshots/ from the real widget
# and its components, using demo data only (no real location, Wi-Fi names or
# API keys ever appear). Nothing is shown on your desktop.
#
#   scripts/screenshots.sh
#
# Needs: kpackagetool6, plasmawindowed, kwin_wayland, spectacle, qml6, python3 + Pillow.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/docs/screenshots"
RAW="$(mktemp -d)"
ID=weather.widget.plus.enhanced.dev
CFG="$HOME/.config/plasmawindowedrc"
BACKUP=""
[ -f "$CFG" ] && { BACKUP="$RAW/rc.bak"; cp "$CFG" "$BACKUP"; }
cleanup() {
    if [ -n "$BACKUP" ]; then cp "$BACKUP" "$CFG"; else rm -f "$CFG"; fi
    rm -f "$HOME/.config/plasmawindowed-appletsrc"
    kpackagetool6 -t Plasma/Applet -r "$ID" >/dev/null 2>&1 || true
    python3 - "$HOME/.cache/weather.widget.plus.enhanced/cache.ini" <<'PY' || true
import re, sys, os
p = sys.argv[1]
if os.path.exists(p):
    parts = re.split(r'(?m)^(?=\[)', open(p).read())
    open(p, "w").write("".join(x for x in parts if not x.startswith("[applet-1]")))
PY
    if [ -n "${KEEP_RAW:-}" ]; then echo "raw files kept in $RAW"; else rm -rf "$RAW"; fi
}
trap cleanup EXIT
mkdir -p "$OUT"

STYLE="QT_QPA_PLATFORMTHEME=kde QT_QUICK_CONTROLS_STYLE=org.kde.desktop"

# 1. The real widget (meteogram popup) with a demo "current location".
"$ROOT/scripts/install.sh" --dev >/dev/null
NOW_MS=$(($(date +%s) * 1000))
cat > "$CFG" <<CONF
[Applets][1]
immutability=1
plugin=$ID

[Applets][1][Configuration]
geometry=0,0,900,560

[Applets][1][Configuration][Appearance]
desktopMode=1

[Applets][1][Configuration][Location]
firstRun=false
placeIndex=0
locationUseGeoclue=false
locationUseWifi=false
locationUseIp=false
lastLocationFix={"source":"wifi","detail":"Google","latitude":52.4986,"longitude":13.403,"altitude":40,"accuracy":18,"name":"Kreuzberg, Berlin","timezone":"Europe/Berlin","timezoneID":133,"timestamp":$NOW_MS,"fingerprint":""}
places=[{"providerId":"om","placeIdentifier":"latitude=52.4986&longitude=13.403&altitude=40","placeAlias":"Kreuzberg, Berlin","timezoneID":133,"isCurrentLocation":true},{"providerId":"om","placeIdentifier":"latitude=35.6595&longitude=139.7005&altitude=38","placeAlias":"Shibuya, Tokyo","timezoneID":201},{"providerId":"om","placeIdentifier":"latitude=40.7128&longitude=-74.006&altitude=10","placeAlias":"New York, US","timezoneID":378}]

[Applets][1][Configuration][Units]
temperatureType=celsius
windSpeedType=kmh
CONF
INNER="$RAW/inner.sh"
cat > "$INNER" <<SH
#!/bin/sh
QT_SCALE_FACTOR=2 plasmawindowed $ID >"$RAW/widget.log" 2>&1 &
sleep 18
spectacle -b -n -f -o "$RAW/widget-full.png" >/dev/null 2>&1
sleep 1
SH
chmod +x "$INNER"
( unset DISPLAY; dbus-run-session -- kwin_wayland --virtual --no-lockscreen --width 2300 --height 1500 \
    --socket wayland-ww-shots --exit-with-session "$INNER" >/dev/null 2>&1 ) || true

# 2. Location UI scenes + settings page, rendered from the real components.
( cd "$ROOT/docs/screenshots/scenes" && env QT_QPA_PLATFORM=offscreen $STYLE QT_SCALE_FACTOR=2 \
    timeout 60 qml6 LocationScenes.qml -- "$RAW" >/dev/null 2>&1 ) || true
( cd "$ROOT/docs/screenshots/scenes" && env QT_QPA_PLATFORM=offscreen $STYLE QT_SCALE_FACTOR=2 \
    timeout 60 qml6 SettingsScene.qml -- "$RAW/settings.png" >/dev/null 2>&1 ) || true

# 3. Crop / frame everything for the README.
python3 "$ROOT/docs/screenshots/compose.py" "$RAW" "$OUT"
ls -la "$OUT"/*.png
