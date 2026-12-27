// UI tests for the location header, picker and status placeholder.
// Run with: tests/run-qml-tests.sh
import QtQuick
import QtTest
import "../../weather.widget.plus/contents/ui" as WW

Item {
    id: root
    width: 900
    height: 500

    // ---- KI18n / widget stand-ins --------------------------------------
    function i18n(fmt) { var a = arguments; return String(fmt).replace(/%(\d+)/g, function (m, n) { return a[n] !== undefined ? a[n] : m }) }
    function i18np(s, p, n) { var a = Array.prototype.slice.call(arguments, 2); return i18n.apply(null, [n === 1 ? s : p].concat(a)) }
    function i18nc(c, fmt) { return i18n.apply(null, Array.prototype.slice.call(arguments, 1)) }
    function dbgprint(m) {}

    property var plasmoid: QtObject {
        property var configuration: ({ placeIndex: 0 })
        property int configureTriggered: 0
        function internalAction(name) { var self = this; return { trigger: function () { self.configureTriggered++ } } }
    }

    QtObject {
        id: locationService
        property var accessPoints: [
            { active: true, bssid: "aa:bb:cc:dd:ee:01", ssid: "HomeNet", signalPercent: 90, signalDbm: -55, frequency: 2412 },
            { active: false, bssid: "aa:bb:cc:dd:ee:02", ssid: "Neighbour", signalPercent: 40, signalDbm: -80, frequency: 5180 }
        ]
        property int scans: 0
        function scanWifi(cb) { scans++; cb(accessPoints, "") }
    }

    QtObject {
        id: main
        property var locationFix: null
        property bool currentPlaceIsDetected: true
        property bool locating: false
        property string locationError: ""
        property string fullRepresentationAlias: "Kreuzberg, Berlin"
        property var currentPlace: ({ timezoneShortName: "CET", identifier: "latitude=52.5&longitude=13.4&altitude=0" })
        property int timezoneType: 2
        property int placesCount: 3
        property var locationReport: []
        property int meteogramModelCount: 10
        property bool loadingError: false
        property string loadingErrorText: ""

        property int redetects: 0
        property int retries: 0
        property int added: 0
        property var navigation: []
        property var manual: null
        property bool manualRemember: false

        function getLocalTimeZone() { return "CET" }
        function redetectLocation() { redetects++ }
        function retryNow() { retries++ }
        function addCurrentLocationPlace(d) { added++ }
        function setNextPlace(initial, dir) { navigation = navigation.concat([dir]) }
        function setManualLocation(p, remember) { manual = p; manualRemember = remember }
    }

    WW.LocationHeader {
        id: header
        width: 860
        y: 0
    }

    WW.StatusPlaceholder {
        id: placeholder
        width: 860
        height: 300
        y: 60
    }

    WW.LocationPicker {
        id: picker
        width: 860
        height: 420
        y: 60
    }

    function findByText(item, text) {
        if (!item) return null
        if (item.text !== undefined && String(item.text) === text && item.visible) return item
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) {
            var f = findByText(kids[i], text)
            if (f) return f
        }
        // contentItem of delegates
        if (item.contentItem && kids.indexOf(item.contentItem) === -1) {
            var c = findByText(item.contentItem, text)
            if (c) return c
        }
        return null
    }

    function findLabelContaining(item, needle) {
        if (!item) return null
        if (item.text !== undefined && typeof item.text === "string" && item.text.indexOf(needle) !== -1 && item.visible && !item.clicked) return item
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) {
            var f = findLabelContaining(kids[i], needle)
            if (f) return f
        }
        return null
    }

    TestCase {
        name: "LocationUi"
        when: windowShown

        function init() {
            main.locationFix = null
            main.currentPlaceIsDetected = true
            main.locating = false
            main.locationError = ""
            main.placesCount = 3
            main.meteogramModelCount = 10
            main.loadingError = false
            main.currentPlace = { timezoneShortName: "CET", identifier: "latitude=52.5&longitude=13.4&altitude=0" }
            main.redetects = 0
            main.retries = 0
            main.manual = null
            main.navigation = []
            picker.visible = false
        }

        function test_header_low_confidence_ip_fix() {
            main.locationFix = { source: "ip", latitude: 52.39, longitude: 13.06, accuracy: 91714, timestamp: Date.now() - 5 * 60000 }
            wait(0)
            verify(header.lowConfidence, "IP fix is low confidence")
            var status = header.statusText()
            verify(status.indexOf("Approximate (IP address)") === 0, status)
            verify(status.indexOf("±92 km") !== -1, status)
            verify(status.indexOf("5 min ago") !== -1, status)
            verify(findByText(header, "Not here?") !== null, "correction button labelled")
        }

        function test_header_precise_and_saved_fixes() {
            main.locationFix = { source: "wifi", latitude: 52.4986, longitude: 13.403, accuracy: 40, timestamp: Date.now() }
            wait(0)
            verify(!header.lowConfidence)
            compare(header.statusText(), "Wi-Fi · ±40 m · just now")
            main.locationFix = { source: "known", latitude: 52.4986, longitude: 13.403, accuracy: 50, timestamp: Date.now(), name: "Home" }
            wait(0)
            compare(header.statusText(), "Saved for this Wi-Fi · just now", "no accuracy for saved places")
            main.locationFix = { source: "manual", pinned: true, latitude: 1, longitude: 1, accuracy: 50, timestamp: Date.now() }
            wait(0)
            verify(!header.lowConfidence, "pinned is never low confidence")
            verify(header.statusText().indexOf("Set manually") === 0)
        }

        function test_header_locating_and_errors() {
            main.locating = true
            compare(header.statusText(), "Detecting your location…")
            main.locating = false
            main.locationError = "Could not determine the location"
            compare(header.statusText(), "Could not determine the location")
            main.currentPlaceIsDetected = false
            compare(header.statusText(), "", "regular places show no location status")
        }

        function test_header_timezone_suffix() {
            main.timezoneType = 1
            compare(header.timezoneSuffix(), "UTC")
            main.timezoneType = 0
            compare(header.timezoneSuffix(), "CET")
            main.timezoneType = 2
            main.currentPlace = { timezoneShortName: "JST", identifier: "x" }
            compare(header.timezoneSuffix(), "JST")
        }

        function test_header_actions() {
            main.locationFix = { source: "ip", latitude: 52.39, longitude: 13.06, accuracy: 91714, timestamp: Date.now() }
            wait(0)
            var redetect = findByText(header, "Detect location again")
            verify(redetect, "re-detect button")
            mouseClick(redetect)
            compare(main.redetects, 1)
            var next = findByText(header, "Next Location")
            mouseClick(next)
            var prev = findByText(header, "Previous Location")
            mouseClick(prev)
            compare(main.navigation, ["+", "-"])
            var picked = 0
            header.pickLocationRequested.connect(function () { picked++ })
            mouseClick(findByText(header, "Not here?"))
            compare(picked, 1)
            main.placesCount = 1
            wait(0)
            compare(findByText(header, "Next Location"), null, "no navigation with a single place")
        }

        function test_placeholder_states() {
            compare(placeholder.state_, "ok")
            verify(!placeholder.visible)
            main.meteogramModelCount = 0
            compare(placeholder.state_, "loading")
            main.loadingError = true
            main.loadingErrorText = "No connection to the weather service"
            compare(placeholder.state_, "error")
            waitForRendering(placeholder)
            mouseClick(findByText(placeholder, "Retry now"))
            compare(main.retries, 1)
            main.currentPlace = { timezoneShortName: "", identifier: "" }
            main.locating = true
            compare(placeholder.state_, "locating")
            main.locating = false
            compare(placeholder.state_, "noLocation")
            waitForRendering(placeholder)
            mouseClick(findByText(placeholder, "Try again"))
            compare(main.redetects, 1)
            main.placesCount = 0
            compare(placeholder.state_, "noPlaces")
            waitForRendering(placeholder)
            mouseClick(findByText(placeholder, "Use my current location"))
            compare(main.added, 1)
        }

        function test_picker_open_scans_and_remember_label() {
            var before = locationService.scans
            picker.open()
            verify(picker.visible)
            compare(locationService.scans, before + 1, "fresh Wi-Fi scan on open")
            compare(picker.apCount, 2)
            verify(findLabelContaining(picker, "Remember for Wi-Fi “HomeNet”") !== null)
            picker.close()
            verify(!picker.visible)
        }

        function test_picker_choose_result_remembers() {
            picker.open()
            picker.results = [{
                location: "Kreuzberg", area: "State of Berlin", country: "Germany", countryCode: "DE",
                latitude: 52.4986, longitude: 13.403, altitude: 80, timezone: "Europe/Berlin", timezoneId: 133
            }]
            wait(50)
            var item = findByText(picker, "Kreuzberg")
            verify(item, "result row shown")
            mouseClick(item)
            verify(main.manual !== null, "manual location set")
            compare(main.manual.name, "Kreuzberg, State of Berlin")
            compare(main.manual.timezoneId, 133)
            compare(main.manualRemember, true)
            verify(!picker.visible, "closes after choosing")
        }

        function test_picker_without_wifi_cannot_remember() {
            var saved = locationService.accessPoints
            locationService.accessPoints = []
            picker.open()
            compare(picker.apCount, 0)
            picker.choose({ location: "Potsdam", area: "Brandenburg", country: "Germany", latitude: 52.3906, longitude: 13.0645, altitude: 35, timezone: "Europe/Berlin", timezoneId: 133 })
            compare(main.manualRemember, false, "cannot remember without networks")
            locationService.accessPoints = saved
        }

        function test_picker_shows_detection_report() {
            main.locationReport = [
                { id: "scan", label: "Wi-Fi scan", status: "ok", message: "5 networks nearby" },
                { id: "wifi", label: "Wi-Fi lookup (beaconDB)", status: "fail", message: "The service does not know these 5 networks" }
            ]
            picker.open()
            wait(20)
            verify(findByText(picker, "Wi-Fi lookup (beaconDB)") !== null)
            verify(findByText(picker, "The service does not know these 5 networks") !== null)
            mouseClick(findByText(picker, "Detect automatically"))
            compare(main.redetects, 1)
            verify(!picker.visible)
        }

        function test_zz_screenshots() {
            main.locationFix = { source: "ip", latitude: 52.39, longitude: 13.06, accuracy: 91714, timestamp: Date.now() - 120000 }
            main.locationReport = [
                { id: "scan", label: "Wi-Fi scan", status: "ok", message: "5 networks nearby" },
                { id: "known", label: "Saved Wi-Fi locations", status: "skipped", message: "None saved yet" },
                { id: "geoclue", label: "System location service", status: "ok", message: "±25 km" },
                { id: "wifi", label: "Wi-Fi lookup (beaconDB)", status: "fail", message: "The service does not know these 5 networks" },
                { id: "ip", label: "IP address", status: "ok", message: "Potsdam · ±252 km · 4 providers disagree by up to 504 km" }
            ]
            picker.open()
            wait(100)
            var dir = "/tmp/wwshots"
            root.grabToImage(function (r) { r.saveToFile(dir + "/qmltest-picker.png") })
            wait(100)
        }
    }
}
