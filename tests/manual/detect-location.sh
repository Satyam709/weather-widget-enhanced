#!/bin/sh
# Runs the widget's location detection outside Plasma and prints a per-source report.
#   tests/manual/detect-location.sh [--verbose] [--known <bssid>] [--google-key <key>]
cd "$(dirname "$0")" && QT_FORCE_STDERR_LOGGING=1 exec qml6 DetectLocation.qml -- "$@" 2>&1 | sed -n 's/^qml: //p'
