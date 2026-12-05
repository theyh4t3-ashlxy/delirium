import QtQuick
import ".."

Rectangle {
    id: track

    property bool checked: false
    signal toggled()

    width: 36
    height: 20
    radius: height / 2
    color: checked ? Theme.primary : (tsMouse.containsMouse ? Theme.widgetHover : Theme.widgetBg)
    border.color: checked ? Theme.primary : Theme.widgetBorder
    border.width: 1

    Behavior on color { ColorAnimation { duration: Theme.animNormal; easing.type: Theme.animColorEasing } }
    Behavior on border.color { ColorAnimation { duration: Theme.animFast; easing.type: Theme.animColorEasing } }

    Rectangle {
        id: knob
        // subtle tactile stretch on press + grow on check
        readonly property int baseSize: track.checked ? 15 : 13
        width: tsMouse.pressed ? (baseSize + 4) : (tsMouse.containsMouse ? (baseSize + 1) : baseSize)
        height: baseSize
        radius: height / 2
        color: track.checked ? Theme.on_primary : Theme.on_surface_variant
        anchors.verticalCenter: parent.verticalCenter
        x: track.checked ? Math.max(3, track.width - knob.width - 3) : 3

        Behavior on x {
            NumberAnimation {
                duration: Theme.animNormal
                easing.type: Theme.animEasing
            }
        }
        Behavior on width { NumberAnimation { duration: Theme.animFast; easing.type: Theme.animEasing } }
        Behavior on height { NumberAnimation { duration: Theme.animNormal; easing.type: Theme.animEasing } }
        Behavior on color { ColorAnimation { duration: Theme.animNormal; easing.type: Theme.animColorEasing } }
    }

    MouseArea {
        id: tsMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            track.toggled()
        }
    }
}
