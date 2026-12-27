#!/bin/sh
# Runs the QML UI tests (tests/qml/tst_*.qml) headlessly with Qt 6's runner.
cd "$(dirname "$0")/qml" && mkdir -p /tmp/wwshots && \
QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-offscreen}" exec /usr/lib/qt6/bin/qmltestrunner -input . "$@"
