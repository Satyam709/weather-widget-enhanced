// Renders the Location settings page with demo data for the README.
import QtQuick
import QtQuick.Controls
import org.kde.kirigami as Kirigami
import "../../../weather.widget.plus/contents/ui/config" as Cfg

ApplicationWindow {
    id: win
    width: 860; height: 930; visible: true
    color: Kirigami.Theme.backgroundColor

    function i18n(fmt) { var a = arguments; return String(fmt).replace(/%(\d+)/g, function (m, n) { return a[n] !== undefined ? a[n] : m }) }
    function i18np(s, p, n) { var a = Array.prototype.slice.call(arguments, 2); return i18n.apply(null, [n === 1 ? s : p].concat(a)) }
    function i18nc(c, fmt) { return i18n.apply(null, Array.prototype.slice.call(arguments, 1)) }
    function dbgprint(m) {}

    property var plasmoid: ({
        metaData: { version: "4.8.0" },
        configuration: {
            places: '[{"providerId":"om","placeIdentifier":"latitude=52.4986&longitude=13.403&altitude=40","placeAlias":"Kreuzberg, Berlin","timezoneID":133,"isCurrentLocation":true},{"providerId":"om","placeIdentifier":"latitude=35.6595&longitude=139.7005&altitude=38","placeAlias":"Shibuya, Tokyo","timezoneID":201,"isCurrentLocation":false},{"providerId":"metno","placeIdentifier":"lat=59.9139&lon=10.7522&altitude=20","placeAlias":"Oslo, Norway","timezoneID":276,"isCurrentLocation":false}]',
            qml_XHR_ALLOW_FILE_READ: false
        }
    })

    Rectangle {
        id: frame
        anchors.fill: parent
        color: Kirigami.Theme.backgroundColor
        Cfg.ConfigLocation {
            id: page
            anchors.fill: parent
            anchors.margins: Kirigami.Units.largeSpacing
            cfg_places: win.plasmoid.configuration.places
            cfg_locationUseGeoclue: true
            cfg_locationUseWifi: true
            cfg_locationUseIp: true
            cfg_locationRefreshMin: 15
            cfg_reloadIntervalMin: 30
            cfg_locationGoogleApiKey: "demo-key-not-real-0000000000"
            cfg_knownLocations: '[{"id":"a","name":"Kreuzberg, Berlin","latitude":52.4986,"longitude":13.403,"ssid":"HomeNet","bssids":["02:00:00:00:00:01","02:00:00:00:00:02","02:00:00:00:00:03","02:00:00:00:00:04"]},{"id":"b","name":"Office, Mitte","latitude":52.5208,"longitude":13.4094,"ssid":"Office-5G","bssids":["02:00:00:00:01:01","02:00:00:00:01:02"]}]'
        }
    }

    function findService(item) {
        var stack = [item]
        while (stack.length) {
            var it = stack.pop()
            if (it && it.detect && it.scanWifi) return it
            for (var i = 0; it && it.data && i < it.data.length; i++) stack.push(it.data[i])
        }
        return null
    }

    Timer {
        interval: 600; running: true
        onTriggered: {
            var svc = findService(page)
            if (svc) {
                svc.report = [
                    { id: "scan", label: "Wi-Fi scan", status: "ok", message: "7 networks nearby" },
                    { id: "known", label: "Saved Wi-Fi locations", status: "ok", message: "Kreuzberg, Berlin" }
                ]
            }
            shot.start()
        }
    }
    Timer {
        id: shot
        interval: 900
        onTriggered: frame.grabToImage(function (r) { r.saveToFile(Qt.application.arguments[Qt.application.arguments.length - 1]); Qt.quit() })
    }
}
