/*
 * Asks the system location service (GeoClue2, via QtPositioning) for a fix.
 * GeoClue combines Wi-Fi (beaconDB), GPS / modem and its own GeoIP.
 *
 * Loaded on demand through a Loader by LocationService.qml so that a missing
 * QtPositioning module only disables this source instead of the whole widget.
 */
import QtQuick
import QtPositioning

Item {
    id: root

    // How long to listen for improving fixes before reporting the best one.
    property int listenMs: 6000
    // Stop early once a fix is at least this accurate (metres).
    property real goodEnoughAccuracy: 150

    signal located(real latitude, real longitude, real accuracy, real altitude)
    signal failed(string message)

    property var best: null
    property bool done: false

    function finish() {
        if (done) {
            return
        }
        done = true
        source.active = false
        listenTimer.stop()
        if (best) {
            located(best.latitude, best.longitude, best.accuracy, best.altitude)
        } else {
            failed(errorText(source.sourceError))
        }
    }

    function errorText(err) {
        switch (err) {
        case PositionSource.AccessError:
            return "Access denied by the location service"
        case PositionSource.ClosedError:
            return "Location service is turned off"
        case PositionSource.UpdateTimeoutError:
            return "No answer from the location service"
        case PositionSource.UnknownSourceError:
            return "Location service error"
        }
        return source.valid ? "No position available" : "Location service (GeoClue) not available"
    }

    PositionSource {
        id: source
        name: "geoclue2"
        PluginParameter { name: "desktopId"; value: "org.kde.plasmashell" }
        preferredPositioningMethods: PositionSource.AllPositioningMethods
        updateInterval: 2000
        active: false

        onPositionChanged: {
            var c = position.coordinate
            if (!c || !c.isValid) {
                return
            }
            var acc = position.horizontalAccuracyValid ? position.horizontalAccuracy : 25000
            if (!root.best || acc < root.best.accuracy) {
                root.best = {
                    latitude: c.latitude,
                    longitude: c.longitude,
                    accuracy: acc,
                    altitude: isNaN(c.altitude) ? 0 : c.altitude
                }
            }
            if (acc <= root.goodEnoughAccuracy) {
                root.finish()
            }
        }

        onSourceErrorChanged: {
            if (sourceError !== PositionSource.NoError && sourceError !== PositionSource.UpdateTimeoutError) {
                root.finish()
            }
        }
    }

    Timer {
        id: listenTimer
        interval: root.listenMs
        onTriggered: root.finish()
    }

    Component.onCompleted: {
        if (!source.valid) {
            Qt.callLater(root.finish)
            return
        }
        source.active = true
        listenTimer.start()
    }

    Component.onDestruction: {
        source.active = false
    }
}
