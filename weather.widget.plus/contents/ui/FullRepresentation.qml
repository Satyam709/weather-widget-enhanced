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
import QtQuick
import org.kde.plasma.components 3.0 as PlasmaComponents
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support
import QtQuick.Layouts
// import QtQuick.Controls
// import org.kde.ksvg as KSvg

Item {
    id: fullRepresentation

    property int imageWidth: widgetWidth // 800 950
    property int imageHeight: widgetHeight // + defaultFontPixelSize // 320

    property double defaultFontPixelSize: Kirigami.Theme.defaultFont.pixelSize
    property double footerHeight: defaultFontPixelSize

    property int nextDayItemSpacing: defaultFontPixelSize * 0.5
    property int nextDaysHeight: defaultFontPixelSize * 9
    property int nextDaysVerticalMargin: defaultFontPixelSize
    property int hourLegendMargin: defaultFontPixelSize * 2 + 4 //+ 2
    property double nextDayItemWidth: (meteogram2.width / nextDaysCount) - nextDayItemSpacing - hourLegend.width / nextDaysCount
    property int headingHeight: Math.max(defaultFontPixelSize * 2, locationHeader.implicitHeight + Kirigami.Units.smallSpacing)
    property double hourLegendBottomMargin: defaultFontPixelSize * 0.2
    property string fullRepresentationAlias: main.fullRepresentationAlias
    property bool weeklyForecastVisible: plasmoid.configuration.weeklyForecastVisible

    width: main.widgetWidth
    height: weeklyForecastVisible ? main.widgetHeight + headingHeight + footerHeight + nextDaysHeight + 14 + 56 : main.widgetHeight + headingHeight + footerHeight + 56

    // implicitWidth: imageWidth
    // implicitHeight: headingHeight + imageHeight + footerHeight + nextDaysHeight + 14

    // Layout.minimumWidth: imageWidth
    // Layout.minimumHeight: headingHeight + imageHeight + footerHeight + nextDaysHeight + 14 + 56

    Layout.minimumWidth: main.widgetWidth
    Layout.minimumHeight: weeklyForecastVisible ? main.widgetHeight + headingHeight + footerHeight + nextDaysHeight + 14 + 56 : main.widgetHeight + headingHeight + footerHeight + 56

    // Layout.preferredWidth: imageWidth
    // Layout.preferredHeight: headingHeight + imageHeight + footerHeight + nextDaysHeight + 14 + 56 //36 69

    LocationHeader {
        id: locationHeader
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        onPickLocationRequested: locationPicker.open()
        Component.onCompleted: {
            nextDaysCount = nextDaysModel.count
        }
    }

    Meteogram {
        id: meteogram2
        visible: !statusPlaceholder.visible
        anchors.top: parent.top
        anchors.topMargin: headingHeight
        anchors.left: parent.left
        anchors.leftMargin: -4 //-2
        anchors.right: parent.right
        anchors.bottom: weeklyForecastVisible ? nextDaysView.top : creditText.top //parent.bottom
        anchors.bottomMargin: weeklyForecastVisible ? 69 : 64
        // width: imageWidth
        // height: imageHeight

        // implicitWidth: 800 //915
        // implicitHeight: 300
    }

    StatusPlaceholder {
        id: statusPlaceholder
        anchors.top: parent.top
        anchors.topMargin: headingHeight
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: creditText.top
        onPickLocationRequested: locationPicker.open()
    }

    ListView {
        id: nextDaysView
        visible: weeklyForecastVisible && !statusPlaceholder.visible
        // anchors.top: meteogram2.bottom
        // anchors.topMargin: 42
        anchors.bottom: fullRepresentation.bottom
        anchors.bottomMargin: nextDaysHeight + footerHeight + nextDaysVerticalMargin
        anchors.left: hourLegend.right
        anchors.leftMargin: Kirigami.Units.smallSpacing //hourLegendMargin * 4 //hourLegend.width// - 2
        anchors.right: meteogram2.right //fullRepresentation.right
        // anchors.rightMargin: -hourLegend.width// * 1.5

        model: nextDaysModel
        orientation: Qt.Horizontal
        spacing: nextDayItemSpacing
        Layout.fillWidth: true
        interactive: false
        displayMarginEnd: 1

        delegate: NextDayItem {
            width: nextDaysView.width / 7.5
            //8 //nextDaysCount //nextDayItemWidth //nextDaysView.width / 7
            height: nextDaysHeight
            visible: index < 7
        }
    }

    Column {
        id: hourLegend
        visible: weeklyForecastVisible && !statusPlaceholder.visible
        anchors.top: nextDaysView.top
        anchors.topMargin: 18
        anchors.bottom: parent.bottom
        anchors.bottomMargin: footerHeight + nextDaysVerticalMargin - 4
        // anchors.leftMargin: 12
        spacing: 1

        width: hourLegendMargin * 1.5 //1.3
        height: nextDaysHeight - defaultFontPixelSize

        PlasmaComponents.Label {
            text: twelveHourClockEnabled ? '3AM' : '3:00'
            width: parent.width
            height: parent.height / 4
            font.pixelSize: defaultFontPixelSize * 0.75
            font.pointSize: -1
            horizontalAlignment: Text.AlignRight
            opacity: 0.6
        }
        PlasmaComponents.Label {
            text: twelveHourClockEnabled ? '9AM' : '9:00'
            width: parent.width
            height: parent.height / 4
            font.pixelSize: defaultFontPixelSize * 0.75
            font.pointSize: -1
            horizontalAlignment: Text.AlignRight
            opacity: 0.6
        }
        PlasmaComponents.Label {
            text: twelveHourClockEnabled ? '3PM' : '15:00'
            width: parent.width
            height: parent.height / 4
            font.pixelSize: defaultFontPixelSize * 0.75
            font.pointSize: -1
            horizontalAlignment: Text.AlignRight
            opacity: 0.6
        }
        PlasmaComponents.Label {
            text: twelveHourClockEnabled ? '9PM' : '21:00'
            width: parent.width
            height: parent.height / 4
            font.pixelSize: defaultFontPixelSize * 0.75
            font.pointSize: -1
            horizontalAlignment: Text.AlignRight
            opacity: 0.6
        }
    }


    /*
     *
     * FOOTER
     *
     */

    MouseArea {
        anchors.left: parent.left
        anchors.bottom: parent.bottom

        width: Math.min(lastReloadedTextComponent.implicitWidth, fullRepresentation.width - creditText.implicitWidth - Kirigami.Units.largeSpacing)
        height: lastReloadedTextComponent.contentHeight

        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        PlasmaComponents.Label {
            id: lastReloadedTextComponent
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            width: parent.width
            elide: Text.ElideRight
            verticalAlignment: Text.AlignBottom

            // After a failed update keep the old forecast but say so.
            text: (main.loadingError && main.meteogramModelCount > 0)
                  ? "\u26a0 " + i18n("Update failed (%1) · %2", main.loadingErrorText, lastReloadedText)
                  : lastReloadedText
            color: (main.loadingError && main.meteogramModelCount > 0) ? Kirigami.Theme.neutralTextColor : Kirigami.Theme.textColor
        }

        PlasmaComponents.Label {
            id: reloadTextComponent
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            verticalAlignment: Text.AlignBottom

            text: '\u21bb '+ i18n("Reload")
            visible: false
        }

        onEntered: {
            lastReloadedTextComponent.visible = false
            reloadTextComponent.visible = true
        }

        onExited: {
            lastReloadedTextComponent.visible = true
            reloadTextComponent.visible = false
        }

        onClicked: {
            main.retryNow()
        }
    }

    PlasmaComponents.Label {
        id: creditText

        anchors.right: parent.right
        anchors.bottom: parent.bottom
        verticalAlignment: Text.AlignBottom

        text: currentPlace.creditLabel
    }

    MouseArea {
        cursorShape: Qt.PointingHandCursor
        anchors.fill: creditText

        hoverEnabled: true

        onClicked: {
            dbgprint('opening: ', currentPlace.creditLink)
            Qt.openUrlExternally(currentPlace.creditLink)
        }

        onEntered: {
            creditText.font.underline = true
        }

        onExited: {
            creditText.font.underline = false
        }
    }

    LocationPicker {
        id: locationPicker
        anchors.fill: parent
        z: 100
    }
}
