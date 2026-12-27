.import "./location-engine.js" as LocationEngine

// Parses the "places" config string. Never throws: a corrupt or empty value
// yields an empty list instead of breaking the whole widget.
function parsePlaces(cfgPlaces) {
    var list
    try {
        list = JSON.parse(cfgPlaces || "[]")
    } catch (e) {
        return []
    }
    if (!Array.isArray(list)) {
        return []
    }
    return list.filter(function (p) {
        return p && typeof p === "object" && typeof p.providerId === "string"
    }).map(function (p) {
        if (p.placeIdentifier === undefined || p.placeIdentifier === null) p.placeIdentifier = ""
        if (p.placeAlias === undefined || p.placeAlias === null) p.placeAlias = ""
        if (p.timezoneID === undefined || p.timezoneID === null || p.timezoneID === "") {
            p.timezoneID = -1
        } else {
            p.timezoneID = parseInt(p.timezoneID)
            if (isNaN(p.timezoneID)) p.timezoneID = -1
        }
        p.isCurrentLocation = (p.isCurrentLocation === true)
        return p
    })
}

function getPlacesArray() {
    return parsePlaces(plasmoid.configuration.places)
}

// A current-location place without coordinates yet (just added).
function newCurrentLocationPlace(providerId) {
    return {
        providerId: providerId === "metno" ? "metno" : "om",
        placeIdentifier: "",
        placeAlias: "",
        timezoneID: -1,
        isCurrentLocation: true
    }
}

function placeHasCoordinates(place) {
    return !!place && LocationEngine.parsePlaceIdentifier(place.placeIdentifier) !== null
}
