
function getLastReloadedTimeText(lastReloaded) {
    var mins = lastReloaded / 60000
    if (mins < 1) {
        return i18n("just now")
    }
    if (mins <= 180) {
        return i18n("%1 min ago", Math.round(mins))
    }

    var hours = mins / 60
    if (hours <= 48) {
        return i18n("%1 hrs ago", Math.round(hours))
    }

    var days = hours / 24
    if (days <= 14) {
        return i18n("%1 days ago", Math.round(days))
    }

    return i18n("long ago")
}

function getReloadedAgoMs(lastReloaded) {
    if (!lastReloaded) {
        lastReloaded = 0
    }
    return new Date().getTime() - lastReloaded
}

function getPlasmoidStatus(lastReloaded, inTrayActiveTimeoutSec) {
    dbgprint2("getPlasmoidStatus")
    dbgprint("lastReloaded=" + lastReloaded)
    dbgprint("inTrayActiveTimeoutSec=" + inTrayActiveTimeoutSec)
    var reloadedAgoMs = getReloadedAgoMs(lastReloaded)
    dbgprint("reloadedAgoMs=" + reloadedAgoMs)
    if (reloadedAgoMs < inTrayActiveTimeoutSec * 1000) {
        return PlasmaCore.Types.ActiveStatus
    } else {
        return PlasmaCore.Types.PassiveStatus
    }
}

function generateCacheKey(placeIdentifier) {
    return 'cache_' + Qt.md5(placeIdentifier)
}

function isXmlStringValid(xmlString) {
    return xmlString.indexOf('<?xml ') === 0 || xmlString.indexOf('<weatherdata>') === 0 || xmlString.indexOf('<current>') === 0
}

// HTTP status -> short human readable reason for the UI.
function httpErrorText(status) {
    if (status === 0) return i18n("No connection to the weather service")
    if (status === 401 || status === 403) return i18n("The weather service refused the request (HTTP %1)", status)
    if (status === 404) return i18n("Location not found by the weather service")
    if (status === 429) return i18n("Too many requests - the weather service is rate limiting")
    if (status >= 500) return i18n("The weather service is having problems (HTTP %1)", status)
    return i18n("Weather download failed (HTTP %1)", status)
}

function fetchXmlFromInternet(getUrl, successCallback, failureCallback) {
    var xhr = new XMLHttpRequest()
    var finished = false
    function fail(msg) {
        if (finished) return
        finished = true
        failureCallback(msg)
    }
    xhr.timeout = (typeof loadingData !== "undefined") ? loadingData.loadingDataTimeoutMs : 15000
    xhr.ontimeout = function () { fail(i18n("The weather service did not respond in time")) }
    xhr.onerror = function () { fail(httpErrorText(0)) }
    xhr.onreadystatechange = function () {
        if (xhr.readyState !== XMLHttpRequest.DONE || finished) {
            return
        }
        if (xhr.status < 200 || xhr.status >= 300) {
            dbgprint('ERROR - status: ' + xhr.status)
            fail(httpErrorText(xhr.status))
            return
        }
        var xmlString = xhr.responseText
        if (!isXmlStringValid(xmlString)) {
            dbgprint('incoming xmlString is not valid: ' + xmlString)
            fail(i18n("The weather service sent an invalid response"))
            return
        }
        finished = true
        successCallback(xmlString)
    }
    dbgprint('GET url opening: ' + getUrl)
    xhr.open('GET', getUrl)
    xhr.send()
    return xhr
}

// Downloads JSON. Calls exactly one of successCallback(jsonString) or
// failureCallback(message). Non-2xx answers, invalid JSON, timeouts and
// network errors are failures (previously they were either ignored, leaving
// the widget "loading" until the watchdog fired, or parsed as weather data).
function fetchJsonFromInternet(getUrl, successCallback, failureCallback) {
    dbgprint2("fetchJsonFromInternet")
    var xhr = new XMLHttpRequest()
    var finished = false
    function fail(msg) {
        if (finished) return
        finished = true
        failureCallback(msg)
    }
    xhr.timeout = (typeof loadingData !== "undefined") ? loadingData.loadingDataTimeoutMs : 15000
    dbgprint('GET url opening: ' + getUrl)
    xhr.open('GET', getUrl)
    xhr.setRequestHeader("User-Agent", "weather-widget-plus-enhanced/5.0 (KDE Plasma weather applet)")
    xhr.ontimeout = function () {
        dbgprint('ERROR - timeout')
        fail(i18n("The weather service did not respond in time"))
    }
    xhr.onerror = function () {
        dbgprint('ERROR - status: ' + xhr.status)
        fail(httpErrorText(0))
    }
    xhr.onreadystatechange = function () {
        if (xhr.readyState !== XMLHttpRequest.DONE || finished) {
            return
        }
        if (xhr.status < 200 || xhr.status >= 300) {
            dbgprint('ERROR - status: ' + xhr.status + ' ' + xhr.responseText)
            fail(httpErrorText(xhr.status))
            return
        }
        var jsonString = xhr.responseText
        if (!isJsonString(jsonString)) {
            dbgprint('incoming jsonString is not valid: ' + jsonString)
            fail(i18n("The weather service sent an invalid response"))
            return
        }
        finished = true
        dbgprint('successfully loaded from the internet: ' + getUrl)
        successCallback(jsonString)
    }
    xhr.send()
    return xhr
}

function isJsonString(str) {
    if (typeof str !== "string" || str.length === 0) {
        return false
    }
    try {
        JSON.parse(str)
    } catch (e) {
        return false
    }
    return true
}
