import QtQuick
import ".."

Rectangle {
    id: root

    property string icon: ""
    property int iconSize: Theme.fontSizeMd
    property color iconColor: Theme.on_surface
    property string tooltip: ""
    property bool highlighted: false

    signal clicked()

    implicitWidth: Math.max(implicitHeight, iconSize + Theme.widgetPaddingH * 2)
    implicitHeight: Math.max(20, Theme.barHeight - 8)

    radius: Theme.widgetRadius
    color: mouseArea.pressed
        ? Theme.widgetActive
        : mouseArea.containsMouse
            ? Theme.widgetHover
            : highlighted
                ? Theme.primary_overlay
                : "transparent"

    Behavior on color { ColorAnimation { duration: Theme.animFast } }

    Text {
        text: root.icon
        font.family: Theme.fontIcon
        font.pixelSize: root.iconSize
        font.variableAxes: Theme.iconAxes
        color: root.iconColor
        anchors.centerIn: parent
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }

    CustomTooltip {
        anchorItem: root
        active: mouseArea.containsMouse && root.tooltip !== ""
        text: root.tooltip
    }
}
