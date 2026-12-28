import QtQuick
import QtQuick.Layouts
import ".."

RowLayout {
    id: root

    property string icon: ""
    property string label: ""
    property string trailingIcon: Theme.iconChevronDown
    property bool checked: false
    property bool isAccent: true
    property bool filled: false
    property bool disabledState: false
    property int buttonHeight: 28
    property real maxRadius: Theme.connectedOuterRadius
    property real innerRadius: Theme.connectedInnerRadius
    property real gap: Theme.connectedGap

    signal clicked()
    signal trailingClicked()

    readonly property real outerR: Math.min(root.maxRadius, Math.round(root.buttonHeight / 2))
    readonly property real seamR: root.checked ? outerR : Math.min(outerR, root.innerRadius)

    readonly property color leadBaseBg: {
        if (root.filled) return Theme.primary;
        if (root.isAccent) return Theme.primary_overlay;
        return Theme.widgetBg;
    }
    readonly property color trailBaseBg: {
        if (root.checked) return Theme.primary;
        if (root.filled) return Theme.primary;
        if (root.isAccent) return Theme.primary_overlay;
        return Theme.widgetBg;
    }
    readonly property color leadFg: {
        if (root.disabledState) return Theme.on_surface_disabled;
        if (leadMouse.pressed || root.filled) return Theme.on_primary;
        return (root.isAccent || leadMouse.containsMouse) ? Theme.primary : Theme.on_surface;
    }
    readonly property color trailFg: {
        if (root.disabledState) return Theme.on_surface_disabled;
        if (trailMouse.pressed || root.checked || root.filled) return Theme.on_primary;
        return (root.isAccent || trailMouse.containsMouse) ? Theme.primary : Theme.on_surface;
    }

    opacity: root.disabledState ? 0.45 : 1.0
    spacing: root.gap

    Rectangle {
        id: leadBtn
        Layout.preferredHeight: root.buttonHeight
        implicitHeight: root.buttonHeight
        implicitWidth: leadRow.implicitWidth + (root.label !== "" ? 14 : 10)
        topLeftRadius: root.outerR
        bottomLeftRadius: root.outerR
        topRightRadius: root.seamR
        bottomRightRadius: root.seamR
        color: {
            if (root.disabledState) return root.leadBaseBg;
            if (leadMouse.pressed) return root.filled ? Theme.statePress(root.leadBaseBg, root.leadFg) : Theme.primary;
            if (leadMouse.containsMouse) return Theme.stateHover(root.leadBaseBg, root.leadFg);
            return root.leadBaseBg;
        }
        border.width: (root.filled || root.isAccent || leadMouse.containsMouse || Theme.isOutlined) ? 1 : 0
        border.color: {
            if (root.filled) return Theme.primary;
            if (root.isAccent) return leadMouse.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.45);
            return leadMouse.containsMouse ? Theme.outline_variant : (Theme.isOutlined ? Theme.widgetBorder : "transparent");
        }

        Behavior on topRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on bottomRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

        RowLayout {
            id: leadRow
            anchors.centerIn: parent
            spacing: 4

            Text {
                visible: root.icon !== ""
                text: root.icon
                font.family: Theme.fontIcon
                font.variableAxes: Theme.iconAxes
                font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
                color: root.leadFg
            }

            Text {
                visible: root.label !== ""
                text: root.label
                font.family: Theme.fontFamily
                font.variableAxes: Theme.sansAxes
                font.pixelSize: Theme.fontSizeXs
                font.weight: root.isAccent || root.filled ? Theme.fontWeightBold : Theme.fontWeightMedium
                color: root.leadFg
            }
        }

        MouseArea {
            id: leadMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: !root.disabledState
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: root.clicked()
        }
    }

    Rectangle {
        id: trailBtn
        Layout.preferredHeight: root.buttonHeight
        Layout.preferredWidth: Math.max(24, root.buttonHeight - 2)
        topLeftRadius: root.seamR
        bottomLeftRadius: root.seamR
        topRightRadius: root.outerR
        bottomRightRadius: root.outerR
        color: {
            if (root.disabledState) return root.trailBaseBg;
            if (trailMouse.pressed) return (root.filled || root.checked) ? Theme.statePress(root.trailBaseBg, root.trailFg) : Theme.primary;
            if (trailMouse.containsMouse) return Theme.stateHover(root.trailBaseBg, root.trailFg);
            return root.trailBaseBg;
        }
        border.width: (root.filled || root.checked || root.isAccent || trailMouse.containsMouse || Theme.isOutlined) ? 1 : 0
        border.color: {
            if (root.filled || root.checked) return Theme.primary;
            if (root.isAccent) return trailMouse.containsMouse ? Theme.primary : Theme.alpha(Theme.primary, 0.45);
            return trailMouse.containsMouse ? Theme.outline_variant : (Theme.isOutlined ? Theme.widgetBorder : "transparent");
        }

        Behavior on topLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

        Text {
            anchors.centerIn: parent
            // optical nudge toward the flat inner seam while collapsed
            anchors.horizontalCenterOffset: root.checked ? 0 : -1
            text: root.trailingIcon
            font.family: Theme.fontIcon
            font.variableAxes: Theme.iconAxes
            font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
            color: root.trailFg
            rotation: root.checked ? 180 : 0

            Behavior on rotation { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
            Behavior on anchors.horizontalCenterOffset { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        }

        MouseArea {
            id: trailMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: !root.disabledState
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: root.trailingClicked()
        }
    }
}
