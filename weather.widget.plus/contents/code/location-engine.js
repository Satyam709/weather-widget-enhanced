.pragma library
/*
 * Location engine: pure, side-effect free helpers used by LocationService.qml
 * and the configuration UI to work out "where am I" from several sources.
 *
 * Nothing in here touches QML objects or the network, so the whole file can
 * be unit-tested with plain Node (see tests/unit/location-engine.test.js).
 *
 * Sources, best first:
 *   known   - a location the user confirmed for the Wi-Fi networks around them
 *   manual  - a location the user pinned by hand
 *   gps     - satellite fix (via GeoClue)
 *   wifi    - Wi-Fi access point lookup (beaconDB / any Ichnaea-compatible API)
 *   geoclue - whatever GeoClue reports (Wi-Fi, cell, or its own GeoIP)
 *   ip      - consensus of several IP geolocation providers
 *   cached  - the last good fix, used while offline
 */

var SOURCE_PRIORITY = {
    "known": 0,
    "manual": 0,
    "gps": 1,
    "wifi": 2,
    "geoclue": 3,
    "ip": 5,
    "cached": 9
}

// Accuracy (metres) assumed when a source does not report one.
var DEFAULT_ACCURACY = {
    "known": 50,
    "manual": 50,
    "gps": 30,
    "wifi": 150,
    "geoclue": 5000,
    "ip": 50000,
    "cached": 50000
}

// A fix better than this is considered "precise" (street / neighbourhood level).
var PRECISE_ACCURACY_M = 5000
// IP results within this distance of each other are treated as agreeing.
var IP_AGREEMENT_KM = 100
// Minimum number of access points accepted by Ichnaea-style services.
var MIN_WIFI_APS = 2
// Coarse fixes must move at least this far before we believe the user moved.
var COARSE_MOVE_THRESHOLD_M = 150000
// Maximum number of BSSIDs remembered per known location.
var MAX_KNOWN_BSSIDS = 12
var MAX_KNOWN_LOCATIONS = 50

var DEFAULT_WIFI_SERVICE_URL = "https://api.beacondb.net/v1/geolocate"

// --------------------------------------------------------------------------
// Geometry
// --------------------------------------------------------------------------

function isFiniteNumber(v) {
    return typeof v === "number" && isFinite(v)
}

function isValidCoordinate(lat, lon) {
    lat = Number(lat)
    lon = Number(lon)
    if (!isFiniteNumber(lat) || !isFiniteNumber(lon)) {
        return false
    }
    if (lat < -90 || lat > 90 || lon < -180 || lon > 180) {
        return false
    }
    // (0,0) "Null Island" is what broken providers return on failure.
    if (Math.abs(lat) < 1e-6 && Math.abs(lon) < 1e-6) {
        return false
    }
    return true
}

function toRad(deg) {
    return deg * Math.PI / 180
}

// Great-circle distance in kilometres.
function distanceKm(lat1, lon1, lat2, lon2) {
    var R = 6371.0088
    var dLat = toRad(lat2 - lat1)
    var dLon = toRad(lon2 - lon1)
    var a = Math.sin(dLat / 2) * Math.sin(dLat / 2) +
            Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) *
            Math.sin(dLon / 2) * Math.sin(dLon / 2)
    return 2 * R * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a))
}

function fixDistanceKm(a, b) {
    return distanceKm(a.latitude, a.longitude, b.latitude, b.longitude)
}

function roundTo(value, decimals) {
    var f = Math.pow(10, decimals)
    return Math.round(Number(value) * f) / f
}

// --------------------------------------------------------------------------
// Place identifiers (the strings stored in the "places" config entry)
// --------------------------------------------------------------------------

function makePlaceIdentifier(providerId, lat, lon, alt) {
    var la = roundTo(lat, 4)
    var lo = roundTo(lon, 4)
    var al = Math.round(Number(alt) || 0)
    if (providerId === "metno") {
        return "lat=" + la + "&lon=" + lo + "&altitude=" + al
    }
    return "latitude=" + la + "&longitude=" + lo + "&altitude=" + al
}

function parsePlaceIdentifier(identifier) {
    if (typeof identifier !== "string" || identifier.length === 0) {
        return null
    }
    var out = {}
    var parts = identifier.split("&")
    for (var i = 0; i < parts.length; i++) {
        var kv = parts[i].split("=")
        if (kv.length !== 2) {
            continue
        }
        var k = kv[0].trim().toLowerCase()
        var v = parseFloat(kv[1])
        if (k === "lat" || k === "latitude") out.latitude = v
        else if (k === "lon" || k === "lng" || k === "longitude") out.longitude = v
        else if (k === "altitude" || k === "alt") out.altitude = v
    }
    if (!isValidCoordinate(out.latitude, out.longitude)) {
        return null
    }
    if (!isFiniteNumber(out.altitude)) {
        out.altitude = 0
    }
    return out
}

// --------------------------------------------------------------------------
// Timezones
// --------------------------------------------------------------------------

var TIMEZONE_ALIASES = {
    "asia/calcutta": "Asia/Kolkata",
    "asia/katmandu": "Asia/Kathmandu",
    "asia/saigon": "Asia/Ho_Chi_Minh",
    "europe/kyiv": "Europe/Kiev",
    "asia/rangoon": "Asia/Yangon",
    "america/buenos_aires": "America/Argentina/Buenos_Aires",
    "america/indianapolis": "America/Indiana/Indianapolis",
    "atlantic/faeroe": "Atlantic/Faroe",
    "pacific/truk": "Pacific/Chuuk",
    "pacific/ponape": "Pacific/Pohnpei",
    "utc": "",
    "etc/utc": ""
}

function normalizeTzName(name) {
    return String(name || "").trim().toLowerCase().replace(/ /g, "_")
}

// Returns the id of the TZData entry for an IANA name ("Asia/Kolkata"), or -1.
// Matches exactly (case-insensitive) - never by substring, which used to map
// e.g. "America/Indiana/Indianapolis" to the wrong zone.
function findTimezoneId(tzData, ianaName) {
    if (!tzData || !ianaName) {
        return -1
    }
    var wanted = normalizeTzName(ianaName)
    var candidates = [wanted]
    if (TIMEZONE_ALIASES.hasOwnProperty(wanted) && TIMEZONE_ALIASES[wanted]) {
        candidates.push(normalizeTzName(TIMEZONE_ALIASES[wanted]))
    }
    // Reverse alias: config might hold the new name while TZData has the old one.
    for (var alias in TIMEZONE_ALIASES) {
        if (normalizeTzName(TIMEZONE_ALIASES[alias]) === wanted) {
            candidates.push(alias)
        }
    }
    for (var c = 0; c < candidates.length; c++) {
        for (var i = 0; i < tzData.length; i++) {
            if (normalizeTzName(tzData[i].displayName) === candidates[c]) {
                return (tzData[i].id !== undefined) ? tzData[i].id : i
            }
        }
    }
    return -1
}

// Looks a timezone entry up by id (ids are stable, array order may not be).
function timezoneById(tzData, id) {
    id = parseInt(id)
    if (!tzData || !isFiniteNumber(id) || id < 0) {
        return null
    }
    if (tzData[id] && tzData[id].id === id) {
        return tzData[id]
    }
    for (var i = 0; i < tzData.length; i++) {
        if (tzData[i].id === id) {
            return tzData[i]
        }
    }
    return null
}

// --------------------------------------------------------------------------
// Wi-Fi scan parsing (nmcli)
// --------------------------------------------------------------------------

// Command used to list access points. Terse mode with escaping, so colons in
// BSSIDs/SSIDs come back as "\:".
var NMCLI_WIFI_COMMAND = "nmcli -t -e yes -f ACTIVE,BSSID,SIGNAL,FREQ,SSID device wifi list"

// Splits one terse nmcli line on unescaped ':' and unescapes fields.
function splitNmcliLine(line) {
    var fields = []
    var cur = ""
    for (var i = 0; i < line.length; i++) {
        var ch = line.charAt(i)
        if (ch === "\\" && i + 1 < line.length) {
            cur += line.charAt(i + 1)
            i++
        } else if (ch === ":") {
            fields.push(cur)
            cur = ""
        } else {
            cur += ch
        }
    }
    fields.push(cur)
    return fields
}

function normalizeMac(mac) {
    if (typeof mac !== "string") {
        return ""
    }
    var hex = mac.trim().toLowerCase().replace(/[^0-9a-f]/g, "")
    if (hex.length !== 12) {
        return ""
    }
    var out = []
    for (var i = 0; i < 12; i += 2) {
        out.push(hex.substr(i, 2))
    }
    var joined = out.join(":")
    if (joined === "00:00:00:00:00:00" || joined === "ff:ff:ff:ff:ff:ff") {
        return ""
    }
    return joined
}

// Locally administered MACs (2nd bit of first octet) are often randomised or
// virtual (hotspots, mesh/ISP routers) and are rarely in public databases.
function isLocallyAdministeredMac(mac) {
    var m = normalizeMac(mac)
    if (!m) {
        return false
    }
    return (parseInt(m.substr(0, 2), 16) & 0x02) === 0x02
}

// "_nomap" suffix is the convention for "please don't use me for location".
function isNomapSsid(ssid) {
    return /_nomap$/i.test(String(ssid || ""))
}

// NetworkManager reports signal as a 0-100 quality; map back to dBm.
function signalPercentToDbm(percent) {
    var p = Number(percent)
    if (!isFiniteNumber(p)) {
        return -90
    }
    var dbm = Math.round(p / 2 - 100)
    return Math.max(-100, Math.min(-20, dbm))
}

// Parses `nmcli -t -e yes -f ACTIVE,BSSID,SIGNAL,FREQ,SSID dev wifi list`.
// Returns access points sorted by signal (strongest first), de-duplicated.
function parseNmcliWifiList(stdout) {
    var aps = []
    var seen = {}
    if (typeof stdout !== "string") {
        return aps
    }
    var lines = stdout.split(/\r?\n/)
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i]
        if (!line || line.trim().length === 0) {
            continue
        }
        var f = splitNmcliLine(line)
        if (f.length < 4) {
            continue
        }
        var mac = normalizeMac(f[1])
        if (!mac || seen[mac]) {
            continue
        }
        seen[mac] = true
        var signal = parseInt(f[2])
        var freq = parseInt(String(f[3]).replace(/[^0-9]/g, ""))
        aps.push({
            active: /^(yes|\*)$/i.test(String(f[0]).trim()),
            bssid: mac,
            signalPercent: isFiniteNumber(signal) ? signal : 0,
            signalDbm: signalPercentToDbm(signal),
            frequency: isFiniteNumber(freq) ? freq : 0,
            ssid: f.length > 4 ? f.slice(4).join(":") : ""
        })
    }
    aps.sort(function (a, b) {
        if (a.active !== b.active) return a.active ? -1 : 1
        return b.signalPercent - a.signalPercent
    })
    return aps
}

function activeAccessPoint(aps) {
    for (var i = 0; i < (aps || []).length; i++) {
        if (aps[i].active) {
            return aps[i]
        }
    }
    return null
}

// A short fingerprint of the visible networks, used to skip lookups when
// nothing changed since the last successful detection.
function wifiFingerprint(aps) {
    var macs = []
    for (var i = 0; i < (aps || []).length && macs.length < 6; i++) {
        if (!isNomapSsid(aps[i].ssid)) {
            macs.push(aps[i].bssid)
        }
    }
    macs.sort()
    return macs.join(",")
}

// Fraction of BSSIDs shared between two fingerprints (0..1).
function fingerprintSimilarity(fpA, fpB) {
    if (!fpA || !fpB) {
        return 0
    }
    var a = fpA.split(",")
    var b = fpB.split(",")
    var setB = {}
    for (var i = 0; i < b.length; i++) setB[b[i]] = true
    var common = 0
    for (var j = 0; j < a.length; j++) if (setB[a[j]]) common++
    return common / Math.max(1, Math.min(a.length, b.length))
}

// --------------------------------------------------------------------------
// Wi-Fi geolocation (Ichnaea API: beaconDB, Google, Positon, ...)
// --------------------------------------------------------------------------

function buildWifiGeolocateRequest(aps) {
    var list = []
    for (var i = 0; i < (aps || []).length; i++) {
        var ap = aps[i]
        if (isNomapSsid(ap.ssid) || !normalizeMac(ap.bssid)) {
            continue
        }
        var entry = {
            macAddress: normalizeMac(ap.bssid),
            signalStrength: ap.signalDbm !== undefined ? ap.signalDbm : signalPercentToDbm(ap.signalPercent)
        }
        if (ap.frequency) {
            entry.frequency = ap.frequency
        }
        list.push(entry)
    }
    if (list.length < MIN_WIFI_APS) {
        return null
    }
    return { considerIp: false, wifiAccessPoints: list }
}

// Returns {latitude, longitude, accuracy, fallback} or null.
// When the service could not use the Wi-Fi data it may answer with an IP based
// estimate and a "fallback" field; we report that so it is not mistaken for a
// precise Wi-Fi fix.
function parseWifiGeolocateResponse(body) {
    var data = body
    if (typeof body === "string") {
        try {
            data = JSON.parse(body)
        } catch (e) {
            return null
        }
    }
    if (!data || data.error || !data.location) {
        return null
    }
    var lat = Number(data.location.lat)
    var lon = Number(data.location.lng !== undefined ? data.location.lng : data.location.lon)
    if (!isValidCoordinate(lat, lon)) {
        return null
    }
    var acc = Number(data.accuracy)
    return {
        latitude: lat,
        longitude: lon,
        accuracy: isFiniteNumber(acc) && acc > 0 ? acc : DEFAULT_ACCURACY.wifi,
        fallback: data.fallback ? String(data.fallback) : ""
    }
}

function wifiServiceName(url) {
    var u = String(url || DEFAULT_WIFI_SERVICE_URL)
    if (u.indexOf("beacondb") !== -1) return "beaconDB"
    if (u.indexOf("googleapis") !== -1) return "Google"
    if (u.indexOf("positon") !== -1) return "Positon"
    if (u.indexOf("unwiredlabs") !== -1) return "Unwired Labs"
    var m = u.match(/^[a-z]+:\/\/([^\/:?]+)/i)
    return m ? m[1] : u
}

// --------------------------------------------------------------------------
// IP geolocation
// --------------------------------------------------------------------------

function pickString() {
    for (var i = 0; i < arguments.length; i++) {
        var v = arguments[i]
        if (typeof v === "string" && v.trim().length > 0) {
            return v.trim()
        }
    }
    return ""
}

function ipResult(lat, lon, city, region, country, countryCode, timezone) {
    lat = Number(lat)
    lon = Number(lon)
    if (!isValidCoordinate(lat, lon)) {
        return null
    }
    return {
        latitude: lat,
        longitude: lon,
        city: pickString(city),
        region: pickString(region),
        country: pickString(country),
        countryCode: pickString(countryCode).toUpperCase(),
        timezone: pickString(timezone)
    }
}

function parseIpApiCom(d) {
    if (!d || (d.status && d.status !== "success")) return null
    return ipResult(d.lat, d.lon, d.city, d.regionName, d.country, d.countryCode, d.timezone)
}

function parseIpWhoIs(d) {
    if (!d || d.success === false) return null
    var tz = (d.timezone && typeof d.timezone === "object") ? d.timezone.id : d.timezone
    return ipResult(d.latitude, d.longitude, d.city, d.region, d.country, d.country_code, tz)
}

function parseIpInfo(d) {
    if (!d || d.bogon || typeof d.loc !== "string") return null
    var p = d.loc.split(",")
    if (p.length !== 2) return null
    return ipResult(parseFloat(p[0]), parseFloat(p[1]), d.city, d.region, "", d.country, d.timezone)
}

function parseFreeIpApi(d) {
    if (!d || d.latitude === undefined) return null
    var tz = (d.timeZones && d.timeZones.length) ? d.timeZones[0] : d.timeZone
    return ipResult(d.latitude, d.longitude, d.cityName, d.regionName, d.countryName, d.countryCode, tz)
}

function parseIpApiCo(d) {
    if (!d || d.error) return null
    return ipResult(d.latitude, d.longitude, d.city, d.region, d.country_name, d.country_code, d.timezone)
}

// Ordered by reliability. ipapi.co is last because it rate-limits shared
// (carrier-grade NAT) addresses very aggressively.
var IP_PROVIDERS = [
    { id: "ip-api.com", url: "http://ip-api.com/json/?fields=status,message,city,regionName,country,countryCode,lat,lon,timezone", parse: parseIpApiCom },
    { id: "ipwho.is", url: "https://ipwho.is/", parse: parseIpWhoIs },
    { id: "ipinfo.io", url: "https://ipinfo.io/json", parse: parseIpInfo },
    { id: "freeipapi.com", url: "https://free.freeipapi.com/api/json", parse: parseFreeIpApi }
]

function ipProviderById(id) {
    for (var i = 0; i < IP_PROVIDERS.length; i++) {
        if (IP_PROVIDERS[i].id === id) return IP_PROVIDERS[i]
    }
    return null
}

function parseIpProviderResponse(providerId, body) {
    var p = ipProviderById(providerId)
    if (!p) return null
    var data = body
    if (typeof body === "string") {
        try {
            data = JSON.parse(body)
        } catch (e) {
            return null
        }
    }
    try {
        var r = p.parse(data)
        if (r) r.provider = providerId
        return r
    } catch (e2) {
        return null
    }
}

// Combines results from several IP providers. IP geolocation for mobile and
// CGNAT connections is often wrong by hundreds of km, and providers disagree,
// so we pick the largest group of results that agree with each other and
// report an honest accuracy for it.
function combineIpResults(results) {
    var valid = []
    for (var i = 0; i < (results || []).length; i++) {
        var r = results[i]
        if (r && isValidCoordinate(r.latitude, r.longitude)) {
            valid.push(r)
        }
    }
    if (valid.length === 0) {
        return null
    }

    var bestIdx = 0
    var bestCount = -1
    for (var a = 0; a < valid.length; a++) {
        var count = 0
        for (var b = 0; b < valid.length; b++) {
            if (a !== b && fixDistanceKm(valid[a], valid[b]) <= IP_AGREEMENT_KM) {
                count++
            }
        }
        if (count > bestCount) {
            bestCount = count
            bestIdx = a
        }
    }

    var cluster = []
    for (var c = 0; c < valid.length; c++) {
        if (c === bestIdx || fixDistanceKm(valid[bestIdx], valid[c]) <= IP_AGREEMENT_KM) {
            cluster.push(valid[c])
        }
    }

    var lat = 0, lon = 0
    for (var k = 0; k < cluster.length; k++) {
        lat += cluster[k].latitude
        lon += cluster[k].longitude
    }
    lat /= cluster.length
    lon /= cluster.length

    var radiusKm = 0
    for (var m = 0; m < cluster.length; m++) {
        radiusKm = Math.max(radiusKm, distanceKm(lat, lon, cluster[m].latitude, cluster[m].longitude))
    }

    // Spread of *all* answers, to tell the user how much providers disagree.
    var spreadKm = 0
    for (var x = 0; x < valid.length; x++) {
        for (var y = x + 1; y < valid.length; y++) {
            spreadKm = Math.max(spreadKm, fixDistanceKm(valid[x], valid[y]))
        }
    }

    var conflicting = valid.length > 1 && cluster.length * 2 <= valid.length
    var accuracyKm = Math.max(25, radiusKm * 1.5)
    if (cluster.length === 1) {
        accuracyKm = Math.max(50, accuracyKm)
    }
    if (conflicting) {
        accuracyKm = Math.max(accuracyKm, spreadKm / 2)
    }

    var head = cluster[0]
    var providers = []
    for (var n = 0; n < cluster.length; n++) {
        if (cluster[n].provider) providers.push(cluster[n].provider)
    }
    return {
        source: "ip",
        latitude: lat,
        longitude: lon,
        accuracy: Math.round(accuracyKm * 1000),
        city: head.city,
        region: head.region,
        country: head.country,
        countryCode: head.countryCode,
        timezone: head.timezone || "",
        providers: providers,
        responses: valid.length,
        agreeing: cluster.length,
        spreadKm: Math.round(spreadKm),
        conflicting: conflicting
    }
}

// --------------------------------------------------------------------------
// Reverse geocoding -> human readable names
// --------------------------------------------------------------------------

function composeName(locality, city, region, country) {
    locality = pickString(locality)
    city = pickString(city)
    region = pickString(region)
    var parts = []
    if (locality) parts.push(locality)
    if (city && city.toLowerCase() !== locality.toLowerCase()) parts.push(city)
    if (parts.length === 1 && region && region.toLowerCase() !== parts[0].toLowerCase()) parts.push(region)
    if (parts.length === 0) {
        if (region) parts.push(region)
        if (country) parts.push(pickString(country))
    }
    return parts.join(", ")
}

function placeName(locality, city, region, country, countryCode) {
    var name = composeName(locality, city, region, country)
    if (!name) {
        return null
    }
    return {
        name: name,
        locality: pickString(locality),
        city: pickString(city),
        region: pickString(region),
        country: pickString(country),
        countryCode: pickString(countryCode).toUpperCase()
    }
}

// zoom: 14 = suburb / neighbourhood, 10 = city / district.
function nominatimReverseUrl(lat, lon, lang, zoom) {
    var z = Math.max(3, Math.min(18, parseInt(zoom) || 14))
    return "https://nominatim.openstreetmap.org/reverse?format=jsonv2&zoom=" + z + "&addressdetails=1" +
            "&lat=" + roundTo(lat, 5) + "&lon=" + roundTo(lon, 5) +
            "&accept-language=" + encodeURIComponent(lang || "en")
}

function photonReverseUrl(lat, lon, lang) {
    var l = String(lang || "en").substr(0, 2)
    if (["en", "de", "fr"].indexOf(l) === -1) l = "en"
    return "https://photon.komoot.io/reverse?lat=" + roundTo(lat, 5) + "&lon=" + roundTo(lon, 5) + "&lang=" + l
}

function bigDataCloudReverseUrl(lat, lon, lang) {
    return "https://api.bigdatacloud.net/data/reverse-geocode-client?latitude=" + roundTo(lat, 5) +
            "&longitude=" + roundTo(lon, 5) + "&localityLanguage=" + encodeURIComponent(String(lang || "en").substr(0, 2))
}

// coarse: the fix is only accurate to tens of km, so naming a suburb or
// village would be misleading - report the town / district instead.
function parseNominatimReverse(d, coarse) {
    if (!d || d.error || !d.address) return null
    var a = d.address
    if (coarse) {
        var town = pickString(a.city, a.town, a.state_district, a.county, a.municipality)
        return placeName("", town || pickString(d.name), a.state, a.country, a.country_code)
    }
    var locality = pickString(a.suburb, a.neighbourhood, a.quarter, a.city_district, a.village, a.hamlet, a.town)
    // Second part: the town / city, else the village a quarter belongs to
    // ("Kunnuvazhy, Marampilly"), else the county / tehsil for villages
    // ("Marampilly, Kunnathunad") - never the locality itself again.
    var city = pickString(a.city, a.town !== locality ? a.town : "", a.municipality,
                          a.village !== locality ? a.village : "", a.county, a.state_district)
    if (!city && !locality) city = pickString(a.village, a.hamlet)
    if (locality === city) locality = ""
    if (!locality && !city) {
        locality = pickString(d.name)
    }
    return placeName(locality, city, a.state, a.country, a.country_code)
}

function parsePhotonReverse(d, coarse) {
    if (!d || !d.features || d.features.length === 0) return null
    var p = d.features[0].properties || {}
    var locality = coarse ? "" : pickString(p.district, p.locality)
    var city = pickString(p.city, p.town, p.village, p.county)
    if (!locality && !city && p.type === "city") city = pickString(p.name)
    return placeName(locality, city, p.state, p.country, p.countrycode)
}

function parseBigDataCloudReverse(d, coarse) {
    if (!d || d.status === 401 || d.countryName === undefined) return null
    var locality = coarse ? "" : pickString(d.locality)
    var city = pickString(d.city)
    if (locality === city) locality = ""
    return placeName(locality, city, d.principalSubdivision, d.countryName, d.countryCode)
}

var REVERSE_GEOCODERS = [
    { id: "nominatim", url: nominatimReverseUrl, parse: parseNominatimReverse, needsUserAgent: true },
    { id: "photon", url: photonReverseUrl, parse: parsePhotonReverse },
    { id: "bigdatacloud", url: bigDataCloudReverseUrl, parse: parseBigDataCloudReverse }
]

function parseReverseGeocode(geocoderId, body, coarse) {
    var data = body
    if (typeof body === "string") {
        try {
            data = JSON.parse(body)
        } catch (e) {
            return null
        }
    }
    for (var i = 0; i < REVERSE_GEOCODERS.length; i++) {
        if (REVERSE_GEOCODERS[i].id === geocoderId) {
            try {
                return REVERSE_GEOCODERS[i].parse(data, !!coarse)
            } catch (e2) {
                return null
            }
        }
    }
    return null
}

// Name to show when reverse geocoding failed.
function fallbackName(fix) {
    if (fix && fix.city) {
        return composeName("", fix.city, fix.region, fix.country)
    }
    if (fix && isValidCoordinate(fix.latitude, fix.longitude)) {
        return roundTo(fix.latitude, 3) + ", " + roundTo(fix.longitude, 3)
    }
    return ""
}

// --------------------------------------------------------------------------
// Remembered ("known") locations tied to Wi-Fi networks
// --------------------------------------------------------------------------

function parseKnownLocations(str) {
    if (Array.isArray(str)) return str
    try {
        var v = JSON.parse(str || "[]")
        return Array.isArray(v) ? v.filter(function (e) {
            return e && isValidCoordinate(e.latitude, e.longitude)
        }) : []
    } catch (e) {
        return []
    }
}

// Finds the remembered location matching the visible access points.
// BSSID matches win; matching only the SSID of the connected network is a
// weaker fallback (ISP-default SSIDs exist in many homes).
function matchKnownLocation(known, aps) {
    if (!known || known.length === 0 || !aps || aps.length === 0) {
        return null
    }
    var visible = {}
    for (var i = 0; i < aps.length; i++) {
        visible[aps[i].bssid] = aps[i]
    }
    var active = activeAccessPoint(aps)
    var best = null
    for (var k = 0; k < known.length; k++) {
        var entry = known[k]
        var matched = []
        var score = 0
        var bssids = entry.bssids || []
        for (var b = 0; b < bssids.length; b++) {
            var ap = visible[normalizeMac(bssids[b])]
            if (ap) {
                matched.push(ap.bssid)
                score += ap.active ? 3 : 1
            }
        }
        var via = matched.length > 0 ? "bssid" : ""
        if (!via && active && entry.ssid && active.ssid && entry.ssid === active.ssid && !isNomapSsid(active.ssid)) {
            via = "ssid"
            score = 0.5
        }
        if (!via) {
            continue
        }
        if (!best || score > best.score) {
            best = { entry: entry, score: score, matched: matched, via: via }
        }
    }
    return best
}

function makeKnownId(now) {
    return "loc-" + Math.round(Number(now) || 0).toString(36) + "-" + Math.floor(Math.random() * 1e6).toString(36)
}

// Adds (or updates) a remembered location for the current Wi-Fi networks.
// place: {name, latitude, longitude, altitude, timezone, timezoneID}
// Returns a new array; the input is not modified.
function rememberKnownLocation(known, place, aps, now) {
    var list = (known || []).map(function (e) {
        return JSON.parse(JSON.stringify(e))
    })
    var useful = []
    for (var i = 0; i < (aps || []).length && useful.length < MAX_KNOWN_BSSIDS; i++) {
        if (!isNomapSsid(aps[i].ssid) && normalizeMac(aps[i].bssid)) {
            useful.push(normalizeMac(aps[i].bssid))
        }
    }
    if (useful.length === 0 || !place || !isValidCoordinate(place.latitude, place.longitude)) {
        return list
    }
    var active = activeAccessPoint(aps)
    var usefulSet = {}
    useful.forEach(function (m) { usefulSet[m] = true })

    // Networks seen here no longer identify any other remembered place.
    list.forEach(function (e) {
        e.bssids = (e.bssids || []).filter(function (m) { return !usefulSet[normalizeMac(m)] })
        if (active && e.ssid === active.ssid && fixDistanceKm(e, place) > 0.5) {
            e.ssid = ""
        }
    })

    var target = null
    for (var j = 0; j < list.length; j++) {
        if (fixDistanceKm(list[j], place) <= 0.3) {
            target = list[j]
            break
        }
    }
    if (!target) {
        target = { id: makeKnownId(now), created: now }
        list.push(target)
    }
    var merged = useful.concat((target.bssids || []).filter(function (m) { return !usefulSet[normalizeMac(m)] }))
    target.bssids = merged.slice(0, MAX_KNOWN_BSSIDS)
    target.ssid = (active && !isNomapSsid(active.ssid)) ? active.ssid : (target.ssid || "")
    target.name = place.name || target.name || fallbackName(place)
    target.latitude = roundTo(place.latitude, 5)
    target.longitude = roundTo(place.longitude, 5)
    target.altitude = Math.round(Number(place.altitude) || 0)
    target.timezone = place.timezone || target.timezone || ""
    if (place.timezoneID !== undefined) target.timezoneID = place.timezoneID
    target.updated = now

    // Drop entries that lost all their networks, keep the most recent ones.
    list = list.filter(function (e) { return (e.bssids && e.bssids.length > 0) || e.ssid })
    list.sort(function (a, b) { return (b.updated || 0) - (a.updated || 0) })
    return list.slice(0, MAX_KNOWN_LOCATIONS)
}

function forgetKnownLocation(known, id) {
    return (known || []).filter(function (e) { return e.id !== id })
}

// --------------------------------------------------------------------------
// Choosing between candidate fixes
// --------------------------------------------------------------------------

function normalizeFix(fix) {
    if (!fix || !isValidCoordinate(fix.latitude, fix.longitude)) {
        return null
    }
    var out = {}
    for (var k in fix) out[k] = fix[k]
    out.latitude = Number(fix.latitude)
    out.longitude = Number(fix.longitude)
    var acc = Number(fix.accuracy)
    out.accuracy = isFiniteNumber(acc) && acc > 0 ? acc : (DEFAULT_ACCURACY[fix.source] || 50000)
    return out
}

// Ranks candidates: remembered/manual locations always win, then any precise
// fix (best accuracy first), then coarse ones by accuracy and source priority.
function chooseBestFix(candidates) {
    var list = []
    for (var i = 0; i < (candidates || []).length; i++) {
        var n = normalizeFix(candidates[i])
        if (n) list.push(n)
    }
    if (list.length === 0) {
        return null
    }
    list.sort(function (a, b) {
        var pa = SOURCE_PRIORITY[a.source] !== undefined ? SOURCE_PRIORITY[a.source] : 8
        var pb = SOURCE_PRIORITY[b.source] !== undefined ? SOURCE_PRIORITY[b.source] : 8
        if ((pa === 0) !== (pb === 0)) return pa === 0 ? -1 : 1
        var preciseA = a.accuracy <= PRECISE_ACCURACY_M
        var preciseB = b.accuracy <= PRECISE_ACCURACY_M
        if (preciseA !== preciseB) return preciseA ? -1 : 1
        if (a.accuracy !== b.accuracy) return a.accuracy - b.accuracy
        return pa - pb
    })
    return list[0]
}

// Decides whether a new fix should replace the one in use. Avoids flapping
// between IP providers that disagree by a few tens of km, but follows real
// moves and accuracy improvements.
function shouldReplaceFix(oldFix, newFix) {
    var n = normalizeFix(newFix)
    if (!n) return false
    var o = normalizeFix(oldFix)
    if (!o) return true
    if (n.source === "known" || n.source === "manual") {
        return o.source !== n.source || fixDistanceKm(o, n) > 0.05 || (n.name && n.name !== o.name)
    }
    if (o.source === "known" || o.source === "manual") {
        // Left the remembered place (or user asked to re-detect).
        return true
    }
    if (n.accuracy * 2 <= o.accuracy) return true
    var movedM = fixDistanceKm(o, n) * 1000
    if (o.accuracy > PRECISE_ACCURACY_M && n.accuracy > PRECISE_ACCURACY_M) {
        // Two coarse (IP-level) estimates: services return different answers
        // for the same connection (seen: 120 km apart, both "±25 km"), so only
        // a large jump means the user actually travelled.
        return movedM > Math.max(COARSE_MOVE_THRESHOLD_M, o.accuracy + n.accuracy)
    }
    return movedM > Math.max(1000, (o.accuracy + n.accuracy) / 2)
}

// --------------------------------------------------------------------------
// Presentation helpers
// --------------------------------------------------------------------------

function formatAccuracy(meters) {
    var m = Number(meters)
    if (!isFiniteNumber(m) || m <= 0) return ""
    if (m < 1000) return "±" + Math.max(5, Math.round(m / 5) * 5) + " m"
    if (m < 10000) return "±" + roundTo(m / 1000, 1) + " km"
    return "±" + Math.round(m / 1000) + " km"
}

function confidenceLevel(meters) {
    var m = Number(meters)
    if (!isFiniteNumber(m) || m <= 0) return "unknown"
    if (m <= 1000) return "high"
    if (m <= 10000) return "medium"
    return "low"
}

// Untranslated labels; QML wraps them in i18n().
function sourceLabel(source, fix) {
    switch (source) {
    case "known": return "Saved Wi-Fi location"
    case "manual": return "Set manually"
    case "gps": return "GPS"
    case "wifi": return "Wi-Fi"
    case "geoclue":
        if (fix && fix.accuracy >= 20000) return "Location service (IP based)"
        return "Location service"
    case "ip": return "IP address"
    case "cached": return "Last known location"
    }
    return String(source || "")
}

function sourceIcon(source) {
    switch (source) {
    case "known": return "network-wireless-connected-100"
    case "manual": return "mark-location"
    case "gps": return "gps"
    case "wifi": return "network-wireless"
    case "geoclue": return "find-location"
    case "ip": return "network-wired"
    case "cached": return "document-open-recent"
    }
    return "find-location"
}

// Short relative age ("now", "5 min", "3 h", "2 d").
function formatAge(ms) {
    var s = Math.max(0, Math.round(Number(ms) / 1000))
    if (!isFiniteNumber(s) || s < 60) return "now"
    var m = Math.round(s / 60)
    if (m < 60) return m + " min"
    var h = Math.round(m / 60)
    if (h < 48) return h + " h"
    return Math.round(h / 24) + " d"
}

// --------------------------------------------------------------------------
// Forward geocoding (place search) via Open-Meteo's geocoding API
// --------------------------------------------------------------------------

function openMeteoSearchUrl(query, lang, count) {
    var l = String(lang || "en").substr(0, 2).toLowerCase()
    return "https://geocoding-api.open-meteo.com/v1/search?name=" + encodeURIComponent(String(query || "").trim()) +
            "&count=" + (count || 10) + "&language=" + encodeURIComponent(l) + "&format=json"
}

// Returns [{location, area, country, countryCode, latitude, longitude,
//           altitude, timezone, timezoneId, timezoneDisplay}]
function parseOpenMeteoSearch(body, tzData) {
    var data = body
    if (typeof body === "string") {
        try {
            data = JSON.parse(body)
        } catch (e) {
            return []
        }
    }
    if (!data || !Array.isArray(data.results)) {
        return []
    }
    var out = []
    for (var i = 0; i < data.results.length; i++) {
        var r = data.results[i]
        if (!r || !isValidCoordinate(r.latitude, r.longitude)) {
            continue
        }
        var tzId = findTimezoneId(tzData, r.timezone)
        var area = pickString(r.admin1, r.admin2)
        if (r.admin2 && r.admin1 && r.admin2 !== r.name && r.admin2 !== r.admin1) {
            area = r.admin2 + ", " + r.admin1
        }
        out.push({
            location: pickString(r.name),
            area: area,
            country: pickString(r.country),
            countryCode: pickString(r.country_code).toUpperCase(),
            latitude: Number(r.latitude),
            longitude: Number(r.longitude),
            altitude: Math.round(Number(r.elevation) || 0),
            timezone: pickString(r.timezone),
            timezoneId: tzId,
            timezoneDisplay: tzId >= 0 && tzData ? String(timezoneById(tzData, tzId).displayName).replace(/_/g, " ") : ""
        })
    }
    return out
}

// "Kreuzberg, State of Berlin, Germany" style label for a search result.
function searchResultLabel(r) {
    if (!r) return ""
    var parts = [r.location]
    if (r.area) parts.push(r.area)
    if (r.country) parts.push(r.country)
    return parts.filter(function (p) { return !!p }).join(", ")
}

// Short alias suitable for the place list ("Kreuzberg, State of Berlin").
function searchResultAlias(r) {
    if (!r) return ""
    var area = String(r.area || "").split(",")[0].trim()
    if (area && area !== r.location) return r.location + ", " + area
    if (r.country) return r.location + ", " + r.country
    return r.location
}

// --------------------------------------------------------------------------
// Google Geolocation API (same database Chrome/Android use - by far the best
// Wi-Fi coverage). Needs the user's own API key.
// --------------------------------------------------------------------------

var GOOGLE_GEOLOCATE_URL = "https://www.googleapis.com/geolocation/v1/geolocate"

function googleGeolocateUrl(apiKey) {
    return GOOGLE_GEOLOCATE_URL + "?key=" + encodeURIComponent(String(apiKey || "").trim())
}

function isGoogleUrl(url) {
    return /googleapis\.com\/geolocation\//i.test(String(url || ""))
}

// Wi-Fi channel from a centre frequency in MHz (2.4, 5 and 6 GHz bands).
function frequencyToChannel(freq) {
    var f = Number(freq)
    if (!isFiniteNumber(f) || f <= 0) return 0
    if (f === 2484) return 14
    if (f >= 2412 && f < 2484) return Math.round((f - 2407) / 5)
    if (f >= 5955 && f <= 7115) return Math.round((f - 5950) / 5)
    if (f >= 5000 && f < 5955) return Math.round((f - 5000) / 5)
    return 0
}

// Google only accepts macAddress, signalStrength, age, channel and
// signalToNoiseRatio - unknown fields (like Ichnaea's "frequency") may be
// rejected, so build a strict request.
function buildGoogleGeolocateRequest(aps) {
    var base = buildWifiGeolocateRequest(aps)
    if (!base) {
        return null
    }
    var byMac = {}
    for (var i = 0; i < aps.length; i++) {
        byMac[normalizeMac(aps[i].bssid)] = aps[i]
    }
    return {
        considerIp: false,
        wifiAccessPoints: base.wifiAccessPoints.map(function (w) {
            var e = { macAddress: w.macAddress, signalStrength: w.signalStrength }
            var ch = frequencyToChannel(byMac[w.macAddress] ? byMac[w.macAddress].frequency : 0)
            if (ch > 0) e.channel = ch
            return e
        })
    }
}

// Request body for whichever service the URL points at.
function buildGeolocateRequestFor(url, aps) {
    return isGoogleUrl(url) ? buildGoogleGeolocateRequest(aps) : buildWifiGeolocateRequest(aps)
}

// Extracts {status, reason, message} from a Google/Ichnaea error body.
function parseGeolocateError(body) {
    var data = body
    if (typeof body === "string") {
        try {
            data = JSON.parse(body)
        } catch (e) {
            return { status: "", reason: "", message: "" }
        }
    }
    var err = (data && data.error) || {}
    // Google puts the specific reason (API_KEY_INVALID, SERVICE_DISABLED...)
    // in "details" and often only a generic one ("badRequest") in "errors".
    var reasons = []
    for (var i = 0; err.details && i < err.details.length; i++) {
        if (err.details[i].reason) reasons.push(String(err.details[i].reason))
    }
    for (var j = 0; err.errors && j < err.errors.length; j++) {
        if (err.errors[j].reason) reasons.push(String(err.errors[j].reason))
    }
    var reason = reasons.join(" ")
    return { status: String(err.status || ""), reason: reason, message: String(err.message || "") }
}

// Untranslated, user-facing explanation of a failed Wi-Fi lookup.
function describeGeolocateError(httpStatus, body, apCount) {
    var e = parseGeolocateError(body)
    var r = (e.reason + " " + e.status).toLowerCase()
    if (httpStatus === 404 || r.indexOf("notfound") !== -1) {
        return "notFound"
    }
    if (r.indexOf("keyinvalid") !== -1 || r.indexOf("api_key_invalid") !== -1 || (httpStatus === 400 && /api key/i.test(e.message))) {
        return "keyInvalid"
    }
    if (r.indexOf("billing") !== -1 || /billing/i.test(e.message)) {
        return "billing"
    }
    if (r.indexOf("accessnotconfigured") !== -1 || r.indexOf("service_disabled") !== -1 || /has not been used|is disabled/i.test(e.message)) {
        return "apiDisabled"
    }
    if (r.indexOf("api_key_service_blocked") !== -1 || r.indexOf("referer") !== -1 || r.indexOf("ip_address_blocked") !== -1) {
        return "keyRestricted"
    }
    if (httpStatus === 429 || r.indexOf("limit") !== -1 || r.indexOf("quota") !== -1 || r.indexOf("resource_exhausted") !== -1) {
        return "quota"
    }
    if (httpStatus === 401 || httpStatus === 403) {
        return "denied"
    }
    if (httpStatus === 0) {
        return "network"
    }
    return "http"
}
