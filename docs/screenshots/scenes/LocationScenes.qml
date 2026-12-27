// Renders README screenshots of the location UI from the real components,
// fed with demo data (no real location, network names or keys).
//   scripts/screenshots.sh   (renders all scenes into docs/screenshots/)
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import "../../../weather.widget.plus/contents/ui" as WW

QQC2.ApplicationWindow {
    id: win
    width: 900
    height: 560
    visible: true
    color: "transparent"

    readonly property string outDir: Qt.application.arguments[Qt.application.arguments.length - 1]

    // ---- KI18n / widget stand-ins --------------------------------------
    function i18n(fmt) { var a = arguments; return String(fmt).replace(/%(\d+)/g, function (m, n) { return a[n] !== undefined ? a[n] : m }) }
    function i18np(s, p, n) { var a = Array.prototype.slice.call(arguments, 2); return i18n.apply(null, [n === 1 ? s : p].concat(a)) }
    function i18nc(c, fmt) { return i18n.apply(null, Array.prototype.slice.call(arguments, 1)) }
    function dbgprint(m) {}

    property var plasmoid: QtObject {
        property var configuration: ({ placeIndex: 0 })
        function internalAction(name) { return { trigger: function () {} } }
    }

    QtObject {
        id: locationService
        property var accessPoints: [
            { active: true, bssid: "02:00:00:00:00:01", ssid: "HomeNet", signalPercent: 92, signalDbm: -54, frequency: 5180 },
            { active: false, bssid: "02:00:00:00:00:02", ssid: "HomeNet", signalPercent: 80, signalDbm: -60, frequency: 2412 },
            { active: false, bssid: "02:00:00:00:00:03", ssid: "Neighbour", signalPercent: 40, signalDbm: -80, frequency: 2437 }
        ]
        function scanWifi(cb) { cb(accessPoints, "") }
    }

    QtObject {
        id: main
        property var locationFix: null
        property bool currentPlaceIsDetected: true
        property bool locating: false
        property string locationError: ""
        property string fullRepresentationAlias: "Kreuzberg, Berlin"
        property var currentPlace: ({ timezoneShortName: "CET", identifier: "latitude=52.4986&longitude=13.403&altitude=40" })
        property int timezoneType: 2
        property int placesCount: 3
        property var locationReport: []
        property int meteogramModelCount: 0
        property bool loadingError: false
        property string loadingErrorText: ""
        function getLocalTimeZone() { return "CET" }
        function redetectLocation() {}
        function retryNow() {}
        function addCurrentLocationPlace(d) {}
        function setNextPlace(i, d) {}
        function setManualLocation(p, r) {}
    }

    // Popup-like card
    Rectangle {
        id: card
        anchors.fill: parent
        color: Kirigami.Theme.backgroundColor
        radius: 10

        WW.LocationHeader {
            id: header
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Kirigami.Units.largeSpacing
        }

        WW.StatusPlaceholder {
            id: placeholder
            anchors.top: header.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            visible: false
        }

        WW.LocationPicker {
            id: picker
            anchors.fill: parent
            anchors.margins: Kirigami.Units.largeSpacing
            radius: 6
        }
    }

    readonly property var demoResults: [
        { location: "Shibuya", area: "Tokyo", country: "Japan", countryCode: "JP", latitude: 35.6595, longitude: 139.7005, altitude: 38, timezone: "Asia/Tokyo", timezoneId: -1 },
        { location: "Shibuya", area: "Shibuya-ku, Tokyo", country: "Japan", countryCode: "JP", latitude: 35.6640, longitude: 139.6982, altitude: 40, timezone: "Asia/Tokyo", timezoneId: -1 },
        { location: "Shibuya Station", area: "Tokyo", country: "Japan", countryCode: "JP", latitude: 35.6581, longitude: 139.7017, altitude: 16, timezone: "Asia/Tokyo", timezoneId: -1 },
        { location: "Shibuyamachi", area: "Saitama", country: "Japan", countryCode: "JP", latitude: 35.8590, longitude: 139.6430, altitude: 12, timezone: "Asia/Tokyo", timezoneId: -1 }
    ]

    readonly property var demoReport: [
        { id: "scan", label: "Wi-Fi scan", status: "ok", message: "7 networks nearby" },
        { id: "known", label: "Saved Wi-Fi locations", status: "skipped", message: "None of the 2 saved places match" },
        { id: "geoclue", label: "System location service", status: "ok", message: "±25 km" },
        { id: "wifi", label: "Wi-Fi lookup (Google)", status: "ok", message: "±18 m" },
        { id: "ip", label: "IP address", status: "ok", message: "Potsdam · ±45 km · 3 of 4 providers agree" }
    ]

    function shot(name, next, waitMs) {
        delay.interval = waitMs || 700
        delay.callback = function () {
            card.grabToImage(function (r) {
                r.saveToFile(outDir + "/" + name + ".png")
                console.log("saved " + name)
                next()
            })
        }
        delay.restart()
    }

    Timer {
        id: delay
        property var callback
        interval: 700
        onTriggered: callback()
    }

    function sceneReport() {
        main.locationFix = { source: "wifi", latitude: 52.4986, longitude: 13.403, accuracy: 18, timestamp: Date.now(), name: "Kreuzberg, Berlin", detail: "Google" }
        main.locationReport = demoReport
        picker.open()
        shot("location-report", scenePicker)
    }

    function scenePicker() {
        main.fullRepresentationAlias = "Potsdam-Mittelmark, Brandenburg"
        main.locationFix = { source: "ip", latitude: 52.12, longitude: 12.6, accuracy: 45000, timestamp: Date.now() - 120000 }
        picker.open()
        picker.results = demoResults
        // Typing triggers the real (public) place search; demo results show
        // until it answers.
        var field = findField(picker)
        if (field) field.text = "Shibuya"
        shot("location-picker", sceneHeader, 3000)
    }

    function sceneHeader() {
        picker.close()
        win.width = 600
        win.height = 340
        main.placesCount = 1
        main.fullRepresentationAlias = "Locating…"
        main.locationFix = null
        placeholder.visible = true
        main.currentPlace = { timezoneShortName: "", identifier: "" }
        main.locating = true
        shot("state-locating", sceneError)
    }

    function sceneError() {
        main.locating = false
        main.fullRepresentationAlias = "Kreuzberg, Berlin"
        main.locationFix = { source: "known", latitude: 52.4986, longitude: 13.403, accuracy: 50, timestamp: Date.now(), name: "Kreuzberg, Berlin" }
        main.currentPlace = { timezoneShortName: "CET", identifier: "latitude=52.4986&longitude=13.403&altitude=40" }
        main.loadingError = true
        main.loadingErrorText = "No connection to the weather service"
        shot("state-error", sceneNoPlaces)
    }

    function sceneNoPlaces() {
        main.loadingError = false
        main.placesCount = 0
        main.currentPlaceIsDetected = false
        main.fullRepresentationAlias = "No location configured"
        main.currentPlace = { timezoneShortName: "", identifier: "" }
        shot("state-empty", function () { Qt.quit() })
    }

    function findField(item) {
        if (!item) return null
        if (item.placeholderText !== undefined && item.echoMode !== undefined) return item
        for (var i = 0; i < item.children.length; i++) {
            var f = findField(item.children[i])
            if (f) return f
        }
        return null
    }

    Component.onCompleted: Qt.callLater(sceneReport)
}
