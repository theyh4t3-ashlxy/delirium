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

    readonly property bool isSharp: Theme.widgetRadius <= 0
    readonly property real maxR: Math.round(Math.min(implicitWidth, implicitHeight) / 2)
    readonly property color baseBg: root.highlighted ? Theme.primary_overlay : "transparent"

    implicitWidth: Math.max(implicitHeight, iconSize + Theme.widgetPaddingH * 2)
    implicitHeight: Math.max(20, Theme.barHeight - 8)

    radius: root.isSharp
        ? 0
        : (root.highlighted || mouseArea.pressed ? root.maxR : Math.min(root.maxR, Theme.barWidgetRadius))
    color: {
        const fg = root.highlighted ? Theme.primary : root.iconColor;
        if (mouseArea.pressed) return baseBg.a > 0 ? Theme.statePress(baseBg, fg) : Theme.alpha(fg, 0.12);
        if (mouseArea.containsMouse) return baseBg.a > 0 ? Theme.stateHover(baseBg, fg) : Theme.alpha(fg, 0.08);
        return baseBg;
    }
    border.color: {
        if (root.highlighted) return Theme.alpha(Theme.primary, Theme.isOutlined ? 0.72 : 0.42);
        if (Theme.isOutlined && mouseArea.containsMouse) return Theme.alpha(Theme.primary, 0.45);
        return Theme.isOutlined ? Theme.widgetBorder : "transparent";
    }
    border.width: (border.color === "transparent" || border.color.a === 0) ? 0 : 1
    scale: mouseArea.pressed ? 0.92 : 1.0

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
    Behavior on border.color {
        ColorAnimation {
            duration: Theme.effectsFastDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.motionEffectsFast
        }
    }
    Behavior on scale {
        NumberAnimation {
            duration: Theme.spatialFastDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.motionSpatialFast
        }
    }

    Text {
        text: root.icon
        font.family: Theme.fontIcon
        font.pixelSize: root.iconSize
        font.variableAxes: Theme.iconAxes
        color: root.highlighted ? Theme.primary : root.iconColor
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
