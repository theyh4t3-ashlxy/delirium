// BarPill.qml — shared bar module container with uniform hover/active/alert/pressed states
import QtQuick
import ".."

Rectangle {
    id: pillRoot

    property var barScreen: null
    property var barMonitor: null

    property bool active: false
    property bool alert: false
    property bool hovered: false
    property bool pressed: false
    property bool pressScale: true

    property int pillSize: Math.max(20, (Theme?.barHeight ?? 48) - 8)
    property color normalBg: Theme?.barPillBg ?? "transparent"
    property color hoverBg: Theme?.barPillHover ?? Theme?.widgetHover
    property color pressedBg: Theme?.widgetActive ?? Theme?.primary_overlay
    property color activeBg: Theme?.primary_overlay ?? Theme?.widgetActive
    property color alertBg: Theme?.error_overlay ?? activeBg

    property color normalBorder: Theme?.barPillBorder ?? "transparent"
    property color hoverBorder: normalBorder
    property color activeBorder: Theme?.primary ?? "transparent"
    property color alertBorder: Theme?.error ?? activeBorder

    readonly property bool _isSharp: (Theme?.widgetRadius ?? 0) <= 0
    readonly property real _maxR: Math.round(Math.min(implicitWidth, implicitHeight) / 2)

    implicitHeight: pillSize
    implicitWidth: pillSize
    radius: pillRoot._isSharp ? 0 : Math.min(Theme?.barWidgetRadius ?? pillRoot._maxR, pillRoot._maxR)

    color: {
        if (alert) return pressed ? Theme.statePress(alertBg, Theme?.error ?? Theme?.on_surface) : (hovered ? Theme.stateHover(alertBg, Theme?.error ?? Theme?.on_surface) : alertBg);
        if (active) return pressed ? Theme.statePress(activeBg, Theme?.primary ?? Theme?.on_surface) : (hovered ? Theme.stateHover(activeBg, Theme?.primary ?? Theme?.on_surface) : activeBg);
        if (pressed) return (normalBg.a > 0) ? Theme.statePress(normalBg, Theme?.on_surface) : pressedBg;
        if (hovered) return (normalBg.a > 0) ? Theme.stateHover(normalBg, Theme?.on_surface) : hoverBg;
        return normalBg;
    }

    border.color: {
        if (alert) return alertBorder;
        if (active) return activeBorder;
        if (hovered) return hoverBorder;
        return Theme?.isOutlined ? normalBorder : "transparent";
    }
    border.width: (border.color === "transparent" || border.color.a === 0) ? 0 : 1

    scale: (pressScale && pressed) ? 0.95 : 1.0

    Behavior on color {
        ColorAnimation {
            duration: Theme?.effectsFastDuration ?? 150
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme?.motionEffectsFast ?? [0.31, 0.94, 0.34, 1.0, 1.0, 1.0]
        }
    }
    Behavior on border.color {
        ColorAnimation {
            duration: Theme?.effectsFastDuration ?? 150
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme?.motionEffectsFast ?? [0.31, 0.94, 0.34, 1.0, 1.0, 1.0]
        }
    }
    Behavior on scale {
        NumberAnimation {
            duration: Theme?.spatialFastDuration ?? 350
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme?.motionSpatialFast ?? [0.42, 1.67, 0.21, 0.90, 1.0, 1.0]
        }
    }

    function anchorToPopup(popup) {
        if (!popup) return;
        let pt = pillRoot.mapToItem(null, 0, 0);
        if (!pt) return;
        popup.targetRelativeX = pt.x + (pillRoot.width / 2);
        popup.targetRelativeY = pt.y + (pillRoot.height / 2);
    }
}
