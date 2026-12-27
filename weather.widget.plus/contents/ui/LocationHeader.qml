/*
 * Popup header: place name, how the automatic location was determined, and
 * actions (re-detect, set location, previous/next place).
 */
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components 3.0 as PlasmaComponents
import org.kde.kirigami as Kirigami
import "../code/location-engine.js" as LocationEngine

RowLayout {
    id: header

    property bool showPlaceNavigation: true
    property bool compact: false

    signal pickLocationRequested()

    spacing: Kirigami.Units.smallSpacing

    readonly property var fix: main.locationFix
    readonly property bool detected: main.currentPlaceIsDetected
    readonly property bool lowConfidence: detected && !!fix && LocationEngine.confidenceLevel(fix.accuracy) === "low" && !fix.pinned && fix.source !== "known"

    // Re-evaluated every minute so "5 min ago" stays current.
    property double now: Date.now()
    Timer {
        interval: 60000
        running: header.visible && header.detected
        repeat: true
        onTriggered: header.now = Date.now()
    }

    function timezoneSuffix() {
        // Depend on these so the label refreshes when they change.
        var alias = main.fullRepresentationAlias
        var tzShort = main.currentPlace.timezoneShortName
        switch (main.timezoneType) {
        case 0:
            return main.getLocalTimeZone()
        case 1:
            return i18n("UTC")
        case 2:
            return tzShort || ""
        }
        return ""
    }

    function sourceText(f) {
        if (!f) return ""
        switch (f.source) {
        case "known": return i18n("Saved for this Wi-Fi")
        case "manual": return i18n("Set manually")
        case "gps": return i18n("GPS")
        case "wifi": return i18n("Wi-Fi")
        case "geoclue": return f.accuracy >= 20000 ? i18n("Approximate (network)") : i18n("Location service")
        case "ip": return i18n("Approximate (IP address)")
        }
        return ""
    }

    function statusText() {
        if (!detected) return ""
        if (main.locating && !fix) return i18n("Detecting your location…")
        if (!fix) return main.locationError !== "" ? main.locationError : ""
        var parts = [sourceText(fix)]
        if (fix.source !== "known" && fix.source !== "manual") {
            var acc = LocationEngine.formatAccuracy(fix.accuracy)
            if (acc) parts.push(acc)
        }
        if (fix.timestamp) {
            var age = header.now - fix.timestamp
            parts.push(age < 60000 ? i18n("just now") : i18n("%1 ago", LocationEngine.formatAge(age)))
        }
        if (main.locating) parts.push(i18n("checking…"))
        return parts.join(" · ")
    }

    Kirigami.Icon {
        visible: header.detected
        source: header.fix && (header.fix.source === "known" || header.fix.source === "manual") ? "mark-location" : "find-location"
        Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
        Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
        Layout.alignment: Qt.AlignVCenter
        color: header.lowConfidence ? Kirigami.Theme.neutralTextColor : Kirigami.Theme.textColor
        isMask: true
    }

    ColumnLayout {
        spacing: 0
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignVCenter

        RowLayout {
            spacing: Kirigami.Units.smallSpacing
            Layout.fillWidth: true

            PlasmaComponents.Label {
                id: placeLabel
                text: main.fullRepresentationAlias
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                Layout.fillWidth: false
                Layout.maximumWidth: header.width * 0.6
                textFormat: Text.PlainText
            }
            PlasmaComponents.Label {
                property string tz: header.timezoneSuffix()
                text: tz !== "" ? "(" + tz + ")" : ""
                visible: text !== ""
                opacity: 0.6
            }
            Item { Layout.fillWidth: true }
        }

        PlasmaComponents.Label {
            id: statusLabel
            visible: header.detected && text !== ""
            text: header.statusText()
            font: Kirigami.Theme.smallFont
            opacity: header.lowConfidence ? 1 : 0.7
            color: header.lowConfidence ? Kirigami.Theme.neutralTextColor : Kirigami.Theme.textColor
            elide: Text.ElideRight
            Layout.fillWidth: true
            textFormat: Text.PlainText
        }
    }

    PlasmaComponents.BusyIndicator {
        visible: header.detected && main.locating
        running: visible
        Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
        Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
    }

    PlasmaComponents.ToolButton {
        visible: header.detected && !main.locating
        icon.name: "view-refresh"
        display: PlasmaComponents.AbstractButton.IconOnly
        text: i18n("Detect location again")
        onClicked: main.redetectLocation()
        PlasmaComponents.ToolTip.text: text
        PlasmaComponents.ToolTip.visible: hovered
        PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
    }

    PlasmaComponents.ToolButton {
        visible: header.detected
        icon.name: "mark-location"
        // Invite a correction when the fix is only IP-level.
        display: (header.lowConfidence && !header.compact) ? PlasmaComponents.AbstractButton.TextBesideIcon : PlasmaComponents.AbstractButton.IconOnly
        text: header.lowConfidence ? i18n("Not here?") : i18n("Set location…")
        onClicked: header.pickLocationRequested()
        PlasmaComponents.ToolTip.text: i18n("Choose your location (and optionally remember it for this Wi-Fi network)")
        PlasmaComponents.ToolTip.visible: hovered
        PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
    }

    Item {
        visible: header.showPlaceNavigation && main.placesCount > 1
        Layout.preferredWidth: Kirigami.Units.largeSpacing
    }

    PlasmaComponents.ToolButton {
        visible: header.showPlaceNavigation && main.placesCount > 1
        icon.name: "go-previous"
        display: PlasmaComponents.AbstractButton.IconOnly
        text: i18n("Previous Location")
        onClicked: main.setNextPlace(false, "-")
        PlasmaComponents.ToolTip.text: text
        PlasmaComponents.ToolTip.visible: hovered
        PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
    }
    PlasmaComponents.Label {
        visible: header.showPlaceNavigation && main.placesCount > 1
        text: (plasmoid.configuration.placeIndex + 1) + " / " + main.placesCount
        opacity: 0.6
        font: Kirigami.Theme.smallFont
    }
    PlasmaComponents.ToolButton {
        visible: header.showPlaceNavigation && main.placesCount > 1
        icon.name: "go-next"
        display: PlasmaComponents.AbstractButton.IconOnly
        text: i18n("Next Location")
        onClicked: main.setNextPlace(false, "+")
        PlasmaComponents.ToolTip.text: text
        PlasmaComponents.ToolTip.visible: hovered
        PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
    }
}
