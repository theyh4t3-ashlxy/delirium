import QtQuick
import ".."

Rectangle {
    id: stRoot
    required property Flickable target
    readonly property bool isSharp: Theme.widgetRadius <= 0
    property int rightInset: 2
    property int verticalInset: isSharp ? 2 : Math.min(12, Math.max(6, Theme.radiusSm))
    anchors.right: target ? target.right : undefined
    anchors.top: target ? target.top : undefined
    anchors.bottom: target ? target.bottom : undefined
    anchors.rightMargin: rightInset
    anchors.topMargin: verticalInset
    anchors.bottomMargin: verticalInset
    width: 4
    radius: isSharp ? 0 : Math.round(width / 2)
    color: "transparent"
    visible: target ? (target.visible && target.visibleArea.heightRatio < 1.0) : false

    Rectangle {
        width: parent.width
        readonly property real trackH: Math.max(0, stRoot.height)
        readonly property real thumbH: Math.min(trackH, Math.max(20, (stRoot.target ? stRoot.target.visibleArea.heightRatio : 1) * trackH))
        height: thumbH
        y: Math.max(0, Math.min(trackH - thumbH, (stRoot.target ? stRoot.target.visibleArea.yPosition : 0) * trackH))
        radius: stRoot.isSharp ? 0 : Math.round(width / 2)
        color: Theme.primary
        opacity: (stRoot.target && stRoot.target.moving) ? 0.90 : 0.60

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.effectsFastDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.motionEffectsFast
            }
        }
    }
}
