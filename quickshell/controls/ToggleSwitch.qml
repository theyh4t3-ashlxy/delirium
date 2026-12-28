import QtQuick
import ".."

Rectangle {
    id: track

    property bool checked: false
    property bool hoveredHint: false
    property bool pressedHint: false
    signal toggled()

    readonly property bool isSharp: Theme.widgetRadius <= 0
    readonly property bool isHovered: tsMouse.containsMouse || track.hoveredHint
    readonly property bool isPressed: tsMouse.pressed || track.pressedHint
    readonly property color trackBase: track.checked
        ? Theme.primary
        : ((Theme.isGlass || Theme.isOled) ? Theme.widgetBg : Theme.tonalSurface(3))
    readonly property color thumbColor: track.checked ? Theme.on_primary : Theme.on_surface_variant

    implicitWidth: 42
    implicitHeight: 24
    width: 42
    height: 24
    radius: isSharp ? 0 : Math.round(height / 2)
    color: {
        if (track.isPressed) return Theme.statePress(trackBase, track.checked ? Theme.on_primary : Theme.on_surface);
        if (track.isHovered) return Theme.stateHover(trackBase, track.checked ? Theme.on_primary : Theme.on_surface);
        return trackBase;
    }
    border.color: {
        if (track.checked) return Theme.isOutlined ? Theme.primary : "transparent";
        if (Theme.isOutlined || track.isHovered) return Theme.alpha(Theme.outline, track.isHovered ? 0.85 : 0.65);
        return Theme.isMonochrome ? Theme.widgetBorder : "transparent";
    }
    border.width: (border.color === "transparent" || border.color.a === 0) ? 0 : 1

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

    // subtle state halo centered on the thumb
    Rectangle {
        id: halo
        anchors.centerIn: knob
        readonly property real targetSize: track.isPressed ? 34 : (track.isHovered ? 28 : 0)
        width: targetSize
        height: targetSize
        radius: track.isSharp ? 0 : Math.round(height / 2)
        color: Theme.alpha(track.checked ? Theme.primary : Theme.on_surface, 0.14)
        opacity: (track.isPressed || track.isHovered) ? 1.0 : 0.0
        visible: opacity > 0.01

        Behavior on width {
            NumberAnimation {
                duration: Theme.spatialFastDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.motionSpatialFast
            }
        }
        Behavior on height {
            NumberAnimation {
                duration: Theme.spatialFastDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.motionSpatialFast
            }
        }
        Behavior on opacity {
            NumberAnimation {
                duration: Theme.effectsFastDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.motionEffectsFast
            }
        }
    }

    Rectangle {
        id: knob
        readonly property int baseH: track.checked ? 18 : 14
        readonly property int padX: track.checked ? 3 : 5
        width: track.isPressed ? (baseH + 5) : (track.isHovered ? (baseH + 2) : baseH)
        height: track.isPressed ? Math.max(12, baseH - 1) : baseH
        radius: track.isSharp ? 0 : Math.round(Math.min(width, height) / 2)
        color: track.thumbColor
        anchors.verticalCenter: parent.verticalCenter
        x: track.checked
            ? Math.max(3, track.width - knob.width - 3)
            : Math.max(3, padX - (track.isPressed ? 2 : (track.isHovered ? 1 : 0)))

        Behavior on x {
            NumberAnimation {
                duration: Theme.spatialFastDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.motionSpatialFast
            }
        }
        Behavior on width {
            NumberAnimation {
                duration: Theme.spatialFastDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.motionSpatialFast
            }
        }
        Behavior on height {
            NumberAnimation {
                duration: Theme.spatialFastDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.motionSpatialFast
            }
        }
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
            visible: track.checked && !Theme.isTextIconSet
            text: Theme.iconCheck
            font.family: Theme.fontIcon
            font.variableAxes: Theme.iconAxes
            font.pixelSize: 11
            color: Theme.primary
            opacity: track.checked ? 1.0 : 0.0

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.effectsFastDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.motionEffectsFast
                }
            }
        }
    }

    MouseArea {
        id: tsMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: track.toggled()
    }
}
