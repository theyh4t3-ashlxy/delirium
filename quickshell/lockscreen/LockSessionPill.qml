// LockSessionPill.qml
import QtQuick
import QtQuick.Layouts
import ".."
import Quickshell

Rectangle {
    id: pillRoot

    property var root: null
    property var lockSurface: null
    property var lock: null

    readonly property bool isSharp: (root?.shapePreset === "sharp") || ((root?.shapePreset ?? "theme") === "theme" && Theme.widgetRadius === 0)

    anchors.top: parent.top
    anchors.left: parent.left
    anchors.margins: 32
    anchors.topMargin: (lockSurface?.entered && !root?.zenMode) ? 32 : 12
    opacity: (lockSurface?.entered && !root?.zenMode) ? 1.0 : 0.0
    visible: (root?.showUserPill ?? true) && opacity > 0.01
    height: 38
    implicitWidth: userRow.implicitWidth + 24
    radius: isSharp ? 0 : Math.min(root?.uiRadiusPill ?? Theme.radiusPill, Math.round(height / 2))
    color: root?.uiPillBg ?? Theme.surface
    border.color: (root?.failedAttempts ?? 0) > 0 ? Theme.alpha(root?.uiError ?? Theme.error, 0.65) : (root?.uiPillBorder ?? "transparent")
    border.width: ((root?.failedAttempts ?? 0) > 0 || Theme.isOutlined || (root?.cardBorderWidth ?? 1) > 1) ? Math.max(1, root?.cardBorderWidth ?? 1) : 0

    Behavior on anchors.topMargin { NumberAnimation { duration: Theme.spatialDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialDefault } }
    Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
    Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

    RowLayout {
        id: userRow
        anchors.centerIn: parent
        spacing: 8

        Text {
            text: lock?.secure ? (Theme.iconDistro ?? Theme.iconUser) : Theme.iconShield
            font.family: Theme.fontIcon
            font.variableAxes: Theme.iconAxes
            font.pixelSize: Theme.fontSizeMd
            color: root?.uiAccent ?? Theme.accent
        }

        Text {
            text: root ? root.fmtText(root.currentUser) : ""
            font.family: Theme.fontMono
            font.variableAxes: Theme.monoAxes
            font.pixelSize: Theme.fontSizeSm
            font.weight: Theme.monoWeightBold
            color: root?.uiTextPrimary ?? Theme.on_surface
        }

        Text {
            text: "• " + (root?.lockedDurationText ?? "")
            font.family: Theme.fontMono
            font.variableAxes: Theme.monoAxes
            font.weight: Theme.monoWeightRegular
            font.pixelSize: Theme.fontSizeXs
            font.features: ({ "tnum": 1 })
            color: root?.uiTextSecondary ?? Theme.on_surface_variant
        }

        Rectangle {
            visible: (root?.failedAttempts ?? 0) > 0
            height: 22
            implicitWidth: failBadgeTxt.implicitWidth + 12
            radius: pillRoot.isSharp ? 0 : Math.min(Math.round(height / 2), Theme.innerRadius(pillRoot.radius, 8))
            color: root?.uiErrorOverlay ?? Theme.error_overlay
            border.color: Theme.isOutlined ? Theme.alpha(root?.uiError ?? Theme.error, 0.55) : "transparent"
            border.width: Theme.isOutlined ? 1 : 0

            Text {
                id: failBadgeTxt
                anchors.centerIn: parent
                text: root ? root.fmtText(root.failedAttempts + (root.failedAttempts === 1 ? " failed try" : " failed tries")) : ""
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.pixelSize: Math.max(10, Theme.fontSizeXs)
                font.weight: Theme.monoWeightBold
                color: root?.uiError ?? Theme.error
            }
        }
    }
}
