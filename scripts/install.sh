#!/bin/sh
# Installs/updates the widget for the current user and reloads Plasma.
#   scripts/install.sh            install + restart plasmashell
#   scripts/install.sh --dev      install a side-by-side copy with id
#                                 weather.widget.plus.enhanced.dev (does not
#                                 touch the live widget) and open it in a window
#   scripts/install.sh --no-restart
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PKG="$ROOT/weather.widget.plus"
MODE=live
RESTART=1
for a in "$@"; do
    case "$a" in
        --dev) MODE=dev ;;
        --no-restart) RESTART=0 ;;
        *) echo "unknown option $a" >&2; exit 2 ;;
    esac
done

if [ "$MODE" = dev ]; then
    TMP="$(mktemp -d)"
    trap 'rm -rf "$TMP"' EXIT
    cp -r "$PKG" "$TMP/pkg"
    python3 - "$TMP/pkg/metadata.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["KPlugin"]["Id"] = "weather.widget.plus.enhanced.dev"
d["KPlugin"]["Name"] = d["KPlugin"]["Name"] + " (dev)"
json.dump(d, open(p, "w"), indent=4, ensure_ascii=False)
PY
    rm -f "$TMP/pkg/metadata.desktop"
    ID=weather.widget.plus.enhanced.dev
    kpackagetool6 -t Plasma/Applet -u "$TMP/pkg" >/dev/null 2>&1 || kpackagetool6 -t Plasma/Applet -i "$TMP/pkg"
    echo "Installed $ID - run: plasmawindowed $ID"
    exit 0
fi

ID="$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["KPlugin"]["Id"])' "$PKG/metadata.json")"
kpackagetool6 -t Plasma/Applet -u "$PKG" >/dev/null 2>&1 || kpackagetool6 -t Plasma/Applet -i "$PKG"
echo "Installed $ID"
if [ "$RESTART" = 1 ]; then
    if systemctl --user is-active --quiet plasma-plasmashell.service; then
        systemctl --user restart plasma-plasmashell.service
    else
        (kquitapp6 plasmashell || true) && (kstart plasmashell >/dev/null 2>&1 &)
    fi
    echo "plasmashell restarted"
fi
