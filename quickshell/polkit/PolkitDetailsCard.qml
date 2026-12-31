import QtQuick
import QtQuick.Layouts
import ".."

Rectangle {
    id: detailsRoot

    property string actionId: ""
    property string cookie: ""
    property bool copied: false
    property bool showCookie: false

    onCookieChanged: showCookie = false

    readonly property bool isSharp: Theme.widgetRadius <= 0

    signal copyRequested()

    implicitHeight: detailsCol.implicitHeight + 20
    radius: detailsRoot.isSharp ? 0 : Theme.radiusMd
    color: Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(2)
    border.color: Theme.isOutlined ? Theme.widgetBorder : "transparent"
    border.width: Theme.isOutlined ? 1 : 0

    ColumnLayout {
        id: detailsCol
        anchors.fill: parent
        anchors.margins: 10
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: "action id"
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.pixelSize: Theme.fontSizeXs
                font.weight: Theme.monoWeightBold
                color: Theme.textSecondary
            }

            Text {
                textFormat: Text.PlainText
                text: detailsRoot.actionId || "n/a"
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.weight: Theme.monoWeightRegular
                font.pixelSize: Theme.fontSizeXs
                color: Theme.textPrimary
                wrapMode: Text.WrapAnywhere
                Layout.fillWidth: true
            }

            Rectangle {
                height: 24
                implicitWidth: copyIdRow.implicitWidth + 14
                radius: detailsRoot.isSharp ? 0 : 12
                scale: copyIdMouse.pressed ? 0.94 : 1.0
                color: detailsRoot.copied
                    ? Theme.primary_overlay
                    : (copyIdMouse.containsMouse ? Theme.tonalSurface(4) : Theme.tonalSurface(3))
                border.color: (detailsRoot.copied || copyIdMouse.containsMouse)
                    ? Theme.alpha(Theme.primary, 0.5)
                    : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                border.width: (detailsRoot.copied || copyIdMouse.containsMouse || Theme.isOutlined) ? 1 : 0

                Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                RowLayout {
                    id: copyIdRow
                    anchors.centerIn: parent
                    spacing: 4

                    Text {
                        text: detailsRoot.copied ? Theme.iconCheck : Theme.iconCopy
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.primary
                    }
                    Text {
                        text: detailsRoot.copied ? "copied" : "copy id"
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Theme.monoWeightBold
                        color: Theme.primary
                    }
                }

                MouseArea {
                    id: copyIdMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: detailsRoot.copyRequested()
                }
            }
        }

        RowLayout {
            visible: detailsRoot.cookie !== ""
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: "cookie"
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.pixelSize: Theme.fontSizeXs
                font.weight: Theme.monoWeightBold
                color: Theme.textSecondary
            }

            Text {
                textFormat: Text.PlainText
                text: detailsRoot.showCookie ? detailsRoot.cookie : "••••••••"
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.weight: Theme.monoWeightRegular
                font.pixelSize: Theme.fontSizeXs
                color: Theme.textSecondary
                wrapMode: Text.WrapAnywhere
                Layout.fillWidth: true
            }

            Rectangle {
                height: 22
                implicitWidth: cookieToggleTxt.implicitWidth + 12
                radius: detailsRoot.isSharp ? 0 : 11
                scale: cookieToggleMouse.pressed ? 0.94 : 1.0
                color: cookieToggleMouse.containsMouse ? Theme.tonalSurface(4) : Theme.tonalSurface(3)
                border.color: cookieToggleMouse.containsMouse
                    ? Theme.alpha(Theme.primary, 0.5)
                    : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                border.width: (cookieToggleMouse.containsMouse || Theme.isOutlined) ? 1 : 0

                Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                Text {
                    id: cookieToggleTxt
                    anchors.centerIn: parent
                    text: detailsRoot.showCookie ? "hide" : "show"
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Theme.monoWeightBold
                    color: Theme.primary
                }

                MouseArea {
                    id: cookieToggleMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: detailsRoot.showCookie = !detailsRoot.showCookie
                }
            }
        }
    }
}
