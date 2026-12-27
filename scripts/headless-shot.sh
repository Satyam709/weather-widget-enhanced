#!/bin/sh
# Renders an installed applet in an invisible nested KWin session and saves a
# screenshot - handy for checking the UI without touching the real desktop.
#   scripts/headless-shot.sh <applet-id> <out.png> [seconds] [WxH]
set -eu
ID="$1"; OUT="$2"; WAIT="${3:-20}"; SIZE="${4:-1100x700}"
W="${SIZE%x*}"; H="${SIZE#*x}"
INNER="$(mktemp)"
cat > "$INNER" <<SH
#!/bin/sh
QT_FORCE_STDERR_LOGGING=1 plasmawindowed "$ID" > "${OUT%.png}.log" 2>&1 &
sleep "$WAIT"
spectacle -b -n -f -o "$OUT" >/dev/null 2>&1
sleep 1
SH
chmod +x "$INNER"
unset DISPLAY
dbus-run-session -- kwin_wayland --virtual --no-lockscreen --width "$W" --height "$H" --socket wayland-ww-test --exit-with-session "$INNER" >/dev/null 2>&1 || true
rm -f "$INNER"
[ -f "$OUT" ] && echo "saved $OUT" || { echo "no screenshot"; exit 1; }
