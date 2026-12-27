// Manual end-to-end check of LocationService against the real services.
// Run: tests/manual/detect-location.sh
import QtQuick
import "../../weather.widget.plus/contents/ui" as WW

Item {
    // KI18n stand-ins (normally provided by Plasma's KLocalizedContext).
    function i18n(fmt) { var a = arguments; return String(fmt).replace(/%(\d+)/g, function (m, n) { return a[n] !== undefined ? a[n] : m }) }
    function i18np(s, p, n) { return i18n(n === 1 ? s : p, n) }
    function dbgprint(msg) { if (Qt.application.arguments.indexOf("--verbose") !== -1) console.log(msg) }

    WW.LocationService {
        id: svc
        googleApiKey: Qt.application.arguments.indexOf("--google-key") !== -1 ? Qt.application.arguments[Qt.application.arguments.indexOf("--google-key") + 1] : ""
        knownLocationsJson: Qt.application.arguments.indexOf("--known") !== -1 ? '[{"id":"t","name":"Test Home","latitude":52.52,"longitude":13.405,"bssids":["' + (Qt.application.arguments[Qt.application.arguments.indexOf("--known") + 1] || "") + '"]}]' : "[]"
        onFinished: (fix, report) => {
            for (var i = 0; i < report.length; i++) {
                var r = report[i]
                console.log("  [" + r.status.toUpperCase() + "] " + r.label + (r.message ? ": " + r.message : ""))
            }
            if (fix) {
                console.log("RESULT " + JSON.stringify({ source: fix.source, name: fix.name, lat: fix.latitude, lon: fix.longitude, accuracy: Math.round(fix.accuracy), timezoneID: fix.timezoneID, detail: fix.detail }))
            } else {
                console.log("RESULT none: " + svc.lastError)
            }
            Qt.exit(fix ? 0 : 1)
        }
    }
    Component.onCompleted: svc.detect({ force: true })
    Timer { interval: 40000; running: true; onTriggered: { console.log("RESULT harness timeout"); Qt.exit(2) } }
}
