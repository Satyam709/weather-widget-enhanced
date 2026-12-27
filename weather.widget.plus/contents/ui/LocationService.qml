/*
 * Works out the device's current location from several sources and turns it
 * into a named place. Used by main.qml (automatic "current location" places)
 * and by the configuration page (detection + diagnostics).
 *
 * Order of work for detect():
 *   1. Scan Wi-Fi (nmcli). If the networks match a location the user saved,
 *      use it straight away - no network requests at all.
 *   2. Otherwise ask, in parallel: GeoClue, a Wi-Fi geolocation service
 *      (beaconDB by default) and several IP geolocation providers.
 *   3. Pick the best candidate (see LocationEngine.chooseBestFix) and
 *      reverse-geocode it to a readable name.
 */
import QtQuick
import org.kde.plasma.plasma5support as Plasma5Support
import "../code/location-engine.js" as LocationEngine
import "../code/timezoneData.js" as TZ

Item {
    id: service

    // ---- configuration --------------------------------------------------
    property bool useGeoclue: true
    property bool useWifi: true
    property bool useIp: true
    property string wifiServiceUrl: ""
    property string googleApiKey: ""         // optional: Google Geolocation API (best Wi-Fi coverage)
    property string knownLocationsJson: "[]"
    property string language: Qt.locale().name
    property int timeoutMs: 15000
    property string userAgent: "weather-widget-plus-enhanced/5.0 (KDE Plasma weather applet)"

    // ---- state ----------------------------------------------------------
    readonly property bool busy: session > 0 && !finalized
    property var accessPoints: []          // last Wi-Fi scan
    property var report: []                // per-source diagnostics of the last run
    property var lastFix: null
    property string lastError: ""

    signal finished(var fix, var report)

    // ---- internals ------------------------------------------------------
    property int session: 0
    property bool finalized: true
    property bool selecting: false       // best candidate being chosen; late results are ignored
    property var candidates: []
    property var pending: ({})
    property var options: ({})
    property var reverseCache: ({})
    property var scanCallbacks: []
    property bool scanRunning: false

    readonly property string effectiveWifiUrl: wifiServiceUrl.trim().length > 0 ? wifiServiceUrl.trim() : LocationEngine.DEFAULT_WIFI_SERVICE_URL
    readonly property string scanCommand: "LC_ALL=C " + LocationEngine.NMCLI_WIFI_COMMAND

    function log(msg) {
        if (typeof dbgprint === "function") {
            dbgprint("[location] " + msg)
        }
    }

    function setReport(id, label, status, message, fix) {
        if (selecting) {
            return
        }
        var r = report.slice()
        var entry = { id: id, label: label, status: status, message: message || "" }
        if (fix) {
            entry.latitude = fix.latitude
            entry.longitude = fix.longitude
            entry.accuracy = fix.accuracy
        }
        var replaced = false
        for (var i = 0; i < r.length; i++) {
            if (r[i].id === id) {
                r[i] = entry
                replaced = true
            }
        }
        if (!replaced) {
            r.push(entry)
        }
        report = r
    }

    // ---- HTTP -----------------------------------------------------------
    function request(method, url, body, headers, timeout, callback) {
        var xhr = new XMLHttpRequest()
        var called = false
        function done(status, text) {
            if (called) {
                return
            }
            called = true
            callback(status, text)
        }
        try {
            xhr.timeout = timeout
            xhr.open(method, url)
            for (var h in headers) {
                try {
                    xhr.setRequestHeader(h, headers[h])
                } catch (e) {
                    log("header " + h + " rejected: " + e)
                }
            }
            xhr.ontimeout = function () { done(0, "timeout") }
            xhr.onerror = function () { done(0, "network error") }
            xhr.onreadystatechange = function () {
                if (xhr.readyState === XMLHttpRequest.DONE) {
                    done(xhr.status, xhr.responseText || "")
                }
            }
            xhr.send(body === undefined ? null : body)
        } catch (e) {
            done(0, String(e))
        }
        return xhr
    }

    // ---- Wi-Fi scan -----------------------------------------------------
    Plasma5Support.DataSource {
        id: executable
        engine: "executable"
        connectedSources: []
        onNewData: (sourceName, data) => {
            disconnectSource(sourceName)
            service.scanRunning = false
            var exitCode = data["exit code"]
            var aps = exitCode === 0 ? LocationEngine.parseNmcliWifiList(data["stdout"] || "") : []
            service.accessPoints = aps
            var cbs = service.scanCallbacks
            service.scanCallbacks = []
            var err = exitCode === 0 ? "" : (exitCode === 127 ? "nmcli not found" : ("nmcli failed (" + exitCode + ")"))
            for (var i = 0; i < cbs.length; i++) {
                cbs[i](aps, err)
            }
        }
    }

    Timer {
        id: scanTimeout
        interval: 6000
        onTriggered: {
            if (!service.scanRunning) {
                return
            }
            service.scanRunning = false
            executable.disconnectSource(service.scanCommand)
            var cbs = service.scanCallbacks
            service.scanCallbacks = []
            for (var i = 0; i < cbs.length; i++) {
                cbs[i](service.accessPoints || [], "Wi-Fi scan timed out")
            }
        }
    }

    function scanWifi(callback) {
        scanCallbacks.push(callback)
        if (scanRunning) {
            return
        }
        scanRunning = true
        scanTimeout.restart()
        executable.connectSource(scanCommand)
    }

    // ---- reverse geocoding ----------------------------------------------
    // accuracy (m) decides the level of detail: neighbourhood for precise fixes,
    // town / district for coarse (IP-level) ones.
    function reverseGeocode(lat, lon, callback, accuracy) {
        var coarse = Number(accuracy) > 10000
        var key = LocationEngine.roundTo(lat, 3) + "," + LocationEngine.roundTo(lon, 3) + "," + language + (coarse ? ",c" : "")
        if (reverseCache[key]) {
            callback(reverseCache[key])
            return
        }
        var geocoders = LocationEngine.REVERSE_GEOCODERS
        function attempt(i) {
            if (i >= geocoders.length) {
                callback(null)
                return
            }
            var g = geocoders[i]
            var headers = { "Accept": "application/json" }
            if (g.needsUserAgent) {
                headers["User-Agent"] = userAgent
            }
            request("GET", g.url(lat, lon, language, coarse ? 10 : 14), undefined, headers, 6000, function (status, text) {
                var name = (status === 200) ? LocationEngine.parseReverseGeocode(g.id, text, coarse) : null
                if (name) {
                    name.geocoder = g.id
                    var c = reverseCache
                    c[key] = name
                    reverseCache = c
                    callback(name)
                } else {
                    log("reverse geocoder " + g.id + " failed: " + status)
                    attempt(i + 1)
                }
            })
        }
        attempt(0)
    }

    // ---- detection --------------------------------------------------------
    // opts: { previousFix, previousFingerprint, force }
    function detect(opts) {
        if (busy) {
            log("detect() ignored - already running")
            return false
        }
        session++
        finalized = false
        selecting = false
        candidates = []
        pending = {}
        options = opts || {}
        report = []
        lastError = ""
        var mySession = session
        log("detect start #" + mySession)

        setReport("scan", i18n("Wi-Fi scan"), "pending", "")
        scanWifi(function (aps, err) {
            if (mySession !== session || finalized) {
                return
            }
            var lae = 0
            for (var i = 0; i < aps.length; i++) {
                if (LocationEngine.isLocallyAdministeredMac(aps[i].bssid)) lae++
            }
            if (err) {
                setReport("scan", i18n("Wi-Fi scan"), "fail", err)
            } else {
                setReport("scan", i18n("Wi-Fi scan"), aps.length > 0 ? "ok" : "fail",
                          aps.length > 0 ? i18np("%1 network nearby", "%1 networks nearby", aps.length) : i18n("No Wi-Fi networks visible"))
            }

            // 1. Remembered locations
            var known = LocationEngine.parseKnownLocations(knownLocationsJson)
            var match = LocationEngine.matchKnownLocation(known, aps)
            if (match) {
                var e = match.entry
                setReport("known", i18n("Saved Wi-Fi locations"), "ok", e.name)
                addCandidate({
                    source: "known",
                    latitude: e.latitude,
                    longitude: e.longitude,
                    altitude: e.altitude || 0,
                    accuracy: LocationEngine.DEFAULT_ACCURACY.known,
                    name: e.name,
                    timezone: e.timezone || "",
                    timezoneID: e.timezoneID,
                    knownId: e.id,
                    detail: match.via === "bssid" ? i18np("%1 matching network", "%1 matching networks", match.matched.length) : i18n("matched by network name")
                })
                finalize()
                return
            }
            setReport("known", i18n("Saved Wi-Fi locations"), "skipped",
                      known.length > 0 ? i18n("None of the %1 saved places match", known.length) : i18n("None saved yet"))

            // Nothing changed since the last precise fix: reuse it.
            var prev = options.previousFix
            var fp = LocationEngine.wifiFingerprint(aps)
            if (!options.force && prev && fp && options.previousFingerprint &&
                    LocationEngine.fingerprintSimilarity(fp, options.previousFingerprint) >= 0.6 &&
                    prev.accuracy <= LocationEngine.PRECISE_ACCURACY_M &&
                    (Date.now() - (prev.timestamp || 0)) < 6 * 3600 * 1000) {
                setReport("reuse", i18n("Previous location"), "ok", i18n("Same Wi-Fi networks as before"))
                var reused = JSON.parse(JSON.stringify(prev))
                reused.fingerprint = fp
                addCandidate(reused)
                finalize()
                return
            }

            // 2. Network sources in parallel, with their own deadline
            deadline.restart()
            startGeoclue(mySession)
            startWifiLookup(mySession, aps, lae)
            startIpLookup(mySession)
            checkDone()
        })
        return true
    }

    function addCandidate(fix) {
        if (selecting) {
            return
        }
        var c = candidates.slice()
        c.push(fix)
        candidates = c
    }

    function begin(id) {
        var p = pending
        p[id] = true
        pending = p
    }

    function end(id, mySession) {
        if (mySession !== session) {
            return
        }
        var p = pending
        delete p[id]
        pending = p
        checkDone()
    }

    function checkDone() {
        if (finalized) {
            return
        }
        for (var k in pending) {
            return
        }
        finalize()
    }

    // -- GeoClue
    Loader {
        id: geoclueLoader
        active: false
        asynchronous: false
        property int forSession: 0
        onStatusChanged: {
            if (status === Loader.Error) {
                service.setReport("geoclue", i18n("System location service"), "fail", i18n("QtPositioning is not installed"))
                active = false
                service.end("geoclue", forSession)
            }
        }
    }

    Connections {
        target: geoclueLoader.item
        ignoreUnknownSignals: true
        function onLocated(latitude, longitude, accuracy, altitude) {
            var s = geoclueLoader.forSession
            var fix = { source: accuracy <= 50 ? "gps" : "geoclue", latitude: latitude, longitude: longitude, accuracy: accuracy, altitude: altitude, detail: "GeoClue" }
            if (s === service.session) {
                service.addCandidate(fix)
                service.setReport("geoclue", i18n("System location service"), "ok", LocationEngine.formatAccuracy(accuracy), fix)
            }
            Qt.callLater(function () { geoclueLoader.active = false })
            service.end("geoclue", s)
        }
        function onFailed(message) {
            var s = geoclueLoader.forSession
            if (s === service.session) {
                service.setReport("geoclue", i18n("System location service"), "fail", message)
            }
            Qt.callLater(function () { geoclueLoader.active = false })
            service.end("geoclue", s)
        }
    }

    function startGeoclue(mySession) {
        if (!useGeoclue) {
            setReport("geoclue", i18n("System location service"), "skipped", i18n("Disabled"))
            return
        }
        begin("geoclue")
        setReport("geoclue", i18n("System location service"), "pending", "")
        geoclueLoader.forSession = mySession
        geoclueLoader.active = false
        geoclueLoader.setSource("GeoClueSource.qml", { listenMs: Math.max(3000, timeoutMs - 7000) })
        geoclueLoader.active = true
    }

    // -- Wi-Fi geolocation services: Google (if a key is set), then the
    //    configured Ichnaea service (beaconDB by default) as a fallback.
    function wifiServices() {
        var list = []
        var key = googleApiKey.trim()
        if (key.length > 0) {
            list.push({ name: "Google", url: LocationEngine.googleGeolocateUrl(key) })
        }
        var custom = effectiveWifiUrl
        if (list.length === 0 || !LocationEngine.isGoogleUrl(custom)) {
            list.push({ name: LocationEngine.wifiServiceName(custom), url: custom })
        }
        return list
    }

    function wifiErrorText(kind, apCount, locallyAdministered) {
        switch (kind) {
        case "notFound":
            var msg = i18n("The service does not know these %1 networks", apCount)
            if (locallyAdministered > 0 && locallyAdministered === apCount) {
                msg += " " + i18n("(they use private/virtual MAC addresses, which public databases rarely map)")
            }
            return msg
        case "keyInvalid": return i18n("The API key is not valid")
        case "apiDisabled": return i18n("The Geolocation API is not enabled for this key's Google Cloud project")
        case "billing": return i18n("Billing must be enabled on the key's Google Cloud project (lookups stay within the free tier)")
        case "keyRestricted": return i18n("The API key is restricted and may not call the Geolocation API")
        case "quota": return i18n("Lookup limit reached - try again later")
        case "denied": return i18n("Access denied - check the API key")
        case "network": return i18n("No response from the service")
        }
        return i18n("The lookup failed")
    }

    function startWifiLookup(mySession, aps, locallyAdministered) {
        var services = wifiServices()
        if (!useWifi) {
            setReport("wifi", i18n("Wi-Fi lookup"), "skipped", i18n("Disabled"))
            return
        }
        if (!LocationEngine.buildWifiGeolocateRequest(aps)) {
            setReport("wifi", i18n("Wi-Fi lookup"), "skipped", i18n("Needs at least two visible Wi-Fi networks"))
            return
        }
        begin("wifi")
        var failures = []
        function attempt(i) {
            if (mySession !== session) {
                return
            }
            if (i >= services.length) {
                setReport("wifi", i18n("Wi-Fi lookup (%1)", services.map(function (x) { return x.name }).join(", ")), "fail", failures.join(" · "))
                end("wifi", mySession)
                return
            }
            var svc = services[i]
            var label = i18n("Wi-Fi lookup (%1)", svc.name)
            var body = LocationEngine.buildGeolocateRequestFor(svc.url, aps)
            setReport("wifi", label, "pending", "")
            request("POST", svc.url, JSON.stringify(body), { "Content-Type": "application/json" }, 8000, function (status, text) {
                if (mySession !== session) {
                    return
                }
                var r = status === 200 ? LocationEngine.parseWifiGeolocateResponse(text) : null
                if (r && !r.fallback) {
                    var fix = { source: "wifi", latitude: r.latitude, longitude: r.longitude, accuracy: r.accuracy, detail: svc.name }
                    addCandidate(fix)
                    setReport("wifi", label, "ok", LocationEngine.formatAccuracy(r.accuracy) +
                              (failures.length ? " · " + failures.join(" · ") : ""), fix)
                    end("wifi", mySession)
                    return
                }
                var kind = (r && r.fallback) ? "notFound" : LocationEngine.describeGeolocateError(status, text)
                log("wifi lookup via " + svc.name + " failed: " + status + " " + kind)
                failures.push(svc.name + ": " + wifiErrorText(kind, body.wifiAccessPoints.length, locallyAdministered))
                attempt(i + 1)
            })
        }
        attempt(0)
    }

    // -- IP geolocation
    function startIpLookup(mySession) {
        if (!useIp) {
            setReport("ip", i18n("IP address"), "skipped", i18n("Disabled"))
            return
        }
        begin("ip")
        setReport("ip", i18n("IP address"), "pending", "")
        var providers = LocationEngine.IP_PROVIDERS
        var results = []
        var remaining = providers.length
        providers.forEach(function (p) {
            request("GET", p.url, undefined, { "Accept": "application/json" }, 6000, function (status, text) {
                if (status === 200) {
                    var r = LocationEngine.parseIpProviderResponse(p.id, text)
                    if (r) {
                        results.push(r)
                    }
                }
                remaining--
                if (remaining > 0 || mySession !== session) {
                    return
                }
                var combined = LocationEngine.combineIpResults(results)
                if (combined) {
                    combined.detail = combined.conflicting
                            ? i18n("%1 providers disagree by up to %2 km", combined.responses, combined.spreadKm)
                            : i18n("%1 of %2 providers agree", combined.agreeing, combined.responses)
                    addCandidate(combined)
                    setReport("ip", i18n("IP address"), "ok", (combined.city ? combined.city + " · " : "") + LocationEngine.formatAccuracy(combined.accuracy) + " · " + combined.detail, combined)
                } else {
                    setReport("ip", i18n("IP address"), "fail", i18n("No provider answered"))
                }
                end("ip", mySession)
            })
        })
    }

    Timer {
        id: deadline
        interval: service.timeoutMs
        onTriggered: {
            if (!service.finalized) {
                service.log("deadline reached")
                var r = service.report.slice()
                for (var i = 0; i < r.length; i++) {
                    if (r[i].status === "pending") {
                        r[i] = { id: r[i].id, label: r[i].label, status: "fail", message: i18n("Timed out") }
                    }
                }
                service.report = r
                service.finalize()
            }
        }
    }

    function finalize() {
        if (finalized) {
            return
        }
        deadline.stop()
        var mySession = session
        selecting = true
        log("candidates: " + JSON.stringify(candidates))
        var best = LocationEngine.chooseBestFix(candidates)
        if (!best) {
            finalized = true
            lastError = i18n("Could not determine the location")
            finished(null, report)
            return
        }
        best.timestamp = Date.now()
        best.fingerprint = best.fingerprint || LocationEngine.wifiFingerprint(accessPoints)
        if (!best.timezone && best.timezoneID === undefined) {
            // Fill timezone from an IP answer that agrees roughly with the fix.
            for (var i = 0; i < candidates.length; i++) {
                var c = candidates[i]
                if (c.timezone && LocationEngine.fixDistanceKm(c, best) < 500) {
                    best.timezone = c.timezone
                    break
                }
            }
        }
        if (best.timezoneID === undefined || best.timezoneID < 0) {
            best.timezoneID = LocationEngine.findTimezoneId(TZ.TZData, best.timezone)
        }

        if (best.name) {
            finalized = true
            lastFix = best
            finished(best, report)
            return
        }
        reverseGeocode(best.latitude, best.longitude, function (place) {
            if (mySession !== session) {
                return
            }
            if (place) {
                best.name = place.name
                best.locality = place.locality
                best.city = place.city
                best.region = place.region
                best.country = place.country
                best.countryCode = place.countryCode
            } else {
                best.name = LocationEngine.fallbackName(best)
            }
            finalized = true
            lastFix = best
            finished(best, report)
        }, best.accuracy)
    }

    function cancel() {
        session++
        finalized = true
        deadline.stop()
        geoclueLoader.active = false
    }
}
