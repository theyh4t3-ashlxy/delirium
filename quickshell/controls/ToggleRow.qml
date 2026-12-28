import QtQuick
import ".."

Rectangle {
    id: trRoot
    property string icon: ""
    property string title: ""
    property string subtitle: ""
    property bool checked: false
    signal toggled()

    readonly property bool isSharp: Theme.widgetRadius <= 0
    readonly property int rowRadius: isSharp ? 0 : Theme.radiusMd

    width: parent ? parent.width : 0
    implicitHeight: subtitle !== "" ? 48 : 38
    height: implicitHeight
    radius: rowRadius
    color: {
        if (trMouse.pressed) return Theme.alpha(Theme.on_surface, 0.12);
        if (trMouse.containsMouse) return Theme.alpha(Theme.on_surface, 0.08);
        return "transparent";
    }
    border.width: (Theme.isOutlined && trMouse.containsMouse) ? 1 : 0
    border.color: Theme.alpha(Theme.primary, 0.45)

    Behavior on color {
        ColorAnimation {
            duration: Theme.effectsFastDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.motionEffectsFast
        }
    }
    Behavior on border.color {
        ColorAnimation {
            duration: Theme.effectsFastDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.motionEffectsFast
        }
    }

    Rectangle {
        id: trIcon
        visible: trRoot.icon !== ""
        anchors.left: parent.left
        anchors.leftMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        width: 28
        height: 28
        radius: trRoot.isSharp ? 0 : (trRoot.checked ? Math.round(height / 2) : Theme.innerRadius(trRoot.rowRadius, 2))
        color: trRoot.checked
            ? Theme.primary_overlay
            : ((Theme.isGlass || Theme.isOled) ? Theme.widgetBg : Theme.tonalSurface(2))
        border.color: trRoot.checked
            ? (Theme.isOutlined ? Theme.alpha(Theme.primary, 0.65) : "transparent")
            : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
        border.width: Theme.isOutlined ? 1 : 0

        Behavior on radius {
            NumberAnimation {
                duration: Theme.spatialFastDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.motionSpatialFast
            }
        }
        Behavior on color {
            ColorAnimation {
                duration: Theme.effectsFastDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.motionEffectsFast
            }
        }

        Text {
            anchors.centerIn: parent
            text: trRoot.icon
            font.family: Theme.fontIcon
            font.variableAxes: Theme.iconAxes
            font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
            color: trRoot.checked ? Theme.primary : Theme.textSecondary
        }
    }

    ToggleSwitch {
        id: trSwitch
        anchors.right: parent.right
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        enabled: false
        hoveredHint: trMouse.containsMouse
        pressedHint: trMouse.pressed
        checked: trRoot.checked

        Binding {
            target: trSwitch
            property: "checked"
            value: trRoot.checked
        }
    }

    Column {
        anchors.left: trIcon.visible ? trIcon.right : parent.left
        anchors.leftMargin: trIcon.visible ? 10 : 6
        anchors.right: trSwitch.left
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1

        Text {
            width: parent.width
            text: trRoot.title
            font.family: Theme.fontFamily
            font.variableAxes: Theme.sansAxes
            font.pixelSize: Theme.fontSizeSm
            font.weight: trRoot.checked ? Theme.fontWeightDemiBold : Theme.fontWeightMedium
            color: Theme.textPrimary
            elide: Text.ElideRight
        }

        Text {
            visible: trRoot.subtitle !== ""
            width: parent.width
            text: trRoot.subtitle
            font.family: Theme.fontFamily
            font.variableAxes: Theme.sansAxes
            font.weight: Theme.fontWeightRegular
            font.pixelSize: Theme.fontSizeXs
            color: Theme.textSecondary
            elide: Text.ElideRight
        }
    }

    MouseArea {
        id: trMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: trRoot.toggled()
    }
}
