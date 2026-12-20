// WallpaperChip.qml — reusable filter/action pill chip for WallpaperBrowser
import QtQuick
import QtQuick.Layouts
import ".."

Rectangle {
    id: chipRoot
    property bool selected: false
    property string label: ""
    property string icon: ""
    property string swatchColor: ""
    property real chipHeight: 26
    property real chipRadius: Theme.radiusPill
    property int fontSize: Theme.fontSizeXs
    property bool fillWidth: false
    readonly property bool hasSwatch: swatchColor !== ""
    readonly property color chipAccent: hasSwatch ? swatchColor : Theme.primary
    property color activeBg: hasSwatch ? Theme.alpha(swatchColor, 0.22) : Theme.primary_overlay
    property color inactiveBg: Theme.widgetBg
    property color activeFg: hasSwatch ? swatchColor : Theme.primary
    property color inactiveFg: Theme.on_surface_variant
    signal clicked()

    Layout.fillWidth: fillWidth
    Layout.preferredHeight: chipHeight
    Layout.preferredWidth: fillWidth ? -1 : (chipRow.implicitWidth + 20)
    radius: chipRadius
    color: selected ? activeBg : (chipMouse.containsMouse ? Theme.widgetHover : inactiveBg)
    border.color: selected ? chipAccent : (chipMouse.containsMouse ? Theme.alpha(chipAccent, 0.45) : (hasSwatch ? Theme.alpha(chipAccent, 0.35) : Theme.widgetBorder))
    border.width: 1

    Behavior on color { ColorAnimation { duration: Theme.animFast; easing.type: Theme.animColorEasing } }
    Behavior on border.color { ColorAnimation { duration: Theme.animFast; easing.type: Theme.animColorEasing } }

    RowLayout {
        id: chipRow
        anchors.centerIn: parent
        spacing: 5

        Rectangle {
            visible: chipRoot.hasSwatch
            Layout.preferredWidth: 7
            Layout.preferredHeight: 7
            radius: 4
            color: chipRoot.chipAccent
        }

        Text {
            visible: chipRoot.icon !== "" && (!Theme.isTextIconSet || chipRoot.label === "")
            text: chipRoot.icon
            font.family: Theme.fontIcon
            font.variableAxes: Theme.iconAxes
            font.pixelSize: chipRoot.fontSize
            color: chipRoot.selected ? chipRoot.activeFg : (chipRoot.hasSwatch ? chipRoot.chipAccent : chipRoot.inactiveFg)
        }

        Text {
            visible: chipRoot.label !== ""
            text: chipRoot.label
            font.family: Theme.fontFamily
            font.variableAxes: Theme.sansAxes
            font.pixelSize: chipRoot.fontSize
            font.weight: chipRoot.selected ? Theme.fontWeightBold : Theme.fontWeightRegular
            color: chipRoot.selected ? chipRoot.activeFg : chipRoot.inactiveFg
        }
    }

    MouseArea {
        id: chipMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: chipRoot.clicked()
    }
}
