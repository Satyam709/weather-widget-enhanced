"use strict"
const test = require("node:test")
const assert = require("node:assert/strict")
const { loadQmlJs, fixture, fixtureText } = require("../helpers/load-qml-js")

const L = loadQmlJs("location-engine.js")
const TZ = loadQmlJs("timezoneData.js").TZData

// Plain-object copy so deepEqual works across vm realms.
const plain = (v) => JSON.parse(JSON.stringify(v))

const BERLIN = { latitude: 52.52, longitude: 13.405 }
const MUNICH = { latitude: 48.1374, longitude: 11.5755 }

test("distanceKm is accurate for known city pairs", () => {
    // Berlin -> Munich is ~504 km.
    const d = L.distanceKm(BERLIN.latitude, BERLIN.longitude, MUNICH.latitude, MUNICH.longitude)
    assert.ok(d > 495 && d < 515, "got " + d)
    assert.equal(L.distanceKm(10, 10, 10, 10), 0)
    // Antipodes ~ half the circumference.
    assert.ok(Math.abs(L.distanceKm(0, 0, 0, 180) - 20015) < 5)
})

test("isValidCoordinate rejects junk and Null Island", () => {
    assert.equal(L.isValidCoordinate(18.5, 73.9), true)
    assert.equal(L.isValidCoordinate("18.5", "73.9"), true)
    assert.equal(L.isValidCoordinate(0, 0), false)
    assert.equal(L.isValidCoordinate(91, 0), false)
    assert.equal(L.isValidCoordinate(10, -181), false)
    assert.equal(L.isValidCoordinate(NaN, 3), false)
    assert.equal(L.isValidCoordinate(undefined, 3), false)
    assert.equal(L.isValidCoordinate(null, null), false)
})

test("place identifiers round-trip for each provider format", () => {
    const om = L.makePlaceIdentifier("om", 18.567912, 73.914333, 559.6)
    assert.equal(om, "latitude=18.5679&longitude=73.9143&altitude=560")
    const metno = L.makePlaceIdentifier("metno", -33.86882, 151.20929, 0)
    assert.equal(metno, "lat=-33.8688&lon=151.2093&altitude=0")
    assert.deepEqual(plain(L.parsePlaceIdentifier(om)), { latitude: 18.5679, longitude: 73.9143, altitude: 560 })
    assert.deepEqual(plain(L.parsePlaceIdentifier(metno)), { latitude: -33.8688, longitude: 151.2093, altitude: 0 })
    assert.equal(L.parsePlaceIdentifier("2644668"), null) // OWM city id
    assert.equal(L.parsePlaceIdentifier(""), null)
    assert.equal(L.parsePlaceIdentifier(undefined), null)
    // Missing altitude defaults to 0
    assert.equal(L.parsePlaceIdentifier("latitude=1.5&longitude=2.5").altitude, 0)
})

test("TZData ids match their array index (main.qml relies on it)", () => {
    TZ.forEach((t, i) => assert.equal(t.id, i, t.displayName))
})

test("findTimezoneId matches exactly, case-insensitively and via aliases", () => {
    const kolkata = L.findTimezoneId(TZ, "Asia/Kolkata")
    assert.equal(TZ[kolkata].displayName, "Asia/Kolkata")
    assert.equal(L.findTimezoneId(TZ, "asia/kolkata"), kolkata)
    assert.equal(L.findTimezoneId(TZ, "Asia/Calcutta"), kolkata, "legacy alias")
    assert.equal(TZ[L.findTimezoneId(TZ, "Europe/Kyiv")].displayName, "Europe/Kiev")
    assert.equal(TZ[L.findTimezoneId(TZ, "America/Argentina/Buenos_Aires")].displayName, "America/Argentina/Buenos_Aires")
    assert.equal(TZ[L.findTimezoneId(TZ, "America/Argentina/Buenos Aires")].displayName, "America/Argentina/Buenos_Aires")
    // The old substring matcher returned a zone for partial names; we must not.
    assert.equal(L.findTimezoneId(TZ, "Asia"), -1)
    assert.equal(L.findTimezoneId(TZ, "Kolkata"), -1)
    assert.equal(L.findTimezoneId(TZ, ""), -1)
    assert.equal(L.findTimezoneId(TZ, "Mars/Olympus_Mons"), -1)
    assert.equal(L.findTimezoneId(null, "Asia/Kolkata"), -1)
})

test("timezoneById finds entries even if the array was re-sorted", () => {
    const sorted = TZ.slice().sort((a, b) => a.displayName.localeCompare(b.displayName))
    assert.equal(L.timezoneById(sorted, 192).displayName, "Asia/Kolkata")
    assert.equal(L.timezoneById(TZ, 192).displayName, "Asia/Kolkata")
    assert.equal(L.timezoneById(TZ, -1), null)
    assert.equal(L.timezoneById(TZ, "abc"), null)
    assert.equal(L.timezoneById(TZ, 99999), null)
})

test("splitNmcliLine honours escaped colons and backslashes", () => {
    assert.deepEqual(plain(L.splitNmcliLine("yes:AA\\:BB\\:CC:42:My\\:SSID")), ["yes", "AA:BB:CC", "42", "My:SSID"])
    assert.deepEqual(plain(L.splitNmcliLine("a\\\\b:c")), ["a\\b", "c"])
    assert.deepEqual(plain(L.splitNmcliLine("")), [""])
})

test("parseNmcliWifiList parses, dedupes and sorts the scan", () => {
    const aps = L.parseNmcliWifiList(fixtureText("nmcli-wifi-list.txt"))
    assert.equal(aps.length, 5, "duplicate BSSID and garbage dropped")
    assert.equal(aps[0].active, true, "connected AP first")
    assert.equal(aps[0].bssid, "3a:10:20:30:40:b6")
    assert.equal(aps[0].ssid, "Home:Net 2.4")
    assert.equal(aps[0].frequency, 2437)
    assert.equal(aps[0].signalPercent, 100, "keeps the first (strongest) duplicate")
    assert.equal(aps[0].signalDbm, -50)
    assert.equal(aps[1].signalPercent, 87)
    assert.ok(aps.slice(1).every((a, i, arr) => i === 0 || arr[i - 1].signalPercent >= a.signalPercent))
    assert.equal(aps.find((a) => a.bssid === "1a:90:a0:b0:c0:84").ssid, "", "hidden SSID")
    assert.deepEqual(plain(L.parseNmcliWifiList("")), [])
    assert.deepEqual(plain(L.parseNmcliWifiList(undefined)), [])
})

test("MAC helpers", () => {
    assert.equal(L.normalizeMac("AA-BB-CC-DD-EE-FF"), "aa:bb:cc:dd:ee:ff")
    assert.equal(L.normalizeMac("aabbccddeeff"), "aa:bb:cc:dd:ee:ff")
    assert.equal(L.normalizeMac("00:00:00:00:00:00"), "")
    assert.equal(L.normalizeMac("zz:bb"), "")
    assert.equal(L.normalizeMac(42), "")
    assert.equal(L.isLocallyAdministeredMac("3A:10:20:30:40:B6"), true)
    assert.equal(L.isLocallyAdministeredMac("00:1A:2B:3C:4D:5E"), false)
    assert.equal(L.isNomapSsid("Cafe_nomap"), true)
    assert.equal(L.isNomapSsid("Cafe_NOMAP"), true)
    assert.equal(L.isNomapSsid("nomap cafe"), false)
})

test("signalPercentToDbm maps NetworkManager quality to dBm within bounds", () => {
    assert.equal(L.signalPercentToDbm(100), -50)
    assert.equal(L.signalPercentToDbm(0), -100)
    assert.equal(L.signalPercentToDbm(50), -75)
    assert.equal(L.signalPercentToDbm("x"), -90)
})

test("wifi fingerprint is order independent and ignores _nomap networks", () => {
    const aps = L.parseNmcliWifiList(fixtureText("nmcli-wifi-list.txt"))
    const fp = L.wifiFingerprint(aps)
    assert.equal(fp, L.wifiFingerprint(aps.slice().reverse()))
    assert.ok(!fp.includes("00:1a:2b:3c:4d:5e"))
    assert.equal(L.fingerprintSimilarity(fp, fp), 1)
    assert.equal(L.fingerprintSimilarity(fp, "aa:aa:aa:aa:aa:aa"), 0)
    assert.equal(L.fingerprintSimilarity("", fp), 0)
})

test("buildWifiGeolocateRequest filters nomap and needs two APs", () => {
    const aps = L.parseNmcliWifiList(fixtureText("nmcli-wifi-list.txt"))
    const req = L.buildWifiGeolocateRequest(aps)
    assert.equal(req.considerIp, false)
    assert.equal(req.wifiAccessPoints.length, 4)
    assert.ok(req.wifiAccessPoints.every((a) => /^([0-9a-f]{2}:){5}[0-9a-f]{2}$/.test(a.macAddress)))
    assert.ok(req.wifiAccessPoints.every((a) => a.signalStrength < 0))
    assert.equal(L.buildWifiGeolocateRequest(aps.slice(0, 1)), null)
    assert.equal(L.buildWifiGeolocateRequest([]), null)
})

test("parseWifiGeolocateResponse handles success, not-found and IP fallback", () => {
    const ok = L.parseWifiGeolocateResponse('{"location":{"lat":18.57,"lng":73.91},"accuracy":42}')
    assert.deepEqual(plain(ok), { latitude: 18.57, longitude: 73.91, accuracy: 42, fallback: "" })
    const notFound = '{"error":{"code":404,"errors":[{"domain":"geolocation","reason":"notFound"}],"message":"Not found"}}'
    assert.equal(L.parseWifiGeolocateResponse(notFound), null)
    const fb = L.parseWifiGeolocateResponse({ location: { lat: 28.8, lng: 78.7 }, accuracy: 25000, fallback: "ipf" })
    assert.equal(fb.fallback, "ipf")
    assert.equal(L.parseWifiGeolocateResponse("not json"), null)
    assert.equal(L.parseWifiGeolocateResponse({ location: { lat: 0, lng: 0 } }), null)
    assert.equal(L.parseWifiGeolocateResponse({ location: { lat: 10, lng: 10 } }).accuracy, L.DEFAULT_ACCURACY.wifi)
})

test("wifiServiceName labels common services", () => {
    assert.equal(L.wifiServiceName(""), "beaconDB")
    assert.equal(L.wifiServiceName("https://api.beacondb.net/v1/geolocate"), "beaconDB")
    assert.equal(L.wifiServiceName("https://www.googleapis.com/geolocation/v1/geolocate?key=X"), "Google")
    assert.equal(L.wifiServiceName("https://example.org:8443/v1/geolocate"), "example.org")
})

test("each IP provider parser understands its real response", () => {
    const cases = [
        ["ip-api.com", "ipapi-com.json", "Potsdam"],
        ["ipwho.is", "ipwhois.json", "Berlin"],
        ["ipinfo.io", "ipinfo.json", "Leipzig"],
        ["freeipapi.com", "freeipapi.json", "Munich"],
    ]
    for (const [id, file, city] of cases) {
        const r = L.parseIpProviderResponse(id, fixture(file))
        assert.ok(r, id + " parsed")
        assert.equal(r.city, city, id)
        assert.equal(r.provider, id)
        assert.ok(L.isValidCoordinate(r.latitude, r.longitude), id + " coords")
        assert.equal(r.timezone, "Europe/Berlin", id + " timezone")
        assert.equal(r.countryCode, "DE", id + " country code")
    }
    // Error payloads are rejected rather than producing (0,0) or NaN.
    assert.equal(L.parseIpProviderResponse("ip-api.com", { status: "fail", message: "reserved range" }), null)
    assert.equal(L.parseIpProviderResponse("ipwho.is", { success: false }), null)
    assert.equal(L.parseIpProviderResponse("ipinfo.io", { bogon: true }), null)
    assert.equal(L.parseIpApiCo(fixture("ipapi-co.json")), null, "rate limited")
    assert.equal(L.parseIpProviderResponse("ip-api.com", "<html>"), null)
    assert.equal(L.parseIpProviderResponse("nope", {}), null)
})

test("combineIpResults flags disagreeing providers (typical for mobile/CGNAT) as conflicting", () => {
    const results = [
        L.parseIpProviderResponse("ip-api.com", fixture("ipapi-com.json")),
        L.parseIpProviderResponse("ipwho.is", fixture("ipwhois.json")),
        L.parseIpProviderResponse("ipinfo.io", fixture("ipinfo.json")),
        L.parseIpProviderResponse("freeipapi.com", fixture("freeipapi.json")),
    ]
    const c = L.combineIpResults(results)
    assert.equal(c.source, "ip")
    assert.equal(c.responses, 4)
    assert.ok(c.spreadKm > 450, "Munich vs Berlin")
    assert.equal(c.agreeing, 2, "Berlin + Potsdam agree")
    assert.equal(c.conflicting, true)
    assert.ok(c.accuracy >= 25000, "never claims better than 25 km")
    assert.ok(c.latitude > 52.3 && c.latitude < 52.6, "picked the Berlin cluster, not Munich")
})

test("combineIpResults: agreement, single result and empty input", () => {
    const a = { latitude: 52.52, longitude: 13.40, city: "Berlin", provider: "a" }
    const b = { latitude: 52.50, longitude: 13.45, city: "Berlin", provider: "b" }
    const far = { latitude: 48.13, longitude: 11.58, city: "Munich", provider: "c" }
    const c = L.combineIpResults([a, b, far])
    assert.equal(c.city, "Berlin")
    assert.equal(c.agreeing, 2)
    assert.equal(c.conflicting, false)
    assert.deepEqual(plain(c.providers), ["a", "b"])
    assert.ok(Math.abs(c.latitude - 52.51) < 0.01)
    const single = L.combineIpResults([null, a])
    assert.equal(single.accuracy, 50000)
    assert.equal(L.combineIpResults([]), null)
    assert.equal(L.combineIpResults([null, { latitude: 0, longitude: 0 }]), null)
    const split = L.combineIpResults([a, far])
    assert.equal(split.conflicting, true)
})

test("reverse geocoders produce neighbourhood + city names", () => {
    const nom = L.parseReverseGeocode("nominatim", fixture("nominatim-kreuzberg.json"))
    assert.equal(nom.name, "Kreuzberg, Berlin")
    assert.equal(nom.countryCode, "DE")
    const nomT = L.parseReverseGeocode("nominatim", fixture("nominatim-shibuya.json"))
    assert.match(nomT.name, /, Shibuya$/)
    assert.equal(L.parseReverseGeocode("nominatim", fixture("nominatim-ocean.json")), null)
    // Quarter of a village (real response): paired with the village, not the state.
    assert.equal(L.parseReverseGeocode("nominatim", fixture("nominatim-village-county.json")).name, "Kunnuvazhy, Marampilly")
    // Village in a town's area (real response).
    assert.equal(L.parseReverseGeocode("nominatim", fixture("nominatim-village-city.json")).name, "Lohrbach, Mosbach")
    // Village with only a county / tehsil: "Village, Tehsil", not "Village, State".
    assert.equal(L.parseReverseGeocode("nominatim", { address: { village: "Marampilly", county: "Kunnathunad", state: "Kerala" } }).name, "Marampilly, Kunnathunad")
    assert.equal(L.parseReverseGeocode("nominatim", { address: { town: "Kaufbeuren", county: "Kaufbeuren", state: "Bavaria" } }).name, "Kaufbeuren, Bavaria")
    assert.equal(L.parseReverseGeocode("nominatim", { address: { village: "Solo", state: "X" } }).name, "Solo, X")
    const ph = L.parseReverseGeocode("photon", fixture("photon-kreuzberg.json"))
    assert.equal(ph.name, "Kreuzberg, Berlin")
    const bdc = L.parseReverseGeocode("bigdatacloud", fixture("bigdatacloud-kreuzberg.json"))
    assert.equal(bdc.name, "Kreuzberg, Berlin")
    assert.equal(L.parseReverseGeocode("photon", { features: [] }), null)
    assert.equal(L.parseReverseGeocode("nominatim", "garbage"), null)
    assert.equal(L.parseReverseGeocode("unknown", {}), null)
})

test("reverse geocoder URLs are well formed", () => {
    assert.match(L.nominatimReverseUrl(18.56791234, 73.9, "en_IN"), /lat=18\.56791&lon=73\.9&accept-language=en_IN$/)
    assert.match(L.photonReverseUrl(1, 2, "hi"), /lang=en$/)
    assert.match(L.photonReverseUrl(1, 2, "de_DE"), /lang=de$/)
    assert.match(L.bigDataCloudReverseUrl(1, 2, "fr_FR"), /localityLanguage=fr$/)
})

test("composeName avoids duplicates and empty parts", () => {
    assert.equal(L.composeName("Kreuzberg", "Berlin", "Berlin"), "Kreuzberg, Berlin")
    assert.equal(L.composeName("", "Mosbach", "Baden-Württemberg"), "Mosbach, Baden-Württemberg")
    assert.equal(L.composeName("Mosbach", "mosbach", "Baden-Württemberg"), "Mosbach, Baden-Württemberg")
    assert.equal(L.composeName("", "", "", "Germany"), "Germany")
    assert.equal(L.composeName("", "", "", ""), "")
    assert.equal(L.fallbackName({ city: "Potsdam", region: "Brandenburg" }), "Potsdam, Brandenburg")
    assert.equal(L.fallbackName({ latitude: 18.56789, longitude: 73.91234 }), "18.568, 73.912")
    assert.equal(L.fallbackName(null), "")
})

test("known locations: remember, match by BSSID, then SSID fallback", () => {
    const aps = L.parseNmcliWifiList(fixtureText("nmcli-wifi-list.txt"))
    const place = { name: "Home", latitude: 52.4986, longitude: 13.403, timezone: "Europe/Berlin", timezoneID: 133 }
    let known = L.rememberKnownLocation([], place, aps, 1000)
    assert.equal(known.length, 1)
    assert.equal(known[0].name, "Home")
    assert.equal(known[0].ssid, "Home:Net 2.4")
    assert.equal(known[0].bssids.length, 4, "nomap AP not stored")
    assert.ok(!known[0].bssids.includes("00:1a:2b:3c:4d:5e"))

    // Match with a partial, re-ordered scan.
    const partial = aps.filter((a) => a.bssid === "f2:50:60:70:80:d8")
    const m = L.matchKnownLocation(known, partial)
    assert.equal(m.via, "bssid")
    assert.equal(m.entry.name, "Home")

    // Different BSSIDs but same connected SSID -> weak match.
    const moved = [{ active: true, bssid: "aa:aa:aa:aa:aa:aa", ssid: "Home:Net 2.4", signalPercent: 90 }]
    assert.equal(L.matchKnownLocation(known, moved).via, "ssid")

    // Nothing in common.
    const elsewhere = [{ active: true, bssid: "bb:bb:bb:bb:bb:bb", ssid: "Office", signalPercent: 90 }]
    assert.equal(L.matchKnownLocation(known, elsewhere), null)
    assert.equal(L.matchKnownLocation([], aps), null)
    assert.equal(L.matchKnownLocation(known, []), null)
})

test("known locations: re-remembering nearby merges; elsewhere steals BSSIDs", () => {
    const aps = L.parseNmcliWifiList(fixtureText("nmcli-wifi-list.txt"))
    let known = L.rememberKnownLocation([], { name: "Home", latitude: 52.4986, longitude: 13.403 }, aps, 1)
    known = L.rememberKnownLocation(known, { name: "Home (fixed)", latitude: 52.4994, longitude: 13.4034 }, aps, 2)
    assert.equal(known.length, 1, "within 300 m -> same entry")
    assert.equal(known[0].name, "Home (fixed)")

    // Same networks now confirmed at a different place (e.g. a travel router).
    known = L.rememberKnownLocation(known, { name: "Hostel", latitude: 48.1374, longitude: 11.5755 }, aps, 3)
    assert.equal(known.length, 1, "old entry lost all its networks and was dropped")
    assert.equal(known[0].name, "Hostel")
    assert.equal(L.matchKnownLocation(known, aps).entry.name, "Hostel")

    assert.equal(L.forgetKnownLocation(known, known[0].id).length, 0)
    // Input arrays are never mutated.
    const before = JSON.stringify(known)
    L.rememberKnownLocation(known, { name: "X", latitude: 1, longitude: 1 }, aps, 4)
    assert.equal(JSON.stringify(known), before)
    // Without Wi-Fi there is nothing to remember against.
    assert.equal(L.rememberKnownLocation([], { name: "X", latitude: 1, longitude: 1 }, [], 5).length, 0)
})

test("parseKnownLocations tolerates bad config values", () => {
    assert.deepEqual(plain(L.parseKnownLocations("")), [])
    assert.deepEqual(plain(L.parseKnownLocations("{bad")), [])
    assert.deepEqual(plain(L.parseKnownLocations("{}")), [])
    assert.equal(L.parseKnownLocations('[{"latitude":1,"longitude":2},{"latitude":"x"}]').length, 1)
})

test("chooseBestFix prefers remembered > precise > coarse", () => {
    const ip = { source: "ip", latitude: 52.39, longitude: 13.06, accuracy: 50000 }
    const geoIp = { source: "geoclue", latitude: 52.12, longitude: 11.63, accuracy: 25000 }
    const wifi = { source: "wifi", latitude: 52.4986, longitude: 13.403, accuracy: 60 }
    const gps = { source: "gps", latitude: 52.4987, longitude: 13.4031, accuracy: 8 }
    const known = { source: "known", latitude: 52.4986, longitude: 13.403, accuracy: 50 }
    assert.equal(L.chooseBestFix([ip, geoIp]).source, "geoclue", "lower accuracy number wins")
    assert.equal(L.chooseBestFix([ip, geoIp, wifi]).source, "wifi")
    assert.equal(L.chooseBestFix([wifi, gps]).source, "gps")
    assert.equal(L.chooseBestFix([gps, known, ip]).source, "known")
    assert.equal(L.chooseBestFix([null, { source: "ip", latitude: 0, longitude: 0 }]), null)
    assert.equal(L.chooseBestFix([]), null)
    // Missing accuracy -> source default
    assert.equal(L.chooseBestFix([{ source: "wifi", latitude: 1, longitude: 1 }]).accuracy, 150)
})

test("shouldReplaceFix follows real moves but ignores IP jitter", () => {
    const ipA = { source: "ip", latitude: 52.52, longitude: 13.405, accuracy: 50000 }
    const ipB = { source: "ip", latitude: 52.3906, longitude: 13.0645, accuracy: 50000 } // ~27 km away
    assert.equal(L.shouldReplaceFix(null, ipA), true)
    assert.equal(L.shouldReplaceFix(ipA, ipB), false, "jitter within accuracy")
    const wifi = { source: "wifi", latitude: 52.4986, longitude: 13.403, accuracy: 80 }
    assert.equal(L.shouldReplaceFix(ipA, wifi), true, "much more accurate")
    const wifiNear = { source: "wifi", latitude: 52.4991, longitude: 13.4035, accuracy: 80 }
    assert.equal(L.shouldReplaceFix(wifi, wifiNear), false, "same spot")
    const wifiFar = { source: "wifi", latitude: 48.1374, longitude: 11.5755, accuracy: 80 }
    assert.equal(L.shouldReplaceFix(wifi, wifiFar), true, "travelled")
    const known = { source: "known", latitude: 52.4986, longitude: 13.403, accuracy: 50, name: "Home" }
    assert.equal(L.shouldReplaceFix(ipA, known), true)
    assert.equal(L.shouldReplaceFix(known, known), false)
    assert.equal(L.shouldReplaceFix(known, Object.assign({}, known, { name: "Renamed" })), true)
    assert.equal(L.shouldReplaceFix(known, ipA), true, "left the remembered place")
    assert.equal(L.shouldReplaceFix(ipA, null), false)
})

test("shouldReplaceFix: GeoClue flip-flopping between two IP answers is ignored", () => {
    // Pattern seen with a mobile connection: GeoClue alternating between two
    // IP-based answers ~130 km apart, both claiming ±25 km.
    const a = { source: "geoclue", latitude: 52.52, longitude: 13.405, accuracy: 25000 }
    const b = { source: "geoclue", latitude: 52.1205, longitude: 11.6276, accuracy: 25000 }
    assert.ok(L.fixDistanceKm(a, b) > 100)
    assert.equal(L.shouldReplaceFix(a, b), false)
    assert.equal(L.shouldReplaceFix(b, a), false)
    // A real trip (Munich -> Magdeburg, ~440 km) is still followed.
    const munich = { source: "ip", latitude: 48.1374, longitude: 11.5755, accuracy: 50000 }
    assert.equal(L.shouldReplaceFix(munich, b), true)
    // A precise fix always wins over coarse ones.
    assert.equal(L.shouldReplaceFix(b, { source: "wifi", latitude: 52.13, longitude: 11.62, accuracy: 60 }), true)
})

test("presentation helpers", () => {
    assert.equal(L.formatAccuracy(42), "±40 m")
    assert.equal(L.formatAccuracy(3), "±5 m")
    assert.equal(L.formatAccuracy(1500), "±1.5 km")
    assert.equal(L.formatAccuracy(25000), "±25 km")
    assert.equal(L.formatAccuracy(0), "")
    assert.equal(L.formatAccuracy("x"), "")
    assert.equal(L.confidenceLevel(50), "high")
    assert.equal(L.confidenceLevel(5000), "medium")
    assert.equal(L.confidenceLevel(50000), "low")
    assert.equal(L.confidenceLevel(undefined), "unknown")
    assert.equal(L.sourceLabel("geoclue", { accuracy: 25000 }), "Location service (IP based)")
    assert.equal(L.sourceLabel("geoclue", { accuracy: 100 }), "Location service")
    assert.equal(L.sourceLabel("known"), "Saved Wi-Fi location")
    assert.ok(L.sourceIcon("wifi").length > 0)
    assert.equal(L.formatAge(5000), "now")
    assert.equal(L.formatAge(5 * 60000), "5 min")
    assert.equal(L.formatAge(3 * 3600000), "3 h")
    assert.equal(L.formatAge(72 * 3600000), "3 d")
})

test("coarse (IP-level) fixes are named by town/district, not village", () => {
    const coarse = L.parseReverseGeocode("nominatim", fixture("nominatim-coarse-germany.json"), true)
    assert.equal(coarse.name, "Potsdam-Mittelmark, Brandenburg", "district, not the village")
    assert.equal(coarse.locality, "", "no suburb/village for coarse fixes")
    const fine = L.parseReverseGeocode("nominatim", fixture("nominatim-kreuzberg.json"), true)
    assert.equal(fine.name, "Berlin", "suburb dropped when coarse")
    assert.equal(L.parseReverseGeocode("nominatim", fixture("nominatim-village-city.json"), true).name, "Mosbach, Baden-Württemberg")
    assert.equal(L.parseReverseGeocode("photon", fixture("photon-kreuzberg.json"), true).name, "Berlin")
    assert.equal(L.parseReverseGeocode("bigdatacloud", fixture("bigdatacloud-kreuzberg.json"), true).name, "Berlin")
    assert.match(L.nominatimReverseUrl(1, 2, "en", 10), /zoom=10/)
    assert.match(L.nominatimReverseUrl(1, 2, "en"), /zoom=14/)
    assert.match(L.nominatimReverseUrl(1, 2, "en", 99), /zoom=18/)
})

test("frequencyToChannel covers 2.4, 5 and 6 GHz", () => {
    assert.equal(L.frequencyToChannel(2412), 1)
    assert.equal(L.frequencyToChannel(2437), 6)
    assert.equal(L.frequencyToChannel(2472), 13)
    assert.equal(L.frequencyToChannel(2484), 14)
    assert.equal(L.frequencyToChannel(5180), 36)
    assert.equal(L.frequencyToChannel(5220), 44)
    assert.equal(L.frequencyToChannel(5785), 157)
    assert.equal(L.frequencyToChannel(5955), 1, "6 GHz channel 1")
    assert.equal(L.frequencyToChannel(6115), 33)
    assert.equal(L.frequencyToChannel(0), 0)
    assert.equal(L.frequencyToChannel("x"), 0)
})

test("Google request uses only fields Google accepts", () => {
    const aps = L.parseNmcliWifiList(fixtureText("nmcli-wifi-list.txt"))
    const req = L.buildGoogleGeolocateRequest(aps)
    assert.equal(req.considerIp, false)
    assert.equal(req.wifiAccessPoints.length, 4, "nomap AP excluded")
    const allowed = new Set(["macAddress", "signalStrength", "age", "channel", "signalToNoiseRatio"])
    for (const ap of req.wifiAccessPoints) {
        for (const k of Object.keys(ap)) assert.ok(allowed.has(k), "unexpected field " + k)
    }
    assert.equal(req.wifiAccessPoints.find((a) => a.macAddress === "3a:10:20:30:40:b6").channel, 6)
    assert.equal(req.wifiAccessPoints.find((a) => a.macAddress === "3a:10:20:30:40:b7").channel, 44)
    assert.equal(L.buildGoogleGeolocateRequest(aps.slice(0, 1)), null)
    // Dispatch by URL
    assert.ok("frequency" in L.buildGeolocateRequestFor("https://api.beacondb.net/v1/geolocate", aps).wifiAccessPoints[0])
    assert.ok(!("frequency" in L.buildGeolocateRequestFor(L.googleGeolocateUrl("k"), aps).wifiAccessPoints[0]))
    assert.equal(L.googleGeolocateUrl(" a b "), "https://www.googleapis.com/geolocation/v1/geolocate?key=a%20b")
    assert.equal(L.isGoogleUrl("https://www.googleapis.com/geolocation/v1/geolocate?key=x"), true)
    assert.equal(L.isGoogleUrl("https://api.beacondb.net/v1/geolocate"), false)
})

test("Google/Ichnaea error bodies are classified", () => {
    // Shapes taken from Google's documented error responses.
    const legacy = (reason, code) => JSON.stringify({ error: { errors: [{ domain: "usageLimits", reason }], code, message: "x" } })
    assert.equal(L.describeGeolocateError(404, legacy("notFound", 404)), "notFound")
    assert.equal(L.describeGeolocateError(400, legacy("keyInvalid", 400)), "keyInvalid")
    assert.equal(L.describeGeolocateError(403, legacy("dailyLimitExceeded", 403)), "quota")
    assert.equal(L.describeGeolocateError(403, legacy("userRateLimitExceeded", 403)), "quota")
    assert.equal(L.describeGeolocateError(403, legacy("accessNotConfigured", 403)), "apiDisabled")
    const modern = (status, reason, message) => JSON.stringify({ error: { code: 403, message, status, details: [{ "@type": "type.googleapis.com/google.rpc.ErrorInfo", reason }] } })
    assert.equal(L.describeGeolocateError(400, modern("INVALID_ARGUMENT", "API_KEY_INVALID", "API key not valid. Please pass a valid API key.")), "keyInvalid")
    assert.equal(L.describeGeolocateError(403, modern("PERMISSION_DENIED", "SERVICE_DISABLED", "Geolocation API has not been used in project 1 before or it is disabled.")), "apiDisabled")
    assert.equal(L.describeGeolocateError(403, modern("PERMISSION_DENIED", "BILLING_DISABLED", "This API method requires billing to be enabled.")), "billing")
    assert.equal(L.describeGeolocateError(403, modern("PERMISSION_DENIED", "API_KEY_SERVICE_BLOCKED", "Requests to this API are blocked.")), "keyRestricted")
    assert.equal(L.describeGeolocateError(429, ""), "quota")
    // Real response from Google for a bad key (errors[].reason is just "badRequest").
    const real = fixture("google-key-invalid.json")
    assert.equal(real.error.errors[0].reason, "badRequest")
    assert.match(L.parseGeolocateError(real).reason, /API_KEY_INVALID/)
    assert.equal(L.describeGeolocateError(400, JSON.stringify({ error: { errors: [{ reason: "badRequest" }], details: [{ reason: "API_KEY_INVALID" }], message: "" } })), "keyInvalid")
    assert.equal(L.describeGeolocateError(0, "timeout"), "network")
    assert.equal(L.describeGeolocateError(500, "<html>"), "http")
    assert.equal(L.describeGeolocateError(403, "{}"), "denied")
})
