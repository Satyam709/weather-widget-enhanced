import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../code/config-utils.js" as ConfigUtils
import "../../code/placesearch-helpers.js" as Helper
import "../../code/timezoneData.js" as TZData
import "../../code/location-engine.js" as LocationEngine
import ".." as WidgetUI
import Qt.labs.qmlmodels
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    function dbgprint(msg) {
        if (!cfg_debugLogging) {
            return
        }

        print('[test weatherWidgetPlus] ' + msg)
    }


    id: generalConfigPage

    property alias cfg_reloadIntervalMin: reloadIntervalMin.value
    property string cfg_places
    property alias cfg_debugLogging: debugLogging.checked
    property alias cfg_locationUseGeoclue: useGeoclueCheck.checked
    property alias cfg_locationUseWifi: useWifiCheck.checked
    property alias cfg_locationUseIp: useIpCheck.checked
    property alias cfg_locationWifiServiceUrl: wifiServiceUrlField.text
    property alias cfg_locationGoogleApiKey: googleKeyField.text
    property alias cfg_locationRefreshMin: locationRefreshSpin.value
    property string cfg_knownLocations: "[]"
    property var knownLocationsList: LocationEngine.parseKnownLocations(cfg_knownLocations)
    property double defaultFontPixelSize: Kirigami.Theme.defaultFont.pixelSize
    property bool env_QML_XHR_ALLOW_FILE_READ: plasmoid.configuration.qml_XHR_ALLOW_FILE_READ
    property bool textColorLight: ((Kirigami.Theme.textColor.r + Kirigami.Theme.textColor.g + Kirigami.Theme.textColor.b) / 3) > 0.5
    property var backgroundColor: Kirigami.Theme.backgroundColor
    property var alternateBackgroundColor: Kirigami.Theme.alternateBackgroundColor
    property var highlightColor: Kirigami.Theme.highlightColor

    // implicitHeight: rhsColumn.height + (footerText.height * 2) + (Kirigami.Units.largeSpacing * 4)


    Component.onCompleted: {

        var places = ConfigUtils.getPlacesArray()
        var f = 0
        ConfigUtils.getPlacesArray().forEach(function (placeObj) {
            placesModel.appendRow({
                providerId: placeObj.providerId,
                placeIdentifier: placeObj.placeIdentifier,
                placeAlias: placeObj.placeAlias,
                timezoneID: (placeObj.timezoneID !== undefined) ? placeObj.timezoneID : -1,
                isCurrentLocation: (placeObj.isCurrentLocation !== undefined) ? placeObj.isCurrentLocation : false,
            })
        })
        let timezoneArray = TZData.TZData.slice().sort(dynamicSort("displayName"))  // copy: never re-order the shared table
        timezoneArray.forEach(function (tz) {
            timezoneDataModel.append({displayName: tz.displayName.replace(/_/gi, " "), id: tz.id});
        })
    }

    function currentLocationRow() {
        // placesModel.rowCount is referenced so bindings re-evaluate.
        for (var r = 0; r < placesModel.rowCount; r++) {
            if (placesModel.getRow(r).isCurrentLocation === true) {
                return r
            }
        }
        return -1
    }

    // Puts a detection result into the "Current location" row (adding the
    // row if needed). Saved with the rest of the page on Apply.
    function applyDetectedLocation(fix) {
        if (!fix) {
            detectStatusLabel.text = i18n("Could not determine your location. Add your town manually above, or check the sources below.")
            return
        }
        var row = currentLocationRow()
        var providerId = (row >= 0 && placesModel.getRow(row).providerId === "metno") ? "metno" : "om"
        var tzId = (fix.timezoneID !== undefined && fix.timezoneID >= 0) ? fix.timezoneID : LocationEngine.findTimezoneId(TZData.TZData, fix.timezone)
        var entry = {
            providerId: providerId,
            placeIdentifier: LocationEngine.makePlaceIdentifier(providerId, fix.latitude, fix.longitude, fix.altitude || 0),
            placeAlias: fix.name || LocationEngine.fallbackName(fix),
            timezoneID: tzId,
            isCurrentLocation: true
        }
        if (row >= 0) {
            placesModel.setRow(row, entry)
        } else {
            placesModel.appendRow(entry)
        }
        placesModelChanged()
        var acc = LocationEngine.formatAccuracy(fix.accuracy)
        detectStatusLabel.text = i18n("Found: %1", entry.placeAlias) + (fix.source !== "known" && acc ? " (" + acc + ")" : "") +
                (LocationEngine.confidenceLevel(fix.accuracy) === "low" && fix.source !== "known"
                 ? " - " + i18n("approximate; use “Set location…” in the widget to correct and remember it")
                 : "")
    }

    function dynamicSort(property) {
        var sortOrder = 1;

        if (property[0] === "-") {
            sortOrder = -1;
            property = property.substr(1);
        }

        return function (a,b) {
            if (sortOrder == -1){
                return b[property].localeCompare(a[property]);
            } else {
                return a[property].localeCompare(b[property]);
            }
        }
    }
    function isNumeric(n) {
        return !isNaN(parseFloat(n)) && isFinite(n);
    }
    function placesModelChanged() {
        dbgprint("placesModelChanged")
        var newPlacesArray = []
        for (var i = 0; i < placesModel.rowCount; i++) {
            var placeObj = placesModel.getRow(i)
            newPlacesArray.push({
                providerId: placeObj.providerId,
                placeIdentifier: placeObj.placeIdentifier,
                placeAlias: placeObj.placeAlias,
                timezoneID: (placeObj.timezoneID !== undefined) ? placeObj.timezoneID : -1,
                isCurrentLocation: (placeObj.isCurrentLocation !== undefined) ? placeObj.isCurrentLocation : false

            })
        }
        cfg_places = JSON.stringify(newPlacesArray)
    }
    function updatenewMetnoCityOKButton() {
        dbgprint("updatenewMetnoCityOKButton")
        // buttons.standardButton(Dialog.Ok).enabled = false
        var latValid = newMetnoCityLatitudeField.acceptableInput
        var longValid = newMetnoCityLongitudeField.acceptableInput
        var altValid = newMetnoCityAltitudeField.acceptableInput
        dbgprint(newMetnoCityAlias.length + "\t" + latValid + "\t" + longValid + "\t" + altValid + "\t" + addMetnoCityIdDialog.timezoneID )
        if ((latValid && longValid && altValid) && (newMetnoCityAlias.length >0) && (addMetnoCityIdDialog.timezoneID > -1)) {
            buttons.standardButton(Dialog.Ok).enabled = true
        } else {
            buttons.standardButton(Dialog.Ok).enabled = false
        }
    }
    function updateUrl() {
        var Url=""
        var latValid = newMetnoCityLatitudeField.acceptableInput
        var longValid = newMetnoCityLongitudeField.acceptableInput
        var altValid = newMetnoCityAltitudeField.acceptableInput
        if (latValid) {
            Url += "lat=" + (Number.fromLocaleString(newMetnoCityLatitudeField.text))
        }
        if (longValid) {
            if (Url.length > 0) {
                Url += "&"
            }
            Url += "lon=" + (Number.fromLocaleString(newMetnoCityLongitudeField.text))
        }
        if (altValid) {
            if (Url.length > 0) {
                Url += "&"
            }
            Url += "altitude=" + (Number.fromLocaleString(newMetnoCityAltitudeField.text))
        }
        newMetnoUrl.text = Url
        updatenewMetnoCityOKButton()
    }

    function updatenewOmCityOKButton() {
        dbgprint("updatenewOmCityOKButton")
        // buttonsOM.standardButton(Dialog.Ok).enabled = false
        var latValid = newOmCityLatitudeField.acceptableInput
        var longValid = newOmCityLongitudeField.acceptableInput
        var altValid = newOmCityAltitudeField.acceptableInput
        dbgprint(newOmCityAlias.length + "\t" + latValid + "\t" + longValid + "\t" + altValid + "\t" + addOmCityIdDialog.timezoneID )
        if ((latValid && longValid && altValid) && (newOmCityAlias.length >0) && (addOmCityIdDialog.timezoneID > -1)) {
            buttonsOM.standardButton(Dialog.Ok).enabled = true
        } else {
            buttonsOM.standardButton(Dialog.Ok).enabled = false
        }
    }
    function updateOmUrl() {
        var Url=""
        var latValid = newOmCityLatitudeField.acceptableInput
        var longValid = newOmCityLongitudeField.acceptableInput
        var altValid = newOmCityAltitudeField.acceptableInput
        if (latValid) {
            Url += "latitude=" + (Number.fromLocaleString(newOmCityLatitudeField.text))
        }
        if (longValid) {
            if (Url.length > 0) {
                Url += "&"
            }
            Url += "longitude=" + (Number.fromLocaleString(newOmCityLongitudeField.text))
        }
        if (altValid) {
            if (Url.length > 0) {
                Url += "&"
            }
            Url += "altitude=" + (Number.fromLocaleString(newOmCityAltitudeField.text))
        }
        newOmUrl.text = Url
        updatenewOmCityOKButton()
    }

    ListModel {
        id: timezoneDataModel
    }

    ListModel {
        id: countryCodesModel
    }

    TableModel {
        id: placesModel
        TableModelColumn {
            display: "providerId"
            // title: "Source"
        }
        // TableModelColumn {
        //     display: "placeIdentifier"
        //     // title: "Place Identifier"
        // }
        TableModelColumn {
            display: "placeAlias"
            // title: "City Name"
        }
        TableModelColumn {
            display: "timezoneID"
            // title: "Action"
        }
        TableModelColumn {
            display: "isCurrentLocation"
        }
    }

    TableModel {
        id: filteredCSVData
        TableModelColumn {
            display: "Location"
        }
        TableModelColumn {
            display: "Area"
        }
        TableModelColumn {
            display: "Latitude"
        }
        TableModelColumn {
            display: "Longitude"
        }
        TableModelColumn {
            display: "Altitude"
        }
        TableModelColumn {
            display: "Timezone"
        }
    }

    TableModel {
        id: myCSVData
        TableModelColumn {
            display: "Location"
        }
        TableModelColumn {
            display: "Area"
        }
        TableModelColumn {
            display: "Latitude"
        }
        TableModelColumn {
            display: "Longitude"
        }
        TableModelColumn {
            display: "Altitude"
        }
        TableModelColumn {
            display: "Timezone"
        }
        TableModelColumn {
            display: "timezoneId"
        }

    }

    // ConfigLocation home page
    ColumnLayout {
        id: rhsColumn
        width: parent.width
        spacing: 0

        // Item {
        //     width: 2
        //     height: 10
        // }

            HorizontalHeaderView {
                id: myhorizontalHeader
                // anchors.left: mytableView.left
                // anchors.leftMargin: 0
                anchors.topMargin: -6
                // anchors.top: parent.top
                // anchors.right: parent.right
                // anchors.rightMargin: 2

                syncView: mytableView
                // columnSpacing: 0
                // clip: true
                model: ListModel {
                    Component.onCompleted: {
                        append({ display: i18n("Source") });
                        // append({ display: i18n("Place Identifier") });
                        append({ display: i18n("City Name") });
                        append({ display: i18n("Action") });
                        // append({ display: ("TBA") });
                    }
                }
            }

        ScrollView {
            id: placesTable
            width: parent.width
            clip: true
            Layout.preferredHeight: 190
            Layout.preferredWidth: parent.width
            Layout.columnSpan: 2

            TableView {
                id: mytableView
                anchors.fill: parent
                property var columnWidths: [14, 59, 27, 0]
                columnWidthProvider: function (column) {
                    let aw = placesTable.width - placesTable.effectiveScrollBarWidth
                    return parseInt(aw * columnWidths[column] / 100 )

                }

                implicitHeight: 200
                implicitWidth: 600
                clip: true
                interactive: true
                rowSpacing: 1
                columnSpacing: 1
                boundsBehavior: Flickable.StopAtBounds
                model: placesModel
                alternatingRows: true

                selectionBehavior: TableView.SelectRows
                selectionModel: ItemSelectionModel {}

                delegate: myChooser

                DelegateChooser {
                    id: myChooser
                    DelegateChoice {
                        column: 0
                        delegate: Rectangle {
                            color: (row % 2) === 0 ? backgroundColor : alternateBackgroundColor
                            Text {
                                anchors.fill: parent
                                anchors.leftMargin: Kirigami.Units.smallSpacing
                                anchors.rightMargin: Kirigami.Units.smallSpacing
                                text: display
                                color: Kirigami.Theme.textColor
                                font.family: Kirigami.Theme.defaultFont.family
                                font.pixelSize: defaultFontPixelSize
                                verticalAlignment: Text.AlignVCenter
                                clip: false
                            }
                        }
                    }
                    DelegateChoice {
                        column: 1
                        delegate: Rectangle {
                            color: (row % 2) === 0 ? backgroundColor : alternateBackgroundColor
                            property bool isAuto: placesModel.rows[row] !== undefined && placesModel.rows[row].isCurrentLocation === true
                            Kirigami.Icon {
                                id: autoIcon
                                visible: parent.isAuto
                                source: "find-location"
                                width: visible ? Kirigami.Units.iconSizes.small : 0
                                height: Kirigami.Units.iconSizes.small
                                anchors.left: parent.left
                                anchors.leftMargin: Kirigami.Units.smallSpacing
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                anchors.fill: parent
                                anchors.leftMargin: Kirigami.Units.smallSpacing * 2 + autoIcon.width
                                anchors.rightMargin: Kirigami.Units.smallSpacing
                                text: parent.isAuto
                                      ? i18n("Current location") + (display ? " — " + display : " — " + i18n("not detected yet"))
                                      : display
                                color: Kirigami.Theme.textColor
                                font.family: Kirigami.Theme.defaultFont.family
                                font.pixelSize: defaultFontPixelSize
                                // horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                elide: Text.ElideRight
                                clip: false
                            }
                        }
                    }
                    // DelegateChoice {
                    //     column: 2
                    //     delegate: Rectangle {
                    //         color: (row % 2) === 0 ? backgroundColor : alternateBackgroundColor
                    //         Text {
                    //             anchors.fill: parent
                    //             anchors.leftMargin: Kirigami.Units.smallSpacing
                    //             anchors.rightMargin: Kirigami.Units.smallSpacing
                    //             id: tableLocation
                    //             text: display
                    //             color: Kirigami.Theme.textColor
                    //             font.family: Kirigami.Theme.defaultFont.family
                    //             font.pixelSize: defaultFontPixelSize
                    //             verticalAlignment: Text.AlignVCenter
                    //             elide: Text.ElideRight
                    //             clip: false
                    //         }
                    //     }
                    // }
                    DelegateChoice {
                        column: 2 // 3
                        id:  myChoice3
                        delegate: GridLayout {
                            columnSpacing: 0
                            Text {
                                id: myrowValue
                                visible: false
                                text: display
                            }
                            Button {
                                Layout.leftMargin: Kirigami.Units.smallSpacing
                                Layout.topMargin: 1
                                id:myButton1
                                icon.name: 'go-up'
                                enabled: row === 0  ? false : true
                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: {
                                        if (row > 0) {
                                            placesModel.moveRow(row, row - 1, 1)
                                            placesModelChanged()
                                        }
                                    }
                                }
                            }
                            Button {
                                Layout.topMargin: 1
                                id:myButton2
                                icon.name: 'go-down'
                                enabled: row == (placesModel.rowCount - 1)  ? false: true
                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: {
                                        if (row < placesModel.rowCount) {
                                            placesModel.moveRow(row, row + 1, 1)
                                            placesModelChanged()
                                        }
                                    }
                                }
                            }
                            Button {
                                Layout.topMargin: 1
                                icon.name: 'list-remove'
                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: {
                                        placesModel.removeRow(row, 1)
                                        placesModelChanged()
                                    }
                                }
                                enabled: (placesModel.rowCount > 1)
                            }
                            Button {
                                // Layout.rightMargin: Kirigami.Units.smallSpacing
                                Layout.topMargin: 1
                                icon.name: 'entry-edit'
                                // The automatic place is maintained by the widget.
                                enabled: placesModel.rows[row] !== undefined && placesModel.rows[row].isCurrentLocation !== true
                                ToolTip.text: enabled ? i18n("Edit") : i18n("Updated automatically - use “Detect now” below or “Set location…” in the widget")
                                ToolTip.visible: hovered
                                ToolTip.delay: Kirigami.Units.toolTipDelay
                                MouseArea {
                                    anchors.fill: parent
                                    enabled: parent.enabled
                                    onClicked: {
                                        let entry = placesModel.getRow(row)
                                        if (entry.providerId === "metno") {
                                            let url = entry.placeIdentifier
                                            newMetnoUrl.text = url
                                            var data = url.match(RegExp("([+-]?[0-9]{1,4}[.]?[0-9]{0,4})","g"))
                                            newMetnoCityLatitudeField.text = Number(data[0]).toLocaleString(Qt.locale(),"f",4)
                                            newMetnoCityLongitudeField.text = Number(data[1]).toLocaleString(Qt.locale(),"f",4)
                                            newMetnoCityAltitudeField.text = (data[2] === undefined) ? 0:data[2]
                                            dbgprint("timezone ID=" + entry.timezoneID)
                                            addMetnoCityIdDialog.timezoneID = entry.timezoneID
                                            for (var i = 0; i < timezoneDataModel.count; i++) {
                                                if (timezoneDataModel.get(i).id == Number(entry.timezoneID)) {
                                                    tzComboBox.currentIndex = i
                                                    break
                                                }
                                            }
                                            newMetnoCityAlias.text = entry.placeAlias
                                            addMetnoCityIdDialog.placeNumberID = row
                                            addMetnoCityIdDialog.open()
                                        }
                                        if (entry.providerId === "om") {
                                            let url = entry.placeIdentifier
                                            newOmUrl.text = url
                                            var data = url.match(RegExp("([+-]?[0-9]{1,4}[.]?[0-9]{0,4})","g"))
                                            newOmCityLatitudeField.text = Number(data[0]).toLocaleString(Qt.locale(),"f",4)
                                            newOmCityLongitudeField.text = Number(data[1]).toLocaleString(Qt.locale(),"f",4)
                                            newOmCityAltitudeField.text = (data[2] === undefined) ? 0:data[2]
                                            dbgprint("timezone ID=" + entry.timezoneID)
                                            addOmCityIdDialog.timezoneID = entry.timezoneID
                                            for (var i = 0; i < timezoneDataModel.count; i++) {
                                                if (timezoneDataModel.get(i).id == Number(entry.timezoneID)) {
                                                    tzComboBoxOm.currentIndex = i
                                                    break
                                                }
                                            }
                                            newOmCityAlias.text = entry.placeAlias
                                            addOmCityIdDialog.placeNumberID = row
                                            addOmCityIdDialog.open()
                                        }
                                        if (entry.providerId === "owm") {
                                            newOwmCityIdField.text = "https://old.openweathermap.org/city/"+entry.placeIdentifier
                                            newOwmCityAlias.text = entry.placeAlias
                                            addOwmCityIdDialog.placeNumberID = row
                                            addOwmCityIdDialog.open()

                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

        }
        Item {
            width: 2
            height: Kirigami.Units.largeSpacing
        }

        Row {
            id: addButtonRow
            // anchors.top: mytableView.bottom
            // anchors.topMargin: Kirigami.Units.largeSpacing * 2
            Button {
                id: omButton
                icon.name: 'list-add'
                text: 'Open-Meteo'
                // width: 250
                onClicked: {
                    newOmCityAlias.text = ''
                    newOmCityLatitudeField.text = ''
                    newOmCityLongitudeField.text = ''
                    newOmCityAltitudeField.text = ''
                    newOmUrl.text = ''
                    newOmCityAlias.focus = true
                    addOmCityIdDialog.placeNumberID=-1
                    addOmCityIdDialog.open()
                }
            }

        Item {
            width: Kirigami.Units.largeSpacing
            height: 2
        }

        Button {
            icon.name: 'list-add'
            text: 'OpenWeather'
            // width: 100
            onClicked: {
                addOwmCityIdDialog.placeNumberID = -1
                newOwmCityIdField.text = ''
                newOwmCityAlias.text = ''
                newOwmCityIdField.focus = true
                addOwmCityIdDialog.open()
            }
        }

            Item {
                width: Kirigami.Units.largeSpacing
                height: 2
            }

            Button {
                icon.name: 'list-add'
                text: 'Met.no'
                // width: 100
                onClicked: {

                    newMetnoCityAlias.text = ''
                    newMetnoCityLatitudeField.text = ''
                    newMetnoCityLongitudeField.text = ''
                    newMetnoCityAltitudeField.text = ''
                    newMetnoUrl.text = ''
                    newMetnoCityAlias.focus = true
                    addMetnoCityIdDialog.placeNumberID=-1
                    addMetnoCityIdDialog.open()
                }
            }
        }

        // ---- Automatic location ------------------------------------------
        WidgetUI.LocationService {
            id: configLocationService
            useGeoclue: useGeoclueCheck.checked
            useWifi: useWifiCheck.checked
            useIp: useIpCheck.checked
            wifiServiceUrl: wifiServiceUrlField.text
            googleApiKey: googleKeyField.text
            knownLocationsJson: cfg_knownLocations
            onFinished: (fix, report) => generalConfigPage.applyDetectedLocation(fix)
        }

        Kirigami.Separator {
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.largeSpacing * 2
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }

        Kirigami.Heading {
            level: 4
            text: i18n("Automatic location")
        }
        Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.7
            font: Kirigami.Theme.smallFont
            text: i18n("The “Current location” place follows you. The best available source wins: Wi-Fi networks you saved, the system location service (GeoClue), a Wi-Fi lookup, and finally your IP address (only accurate to tens of km - mobile and CGNAT connections are often far off).")
        }

        RowLayout {
            Layout.topMargin: Kirigami.Units.smallSpacing
            spacing: Kirigami.Units.smallSpacing
            Button {
                id: detectButton
                icon.name: 'find-location'
                enabled: !configLocationService.busy
                text: generalConfigPage.currentLocationRow() >= 0 ? i18n("Detect now") : i18n("Add “Current location”")
                onClicked: {
                    detectStatusLabel.text = ""
                    configLocationService.detect({ force: true })
                }
            }
            BusyIndicator {
                running: configLocationService.busy
                visible: running
                Layout.preferredHeight: detectButton.height
                Layout.preferredWidth: detectButton.height
            }
            Label {
                id: detectStatusLabel
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                color: Kirigami.Theme.textColor
            }
        }

        // Per-source report of the last detection
        ColumnLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.largeSpacing
            spacing: 2
            visible: configLocationService.report.length > 0
            Repeater {
                model: configLocationService.report
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing
                    Kirigami.Icon {
                        source: modelData.status === "ok" ? "dialog-ok-apply" : modelData.status === "fail" ? "dialog-error-symbolic" : modelData.status === "pending" ? "content-loading-symbolic" : "dialog-information-symbolic"
                        Layout.preferredWidth: Kirigami.Units.iconSizes.small
                        Layout.preferredHeight: Kirigami.Units.iconSizes.small
                        opacity: modelData.status === "skipped" ? 0.4 : 1
                    }
                    Label {
                        text: modelData.label
                        opacity: modelData.status === "skipped" ? 0.6 : 1
                    }
                    Label {
                        text: modelData.message
                        opacity: 0.7
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }
            }
        }

        GridLayout {
            columns: 2
            Layout.topMargin: Kirigami.Units.smallSpacing
            Layout.fillWidth: true
            columnSpacing: Kirigami.Units.largeSpacing

            Label { text: i18n("Sources:"); Layout.alignment: Qt.AlignRight | Qt.AlignTop }
            ColumnLayout {
                spacing: 0
                CheckBox {
                    id: useGeoclueCheck
                    text: i18n("System location service (GeoClue: Wi-Fi, GPS, mobile network)")
                }
                CheckBox {
                    id: useWifiCheck
                    text: i18n("Wi-Fi lookup (sends nearby network IDs to the service below)")
                }
                CheckBox {
                    id: useIpCheck
                    text: i18n("IP address (approximate)")
                }
            }

            Label { text: i18n("Wi-Fi service:"); Layout.alignment: Qt.AlignRight }
            TextField {
                id: wifiServiceUrlField
                Layout.fillWidth: true
                enabled: useWifiCheck.checked
                placeholderText: LocationEngine.DEFAULT_WIFI_SERVICE_URL
            }
            Item { width: 1; height: 1 }
            Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                opacity: 0.7
                font: Kirigami.Theme.smallFont
                text: i18n("Any Ichnaea-compatible API. Leave empty for beaconDB (free, community run). Used as a fallback when a Google key is set.")
            }

            Label { text: i18n("Google API key:"); Layout.alignment: Qt.AlignRight }
            RowLayout {
                Layout.fillWidth: true
                TextField {
                    id: googleKeyField
                    Layout.fillWidth: true
                    enabled: useWifiCheck.checked
                    echoMode: showKeyButton.checked ? TextInput.Normal : TextInput.Password
                    placeholderText: i18n("Optional - enables Google-level accuracy")
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
                }
                Button {
                    id: showKeyButton
                    checkable: true
                    icon.name: checked ? "password-show-off" : "password-show-on"
                    display: AbstractButton.IconOnly
                    text: i18n("Show key")
                    ToolTip.text: text
                    ToolTip.visible: hovered
                }
                Button {
                    icon.name: "internet-services"
                    text: i18n("Get a key…")
                    onClicked: Qt.openUrlExternally("https://console.cloud.google.com/apis/library/geolocation.googleapis.com")
                }
            }
            Item { width: 1; height: 1 }
            Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                opacity: 0.7
                font: Kirigami.Theme.smallFont
                text: i18n("Uses the same Wi-Fi database as Google Maps and Chrome, which knows almost every network. Enable the Geolocation API in a Google Cloud project, create an API key restricted to it, and paste it here. Free up to 10,000 lookups a month; the widget only looks up when the nearby networks change (typically a few times a day). Press “Detect now” to test the key.")
            }

            Label { text: i18n("Re-check every:"); Layout.alignment: Qt.AlignRight }
            RowLayout {
                SpinBox {
                    id: locationRefreshSpin
                    from: 0
                    to: 240
                    stepSize: 5
                }
                Label {
                    text: locationRefreshSpin.value === 0 ? i18n("only at start-up and on demand") : i18nc("Abbreviation for minutes", "min")
                }
            }
        }

        Label {
            Layout.topMargin: Kirigami.Units.largeSpacing
            text: i18n("Saved Wi-Fi locations")
            font.weight: Font.DemiBold
        }
        Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.7
            font: Kirigami.Theme.smallFont
            text: generalConfigPage.knownLocationsList.length === 0
                  ? i18n("None yet. In the widget, click “Set location…” next to the place name and keep “Remember for this Wi-Fi network” checked - the location is then recognised instantly whenever those networks are nearby, without any internet lookup.")
                  : i18n("Recognised instantly whenever these networks are nearby.")
        }
        Repeater {
            model: generalConfigPage.knownLocationsList
            delegate: RowLayout {
                required property var modelData
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.largeSpacing
                Kirigami.Icon {
                    source: "network-wireless"
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                }
                Label {
                    text: modelData.name
                    font.weight: Font.DemiBold
                }
                Label {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    opacity: 0.7
                    text: (modelData.ssid ? "“" + modelData.ssid + "” · " : "") +
                          i18np("%1 network", "%1 networks", (modelData.bssids || []).length) +
                          " · " + Number(modelData.latitude).toFixed(3) + ", " + Number(modelData.longitude).toFixed(3)
                }
                Button {
                    icon.name: "edit-delete"
                    text: i18n("Forget")
                    onClicked: generalConfigPage.cfg_knownLocations = JSON.stringify(LocationEngine.forgetKnownLocation(generalConfigPage.knownLocationsList, modelData.id))
                }
            }
        }

        // Label {
        //     topPadding: 16
        //     bottomPadding: 6
        //     text: i18n("Middle-click the widget to reload manually")
        //     //font.bold: true
        //     Layout.alignment: Qt.AlignLeft
        // }
        // Item {
        //     width: 2
        //     height: Kirigami.Units.largeSpacing * 3
        //     Layout.rowSpan: 2
        // }
        Item {
            id: reloadItem
            width: parent.width
            Layout.topMargin: Kirigami.Units.largeSpacing * 3

            Label {
                id: reloadLabel1
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                text: i18n("Reload interval") + ":"
                Layout.alignment: Qt.AlignLeft
                rightPadding: 6
            }
            SpinBox {
                id: reloadIntervalMin
                live: true
                anchors.verticalCenter: parent.verticalCenter
                anchors.left:reloadLabel1.right
                stepSize: 10
                // width: (reloadIntervalMinText.length * (font.pixelSize * 0.86)) + 48 //64
                // width: implicitWidth

                from: 20
                to: 120
                // suffix: i18nc("Abbreviation for minutes", "min")
                // width: 72

                // background: Rectangle {
                //     implicitWidth: 72
                // }

                contentItem: TextInput {
                    id: reloadIntervalMinText
                    text: reloadIntervalMin.value// + "  "
                    horizontalAlignment: Qt.AlignLeft
                    verticalAlignment: Qt.AlignVCenter
                    color: Kirigami.Theme.textColor
                    selectionColor: Kirigami.Theme.highlightColor
                    leftPadding: 8
                    rightPadding: 2
                    // validator: reloadIntervalMin.validator
                    // Layout.leftMargin: 4
                    // Layout.minimumWidth: 32
                }
            }
            Label {
                id: reloadIntervalAbbreviation
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: reloadIntervalMin.right
                text: i18nc("Abbreviation for minutes", "min")
                leftPadding: 6
            }

            // Item {
            //     id: reloadItemNote
            //     width: parent.width
            //     Layout.topMargin: Kirigami.Units.largeSpacing //30
            //     Label {
            //         id: reloadIntervalNote
            //         font: Kirigami.Theme.smallFont
            //         text: i18n("Middle-click the widget to reload manually")
            //         anchors.verticalCenter: parent.verticalCenter
            //         // anchors.left:reloadItem.right
            //         // leftPadding: 18
            //         Layout.rowSpan: 3
            //         Layout.preferredWidth: 75
            //         wrapMode: Text.WordWrap
            //     }
            // }

        }

        Item {
            id: reloadItemNote
            width: parent.width
            // anchors.top: reloadItem.bottom
            Layout.topMargin: Kirigami.Units.largeSpacing * 4
            Label {
                id: reloadIntervalNote
                font: Kirigami.Theme.smallFont
                text: i18n("Middle-click the widget to reload manually")
                anchors.verticalCenter: parent.verticalCenter
                // anchors.left:reloadItem.right
                // leftPadding: 18
                Layout.rowSpan: 3
                Layout.preferredWidth: 75
                wrapMode: Text.WordWrap
            }

            Item {
                width: 2
                height: 2
                Layout.columnSpan: 3
                // Layout.rowSpan: 3
            }
        }

        CheckBox {
            id: debugLogging
            checked: false
            text: "Debug"
            Layout.alignment: Qt.AlignLeft
            visible: false
        }

        Item {
            id:footerText
            // Part of the column now (it used to anchor to an item in another
            // parent, which Qt ignored, so the credits could overlap settings).
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.largeSpacing * 2
            implicitHeight: versionNumber.implicitHeight + attributionIcons.implicitHeight + attribution1.implicitHeight +
                            attribution2.implicitHeight + attribution3.implicitHeight + attributionOm.implicitHeight + 12

            // Rectangle {
            //     anchors.fill: parent
            //     // anchors.top:
            // }

            Label {
                id: versionNumber
                anchors.bottom: attributionIcons.top
                anchors.bottomMargin: 2
                font: Kirigami.Theme.smallFont
                text: i18n("Plasmoid version") + ": " + (plasmoid.metaData ? plasmoid.metaData.version : "")
                MouseArea {
                    cursorShape: Qt.PointingHandCursor
                    anchors.fill: versionNumber

                    hoverEnabled: true

                    onClicked: {
                        Qt.openUrlExternally('https://github.com/Satyam709/weather-widget-enhanced')
                    }

                    onEntered: {
                        versionNumber.font.underline = true
                    }

                    onExited: {
                        versionNumber.font.underline = false
                    }
                }
            }

            Label {
                id: attributionIcons
                anchors.bottom: attribution1.top
                anchors.bottomMargin: 2
                font: Kirigami.Theme.smallFont
                text: i18n("Weather icons created by Erik Flowers")
                MouseArea {
                    cursorShape: Qt.PointingHandCursor
                    anchors.fill: attributionIcons

                    hoverEnabled: true

                    onClicked: {
                        Qt.openUrlExternally('https://erikflowers.github.io/weather-icons/')
                    }

                    onEntered: {
                        attributionIcons.font.underline = true
                    }

                    onExited: {
                        attributionIcons.font.underline = false
                    }
                }
            }

            Label {
                id: attribution1
                anchors.bottom: attribution2.top
                anchors.bottomMargin: 2
                font: Kirigami.Theme.smallFont
                text: i18n("Met.no forecast data provided by The Norwegian Meteorological Institute")
                MouseArea {
                    cursorShape: Qt.PointingHandCursor
                    anchors.fill: attribution1

                    hoverEnabled: true

                    onClicked: {
                        Qt.openUrlExternally('https://www.met.no/en/About-us')
                    }

                    onEntered: {
                        attribution1.font.underline = true
                    }

                    onExited: {
                        attribution1.font.underline = false
                    }
                }
            }

            Label {
                id: attribution2
                anchors.bottom: attribution3.top
                anchors.bottomMargin: 2
                font: Kirigami.Theme.smallFont
                text: i18n("Sunrise/sunset data provided by Sunrise - Sunset")
                MouseArea {
                    cursorShape: Qt.PointingHandCursor
                    anchors.fill: attribution2

                    hoverEnabled: true

                    onClicked: {
                        Qt.openUrlExternally('https://sunrise-sunset.org/about')
                    }

                    onEntered: {
                        attribution2.font.underline = true
                    }

                    onExited: {
                        attribution2.font.underline = false
                    }
                }
            }

            Label {
                id: attribution3
                anchors.bottom: attributionOm.top
                anchors.bottomMargin: 2
                font: Kirigami.Theme.smallFont
                text: i18n("OWM forecast data provided by OpenWeather")
                MouseArea {
                    cursorShape: Qt.PointingHandCursor
                    anchors.fill: attribution3

                    hoverEnabled: true

                    onClicked: {
                        Qt.openUrlExternally('https://openweathermap.org/about-us')
                    }

                    onEntered: {
                        attribution3.font.underline = true
                    }

                    onExited: {
                        attribution3.font.underline = false
                    }
                }
            }

            Label {
                id: attributionOm
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 2
                font: Kirigami.Theme.smallFont
                text: i18n("OM forecast data provided by Open-Meteo")
                MouseArea {
                    cursorShape: Qt.PointingHandCursor
                    anchors.fill: attributionOm

                    hoverEnabled: true

                    onClicked: {
                        Qt.openUrlExternally('https://open-meteo.com/')
                    }

                    onEntered: {
                        attributionOm.font.underline = true
                    }

                    onExited: {
                        attributionOm.font.underline = false
                    }
                }
            }

        }

    }

    // Item {
    //     width: 2
    //     height: 2
    //     Layout.columnSpan: 3
    //     // Layout.rowSpan: 3
    // }



    // changePlaceAliasDialog
    // Dialog {
    //     id: changePlaceAliasDialog
    //     title: i18n("Change City Name")
    //     implicitWidth: generalConfigPage.width
    //     implicitHeight: rhsColumn.height + 20
    //     background: Rectangle {
    //         color: Kirigami.Theme.backgroundColor
    //     }
    //
    //     standardButtons: Dialog.Ok | Dialog.Cancel
    //
    //     onAccepted: {
    //         placesModel.setProperty(changePlaceAliasDialog.tableIndex, 'placeAlias', newPlaceAliasField.text)
    //         placesModelChanged()
    //         changePlaceAliasDialog.close()
    //     }
    //
    //     property int tableIndex: 0
    //
    //     TextField {
    //         id: newPlaceAliasField
    //         placeholderText: i18n("Enter city name")
    //         width: parent.width
    //     }
    // }

    // addOwmCityIdDialog
    Dialog {
        id: addOwmCityIdDialog
        title: i18n("Add OpenWeather Map Location")
        property int placeNumberID: -1
        //width: 500
        //height: newOwmCityIdField.height * 9
        implicitWidth: generalConfigPage.width
        implicitHeight: rhsColumn.height + 20
        background: Rectangle {
            color: Kirigami.Theme.backgroundColor
        }
        popupType: Dialog.Window
        modal: true
        header: Label { // Kirigami.Heading
            // text: i18n("Add OpenWeather Map Location")
            // leftPadding: Kirigami.Units.gridUnit
            // topPadding: Kirigami.Units.gridUnit
        }
        footer: DialogButtonBox {
            id: owmButtons
            standardButtons: Dialog.Ok | Dialog.Cancel
        }

        onAccepted: {
            var url = newOwmCityIdField.text
            var match = /https?:\/\/old\.openweathermap\.org\/city\/([0-9]+)(\/)?/.exec(url)

            var resultString = null

            if (match !== null) {
                resultString = match[1]

                dbgprint(addOwmCityIdDialog.placeNumberID)
                if (addOwmCityIdDialog.placeNumberID === -1) {
                    placesModel.appendRow({
                        providerId: 'owm',
                        placeIdentifier: resultString,
                        placeAlias: newOwmCityAlias.text,
                        timezoneID: -1,
                        isCurrentLocation: false
                    })
                } else {
                    var existingRow = placesModel.getRow(addOwmCityIdDialog.placeNumberID)
                    placesModel.setRow(addOwmCityIdDialog.placeNumberID,{
                        providerId: 'owm',
                        placeIdentifier: resultString,
                        placeAlias: newOwmCityAlias.text,
                        timezoneID: -1,
                        isCurrentLocation: (existingRow.isCurrentLocation !== undefined) ? existingRow.isCurrentLocation : false
                    })
                }
                placesModelChanged()
                close()
            }
        }

        TextField {
            id: newOwmCityIdField
            placeholderText: i18n("Paste URL here")
            width: parent.width
            onTextEdited: {
                var match = /https?:\/\/old\.openweathermap\.org\/city\/([0-9]+)(\/)?/.exec(newOwmCityIdField.text)
                if (match === null) {
                    owmButtons.standardButton(Dialog.Ok).enabled = false
                } else {
                    owmButtons.standardButton(Dialog.Ok).enabled = true
                }
            }
        }

        TextField {
            id: newOwmCityAlias
            anchors.top: newOwmCityIdField.bottom
            anchors.topMargin: 10
            placeholderText: i18n("City Name")
            width: parent.width
            Keys.onReturnPressed: {
                var match = /https?:\/\/old\.openweathermap\.org\/city\/([0-9]+)(\/)?/.exec(newOwmCityIdField.text)
                if (match === null) {
                    owmButtons.standardButton(Dialog.Ok).enabled = false
                } else if (newOwmCityAlias.length > 0) {
                    addOwmCityIdDialog.accept()
                }
            }
        }

        Label {
            id: owmInfo
            anchors.top: newOwmCityAlias.bottom
            anchors.topMargin: 10
            font.italic: true
            text: i18n("Find your city ID by searching here") + ":"
        }

        Label {
            id: owmLink
            anchors.top: owmInfo.bottom
            font.italic: true
            text: 'http://old.openweathermap.org/find'
            //'http://openweathermap.org/find'
        }

        MouseArea {
            cursorShape: Qt.PointingHandCursor
            anchors.fill: owmLink

            hoverEnabled: true

            onClicked: {
                Qt.openUrlExternally(owmLink.text)
            }

            onEntered: {
                owmLink.font.underline = true
            }

            onExited: {
                owmLink.font.underline = false
            }
        }

        Label {
            anchors.top: owmLink.bottom
            font.italic: true
            text: i18n("and then paste the whole URL into the corresponding field\ne.g. https://old.openweathermap.org/city/2946447 for Bonn, Germany")
        }

    }

    // addMetnoCityIdDialog
    Dialog {

        id: addMetnoCityIdDialog
        title: i18n("Add Met.no Map Location")

        property int timezoneID: -1
        property int placeNumberID: -1

        implicitWidth: generalConfigPage.width
        implicitHeight: rhsColumn.height + 20
        background: Rectangle {
            color: Kirigami.Theme.backgroundColor
        }
        popupType: Dialog.Window
        modal: true
        header: Label { // Kirigami.Heading
            // text: i18n("Add Met.no Map Location")
            // leftPadding: Kirigami.Units.gridUnit
            // topPadding: Kirigami.Units.gridUnit
        }
        footer: DialogButtonBox {
            id: buttons
            standardButtons: Dialog.Ok | Dialog.Cancel
        }


        Item {
            anchors.fill: parent
            id: metNoRowLayout
            // implicitWidth: 550
            implicitHeight: metNoRow1.height * 4
            property int labelWidth: 80
            property int textboxWidth:( metNoRowLayout.width - (3* metNoRowLayout) ) / 3
            ColumnLayout{
                id: metNoColumnLayout
                spacing: 8
                RowLayout {
                    Layout.fillWidth: true
                    Label {
                        text: i18n("Search") + ":"
                        Layout.alignment: Qt.AlignVCenter
                    }
                    TextField {
                        id: metnoSearchField
                        Layout.fillWidth: true
                        placeholderText: i18n("Type city name to search...")
                        onTextEdited: {
                            metnoSearchTimer.restart()
                        }
                    }
                    Button {
                        text: i18n("Online")
                        onClicked: {
                            metnoSearchOnlineButton.enabled = false
                            Helper.searchNominatim(metnoSearchField.text, function(results) {
                                metnoSearchOnlineButton.enabled = true
                                metnoSearchResultsModel.clear()
                                for (var i = 0; i < results.length; i++) {
                                    metnoSearchResultsModel.append(results[i])
                                }
                                if (results.length === 0) {
                                    metnoSearchStatusLabel.text = i18n("No results found online")
                                    metnoSearchStatusLabel.visible = true
                                } else {
                                    metnoSearchStatusLabel.visible = false
                                }
                                if (metnoSearchResultsModel.count > 0) {
                                    metnoSearchResultsView.visible = true
                                }
                            })
                        }
                        id: metnoSearchOnlineButton
                    }
                }
                Timer {
                    id: metnoSearchTimer
                    interval: 300
                    onTriggered: {
                        var query = metnoSearchField.text.trim()
                        if (query.length < 2) {
                            metnoSearchResultsModel.clear()
                            metnoSearchResultsView.visible = false
                            metnoSearchStatusLabel.visible = false
                            return
                        }
                        Helper.preloadCSVForSearch(function() {
                            var results = Helper.searchLocalCSV(query)
                            metnoSearchResultsModel.clear()
                            if (results.length === 0) {
                                metnoSearchStatusLabel.text = i18n("No matches in local DB. Try 'Online' search.")
                                metnoSearchStatusLabel.visible = true
                                metnoSearchResultsView.visible = false
                            } else {
                                metnoSearchStatusLabel.visible = false
                                for (var i = 0; i < results.length; i++) {
                                    metnoSearchResultsModel.append(results[i])
                                }
                                metnoSearchResultsView.visible = true
                            }
                        })
                    }
                }
                Label {
                    id: metnoSearchStatusLabel
                    visible: false
                    font.italic: true
                    color: Kirigami.Theme.textColor
                }
                ScrollView {
                    id: metnoSearchResultsView
                    visible: false
                    Layout.fillWidth: true
                    Layout.preferredHeight: 120
                    clip: true
                    ListView {
                        id: metnoSearchResultsList
                        model: ListModel { id: metnoSearchResultsModel }
                        delegate: ItemDelegate {
                            width: metnoSearchResultsList.width
                            text: model.location + (model.area ? ", " + model.area : "") + (model.country ? ", " + model.country : "") + " (" + parseFloat(model.latitude).toFixed(3) + ", " + parseFloat(model.longitude).toFixed(3) + ")"
                            onClicked: {
                                newMetnoCityAlias.text = model.location + (model.country ? ", " + model.country : "")
                                newMetnoCityLatitudeField.text = Number(parseFloat(model.latitude)).toLocaleString(Qt.locale(), "f", 4)
                                newMetnoCityLongitudeField.text = Number(parseFloat(model.longitude)).toLocaleString(Qt.locale(), "f", 4)
                                newMetnoCityAltitudeField.text = model.altitude || 0
                                updateUrl()
                                if (model.timezoneId !== undefined && model.timezoneId >= 0) {
                                    addMetnoCityIdDialog.timezoneID = model.timezoneId
                                    for (var tzIdx = 0; tzIdx < timezoneDataModel.count; tzIdx++) {
                                        if (timezoneDataModel.get(tzIdx).id === Number(model.timezoneId)) {
                                            tzComboBox.currentIndex = tzIdx
                                            break
                                        }
                                    }
                                }
                                metnoSearchResultsView.visible = false
                            }
                        }
                    }
                }

                RowLayout {
                    id: metNoRow1
                    Layout.preferredWidth: metNoRowLayout.width
                    Label {
                        text: i18n("City Name") + ":"
                        Layout.alignment: Qt.AlignVCenter
                    }
                    TextField {
                        id: newMetnoCityAlias
                        focus: true
                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredWidth: (omRowLayout.labelWidth * 3.5)
                        onTextEdited: {
                            updateUrl()
                        }
                        Keys.onReturnPressed: {
                            if (newMetnoCityAlias.length > 0 && buttons.standardButton(Dialog.Ok).enabled) {
                                addMetnoCityIdDialog.accept()
                            }
                        }
                    }
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Label {
                        id: newMetnoCityLatitudeLabel
                        text: i18n("Latitude") + ":"
                        Layout.preferredWidth: metNoRowLayout.labelWidth
                        horizontalAlignment: Text.AlignRight
                    }
                    TextField {
                        id: newMetnoCityLatitudeField
                        Layout.preferredWidth: metNoRowLayout.textboxWidth
                        Layout.fillWidth: true
                        validator: DoubleValidator { bottom: -90; top: 90; decimals: 4 }
                        color: newMetnoCityAltitudeLabel.color
                        onTextEdited: {
                            updateUrl()
                        }
                        Keys.onReturnPressed: {
                            if (newMetnoCityLatitudeField.length > 0 && buttons.standardButton(Dialog.Ok).enabled) {
                                addMetnoCityIdDialog.accept()
                            }
                        }
                    }

                    Label {
                        id: newMetnoCityLongitudeLabel
                        horizontalAlignment: Text.AlignRight
                        Layout.preferredWidth: metNoRowLayout.labelWidth
                        text: i18n("Longitude") + ":"
                    }

                    TextField {
                        id: newMetnoCityLongitudeField
                        validator: DoubleValidator { bottom: -180; top: 180; decimals: 4 }
                        Layout.fillWidth: true
                        Layout.preferredWidth:  metNoRowLayout.textboxWidth
                        color: newMetnoCityAltitudeLabel.color
                        onTextEdited: {
                            updateUrl()
                        }
                        Keys.onReturnPressed: {
                            if (newMetnoCityLongitudeField.length > 0 && buttons.standardButton(Dialog.Ok).enabled) {
                                addMetnoCityIdDialog.accept()
                            }
                        }
                    }
                    Label {
                        id: newMetnoCityAltitudeLabel
                        horizontalAlignment: Text.AlignRight
                        Layout.preferredWidth: metNoRowLayout.labelWidth
                        text: i18n("Altitude") + ": "
                    }

                    TextField {
                        id: newMetnoCityAltitudeField
                        Layout.fillWidth: true
                        Layout.preferredWidth:  metNoRowLayout.textboxWidth
                        validator: IntValidator { bottom: -999; top: 5000 }
                        color: newMetnoCityAltitudeLabel.color
                        onTextEdited: {
                            updateUrl()
                        }
                        Keys.onReturnPressed: {
                            if (newMetnoCityAltitudeField.length > 0 && buttons.standardButton(Dialog.Ok).enabled) {
                                addMetnoCityIdDialog.accept()
                            }
                        }
                    }
                }
                RowLayout {
                    Layout.preferredWidth: metNoRowLayout.width
                    Label {
                        text: i18n("URL")+": "
                        Layout.alignment: Qt.AlignVCenter
                        horizontalAlignment: Text.AlignRight
                        Layout.preferredWidth: metNoRowLayout.labelWidth
                        visible: false
                    }
                    TextField {
                        id: newMetnoUrl
                        placeholderText: ("lat=####&lon=####&altitude=####")
                        Layout.columnSpan: 5
                        Layout.fillWidth: true
                        color: newMetnoCityAltitudeLabel.color
                        visible: false

                        function updateFields() {
                            function localiseFloat(data) {
                                return Number(data).toLocaleString(Qt.locale(),"f",4)
                            }

                            var data = newMetnoUrl.text.match(RegExp("([+-]?[0-9]{1,4}[.]?[0-9]{0,4})","g"))
                            if (data === undefined)
                                return
                                if (data.length === 3) {
                                    var newlat = localiseFloat(data[0])
                                    var newlon = localiseFloat(data[1])
                                    var newalt = Number(data[2])
                                    if ((! newMetnoCityLatitudeField.acceptableInput) || (newMetnoCityLatitudeField.text.length === 0) || (newMetnoCityLatitudeField.text !== newlat)) {
                                        newMetnoCityLatitudeField.text = newlat
                                    }
                                    if ((! newMetnoCityLongitudeField.acceptableInput) || (newMetnoCityLongitudeField.text.length === 0) || (newMetnoCityLongitudeField.text !== newlon)) {
                                        newMetnoCityLongitudeField.text = newlon
                                    }
                                    if ((! newMetnoCityAltitudeField.acceptableInput) || (newMetnoCityAltitudeField.text.length === 0)  || (newMetnoCityAltitudeField.text !== data[2])) {
                                        //                             if ((newalt >= newMetnoCityAltitudeField.validator.bottom) && (newalt <= newMetnoCityAltitudeField.validator.top)) {
                                        newMetnoCityAltitudeField.text = data[2]
                                        //                             }
                                    }
                                }
                                updatenewMetnoCityOKButton()
                        }

                        onTextEdited: {
                            updateFields()
                        }

                        onEditingFinished: {
                            updateFields()
                        }
                    }
                }
                RowLayout {
                    id: tzRow
                    Layout.fillWidth: true
                    Label {
                        id: newMetnoCityTimezoneLabel
                        text: i18n("Timezone") + ":"
                        // Layout.preferredWidth: metNoRowLayout.labelWidth
                        Layout.alignment: Qt.AlignRight
                    }
                    ComboBox {
                        id: tzComboBox
                        model: timezoneDataModel
                        currentIndex: -1
                        textRole: "displayName"
                        Layout.preferredWidth: (omRowLayout.labelWidth * 3.5)
                        onCurrentIndexChanged: {
                            if (tzComboBox.currentIndex > 0) {
                                addMetnoCityIdDialog.timezoneID = timezoneDataModel.get(tzComboBox.currentIndex).id
                            }
                            updateUrl()
                        }
                        Keys.onReturnPressed: {
                            if (tzComboBox.currentIndex > 0 && buttons.standardButton(Dialog.Ok).enabled) {
                                addMetnoCityIdDialog.accept()
                            }
                        }
                    }
                }
            }
            Label {
                id: geonamesInfo
                anchors.top: metNoColumnLayout.bottom
                anchors.topMargin: 10
                font.italic: true
                text: i18n("Find your city data by searching here") + ":"
            }

            Label {
                id: geonamesLink
                anchors.top: geonamesInfo.bottom
                font.italic: true
                text: 'https://www.geonames.org/'
            }

            MouseArea {
                cursorShape: Qt.PointingHandCursor
                anchors.fill: geonamesLink

                hoverEnabled: true

                onClicked: {
                    Qt.openUrlExternally(geonamesLink.text)
                }

                onEntered: {
                    geonamesLink.font.underline = true
                }

                onExited: {
                    geonamesLink.font.underline = false
                }
            }

            Label {
                id: geonamesInfo2
                anchors.top: geonamesLink.bottom
                font.italic: true
                text: i18n("and then paste the appropriate data into the corresponding fields")
            }
            Label {
                id: geonamesInfo3
                anchors.top: geonamesInfo2.bottom
                font.italic: true
                text: i18n("e.g. Latitude: 19.4284 Longitude: -99.1276 Altitude: 2240")
            }
            Label {
                id: geonamesInfo4
                anchors.top: geonamesInfo3.bottom
                font.italic: true
                text: i18n("for Mexico City, Mexico")
            }
            Label {
                id: geonamesInfo5
                anchors.top: geonamesInfo3.bottom
                anchors.left: geonamesInfo4.right
                font.italic: true
                text: i18n(" (Maximum of 4 decimal places)")
            }
            // Label {
            //     id: geonamesLink2
            //     anchors.top: geonamesInfo3.bottom
            //     anchors.left: geonamesInfo4.right
            //     font.italic: true
            //     text: i18n("Mexico City, Mexico")
            // }
            // MouseArea {
            //     cursorShape: Qt.PointingHandCursor
            //     anchors.fill: geonamesLink2
            //
            //     hoverEnabled: true
            //
            //     onClicked: {
            //         Qt.openUrlExternally('https://www.geonames.org/3530597/mexico-city.html')
            //     }
            //
            //     onEntered: {
            //         geonamesLink2.font.underline = true
            //     }
            //
            //     onExited: {
            //         geonamesLink2.font.underline = false
            //     }
            // }

        }
        onOpened: {
            updatenewMetnoCityOKButton()
            // buttons.standardButton(Dialog.Ok).enabled = false;
        }

        onAccepted: {
            var resultString = newMetnoUrl.text
            if (resultString.length === 0) {
                resultString="lat="+newMetnoCityLatitudeField.text+"&lon="+newMetnoCityLongitudeField.text+"&altitude="+newMetnoCityAltitudeField.text
            }
            if (addMetnoCityIdDialog.placeNumberID === -1) {
                placesModel.appendRow({
                    providerId: 'metno',
                    placeIdentifier: resultString,
                    placeAlias: newMetnoCityAlias.text,
                    timezoneID: addMetnoCityIdDialog.timezoneID,
                    isCurrentLocation: false
                })
            } else {
                var existingRow = placesModel.getRow(addMetnoCityIdDialog.placeNumberID)
                placesModel.setRow(addMetnoCityIdDialog.placeNumberID,{
                    providerId: 'metno',
                    placeIdentifier: resultString,
                    placeAlias: newMetnoCityAlias.text,
                    timezoneID: addMetnoCityIdDialog.timezoneID,
                    isCurrentLocation: (existingRow.isCurrentLocation !== undefined) ? existingRow.isCurrentLocation : false
                })
            }
            placesModelChanged()
            close()
        }

    }

    // addOmCityIdDialog
    Dialog {

        id: addOmCityIdDialog
        title: i18n("Add Open-Meteo Map Location")

        property int timezoneID: -1
        property int placeNumberID: -1

        implicitWidth: generalConfigPage.width
        implicitHeight: rhsColumn.height + 20
        background: Rectangle {
            color: Kirigami.Theme.backgroundColor
        }
        modal: true
        popupType: Dialog.Window
        header: Label { // Kirigami.Heading
            // text: i18n("Add Open-Meteo Map Location")
            // leftPadding: Kirigami.Units.gridUnit
            // topPadding: Kirigami.Units.gridUnit
        }
        footer: DialogButtonBox {
            id: buttonsOM
            standardButtons: Dialog.Ok | Dialog.Cancel
        }


        Item {
            anchors.fill: parent
            id: omRowLayout
            // implicitWidth: 550
            implicitHeight: omRow1.height * 4
            property int labelWidth: 80
            property int textboxWidth:( omRowLayout.width - (3* omRowLayout) ) / 3
            ColumnLayout{
                id: omColumnLayout
                spacing: 8
                RowLayout {
                    Layout.fillWidth: true
                    Label {
                        text: i18n("Search") + ":"
                        Layout.alignment: Qt.AlignVCenter
                    }
                    TextField {
                        id: omSearchField
                        Layout.fillWidth: true
                        placeholderText: i18n("Type city name to search...")
                        onTextEdited: {
                            omSearchTimer.restart()
                        }
                    }
                    Button {
                        text: i18n("Online")
                        onClicked: {
                            omSearchOnlineButton.enabled = false
                            Helper.searchNominatim(omSearchField.text, function(results) {
                                omSearchOnlineButton.enabled = true
                                omSearchResultsModel.clear()
                                for (var i = 0; i < results.length; i++) {
                                    omSearchResultsModel.append(results[i])
                                }
                                if (results.length === 0) {
                                    omSearchStatusLabel.text = i18n("No results found online")
                                    omSearchStatusLabel.visible = true
                                } else {
                                    omSearchStatusLabel.visible = false
                                }
                                if (omSearchResultsModel.count > 0) {
                                    omSearchResultsView.visible = true
                                }
                            })
                        }
                        id: omSearchOnlineButton
                    }
                }
                Timer {
                    id: omSearchTimer
                    interval: 300
                    onTriggered: {
                        var query = omSearchField.text.trim()
                        if (query.length < 2) {
                            omSearchResultsModel.clear()
                            omSearchResultsView.visible = false
                            omSearchStatusLabel.visible = false
                            return
                        }
                        Helper.preloadCSVForSearch(function() {
                            var results = Helper.searchLocalCSV(query)
                            omSearchResultsModel.clear()
                            if (results.length === 0) {
                                omSearchStatusLabel.text = i18n("No matches in local DB. Try 'Online' search.")
                                omSearchStatusLabel.visible = true
                                omSearchResultsView.visible = false
                            } else {
                                omSearchStatusLabel.visible = false
                                for (var i = 0; i < results.length; i++) {
                                    omSearchResultsModel.append(results[i])
                                }
                                omSearchResultsView.visible = true
                            }
                        })
                    }
                }
                Label {
                    id: omSearchStatusLabel
                    visible: false
                    font.italic: true
                    color: Kirigami.Theme.textColor
                }
                ScrollView {
                    id: omSearchResultsView
                    visible: false
                    Layout.fillWidth: true
                    Layout.preferredHeight: 120
                    clip: true
                    ListView {
                        id: omSearchResultsList
                        model: ListModel { id: omSearchResultsModel }
                        delegate: ItemDelegate {
                            width: omSearchResultsList.width
                            text: model.location + (model.area ? ", " + model.area : "") + (model.country ? ", " + model.country : "") + " (" + parseFloat(model.latitude).toFixed(3) + ", " + parseFloat(model.longitude).toFixed(3) + ")"
                            onClicked: {
                                newOmCityAlias.text = model.location + (model.country ? ", " + model.country : "")
                                newOmCityLatitudeField.text = Number(parseFloat(model.latitude)).toLocaleString(Qt.locale(), "f", 4)
                                newOmCityLongitudeField.text = Number(parseFloat(model.longitude)).toLocaleString(Qt.locale(), "f", 4)
                                newOmCityAltitudeField.text = model.altitude || 0
                                updateOmUrl()
                                if (model.timezoneId !== undefined && model.timezoneId >= 0) {
                                    addOmCityIdDialog.timezoneID = model.timezoneId
                                    for (var tzIdx = 0; tzIdx < timezoneDataModel.count; tzIdx++) {
                                        if (timezoneDataModel.get(tzIdx).id === Number(model.timezoneId)) {
                                            tzComboBoxOm.currentIndex = tzIdx
                                            break
                                        }
                                    }
                                }
                                omSearchResultsView.visible = false
                            }
                        }
                    }
                }

                RowLayout {
                    id: omRow1
                    Layout.preferredWidth: omRowLayout.width
                    Label {
                        text: i18n("City Name") + ":"
                        Layout.alignment: Qt.AlignVCenter
                    }
                    TextField {
                        id: newOmCityAlias
                        focus: true
                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredWidth: (omRowLayout.labelWidth * 3.5)
                        onTextEdited: {
                            updateOmUrl()
                        }
                        Keys.onReturnPressed: {
                            if (newOmCityAlias.length > 0 && buttonsOM.standardButton(Dialog.Ok).enabled) {
                                addOmCityIdDialog.accept()
                            }
                        }
                    }
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Label {
                        id: newOmCityLatitudeLabel
                        text: i18n("Latitude") + ":"
                        Layout.preferredWidth: omRowLayout.labelWidth
                        horizontalAlignment: Text.AlignRight
                    }
                    TextField {
                        id: newOmCityLatitudeField
                        Layout.preferredWidth: omRowLayout.textboxWidth
                        Layout.fillWidth: true
                        validator: DoubleValidator { bottom: -90; top: 90; decimals: 4 }
                        color: newOmCityAltitudeLabel.color
                        onTextEdited: {
                            updateOmUrl()
                        }
                        Keys.onReturnPressed: {
                            if (newOmCityLatitudeField.length > 0 && buttonsOM.standardButton(Dialog.Ok).enabled) {
                                addOmCityIdDialog.accept()
                            }
                        }
                    }

                    Label {
                        id: newOmCityLongitudeLabel
                        horizontalAlignment: Text.AlignRight
                        Layout.preferredWidth: omRowLayout.labelWidth
                        text: i18n("Longitude") + ":"
                    }

                    TextField {
                        id: newOmCityLongitudeField
                        validator: DoubleValidator { bottom: -180; top: 180; decimals: 4 }
                        Layout.fillWidth: true
                        Layout.preferredWidth:  omRowLayout.textboxWidth
                        color: newOmCityAltitudeLabel.color
                        onTextEdited: {
                            updateOmUrl()
                        }
                        Keys.onReturnPressed: {
                            if (newOmCityLongitudeField.length > 0 && buttonsOM.standardButton(Dialog.Ok).enabled) {
                                addOmCityIdDialog.accept()
                            }
                        }
                    }
                    Label {
                        id: newOmCityAltitudeLabel
                        horizontalAlignment: Text.AlignRight
                        Layout.preferredWidth: omRowLayout.labelWidth
                        text: i18n("Altitude") + ": "
                    }

                    TextField {
                        id: newOmCityAltitudeField
                        Layout.fillWidth: true
                        Layout.preferredWidth:  omRowLayout.textboxWidth
                        validator: IntValidator { bottom: -999; top: 5000 }
                        color: newOmCityAltitudeLabel.color
                        onTextEdited: {
                            updateOmUrl()
                        }
                        Keys.onReturnPressed: {
                            if (newOmCityAltitudeField.length > 0 && buttonsOM.standardButton(Dialog.Ok).enabled) {
                                addOmCityIdDialog.accept()
                            }
                        }
                    }
                }
                RowLayout {
                    Layout.preferredWidth: omRowLayout.width
                    Label {
                        text: i18n("URL")+": "
                        Layout.alignment: Qt.AlignVCenter
                        horizontalAlignment: Text.AlignRight
                        Layout.preferredWidth: omRowLayout.labelWidth
                        visible: false
                    }
                    TextField {
                        id: newOmUrl
                        placeholderText: ("lat=####&lon=####&altitude=####")
                        Layout.columnSpan: 5
                        Layout.fillWidth: true
                        color: newOmCityAltitudeLabel.color
                        visible: false

                        function updateFields() {
                            function localiseFloat(data) {
                                return Number(data).toLocaleString(Qt.locale(),"f",4)
                            }

                            var data = newOmUrl.text.match(RegExp("([+-]?[0-9]{1,4}[.]?[0-9]{0,4})","g"))
                            if (data === undefined)
                                return
                                if (data.length === 3) {
                                    var newlat = localiseFloat(data[0])
                                    var newlon = localiseFloat(data[1])
                                    var newalt = Number(data[2])
                                    if ((! newOmCityLatitudeField.acceptableInput) || (newOmCityLatitudeField.text.length === 0) || (newOmCityLatitudeField.text !== newlat)) {
                                        newOmCityLatitudeField.text = newlat
                                    }
                                    if ((! newOmCityLongitudeField.acceptableInput) || (newOmCityLongitudeField.text.length === 0) || (newOmCityLongitudeField.text !== newlon)) {
                                        newOmCityLongitudeField.text = newlon
                                    }
                                    if ((! newOmCityAltitudeField.acceptableInput) || (newOmCityAltitudeField.text.length === 0)  || (newOmCityAltitudeField.text !== data[2])) {
                                        //                             if ((newalt >= newOmCityAltitudeField.validator.bottom) && (newalt <= newOmCityAltitudeField.validator.top)) {
                                        newOmCityAltitudeField.text = data[2]
                                        //                             }
                                    }
                                }
                                updatenewOmCityOKButton()
                        }

                        onTextEdited: {
                            updateFields()
                        }

                        onEditingFinished: {
                            updateFields()
                        }
                    }
                }
                RowLayout {
                    id: tzRowOm
                    // Layout.fillWidth: true
                    Layout.preferredWidth: omRowLayout.width
                    Label {
                        id: newOmCityTimezoneLabel
                        text: i18n("Timezone") + ":"
                        // Layout.preferredWidth: omRowLayout.labelWidth
                        // horizontalAlignment: Text.AlignRight
                        // Layout.rightMargin: 2
                        Layout.alignment: Qt.AlignRight
                    }
                    ComboBox {
                        id: tzComboBoxOm
                        model: timezoneDataModel
                        currentIndex: -1
                        textRole: "displayName"
                        Layout.preferredWidth: (omRowLayout.labelWidth * 3.5)
                        // Layout.alignment: Qt.AlignVCenter
                        onCurrentIndexChanged: {
                            if (tzComboBoxOm.currentIndex > 0) {
                                addOmCityIdDialog.timezoneID = timezoneDataModel.get(tzComboBoxOm.currentIndex).id
                            }
                            updateOmUrl()
                        }
                        Keys.onReturnPressed: {
                            if (tzComboBoxOm.currentIndex > 0 && buttonsOM.standardButton(Dialog.Ok).enabled) {
                                addOmCityIdDialog.accept()
                            }
                        }
                    }
                    Item {
                        // spacer item
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        // Rectangle { anchors.fill: parent; color: "#ffaaaa" } // to visualize the spacer
                    }
                }
                // RowLayout {
                //     id: metNoRow1
                //     Layout.preferredWidth: metNoRowLayout.width
                //     Label {
                //         text: i18n("City Name") + ":"
                //         Layout.alignment: Qt.AlignVCenter
                //     }
                //     TextField {
                //         id: newMetnoCityAlias
                //         Layout.alignment: Qt.AlignVCenter
                //         // placeholderText: i18n("City Name")
                //         onTextEdited: {
                //             updateUrl()
                //         }
                //     }
            }
            Label {
                id: geonamesInfoOm
                anchors.top: omColumnLayout.bottom
                anchors.topMargin: 10
                font.italic: true
                text: i18n("Find your city data by searching here") + ":"
            }

            Label {
                id: geonamesLinkOm
                anchors.top: geonamesInfoOm.bottom
                font.italic: true
                text: 'https://www.geonames.org/'
            }

            MouseArea {
                cursorShape: Qt.PointingHandCursor
                anchors.fill: geonamesLinkOm

                hoverEnabled: true

                onClicked: {
                    Qt.openUrlExternally(geonamesLinkOm.text)
                }

                onEntered: {
                    geonamesLinkOm.font.underline = true
                }

                onExited: {
                    geonamesLinkOm.font.underline = false
                }
            }

            Label {
                id: geonamesInfo2Om
                anchors.top: geonamesLinkOm.bottom
                font.italic: true
                text: i18n("and then paste the appropriate data into the corresponding fields")
            }
            Label {
                id: geonamesInfo3Om
                anchors.top: geonamesInfo2Om.bottom
                font.italic: true
                text: i18n("e.g. Latitude: 19.4284 Longitude: -99.1276 Altitude: 2240")
            }
            Label {
                id: geonamesInfo4Om
                anchors.top: geonamesInfo3Om.bottom
                font.italic: true
                text: i18n("for Mexico City, Mexico")
            }
            Label {
                id: geonamesInfo5Om
                anchors.top: geonamesInfo3Om.bottom
                anchors.left: geonamesInfo4Om.right
                font.italic: true
                text: i18n(" (Maximum of 4 decimal places)")
            }
            // Label {
            //     id: geonamesLinkOm2
            //     anchors.top: geonamesInfo3Om.bottom
            //     anchors.left: geonamesInfo4Om.right
            //     font.italic: true
            //     text: i18n("Mexico City, Mexico")
            // }
            // MouseArea {
            //     cursorShape: Qt.PointingHandCursor
            //     anchors.fill: geonamesLinkOm2
            //
            //     hoverEnabled: true
            //
            //     onClicked: {
            //         Qt.openUrlExternally('https://www.geonames.org/3530597/mexico-city.html')
            //     }
            //
            //     onEntered: {
            //         geonamesLinkOm2.font.underline = true
            //     }
            //
            //     onExited: {
            //         geonamesLinkOm2.font.underline = false
            //     }
            // }

        }
        onOpened: {
            updatenewOmCityOKButton()
            // buttons.standardButton(Dialog.Ok).enabled = false;
        }

        onAccepted: {
            var resultString = newOmUrl.text
            if (resultString.length === 0) {
                resultString="latitude="+newOmCityLatitudeField.text+"&longitude="+newOmCityLongitudeField.text+"&altitude="+newOmCityAltitudeField.text
            }
            if (addOmCityIdDialog.placeNumberID === -1) {
                placesModel.appendRow({
                    providerId: 'om',
                    placeIdentifier: resultString,
                    placeAlias: newOmCityAlias.text,
                    timezoneID: addOmCityIdDialog.timezoneID,
                    isCurrentLocation: false
                })
            } else {
                var existingRow = placesModel.getRow(addOmCityIdDialog.placeNumberID)
                placesModel.setRow(addOmCityIdDialog.placeNumberID,{
                    providerId: 'om',
                    placeIdentifier: resultString,
                    placeAlias: newOmCityAlias.text,
                    timezoneID: addOmCityIdDialog.timezoneID,
                    isCurrentLocation: (existingRow.isCurrentLocation !== undefined) ? existingRow.isCurrentLocation : false
                })
            }
            placesModelChanged()
            close()
        }

    }

}
