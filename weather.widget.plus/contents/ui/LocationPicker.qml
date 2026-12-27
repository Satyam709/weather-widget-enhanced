/*
 * Overlay to correct the automatic location: search a place and optionally
 * remember it for the Wi-Fi networks around you, so it is picked
 * automatically next time. Also explains how the current fix was obtained.
 */
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.components 3.0 as PlasmaComponents
import org.kde.kirigami as Kirigami
import "../code/location-engine.js" as LocationEngine
import "../code/timezoneData.js" as TZ

Rectangle {
    id: picker

    color: Kirigami.Theme.backgroundColor
    visible: false
    focus: visible

    property var results: []
    property bool searching: false
    property string searchError: ""
    property int searchSeq: 0
    property var activeAp: LocationEngine.activeAccessPoint(locationService.accessPoints)
    property int apCount: (locationService.accessPoints || []).length

    signal closed()

    function open() {
        visible = true
        searchField.text = ""
        results = []
        searchError = ""
        // Refresh the Wi-Fi list so "remember" uses what is around right now.
        locationService.scanWifi(function () {})
        searchField.forceActiveFocus()
    }

    function close() {
        visible = false
        closed()
    }

    Keys.onEscapePressed: close()

    // Swallow clicks so they do not reach the meteogram underneath.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onWheel: (wheel) => wheel.accepted = true
    }

    function runSearch(query) {
        var seq = ++searchSeq
        query = query.trim()
        if (query.length < 2) {
            results = []
            searching = false
            searchError = ""
            return
        }
        searching = true
        searchError = ""
        var xhr = new XMLHttpRequest()
        xhr.timeout = 10000
        xhr.open("GET", LocationEngine.openMeteoSearchUrl(query, Qt.locale().name, 10))
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE || seq !== searchSeq) {
                return
            }
            searching = false
            if (xhr.status === 200) {
                results = LocationEngine.parseOpenMeteoSearch(xhr.responseText, TZ.TZData)
                searchError = results.length === 0 ? i18n("No places found for “%1”", query) : ""
            } else {
                results = []
                searchError = i18n("Search failed - check your internet connection")
            }
        }
        xhr.ontimeout = function () {
            if (seq === searchSeq) {
                searching = false
                searchError = i18n("Search timed out")
            }
        }
        xhr.send()
    }

    function choose(r) {
        main.setManualLocation({
            name: LocationEngine.searchResultAlias(r),
            latitude: r.latitude,
            longitude: r.longitude,
            altitude: r.altitude,
            timezone: r.timezone,
            timezoneId: r.timezoneId
        }, rememberBox.checked && rememberBox.enabled)
        close()
    }

    function statusIcon(status) {
        switch (status) {
        case "ok": return "dialog-ok-apply"
        case "fail": return "dialog-error-symbolic"
        case "pending": return "content-loading-symbolic"
        }
        return "dialog-information-symbolic"
    }

    Timer {
        id: debounce
        interval: 350
        onTriggered: picker.runSearch(searchField.text)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.smallSpacing
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            Layout.fillWidth: true
            Kirigami.Heading {
                level: 4
                text: i18n("Where are you?")
                Layout.fillWidth: true
            }
            PlasmaComponents.ToolButton {
                icon.name: "window-close"
                display: PlasmaComponents.AbstractButton.IconOnly
                text: i18n("Close")
                onClicked: picker.close()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            PlasmaComponents.TextField {
                id: searchField
                Layout.fillWidth: true
                placeholderText: i18n("Search for a city, town or neighbourhood…")
                clearButtonShown: true
                onTextChanged: debounce.restart()
                Keys.onReturnPressed: {
                    if (picker.results.length > 0) {
                        picker.choose(picker.results[0])
                    } else {
                        debounce.stop()
                        picker.runSearch(text)
                    }
                }
                Keys.onDownPressed: resultsView.forceActiveFocus()
                Keys.onEscapePressed: picker.close()
            }
            PlasmaComponents.BusyIndicator {
                running: picker.searching
                visible: picker.searching
                Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
            }
        }

        PlasmaComponents.CheckBox {
            id: rememberBox
            Layout.fillWidth: true
            checked: true
            enabled: picker.apCount > 0
            text: picker.apCount === 0
                  ? i18n("Remember for this Wi-Fi network (no Wi-Fi networks visible)")
                  : (picker.activeAp && picker.activeAp.ssid
                     ? i18n("Remember for Wi-Fi “%1” and nearby networks", picker.activeAp.ssid)
                     : i18n("Remember for the %1 Wi-Fi networks nearby", picker.apCount))
            PlasmaComponents.ToolTip.text: i18n("Next time these networks are in range, this location is used automatically - no internet lookup needed. Otherwise the location stays fixed until you press “Detect location again”.")
            PlasmaComponents.ToolTip.visible: hovered
            PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
        }

        // Search results
        PlasmaComponents.ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: picker.results.length > 0
            ListView {
                id: resultsView
                model: picker.results
                clip: true
                keyNavigationEnabled: true
                delegate: PlasmaComponents.ItemDelegate {
                    required property var modelData
                    required property int index
                    width: ListView.view.width
                    highlighted: ListView.isCurrentItem
                    contentItem: ColumnLayout {
                        spacing: 0
                        PlasmaComponents.Label {
                            text: modelData.location
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        PlasmaComponents.Label {
                            // No dangling separator when a result has no region/country.
                            text: [[modelData.area, modelData.country].filter(function (s) { return !!s }).join(", "),
                                   modelData.latitude.toFixed(3) + ", " + modelData.longitude.toFixed(3)]
                                  .filter(function (s) { return !!s }).join("  ·  ")
                            font: Kirigami.Theme.smallFont
                            opacity: 0.7
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }
                    onClicked: picker.choose(modelData)
                    Keys.onReturnPressed: picker.choose(modelData)
                }
            }
        }

        PlasmaComponents.Label {
            visible: picker.searchError !== ""
            text: picker.searchError
            opacity: 0.7
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
        }

        // How the current location was found (shown while not searching)
        ColumnLayout {
            visible: picker.results.length === 0 && searchField.text.trim().length < 2
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents.Label {
                text: i18n("How your location was determined:")
                font.weight: Font.DemiBold
                visible: main.locationReport.length > 0
            }
            Repeater {
                model: main.locationReport
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing
                    Kirigami.Icon {
                        source: picker.statusIcon(modelData.status)
                        Layout.preferredWidth: Kirigami.Units.iconSizes.small
                        Layout.preferredHeight: Kirigami.Units.iconSizes.small
                        opacity: modelData.status === "skipped" ? 0.4 : 1
                    }
                    PlasmaComponents.Label {
                        text: modelData.label
                        opacity: modelData.status === "skipped" ? 0.6 : 1
                    }
                    PlasmaComponents.Label {
                        text: modelData.message
                        opacity: 0.6
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                        font: Kirigami.Theme.smallFont
                    }
                }
            }
            PlasmaComponents.Label {
                visible: main.locationReport.length === 0
                text: main.locationFix && main.locationFix.source === "manual"
                      ? i18n("The location was set manually and stays fixed until you detect it again.")
                      : (main.locationFix && main.locationFix.source === "known"
                         ? i18n("The location was recognised from a saved Wi-Fi network.")
                         : i18n("Search for your town above to set your location."))
                opacity: 0.7
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
            Item { Layout.fillHeight: true }
            RowLayout {
                Layout.fillWidth: true
                PlasmaComponents.Button {
                    icon.name: "find-location"
                    text: i18n("Detect automatically")
                    onClicked: {
                        main.redetectLocation()
                        picker.close()
                    }
                }
                Item { Layout.fillWidth: true }
                PlasmaComponents.Button {
                    icon.name: "configure"
                    text: i18n("Location settings…")
                    onClicked: {
                        picker.close()
                        plasmoid.internalAction("configure").trigger()
                    }
                }
            }
        }
    }
}
