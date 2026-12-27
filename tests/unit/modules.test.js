"use strict"
// Tests for the remaining JS modules: units, icons, config parsing, place
// search (local CSV + online), and the download helpers' error handling.
const test = require("node:test")
const assert = require("node:assert/strict")
const { loadQmlJs, fixture } = require("../helpers/load-qml-js")
const { makeFakeXhr } = require("../helpers/fake-xhr")

const plain = (v) => JSON.parse(JSON.stringify(v))
const L = loadQmlJs("location-engine.js")
const TZ = loadQmlJs("timezoneData.js")

// ---------------------------------------------------------------- units
test("temperature conversion and rounding never yields -0", () => {
    const U = loadQmlJs("unit-utils.js")
    assert.equal(U.getTemperatureNumber("21.6", U.TemperatureType.CELSIUS), 22)
    assert.equal(U.getTemperatureNumber(0, U.TemperatureType.FAHRENHEIT), 32)
    assert.equal(U.getTemperatureNumber(-40, U.TemperatureType.FAHRENHEIT), -40)
    assert.equal(U.getTemperatureNumber(0, U.TemperatureType.KELVIN), 273)
    const nearZero = U.getTemperatureNumber(-0.3, U.TemperatureType.CELSIUS)
    assert.ok(!Object.is(nearZero, -0), "-0.3 °C must not render as -0")
    assert.equal(U.getTemperatureNumberExt(-0.4, U.TemperatureType.CELSIUS), "0°")
    assert.equal(U.getTemperatureNumberExt(10, U.TemperatureType.KELVIN), "283")
    assert.equal(U.getTemperatureEnding(U.TemperatureType.FAHRENHEIT), "°F")
})

test("pressure, wind speed and hour helpers", () => {
    const U = loadQmlJs("unit-utils.js")
    assert.equal(U.getPressureNumber(1013.25, U.PressureType.HPA), 1013.25)
    assert.equal(U.getPressureNumber(1013.25, U.PressureType.INHG), 29.9)
    assert.equal(U.getPressureNumber(1013.25, U.PressureType.MMHG), 760)
    assert.equal(U.getPressureText(1000, U.PressureType.HPA), "1000 hPa")
    assert.equal(U.getWindSpeedNumber(10, U.WindSpeedType.KMH), 36)
    assert.equal(U.getWindSpeedNumber(10, U.WindSpeedType.MPH), 22.4)
    assert.equal(U.getWindSpeedText(3, U.WindSpeedType.MPS), "3 m/s")
    assert.equal(U.getHourText(0, true), 12)
    assert.equal(U.getHourText(13, true), "01")
    assert.equal(U.getHourText(7, false), "07")
    assert.equal(U.getAmOrPm(0), "AM")
    assert.equal(U.getAmOrPm(12), "PM")
})

test("convertDate handles UTC and location-local time", () => {
    const U = loadQmlJs("unit-utils.js")
    const d = new Date(Date.UTC(2026, 11, 27, 12, 0, 0))
    const utc = U.convertDate(d, U.TimezoneType.UTC, 0)
    assert.equal(utc.getHours(), 12, "wall clock shows UTC hour")
    const ist = U.convertDate(d, U.TimezoneType.LOCATION_LOCAL_TIME, 19800)
    assert.equal(ist.getHours(), 17)
    assert.equal(ist.getMinutes(), 30)
    assert.equal(U.convertDate(d, U.TimezoneType.USER_LOCAL_TIME, 0).getTime(), d.getTime())
})

// ---------------------------------------------------------------- icons
test("wind direction icon covers the whole compass incl. 360°", () => {
    const I = loadQmlJs("icons.js")
    const north = I.getWindDirectionIconCode(0)
    assert.equal(I.getWindDirectionIconCode(360), north, "360° is north (was the 'unknown' glyph)")
    assert.equal(I.getWindDirectionIconCode(350), north)
    assert.equal(I.getWindDirectionIconCode(-10), north)
    assert.equal(I.getWindDirectionIconCode(22), north)
    assert.notEqual(I.getWindDirectionIconCode(40), north, "40° is north-east")
    assert.equal(I.getWindDirectionIconCode(720 + 90), I.getWindDirectionIconCode(90))
    const unknown = "\uf073"
    assert.equal(I.getWindDirectionIconCode(NaN), unknown)
    assert.equal(I.getWindDirectionIconCode(undefined), unknown)
    // All eight sectors are distinct
    const set = new Set([0, 45, 90, 135, 180, 225, 270, 315].map((a) => I.getWindDirectionIconCode(a)))
    assert.equal(set.size, 8)
})

test("weather icon mapping for every Open-Meteo WMO code, day and night", () => {
    const I = loadQmlJs("icons.js")
    const wmo = [0, 1, 2, 3, 45, 48, 51, 53, 55, 56, 57, 61, 63, 65, 66, 67, 71, 73, 75, 77, 80, 81, 82, 85, 86, 95, 96, 99]
    for (const code of wmo) {
        for (const part of [0, 1]) {
            const glyph = I.getIconCode(code + 1, "om", part) // provider adds 1
            assert.ok(typeof glyph === "string" && glyph.length === 1, `om ${code}/${part} -> ${glyph}`)
            assert.notEqual(glyph, "\uf07b", `om ${code} has a real icon`)
        }
    }
    assert.notEqual(I.getIconCode(1, "om", 0), I.getIconCode(1, "om", 1), "clear sky differs day/night")
    assert.equal(I.getIconCode(9999, "om", 0), "\uf07b", "unknown code -> N/A glyph")
    assert.equal(I.getIconCode(1, "nope", 0), "\uf07b")
})

// ---------------------------------------------------------------- config
test("parsePlaces normalises entries and survives corrupt config", () => {
    const C = loadQmlJs("config-utils.js", { LocationEngine: L })
    assert.deepEqual(plain(C.parsePlaces("")), [])
    assert.deepEqual(plain(C.parsePlaces("not json")), [])
    assert.deepEqual(plain(C.parsePlaces('{"a":1}')), [])
    const p = C.parsePlaces(JSON.stringify([
        { providerId: "om", placeIdentifier: "latitude=1&longitude=2&altitude=0", placeAlias: "A", timezoneID: "192" },
        { providerId: "owm", placeIdentifier: "2644668", placeAlias: "Leicester" },
        { placeAlias: "no provider" },
        null,
        { providerId: "om", isCurrentLocation: true },
    ]))
    assert.equal(p.length, 3)
    assert.equal(p[0].timezoneID, 192, "string ids become numbers")
    assert.equal(p[0].isCurrentLocation, false)
    assert.equal(p[1].timezoneID, -1, "missing timezone -> -1")
    assert.equal(p[2].isCurrentLocation, true)
    assert.equal(p[2].placeIdentifier, "")
    assert.equal(C.placeHasCoordinates(p[0]), true)
    assert.equal(C.placeHasCoordinates(p[1]), false)
    assert.equal(C.placeHasCoordinates(p[2]), false)
    assert.deepEqual(plain(C.newCurrentLocationPlace("metno")), { providerId: "metno", placeIdentifier: "", placeAlias: "", timezoneID: -1, isCurrentLocation: true })
    assert.equal(C.newCurrentLocationPlace("owm").providerId, "om", "auto place needs a coordinate provider")
})

test("first run ships a single automatic current-location place", () => {
    const fs = require("node:fs")
    const path = require("node:path")
    const xml = fs.readFileSync(path.resolve(__dirname, "../../weather.widget.plus/contents/config/main.xml"), "utf8")
    const m = xml.match(/<entry name="places" type="String">[\s\S]*?<default>([\s\S]*?)<\/default>/)
    const json = m[1].replace(/&amp;/g, "&")
    const C = loadQmlJs("config-utils.js", { LocationEngine: L })
    const places = C.parsePlaces(json)
    assert.equal(places.length, 1)
    assert.equal(places[0].isCurrentLocation, true)
    assert.equal(places[0].providerId, "om")
    assert.equal(C.placeHasCoordinates(places[0]), false, "detected on first run")
})

// ---------------------------------------------------------------- place search
function loadSearch(routes, log) {
    return loadQmlJs("placesearch-helpers.js", {
        TZData: TZ,
        LocationEngine: L,
        XMLHttpRequest: makeFakeXhr(routes, log),
        Qt: { resolvedUrl: (u) => u, locale: () => ({ name: "en_GB" }) },
    })
}

test("local CSV search loads bundled databases and ranks matches", async () => {
    const H = loadSearch()
    await new Promise((resolve) => H.preloadCSVForSearch(resolve))
    assert.ok(H.globalSearchIndex.length > 10000, "index built from bundled CSVs")
    const mumbai = H.searchLocalCSV("mumbai")
    assert.ok(mumbai.length > 0)
    assert.equal(mumbai[0].location, "Mumbai", "exact name first")
    assert.equal(mumbai[0].country, "India")
    assert.equal(TZ.TZData[mumbai[0].timezoneId].displayName, "Asia/Kolkata")
    // (The bundled DB is incomplete - e.g. no Kurukshetra - online search covers those.)
    const munich = H.searchLocalCSV("münchen")
    assert.ok(munich.length > 0, "non-ASCII names are searchable")
    assert.deepEqual(plain(H.searchLocalCSV("p")), [], "needs 2+ characters")
    assert.ok(H.searchLocalCSV("zzzzqqq").length === 0)
    assert.ok(H.searchLocalCSV("london").length <= 15, "capped")
})

test("callbacks queued while CSVs load are all called (none answered early)", async () => {
    const H = loadSearch()
    const order = []
    await new Promise((resolve) => {
        let n = 0
        const done = (tag) => () => { order.push([tag, H.globalSearchLoaded]); if (++n === 2) resolve() }
        H.preloadCSVForSearch(done("a"))
        H.preloadCSVForSearch(done("b")) // previously: called immediately with an empty index
    })
    assert.deepEqual(order, [["a", true], ["b", true]])
})

test("online search always calls back, newest query wins", async () => {
    const log = []
    const H = loadSearch([
        { match: /geocoding-api\.open-meteo\.com.*name=Kreuzberg/, respond: () => ({ status: 200, body: JSON.stringify(fixture("openmeteo-geocode.json")) }) },
        { match: /geocoding-api\.open-meteo\.com.*name=Fail/, respond: () => ({ status: 503, body: "" }) },
        { match: /geocoding-api\.open-meteo\.com.*name=Slow/, respond: () => ({ timeout: true }) },
    ], log)
    const res = await new Promise((r) => H.searchNominatim("Kreuzberg", r))
    assert.equal(res.length, 3)
    assert.equal(res[0].location, "Kreuzberg")
    assert.equal(TZ.TZData[res[0].timezoneId].displayName, "Europe/Berlin")
    assert.equal(TZ.TZData[res[2].timezoneId].displayName, "Europe/Vienna", "Austrian result")
    assert.match(log[0].url, /language=en&/)
    assert.deepEqual(plain(await new Promise((r) => H.searchNominatim("Fail", r))), [])
    assert.deepEqual(plain(await new Promise((r) => H.searchNominatim("Slow", r))), [])
    assert.deepEqual(plain(await new Promise((r) => H.searchNominatim(" ", r))), [])
    // Two quick queries (used to be silently dropped -> UI stuck): only the
    // latest reports, and it does report.
    const calls = []
    await new Promise((resolve) => {
        H.searchNominatim("Kreuz", (r) => calls.push(["first", r.length]))
        H.searchNominatim("Kreuzberg", (r) => { calls.push(["second", r.length]); resolve() })
    })
    await new Promise((r) => setImmediate(r))
    assert.deepEqual(calls, [["second", 3]])
})

test("parseOpenMeteoSearch builds labels, aliases and timezone ids", () => {
    const res = L.parseOpenMeteoSearch(fixture("openmeteo-geocode.json"), TZ.TZData)
    assert.equal(res.length, 3)
    assert.equal(res[0].area, "State of Berlin")
    assert.equal(res[1].area, "Upper Palatinate, Bavaria", "admin2, admin1")
    assert.equal(res[0].altitude, 80)
    assert.equal(res[0].timezoneDisplay, "Europe/Berlin")
    assert.equal(res[2].countryCode, "AT")
    assert.equal(L.searchResultLabel(res[1]), "Kreuzberg, Upper Palatinate, Bavaria, Germany")
    assert.equal(L.searchResultAlias(res[1]), "Kreuzberg, Upper Palatinate")
    assert.equal(L.searchResultAlias({ location: "Paris", area: "", country: "France" }), "Paris, France")
    assert.deepEqual(plain(L.parseOpenMeteoSearch("{}", TZ.TZData)), [])
    assert.deepEqual(plain(L.parseOpenMeteoSearch("garbage", TZ.TZData)), [])
    assert.deepEqual(plain(L.parseOpenMeteoSearch({ results: [{ name: "X", latitude: 0, longitude: 0 }] }, TZ.TZData)), [])
    assert.match(L.openMeteoSearchUrl("São Paulo", "pt_BR", 5), /name=S%C3%A3o%20Paulo&count=5&language=pt/)
})

test("CSV display helpers survive unknown codes and bad lines", () => {
    const H = loadSearch()
    assert.equal(H.getshortCode("India"), "IN")
    assert.equal(H.getshortCode("Atlantis"), "", "used to throw")
    assert.equal(H.getDisplayName("IN"), "India")
    assert.equal(H.getDisplayName("ZZ"), "ZZ")
    assert.equal(H.parseCSVLineExt("", "IN", "India"), null)
    assert.equal(H.parseCSVLineExt("a\tb", "IN", "India"), null)
    const row = H.parseCSVLine("01\tPort Blair\t11.66613\t92.74635\t36\t9999")
    assert.equal(row.Timezone, "", "unknown timezone id no longer throws")
})

// ---------------------------------------------------------------- downloads
function loadLoader(routes) {
    return loadQmlJs("data-loader.js", {
        XMLHttpRequest: makeFakeXhr(routes),
        loadingData: { loadingDataTimeoutMs: 1000 },
    })
}

function fetchJson(D, url) {
    return new Promise((resolve) => {
        D.fetchJsonFromInternet(url, (s) => resolve({ ok: true, s }), (m) => resolve({ ok: false, m }))
    })
}

test("fetchJsonFromInternet: success, HTTP errors, bad JSON, timeout, network error", async () => {
    const D = loadLoader([
        { match: /ok/, respond: () => ({ status: 200, body: '{"current":{}}' }) },
        { match: /ratelimit/, respond: () => ({ status: 429, body: '{"error":true,"reason":"Too many"}' }) },
        { match: /server/, respond: () => ({ status: 502, body: "<html>" }) },
        { match: /badjson/, respond: () => ({ status: 200, body: "<html>oops</html>" }) },
        { match: /empty/, respond: () => ({ status: 200, body: "" }) },
        { match: /slow/, respond: () => ({ timeout: true }) },
        { match: /offline/, respond: () => ({ error: true }) },
    ])
    assert.deepEqual(await fetchJson(D, "https://x/ok"), { ok: true, s: '{"current":{}}' })
    const rl = await fetchJson(D, "https://x/ratelimit")
    assert.equal(rl.ok, false, "a JSON error body is not weather data")
    assert.match(rl.m, /rate limiting/)
    assert.match((await fetchJson(D, "https://x/server")).m, /HTTP 502/)
    assert.match((await fetchJson(D, "https://x/badjson")).m, /invalid response/)
    assert.equal((await fetchJson(D, "https://x/empty")).ok, false)
    assert.match((await fetchJson(D, "https://x/slow")).m, /did not respond in time/)
    assert.match((await fetchJson(D, "https://x/offline")).m, /No connection/)
})

test("fetchXmlFromInternet reports invalid documents instead of hanging", async () => {
    const D = loadLoader([
        { match: /good/, respond: () => ({ status: 200, body: "<?xml version=\"1.0\"?><current/>" }) },
        { match: /bad/, respond: () => ({ status: 200, body: "{}" }) },
        { match: /gone/, respond: () => ({ status: 404, body: "" }) },
    ])
    const call = (u) => new Promise((r) => D.fetchXmlFromInternet(u, (s) => r({ ok: true }), (m) => r({ ok: false, m })))
    assert.equal((await call("https://x/good")).ok, true)
    assert.equal((await call("https://x/bad")).ok, false)
    assert.match((await call("https://x/gone")).m, /not found/)
})

test("relative 'last reloaded' text", () => {
    const D = loadLoader([])
    assert.equal(D.getLastReloadedTimeText(20 * 1000), "just now")
    assert.equal(D.getLastReloadedTimeText(5 * 60000), "5 min ago")
    assert.equal(D.getLastReloadedTimeText(5 * 3600000), "5 hrs ago")
    assert.equal(D.getLastReloadedTimeText(3 * 86400000), "3 days ago")
    assert.equal(D.getLastReloadedTimeText(30 * 86400000), "long ago")
    assert.equal(D.generateCacheKey("a"), "cache_0cc175b9c0f1b6a831c399e269772661")
})
