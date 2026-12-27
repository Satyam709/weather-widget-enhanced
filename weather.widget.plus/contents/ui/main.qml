/*
 * Copyright 2015  Martin Kotelnik <clearmartin@seznam.cz>
 *
 * This program is free software; you can redistribute it and/or
 * modify it under the terms of the GNU General Public License as
 * published by the Free Software Foundation; either version 2 of
 * the License, or (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <http: //www.gnu.org/licenses/>.
 */
import QtQuick 2.15
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import QtQuick.Controls
// import QtQuick.Window
import org.kde.plasma.components 3.0 as PlasmaComponents
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.kirigami as Kirigami
import "providers"
import "../code/data-loader.js" as DataLoader
import "../code/config-utils.js" as ConfigUtils
import "../code/icons.js" as IconTools
import "../code/unit-utils.js" as UnitUtils
import "../code/timezoneData.js" as TZ
import "../code/location-engine.js" as LocationEngine

PlasmoidItem {
    id: main
    Plasmoid.backgroundHints: PlasmaCore.Types.DefaultBackground | PlasmaCore.Types.ConfigurableBackground

    /* Includes */
    WeatherCache {
        id: weatherCache
        cacheId: cacheData.plasmoidCacheId
    }
    Plasma5Support.DataSource {
        id: dataSource
        engine: "time"
        connectedSources: ["Local"]
        interval: 0
    }
    FontLoader {
        source: "../fonts/weathericons-regular-webfont-2.0.11.ttf"
    }
    OpenMeteo {
        id: omProvider
    }
    MetNo {
        id: metnoProvider
    }
    OpenWeatherMap {
        id: owmProvider
    }
    LocationService {
        id: locationService
        useGeoclue: plasmoid.configuration.locationUseGeoclue
        useWifi: plasmoid.configuration.locationUseWifi
        useIp: plasmoid.configuration.locationUseIp
        wifiServiceUrl: plasmoid.configuration.locationWifiServiceUrl
        googleApiKey: plasmoid.configuration.locationGoogleApiKey
        knownLocationsJson: plasmoid.configuration.knownLocations
        onFinished: (fix, report) => main.onLocationDetected(fix, report)
    }
    property bool loadingDataComplete: false

    // Automatic location state (for the "current location" place)
    readonly property int meteogramModelCount: meteogramModel.count
    property var locationFix: null          // fix in use: {source, latitude, longitude, accuracy, name, timestamp, ...}
    property var locationReport: []         // per-source diagnostics of the last detection
    readonly property bool locating: locationService.busy
    property string locationError: ""
    property bool applyingLocation: false   // we are writing "places" ourselves

    // Weather download state shown in the UI
    property bool loadingError: false
    property string loadingErrorText: ""
    property int loadGeneration: 0
    property double lastTickTime: 0
    property bool resumePending: false

    /* GUI layout stuff */
    property Component fr: FullRepresentation { }
    property Component cr: CompactRepresentation { }
    property Component frInTray: FullRepresentationInTray { }
    property Component crInTray: CompactRepresentationInTray { }

    compactRepresentation: inTray ? crInTray : cr
    fullRepresentation: inTray ? frInTray : fr

    // switchWidth: inTray ? 256 : undefined
    // switchHeight: inTray ? 128 : undefined

    preferredRepresentation: inTray ? undefined : onDesktop ? (desktopMode === 1 ? fullRepresentation : compactRepresentation) : compactRepresentation

    property bool vertical: (plasmoid.formFactor === PlasmaCore.Types.Vertical)
    property bool onDesktop: (plasmoid.location === PlasmaCore.Types.Desktop || plasmoid.location === PlasmaCore.Types.Floating)


    toolTipTextFormat: Text.RichText

    // User Preferences
    property int mgAxisFontSize: plasmoid.configuration.mgAxisFontSize
    property int mgPressureFontSize: plasmoid.configuration.mgAxisFontSize
    property int mgHoursFontSize: plasmoid.configuration.mgHoursFontSize
    property int mgTrailingZeroesFontSize: plasmoid.configuration.mgTrailingZeroesFontSize
    // property int tempLabelPosition: plasmoid.configuration.tempLabelPosition
    // property int pressureLabelPosition: plasmoid.configuration.pressureLabelPosition

    property int widgetWidthInTray: plasmoid.configuration.widgetWidthInTray
    property int widgetHeightInTray: plasmoid.configuration.widgetHeightInTray
    property int hourSpanOm: plasmoid.configuration.hourSpanOm
    property int widgetWidth: plasmoid.configuration.widgetWidth
    property int widgetHeight: plasmoid.configuration.widgetHeight
    property int layoutType: plasmoid.configuration.layoutType
    property int widgetOrder: plasmoid.configuration.widgetOrder
    property int desktopMode: plasmoid.configuration.desktopMode
    property int iconSizeMode: plasmoid.configuration.iconSizeMode
    property int textSizeMode: plasmoid.configuration.textSizeMode
    property bool debugLogging: plasmoid.configuration.debugLogging
    property int inTrayActiveTimeoutSec: plasmoid.configuration.inTrayActiveTimeoutSec
    property string widgetFontName: (plasmoid.configuration.widgetFontName === "") ? Kirigami.Theme.defaultFont : plasmoid.configuration.widgetFontName
    property int widgetFontSize: plasmoid.configuration.widgetFontSize
    property int temperatureType: plasmoid.configuration.temperatureType
    property int timezoneType: plasmoid.configuration.timezoneType
    property int pressureType: plasmoid.configuration.pressureType
    property int windSpeedType: plasmoid.configuration.windSpeedType
    property int precType: plasmoid.configuration.precType
    property bool twelveHourClockEnabled: Qt.locale().timeFormat(Locale.ShortFormat).toString().indexOf('AP') > -1
    property bool env_QML_XHR_ALLOW_FILE_READ: plasmoid.configuration.qml_XHR_ALLOW_FILE_READ
    property bool inTray: (plasmoid.containment.containmentType === 129) && ((plasmoid.formFactor === 2) || (plasmoid.formFactor === 3))
    // property bool expanded: plasmoid.expanded
    readonly property string placesStr: plasmoid.configuration.places

    // Cache, Last Load Time, Widget Status
    property string fullRepresentationAlias
    property string iconNameStr
    property string temperatureStr
    property bool meteogramModelChanged: false
    property int nextDaysCount

    property var loadingData: ({
                                   loadingDatainProgress: false,            // Download Attempt in progress Flag.
                                   loadingDataTimeoutMs: 15000,             // Download Timeout in ms.
                                   loadingXhrs: [],                         // Array of Download Attempt Objects
                                   loadingError: false,                     // Whether the last Download Attempt was successful
                                   lastloadingStartTime: 0,                 // Time download last attempted.
                                   lastloadingSuccessTime: 0,               // Time download last successful.
                                   failedAttemptCount: 0
                               })
    property string lastReloadedText: "⬇ " + i18n("not updated yet")

    property var cacheData: ({
                                 plasmoidCacheId: plasmoid.id,
                                 cacheKey: "",
                                 cacheMap: ({})
                             })

    // Current Place Data
    property var currentPlace: ({
                                    alias: "",
                                    identifier: "",
                                    provider: "",
                                    providerId:"",
                                    timezoneID: 0,
                                    timezoneShortName: "",
                                    timezoneOffset: 0,
                                    creditLink: "",
                                    creditLabel: "",
                                    cacheID: "",
                                    nextReload: 0
                                })

    property int placesCount
    property bool currentPlaceIsDetected: false

    property var timerData: ({
                                 reloadIntervalMin: 0 ,   // Download Attempt Frequency in minutes
                                 reloadIntervalMs: 0,               // Download Attempt Frequency in milliseconds
                                 nextReload: 0                 // Time next download is due.
                             })



    property bool useOnlineWeatherData: true


    /* Data Models */
    property var currentWeatherModel
    ListModel {
        id: nextDaysModel
    }
    ListModel {
        id: meteogramModel
    }



    onLoadingDataCompleteChanged: {
        dbgprint2("loadingDataComplete:" + loadingDataComplete)
    }

    onEnv_QML_XHR_ALLOW_FILE_READChanged: {
        plasmoid.configuration.qml_XHR_ALLOW_FILE_READ = env_QML_XHR_ALLOW_FILE_READ
        dbgprint("QML_XHR_ALLOW_FILE_READ Enabled: " + env_QML_XHR_ALLOW_FILE_READ)
    }

    property bool initialized: false

    onPlacesStrChanged: {
        // Ignore the initial binding evaluation (Component.onCompleted loads
        // the first place) and our own writes.
        if (applyingLocation || !initialized) {
            return
        }
        let places = ConfigUtils.getPlacesArray()
        placesCount = places.length
        if (places.length === 0) {
            setNextPlace(true)
            return
        }
        let i = Math.min(Math.max(plasmoid.configuration.placeIndex, 0), places.length - 1)
        let p = places[i]
        // Only reload when the place on screen actually changed (the old code
        // compared an object to a string and reloaded on every edit).
        if (p.providerId !== currentPlace.providerId ||
                p.placeIdentifier !== currentPlace.identifier ||
                p.placeAlias !== currentPlace.alias ||
                p.isCurrentLocation !== currentPlaceIsDetected ||
                parseInt(p.timezoneID) !== parseInt(currentPlace.timezoneID)) {
            setNextPlace(true)
        }
    }

    function dbgprint(msg) {
        if (!debugLogging) {
            return
        }

        print("[kate weatherWidget] " + msg)
    }
    function dbgprint2(msg) {
        if (!debugLogging) {
            return
        }
        console.log("\n\n")
        console.log("*".repeat(msg.length + 4))
        console.log("* " + msg +" *")
        console.log("*".repeat(msg.length + 4))
    }

    function getLocalTimeZone() {
        var local = dataSource.data["Local"]
        return (local && local["Timezone Abbreviation"]) ? local["Timezone Abbreviation"] : ""
    }
    function getLocalOffsetSeconds() {
        var local = dataSource.data["Local"]
        if (local && local["Offset"] !== undefined) {
            return parseInt(local["Offset"])
        }
        return -new Date().getTimezoneOffset() * 60
    }
    // TZData id of the system timezone, or -1.
    function systemTimezoneId() {
        var local = dataSource.data["Local"]
        var name = (local && local["Timezone"]) ? local["Timezone"] : ""
        return LocationEngine.findTimezoneId(TZ.TZData, name)
    }
    function dateNow() {
        var now=new Date().getTime()
        return now
    }

    function setCurrentProviderAccordingId(providerId) {
        currentPlace.providerId = providerId
        if (providerId === "owm") {
            dbgprint("setting provider OpenWeatherMap")
            return owmProvider
        }
        if (providerId === "metno") {
            dbgprint("setting provider metno")
            return metnoProvider
        }
        if (providerId === "om") {
            dbgprint("setting provider OpenMeteo")
            return omProvider
        }
    }
    function emptyWeatherModel() {
        return {
            temperature: -9999,
            iconName: 0,
            windDirection: 0,
            windSpeedMps: 0,
            pressureHpa: 0,
            humidity: 0,
            cloudiness: 0,
            sunRise: new Date("2000-01-01T00:00:00"),
            sunSet: new Date("2000-01-01T00:00:00"),
            sunRiseTime: "0:00",
            sunSetTime: "0:00",
            isDay: false,
            nearFutureWeather: {
                iconName: null,
                temperature: null
            }
        }
    }
    function setNextPlace(initial,direction) {
        if (direction === undefined) {
            direction = "+"
        }
        var places = ConfigUtils.getPlacesArray()
        placesCount = places.length
        if (places.length === 0) {
            showStatusPlace(i18n("No location configured"))
            return
        }
        var placeIndex = plasmoid.configuration.placeIndex
        dbgprint("places count=" + placesCount + ", placeIndex=" + placeIndex)
        if (!initial) {
            (direction === "+") ? placeIndex++ : placeIndex--
        }
        if (placeIndex > places.length - 1) {
            placeIndex = 0
        }
        if (placeIndex < 0 ) {
            placeIndex = places.length - 1
        }
        if (plasmoid.configuration.placeIndex !== placeIndex) {
            plasmoid.configuration.placeIndex = placeIndex
        }
        dbgprint("placeIndex now: " + placeIndex)
        var placeObject = places[placeIndex]

        if (placeObject.isCurrentLocation === true) {
            currentPlaceIsDetected = true
            if (!locationFix) {
                locationFix = readStoredFix()
            }
            // The place was changed elsewhere (e.g. "Detect now" in the
            // settings): a stored fix for other coordinates is stale.
            var placeCoords = LocationEngine.parsePlaceIdentifier(placeObject.placeIdentifier)
            if (locationFix && placeCoords &&
                    LocationEngine.distanceKm(placeCoords.latitude, placeCoords.longitude, locationFix.latitude, locationFix.longitude) > 1) {
                locationFix = null
                storeFix(null)
            }
            if (ConfigUtils.placeHasCoordinates(placeObject)) {
                // Show the last known position right away, refine in the background.
                loadPlace(placeObject)
            } else {
                showStatusPlace(i18n("Locating…"), placeObject)
            }
            startLocationDetection(false)
            return
        }

        locationService.cancel()
        loadPlace(placeObject)
    }

    // Shows a place-less state ("Locating…", "No location configured").
    function showStatusPlace(text, placeObject) {
        abortLoading()
        currentWeatherModel = emptyWeatherModel()
        nextDaysModel.clear()
        meteogramModel.clear()
        nextDaysCount = 0
        currentPlace.identifier = ""
        currentPlace.alias = text
        currentPlace.providerId = placeObject ? placeObject.providerId : ""
        currentPlace.creditLabel = ""
        currentPlace.creditLink = ""
        currentPlaceIsDetected = !!placeObject && placeObject.isCurrentLocation === true
        fullRepresentationAlias = text
        iconNameStr = '\uf07b'
        temperatureStr = '--'
        toolTipMainText = text
        toolTipSubText = ""
        loadingDataComplete = true
    }

    // ---- Automatic location ------------------------------------------------

    function readStoredFix() {
        var s = plasmoid.configuration.lastLocationFix
        if (!s) {
            return null
        }
        try {
            var f = JSON.parse(s)
            return LocationEngine.isValidCoordinate(f.latitude, f.longitude) ? f : null
        } catch (e) {
            return null
        }
    }

    function storeFix(fix) {
        plasmoid.configuration.lastLocationFix = fix ? JSON.stringify(fix) : ""
    }

    // Index of the displayed place if it is the automatic one, else -1.
    function currentDetectedPlaceIndex() {
        var places = ConfigUtils.getPlacesArray()
        var i = plasmoid.configuration.placeIndex
        return (places[i] && places[i].isCurrentLocation === true) ? i : -1
    }

    function startLocationDetection(force) {
        if (!currentPlaceIsDetected) {
            return
        }
        if (!force && locationFix && locationFix.pinned) {
            dbgprint("location pinned by user - not detecting")
            return
        }
        locationError = ""
        locationService.detect({
            previousFix: force ? null : locationFix,
            previousFingerprint: (!force && locationFix) ? (locationFix.fingerprint || "") : "",
            force: !!force
        })
    }

    // "Re-detect" button: drops a manual pin and asks all sources again.
    function redetectLocation() {
        if (locationFix && locationFix.pinned) {
            locationFix = null
            storeFix(null)
        }
        startLocationDetection(true)
    }

    function onLocationDetected(fix, report) {
        locationReport = report
        var idx = currentDetectedPlaceIndex()
        var places = ConfigUtils.getPlacesArray()
        if (!fix) {
            locationError = locationService.lastError
            if (idx >= 0 && !ConfigUtils.placeHasCoordinates(places[idx])) {
                showStatusPlace(i18n("Location unavailable"), places[idx])
            }
            return
        }
        locationError = ""
        dbgprint("location detected: " + fix.source + " " + fix.name + " ±" + Math.round(fix.accuracy) + "m")
        if (idx >= 0 && ConfigUtils.placeHasCoordinates(places[idx]) && locationFix &&
                !LocationEngine.shouldReplaceFix(locationFix, fix)) {
            // Same place as before: keep it (avoids flapping), refresh metadata.
            var kept = JSON.parse(JSON.stringify(locationFix))
            kept.timestamp = fix.timestamp
            kept.fingerprint = fix.fingerprint || kept.fingerprint
            locationFix = kept
            storeFix(kept)
            return
        }
        locationFix = fix
        storeFix(fix)
        if (idx >= 0) {
            applyFixToPlace(fix, idx)
        }
    }

    // Writes a fix into the automatic place (coordinates *and* name - the old
    // code only updated coordinates, leaving a stale name on screen).
    function applyFixToPlace(fix, idx) {
        var places = ConfigUtils.getPlacesArray()
        var place = places[idx]
        if (!place) {
            return
        }
        var providerId = (place.providerId === "metno") ? "metno" : "om"
        var tzId = (fix.timezoneID !== undefined && fix.timezoneID >= 0) ? fix.timezoneID : LocationEngine.findTimezoneId(TZ.TZData, fix.timezone)
        if (tzId < 0) {
            tzId = systemTimezoneId()
        }
        var identifier = LocationEngine.makePlaceIdentifier(providerId, fix.latitude, fix.longitude, fix.altitude || 0)
        var alias = fix.name || LocationEngine.fallbackName(fix)
        var locationChanged = place.placeIdentifier !== identifier || place.providerId !== providerId || place.timezoneID !== tzId
        var aliasChanged = place.placeAlias !== alias
        place.placeIdentifier = identifier
        place.placeAlias = alias
        place.timezoneID = tzId
        place.providerId = providerId
        if (locationChanged || aliasChanged) {
            applyingLocation = true
            plasmoid.configuration.places = JSON.stringify(places)
            applyingLocation = false
        }
        if (locationChanged || currentPlace.identifier !== identifier) {
            loadPlace(place)
        } else if (currentPlace.alias !== alias) {
            currentPlace.alias = alias
            fullRepresentationAlias = alias
            refreshTooltipSubText()
        }
    }

    // place: {name, latitude, longitude, altitude, timezone, timezoneId}
    // remember: tie the location to the Wi-Fi networks currently visible.
    function setManualLocation(p, remember) {
        var now = dateNow()
        var tzId = (p.timezoneId !== undefined && p.timezoneId >= 0) ? p.timezoneId : LocationEngine.findTimezoneId(TZ.TZData, p.timezone)
        var place = {
            name: p.name,
            latitude: Number(p.latitude),
            longitude: Number(p.longitude),
            altitude: Number(p.altitude) || 0,
            timezone: p.timezone || "",
            timezoneID: tzId
        }
        var aps = locationService.accessPoints || []
        var canRemember = !!remember && aps.length > 0
        if (canRemember) {
            var known = LocationEngine.rememberKnownLocation(LocationEngine.parseKnownLocations(plasmoid.configuration.knownLocations), place, aps, now)
            plasmoid.configuration.knownLocations = JSON.stringify(known)
        }
        locationService.cancel()
        var fix = {
            source: canRemember ? "known" : "manual",
            latitude: place.latitude,
            longitude: place.longitude,
            altitude: place.altitude,
            accuracy: LocationEngine.DEFAULT_ACCURACY.known,
            name: place.name,
            timezone: place.timezone,
            timezoneID: tzId,
            timestamp: now,
            pinned: !canRemember,
            fingerprint: LocationEngine.wifiFingerprint(aps)
        }
        locationFix = fix
        storeFix(fix)
        locationError = ""
        locationReport = []
        var idx = currentDetectedPlaceIndex()
        if (idx < 0) {
            idx = addCurrentLocationPlace(false)
        }
        applyFixToPlace(fix, idx)
    }

    // Adds an automatic place (if none exists) and switches to it.
    function addCurrentLocationPlace(detect) {
        var places = ConfigUtils.getPlacesArray()
        var idx = -1
        for (var i = 0; i < places.length; i++) {
            if (places[i].isCurrentLocation === true) {
                idx = i
                break
            }
        }
        applyingLocation = true
        if (idx < 0) {
            places.push(ConfigUtils.newCurrentLocationPlace("om"))
            idx = places.length - 1
            plasmoid.configuration.places = JSON.stringify(places)
        }
        plasmoid.configuration.placeIndex = idx
        applyingLocation = false
        placesCount = places.length
        if (detect !== false) {
            setNextPlace(true)
        }
        return idx
    }

    function forgetKnownLocation(id) {
        var known = LocationEngine.forgetKnownLocation(LocationEngine.parseKnownLocations(plasmoid.configuration.knownLocations), id)
        plasmoid.configuration.knownLocations = JSON.stringify(known)
        if (locationFix && locationFix.knownId === id) {
            redetectLocation()
        }
    }

    function loadPlace(placeObject) {
        abortLoading()
        currentWeatherModel = emptyWeatherModel()
        nextDaysModel.clear()
        meteogramModel.clear()
        loadingError = false
        loadingErrorText = ""
        loadingData.failedAttemptCount = 0

        currentPlace.identifier = placeObject.placeIdentifier
        currentPlace.alias = placeObject.placeAlias
        currentPlace.providerId = placeObject.providerId
        currentPlace.provider = setCurrentProviderAccordingId(placeObject.providerId)
        currentPlace.nextReload = 0
        currentPlaceIsDetected = (placeObject.isCurrentLocation === true)

        if (placeObject.timezoneID === undefined || placeObject.timezoneID === null) {
            currentPlace.timezoneID = -1
        } else {
            currentPlace.timezoneID = parseInt(placeObject.timezoneID)
        }

        // Unknown timezone: fall back to the system's instead of crashing
        // (TZData[-1] used to throw and leave the widget blank).
        let tzData = LocationEngine.timezoneById(TZ.TZData, currentPlace.timezoneID)
        currentPlace.timezoneShortName = "LOCAL"
        if (currentPlace.providerId === "metno" || currentPlace.providerId === "om") {
            if (!tzData) {
                currentPlace.timezoneShortName = getLocalTimeZone() || "LOCAL"
                currentPlace.timezoneOffset = getLocalOffsetSeconds()
            } else if (TZ.isDST(tzData.DSTData)) {
                currentPlace.timezoneShortName = tzData.DSTName
                currentPlace.timezoneOffset = parseInt(tzData.DSTOffset)
            } else {
                currentPlace.timezoneShortName = tzData.TZName
                currentPlace.timezoneOffset = parseInt(tzData.Offset)
            }
        }

        fullRepresentationAlias = currentPlace.alias


        cacheData.cacheKey = DataLoader.generateCacheKey(currentPlace.identifier)
        currentPlace.cacheID = DataLoader.generateCacheKey(currentPlace.identifier)
        dbgprint("cacheKey for " + currentPlace.identifier + " is: " + currentPlace.cacheID)

        var ok = loadFromCache()
        dbgprint("CACHE " + ok)
        if (!ok) {
            loadDataFromInternet()
        }
    }

    // Cancels an in-flight download so a late answer for the previous place
    // cannot overwrite the place now on screen.
    function abortLoading() {
        loadGeneration++
        var xhrs = loadingData.loadingXhrs || []
        loadingData.loadingXhrs = []
        for (var i = 0; i < xhrs.length; i++) {
            try {
                if (xhrs[i] && xhrs[i].abort) {
                    xhrs[i].abort()
                }
            } catch (e) {
            }
        }
        loadingData.loadingDatainProgress = false
    }
    function loadDataFromInternet() {
        dbgprint2("loadDataFromInternet")

        if (loadingData.loadingDatainProgress) {
            dbgprint("still loading")
            return
        }
        if (!currentPlace.identifier || !currentPlace.providerId) {
            dbgprint("no place to load")
            return
        }
        loadingDataComplete = false
        loadingData.loadingDatainProgress = true
        loadingData.lastloadingStartTime = dateNow()
        loadingData.nextReload = -1
        currentPlace.provider = setCurrentProviderAccordingId(currentPlace.providerId)
        currentPlace.creditLink = currentPlace.provider.getCreditLink(currentPlace.identifier)
        currentPlace.creditLabel = currentPlace.provider.getCreditLabel(currentPlace.identifier)
        var gen = ++loadGeneration
        loadingData.loadingXhrs = currentPlace.provider.loadDataFromInternet(
                    function () {
                        if (gen === loadGeneration) {
                            dataLoadedFromInternet()
                        }
                    },
                    function (message) {
                        if (gen === loadGeneration) {
                            reloadDataFailureCallback(message)
                        }
                    },
                    { placeIdentifier: currentPlace.identifier, timezoneID: currentPlace.timezoneID }) || []

    }
    function dataLoadedFromInternet() {
        dbgprint2("dataLoadedFromInternet")
        dbgprint("Data Loaded From Internet successfully")

        loadingData.lastloadingSuccessTime = dateNow()
        loadingData.loadingDatainProgress = false
        loadingData.loadingXhrs = []
        loadingData.nextReload = dateNow() + timerData.reloadIntervalMs
        loadingData.failedAttemptCount = 0
        loadingError = false
        loadingErrorText = ""
        currentPlace.nextReload = dateNow() + timerData.reloadIntervalMs
        dbgprint(dateNow() + " + " +  timerData.reloadIntervalMs + " = " + loadingData.nextReload)

        nextDaysCount = nextDaysModel.count

        updateLastReloadedText()
        updateCompactItem()
        refreshTooltipSubText()
        dbgprint("meteogramModelChanged:" + meteogramModelChanged)
        meteogramModelChanged = !meteogramModelChanged
        dbgprint("meteogramModelChanged:" + meteogramModelChanged)

        saveToCache()
    }
    function reloadDataFailureCallback(message) {
        dbgprint("Failed to Load Data successfully: " + message)
        // The old code cleared cacheData.loadingDatainProgress (wrong object),
        // so every failure blocked reloads until the 15 s watchdog fired.
        loadingData.loadingDatainProgress = false
        loadingData.loadingXhrs = []
        loadingData.failedAttemptCount++
        let retrySec = Math.min(loadingData.failedAttemptCount, 10) * 30
        currentPlace.nextReload = dateNow() + retrySec * 1000
        loadingError = true
        loadingErrorText = (message && String(message).length > 0) ? String(message) : i18n("Could not download weather data")
        dbgprint("Error getting weather data. Retrying in " + retrySec + " s")
        if (meteogramModel.count === 0) {
            loadFromCache(true)
        }
        loadingDataComplete = true
    }
    function retryNow() {
        loadingData.failedAttemptCount = 0
        abortLoading()
        loadDataFromInternet()
    }
    function updateLastReloadedText() {
        // dbgprint("updateLastReloadedText: " + loadingData.lastloadingSuccessTime)
        if (loadingData.lastloadingSuccessTime > 0) {
            lastReloadedText = '⬇ ' + DataLoader.getLastReloadedTimeText(dateNow() - loadingData.lastloadingSuccessTime)
        }
        // plasmoid.status = DataLoader.getPlasmoidStatus(loadingData.lastloadingSuccessTime, inTrayActiveTimeoutSec)
        // dbgprint(plasmoid.status)
    }
    function updateCompactItem(){
        dbgprint2("updateCompactItem")
        dbgprint(JSON.stringify(currentWeatherModel))
        let icon = currentWeatherModel.iconName
        iconNameStr = (icon > 0) ? IconTools.getIconCode(icon, currentPlace.providerId, currentWeatherModel.isDay) : '\uf07b'
        temperatureStr = -200 < currentWeatherModel.temperature && currentWeatherModel.temperature < 200 ? UnitUtils.getTemperatureNumberExt(currentWeatherModel.temperature, temperatureType) : '--'
        // currentWeatherModel.temperature !== 9999 ? UnitUtils.getTemperatureNumberExt(currentWeatherModel.temperature, temperatureType) : '--'
    }

    function refreshTooltipSubText() {
        // dbgprint(JSON.stringify(currentWeatherModel))
        dbgprint2("refreshTooltipSubText")
        if (currentWeatherModel === undefined || currentWeatherModel.nearFutureWeather.iconName === null || currentWeatherModel.count === 0) {
            dbgprint("model not yet ready")
            return
        }
        // for(const [key,value] of Object.entries(currentPlace)) { console.log(`  ${key}: ${value}`) }
        // for(const [key,value] of Object.entries(currentWeatherModel)) { console.log(`  ${key}: ${value}`) }

        var nearFutureWeather = currentWeatherModel.nearFutureWeather
        var futureWeatherIcon = IconTools.getIconCode(nearFutureWeather.iconName, currentPlace.providerId, (currentWeatherModel.isDay ? 1 : 0))
        var wind1=Math.round(currentWeatherModel.windDirection)
        var windDirectionIcon = IconTools.getWindDirectionIconCode(wind1)
        var lastReloadedSubText = lastReloadedText
        var subText = ""
        subText += "<br /><br /><font size=\"4\" style=\"font-family: weathericons;\">" + windDirectionIcon + "</font><font size=\"4\"> " + wind1 + "\u00B0 &nbsp; @ " + UnitUtils.getWindSpeedText(currentWeatherModel.windSpeedMps, windSpeedType) + "</font>"
        subText += "<br /><font size=\"4\">" + UnitUtils.getPressureText(currentWeatherModel.pressureHpa, pressureType) + "</font>"
        subText += "<br /><table>"
        if ((currentWeatherModel.humidity !== undefined) && (currentWeatherModel.cloudiness !== undefined)) {
            subText += "<tr>"
            subText += "<td><font size=\"4\"><font style=\"font-family: weathericons\">\uf07a</font>&nbsp;" + currentWeatherModel.humidity + "%</font></td>"
            subText += "<td><font size=\"4\"><font style=\"font-family: weathericons\">\uf013</font>&nbsp;" + currentWeatherModel.cloudiness + "%</font></td>"
            subText += "</tr>"
            subText += "<tr><td>&nbsp;</td><td></td></tr>"
        }
        subText += "<tr>"
        let tzName = "GMT"
        if (timezoneType === 0) { tzName = getLocalTimeZone() }
        if (timezoneType === 1) { tzName = "GMT" }
        if (timezoneType === 2) { tzName = currentPlace.timezoneShortName }
        subText += "<td><font size=\"4\"><font style=\"font-family: weathericons\">\uf051</font>&nbsp;" + Qt.formatTime(currentWeatherModel.sunRiseTime) + " " + tzName + "&nbsp;&nbsp;&nbsp;</font></td>"
        subText += "</tr>"
        subText += "<tr>"
        subText += "<td><font size=\"4\"><font style=\"font-family: weathericons\">\uf052</font>&nbsp;" + Qt.formatTime(currentWeatherModel.sunSetTime) + " " + tzName + "</font></td>"
        subText += "</tr>"
        subText += "</table>"

        subText += "<br /><br />"
        subText += "<font size=\"3\">" + i18n("next hour") + ":" + "</font>"
        subText += "<b>"
        subText += "<font size=\"6\">&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;" + UnitUtils.getTemperatureNumber(nearFutureWeather.temperature, temperatureType) + "°"
        subText += "&nbsp;&nbsp;<font style=\"font-family: weathericons\">" + futureWeatherIcon + "</font></font>"
        subText += "</b>"
        toolTipMainText = currentPlace.alias
        toolTipSubText = lastReloadedText + subText
    }

    Component.onCompleted: {
        dbgprint2("MAIN.QML")
        dbgprint((currentPlace))

        if (plasmoid.configuration.firstRun) {
            if (plasmoid.configuration.widgetFontSize === undefined) {
                plasmoid.configuration.widgetFontSize = 30
                widgetFontSize = 20
            }

            switch (Qt.locale().measurementSystem) {
            case (Locale.MetricSystem):
                plasmoid.configuration.temperatureType = 0
                plasmoid.configuration.pressureType = 0
                plasmoid.configuration.windSpeedType = 2
                break;
            case (Locale.ImperialUSSystem):
                plasmoid.configuration.temperatureType = 1
                plasmoid.configuration.pressureType = 1
                plasmoid.configuration.windSpeedType = 1
                break;
            case (Locale.ImperialUKSystem):
                plasmoid.configuration.temperatureType = 0
                plasmoid.configuration.pressureType = 0
                plasmoid.configuration.windSpeedType = 1
                break;
            }
            plasmoid.configuration.firstRun = false
        }
        timerData.reloadIntervalMin = Math.max(1, plasmoid.configuration.reloadIntervalMin)
        timerData.reloadIntervalMs = timerData.reloadIntervalMin * 60000

        dbgprint("plasmoid.formFactor:" + plasmoid.formFactor)
        dbgprint("plasmoid.location:" + plasmoid.location)
        dbgprint("plasmoid.configuration.layoutType:" + plasmoid.configuration.layoutType)
        dbgprint("plasmoid.containment.containmentType:" + plasmoid.containment.containmentType)
        if (inTray) {
            dbgprint("IN TRAY!")
        }

        dbgprint2(" Load Cache")
        var cacheContent = weatherCache.readCache()

        dbgprint("readCache result length: " + cacheContent.length)

        // fill cache
        if (cacheContent) {
            try {
                cacheData.cacheMap = JSON.parse(cacheContent)
                dbgprint("cacheMap initialized - keys:")
                for (var key in cacheData.cacheMap) {
                    dbgprint("  " + key + ", data: " + cacheData.cacheMap[key])
                }
            } catch (error) {
                dbgprint("error parsing cacheContent")
            }
        }
        cacheData.cacheMap = cacheData.cacheMap || {}

        dbgprint2("get Default Place")
        initialized = true
        setNextPlace(true)

    }

    // Apply a changed update interval immediately (was only read at start-up).
    property int reloadIntervalMinCfg: plasmoid.configuration.reloadIntervalMin
    onReloadIntervalMinCfgChanged: {
        timerData.reloadIntervalMin = Math.max(1, reloadIntervalMinCfg)
        timerData.reloadIntervalMs = timerData.reloadIntervalMin * 60000
        if (loadingData.lastloadingSuccessTime > 0 && !loadingError) {
            currentPlace.nextReload = loadingData.lastloadingSuccessTime + timerData.reloadIntervalMs
        }
    }

    onTimezoneTypeChanged: {
        if (currentPlace.identifier !== "") {
            dbgprint2('timezoneType changed')
            cacheData.cacheKey = DataLoader.generateCacheKey(currentPlace.identifier)
            currentPlace.cacheID = DataLoader.generateCacheKey(currentPlace.identifier)
            dbgprint("cacheKey for " + currentPlace.identifier + " is: " + currentPlace.cacheID)
            abortLoading()
            loadDataFromInternet()
            meteogramModelChanged = ! meteogramModelChanged
        }
    }

    // keepSchedule: do not take the cached reload time (used after a failed
    // download, so the retry back-off is not replaced by a time in the past).
    function loadFromCache(keepSchedule) {
        dbgprint2("loadFromCache")
        dbgprint('loading from cache, config key: ' + cacheData.cacheKey)

        var entry = cacheData.cacheMap ? cacheData.cacheMap[cacheData.cacheKey] : null
        if (!entry) {
            dbgprint('cache not available')
            return false
        }
        try {
            // Values from the configuration win over cached ones - the cache
            // used to resurrect stale names (e.g. an old "current location").
            var keep = {
                alias: currentPlace.alias,
                identifier: currentPlace.identifier,
                providerId: currentPlace.providerId,
                timezoneID: currentPlace.timezoneID,
                timezoneShortName: currentPlace.timezoneShortName,
                timezoneOffset: currentPlace.timezoneOffset,
                cacheID: currentPlace.cacheID,
                nextReload: currentPlace.nextReload
            }
            var cachedPlace = JSON.parse(entry[1])
            for (var k in keep) {
                if (k === "nextReload" && !keepSchedule) {
                    continue
                }
                cachedPlace[k] = keep[k]
            }
            var weather = (typeof entry[2] === "string") ? JSON.parse(entry[2]) : entry[2]
            let meteogramModelData = JSON.parse(entry[3])
            let nextDaysModelData = JSON.parse(entry[4])

            currentPlace = cachedPlace
            currentPlace.provider = setCurrentProviderAccordingId(currentPlace.providerId)
            currentWeatherModel = weather
            if (entry.t && !keepSchedule) {
                loadingData.lastloadingSuccessTime = entry.t
            }

            meteogramModel.clear()
            for (var i = 0; i < meteogramModelData.length; ++i) {
                meteogramModelData[i]['from'] = new Date(Date.parse(meteogramModelData[i]['from']))
                meteogramModelData[i]['to'] = new Date(Date.parse(meteogramModelData[i]['to']))
                meteogramModel.append(meteogramModelData[i])
            }

            nextDaysModel.clear()
            for (var j = 0; j < nextDaysModelData.length; ++j) {
                nextDaysModel.append(nextDaysModelData[j])
            }
        } catch (e) {
            dbgprint("cache entry unusable: " + e)
            delete cacheData.cacheMap[cacheData.cacheKey]
            return false
        }
        nextDaysCount = nextDaysModel.count
        fullRepresentationAlias = currentPlace.alias

        updateLastReloadedText()
        updateCompactItem()
        refreshTooltipSubText()
        meteogramModelChanged = !meteogramModelChanged
        loadingDataComplete = true

        return true
    }
    function saveToCache() {
        dbgprint2("saveCache")
        let cacheID = currentPlace.cacheID
        if (!cacheID) {
            return
        }

        var meteogramModelData = ([])
        for (var i = 0; i < meteogramModel.count; ++i) {
            meteogramModelData.push(meteogramModel.get(i))
        }

        var nextDayModelData = ([])
        for (i = 0; i < nextDaysModel.count; ++i) {
            nextDayModelData.push(nextDaysModel.get(i))
        }
        var placeCopy = {}
        for (var k in currentPlace) {
            if (k !== "provider") {
                placeCopy[k] = currentPlace[k]
            }
        }

        let contentToCache = {1: JSON.stringify(placeCopy), 2: JSON.stringify(currentWeatherModel), 3: JSON.stringify(meteogramModelData), 4: JSON.stringify(nextDayModelData), t: loadingData.lastloadingSuccessTime}
        dbgprint("saving cacheKey = " + cacheID)
        cacheData.cacheMap[cacheID] = contentToCache

        // Keep the cache small: only the most recently refreshed places.
        var keys = Object.keys(cacheData.cacheMap)
        if (keys.length > 12) {
            keys.sort(function (a, b) {
                return (cacheData.cacheMap[b].t || 0) - (cacheData.cacheMap[a].t || 0)
            })
            for (var j = 12; j < keys.length; j++) {
                delete cacheData.cacheMap[keys[j]]
            }
        }
        weatherCache.writeCache(JSON.stringify(cacheData.cacheMap))
    }


    Timer {
        interval: 10000
        running: true
        repeat: true
        onTriggered: {
            var now=dateNow()

            // A long gap between ticks means the machine was suspended:
            // refresh the location and the weather once the network is back.
            if (main.lastTickTime > 0 && now - main.lastTickTime > 120000) {
                dbgprint("resume from suspend detected")
                main.resumePending = true
            } else if (main.resumePending) {
                main.resumePending = false
                loadingData.failedAttemptCount = 0
                currentPlace.nextReload = now
                if (currentPlaceIsDetected) {
                    startLocationDetection(false)
                }
            }
            main.lastTickTime = now

            updateLastReloadedText()

            if (loadingData.loadingDatainProgress) {
                dbgprint("Timeout in:" + (loadingData.lastloadingStartTime + loadingData.loadingDataTimeoutMs - now))
                if (now > (loadingData.lastloadingStartTime + loadingData.loadingDataTimeoutMs)) {
                    console.log("Timed out downloading weather data - aborting attempt.")
                    abortLoading()
                    reloadDataFailureCallback(i18n("The weather service did not respond in time"))
                }
            } else if (!main.resumePending) {
                if (currentPlace.identifier && now > currentPlace.nextReload) {
                    loadDataFromInternet()
                }
            }

        }
    }

    // Periodically re-check the automatic location (cheap when nothing moved:
    // a Wi-Fi scan, and no network requests if the networks are unchanged).
    Timer {
        interval: Math.max(1, plasmoid.configuration.locationRefreshMin) * 60000
        running: main.currentPlaceIsDetected && plasmoid.configuration.locationRefreshMin > 0
        repeat: true
        onTriggered: main.startLocationDetection(false)
    }
}
