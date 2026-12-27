// Renders the Location settings page outside Plasma, optionally runs
// "Detect now", and saves a screenshot.  Usage (offscreen):
//   QT_QPA_PLATFORM=offscreen qml6 ConfigLocationHarness.qml -- <out.png> [detect]
import QtQuick
import QtQuick.Controls
import "../../weather.widget.plus/contents/ui/config" as Cfg

ApplicationWindow {
    id: win
    width: 900; height: 1150; visible: true

    function i18n(fmt) { var a = arguments; return String(fmt).replace(/%(\d+)/g, function (m, n) { return a[n] !== undefined ? a[n] : m }) }
    function i18np(s, p, n) { var a = Array.prototype.slice.call(arguments, 2); return i18n.apply(null, [n === 1 ? s : p].concat(a)) }
    function i18nc(c, fmt) { return i18n.apply(null, Array.prototype.slice.call(arguments, 1)) }
    function dbgprint(m) {}

    property var plasmoid: ({
        configuration: {
            places: '[{"providerId":"om","placeIdentifier":"latitude=52.3906&longitude=13.0645&altitude=35","placeAlias":"Potsdam, Germany","timezoneID":133,"isCurrentLocation":false},{"providerId":"om","placeIdentifier":"","placeAlias":"","timezoneID":-1,"isCurrentLocation":true}]',
            qml_XHR_ALLOW_FILE_READ: false
        }
    })
    readonly property var args: Qt.application.arguments.slice(Qt.application.arguments.indexOf("--") + 1)

    Cfg.ConfigLocation {
        id: page
        anchors.fill: parent
        cfg_places: win.plasmoid.configuration.places
        cfg_locationUseGeoclue: true
        cfg_locationUseWifi: true
        cfg_locationUseIp: true
        cfg_locationRefreshMin: 15
        cfg_reloadIntervalMin: 30
        cfg_knownLocations: '[{"id":"a","name":"Home, Kreuzberg","latitude":52.4986,"longitude":13.403,"ssid":"HomeNet","bssids":["aa:bb:cc:dd:ee:01","aa:bb:cc:dd:ee:02"]}]'
    }

    Timer {
        id: shot
        interval: 1500
        onTriggered: page.grabToImage(function (r) { r.saveToFile(win.args[0]); console.log("SAVED " + win.args[0] + " places=" + page.cfg_places); Qt.quit() })
    }
    Connections {
        target: page.children.length ? null : null
    }
    Component.onCompleted: {
        if (args[1] === "detect") {
            var svc = findService(page)
            svc.finished.connect(function () { shot.start() })
            svc.detect({ force: true })
        } else {
            shot.start()
        }
    }
    function findService(item) {
        // configLocationService lives inside the page; find it by duck typing.
        var stack = [item]
        while (stack.length) {
            var it = stack.pop()
            if (it && it.detect && it.scanWifi) return it
            for (var i = 0; it && it.data && i < it.data.length; i++) stack.push(it.data[i])
        }
        return null
    }
}
