// LockPowerDock.qml
import QtQuick
import QtQuick.Layouts
import ".."
import Quickshell

RowLayout {
    id: dockRoot

    property var root: null
    property var lockSurface: null

    readonly property bool isSharp: (root?.shapePreset === "sharp") || ((root?.shapePreset ?? "theme") === "theme" && Theme.widgetRadius === 0)
    readonly property int outerCap: isSharp ? 0 : Math.min(root?.uiRadiusPill ?? Theme.radiusPill, 22)
    readonly property int innerCap: isSharp ? 0 : Math.min(outerCap, Math.max(4, Theme.connectedInnerRadius))

    anchors.bottom: parent.bottom
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.margins: 36
    anchors.bottomMargin: (lockSurface?.entered && !root?.zenMode && root?.showPowerDock) ? 36 : 12
    opacity: (lockSurface?.entered && !root?.zenMode && root?.showPowerDock) ? 1.0 : 0.0
    visible: opacity > 0.01
    spacing: Theme.connectedGap

    Behavior on anchors.bottomMargin { NumberAnimation { duration: Theme.spatialDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialDefault } }
    Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

    component PowerPill: Rectangle {
        id: pRoot
        property string actionId: ""
        property string icon: ""
        property string label: ""
        property var command: []
        property bool isFirst: false
        property bool isLast: false

        readonly property bool isArmed: lockSurface?.pendingPowerAction === pRoot.actionId
        readonly property real leftCap: (isArmed || isFirst) ? dockRoot.outerCap : dockRoot.innerCap
        readonly property real rightCap: (isArmed || isLast) ? dockRoot.outerCap : dockRoot.innerCap
        readonly property bool showBorder: isArmed || pMouse.containsMouse || Theme.isOutlined || (root?.cardBorderWidth ?? 1) > 1

        height: 44
        implicitWidth: isArmed ? (pRow.implicitWidth + 28) : 46
        topLeftRadius: Math.min(leftCap, Math.round(height / 2))
        bottomLeftRadius: Math.min(leftCap, Math.round(height / 2))
        topRightRadius: Math.min(rightCap, Math.round(height / 2))
        bottomRightRadius: Math.min(rightCap, Math.round(height / 2))
        scale: pMouse.pressed ? 0.93 : 1.0
        color: isArmed
            ? (pMouse.pressed ? Theme.statePress(root?.uiError ?? Theme.error, root?.uiOnError ?? Theme.on_error) : (root?.uiError ?? Theme.error))
            : (pMouse.pressed ? (root?.uiWidgetActive ?? Theme.widgetActive) : (pMouse.containsMouse ? (root?.uiPillHover ?? Theme.pillHover) : (root?.uiPillBg ?? Theme.pillBg)))
        border.color: isArmed
            ? (root?.uiError ?? Theme.error)
            : (pMouse.containsMouse ? Theme.alpha(root?.uiAccent ?? Theme.accent, 0.55) : (root?.uiPillBorder ?? "transparent"))
        border.width: showBorder ? Math.max(1, root?.cardBorderWidth ?? 1) : 0

        Behavior on implicitWidth { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on topLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on topRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on bottomRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

        RowLayout {
            id: pRow
            anchors.centerIn: parent
            spacing: 6

            Text {
                text: pRoot.isArmed ? Theme.iconFlame : pRoot.icon
                font.family: Theme.fontIcon
                font.variableAxes: Theme.iconAxes
                font.pixelSize: Theme.fontSizeMd
                color: pRoot.isArmed ? (root?.uiOnError ?? Theme.on_error) : (pMouse.containsMouse ? (root?.uiAccent ?? Theme.accent) : (root?.uiTextPrimary ?? Theme.on_surface))
            }

            Text {
                visible: pRoot.isArmed
                text: root ? root.fmtText("confirm " + pRoot.label + "?") : ("confirm " + pRoot.label + "?")
                font.family: Theme.fontFamily
                font.variableAxes: Theme.sansAxes
                font.pixelSize: Theme.fontSizeXs
                font.weight: Theme.fontWeightBold
                color: root?.uiOnError ?? Theme.on_error
            }
        }

        MouseArea {
            id: pMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (lockSurface) lockSurface.requestPowerAction(pRoot.actionId, pRoot.command);
            }
        }
    }

    PowerPill {
        actionId: "poweroff"
        icon: Theme.iconPower
        label: "shut down"
        isFirst: true
        command: ["systemctl", "poweroff"]
    }

    PowerPill {
        actionId: "reboot"
        icon: Theme.iconReboot
        label: "restart"
        command: ["systemctl", "reboot"]
    }

    PowerPill {
        actionId: "suspend"
        icon: Theme.iconSuspend
        label: "sleep"
        isLast: !(root?.allowLogoutOnLock ?? true)
        command: ["systemctl", "suspend"]
    }

    PowerPill {
        visible: root?.allowLogoutOnLock ?? true
        actionId: "logout"
        icon: Theme.iconLogout
        label: "log out"
        isLast: true
        command: [
            "sh", "-c",
            "hyprshutdown 2>/dev/null || uwsm stop 2>/dev/null || hyprctl dispatch 'hl.dsp.exit()'"
        ]
    }
}
