/*
 * Shown instead of an empty meteogram: no place configured, locating,
 * loading, or a download error - each with a way forward.
 */
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components 3.0 as PlasmaComponents
import org.kde.kirigami as Kirigami

Item {
    id: placeholder

    signal pickLocationRequested()

    readonly property bool noPlaces: main.placesCount === 0
    readonly property bool noCoordinates: !main.currentPlace.identifier
    readonly property bool hasData: main.meteogramModelCount > 0
    readonly property string state_: noPlaces ? "noPlaces"
                                    : (noCoordinates && main.locating) ? "locating"
                                    : noCoordinates ? "noLocation"
                                    : hasData ? "ok"
                                    : main.loadingError ? "error"
                                    : "loading"

    visible: state_ !== "ok"

    ColumnLayout {
        anchors.centerIn: parent
        width: Math.min(parent.width - Kirigami.Units.gridUnit * 2, Kirigami.Units.gridUnit * 26)
        spacing: Kirigami.Units.largeSpacing

        PlasmaComponents.BusyIndicator {
            Layout.alignment: Qt.AlignHCenter
            visible: placeholder.state_ === "locating" || placeholder.state_ === "loading"
            running: visible
        }

        Kirigami.Icon {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: Kirigami.Units.iconSizes.large
            Layout.preferredHeight: Kirigami.Units.iconSizes.large
            visible: !(placeholder.state_ === "locating" || placeholder.state_ === "loading")
            source: placeholder.state_ === "error" ? "network-disconnect" : "mark-location"
            opacity: 0.6
        }

        Kirigami.Heading {
            Layout.fillWidth: true
            level: 3
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            opacity: 0.8
            text: {
                switch (placeholder.state_) {
                case "noPlaces": return i18n("No location configured")
                case "locating": return i18n("Detecting your location…")
                case "noLocation": return i18n("Couldn't determine your location")
                case "error": return i18n("Couldn't load the weather")
                }
                return i18n("Loading weather…")
            }
        }

        PlasmaComponents.Label {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            opacity: 0.7
            visible: text !== ""
            text: {
                switch (placeholder.state_) {
                case "noPlaces": return i18n("Use your current location, or add places in the settings.")
                case "noLocation": return main.locationError !== "" ? main.locationError + ". " + i18n("Search for your town instead.") : i18n("Search for your town instead.")
                case "error": return main.loadingErrorText
                }
                return ""
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents.Button {
                visible: placeholder.state_ === "noPlaces"
                icon.name: "find-location"
                text: i18n("Use my current location")
                onClicked: main.addCurrentLocationPlace(true)
            }
            PlasmaComponents.Button {
                visible: placeholder.state_ === "noLocation"
                icon.name: "mark-location"
                text: i18n("Set location…")
                onClicked: placeholder.pickLocationRequested()
            }
            PlasmaComponents.Button {
                visible: placeholder.state_ === "noLocation"
                icon.name: "view-refresh"
                text: i18n("Try again")
                onClicked: main.redetectLocation()
            }
            PlasmaComponents.Button {
                visible: placeholder.state_ === "error"
                icon.name: "view-refresh"
                text: i18n("Retry now")
                onClicked: main.retryNow()
            }
            PlasmaComponents.Button {
                visible: placeholder.state_ === "noPlaces"
                icon.name: "configure"
                text: i18n("Settings…")
                onClicked: plasmoid.internalAction("configure").trigger()
            }
        }
    }
}
