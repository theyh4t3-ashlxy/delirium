import QtQuick
import QtQuick.Layouts
import ".."

Rectangle {
    id: cmdRoot

    property string shortCommand: ""
    property string extractedCommand: ""
    property bool copied: false

    readonly property bool isSharp: Theme.widgetRadius <= 0
    readonly property int cardR: isSharp ? 0 : Theme.radiusLg

    signal copyRequested()

    implicitHeight: cmdBoxCol.implicitHeight + 20
    radius: cmdRoot.cardR
    color: Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(2)
    border.color: Theme.isOutlined ? Theme.alpha(Theme.primary, 0.5) : "transparent"
    border.width: Theme.isOutlined ? 1 : 0

    ColumnLayout {
        id: cmdBoxCol
        anchors.fill: parent
        anchors.margins: 10
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                radius: cmdRoot.isSharp ? 0 : Math.min(14, Math.max(Theme.radiusSm, Theme.innerRadius(cmdRoot.cardR, 10)))
                color: Theme.primary_overlay

                Text {
                    anchors.centerIn: parent
                    text: Theme.iconTerminal
                    font.family: Theme.fontIcon
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: Theme.fontSizeSm
                    color: Theme.primary
                }
            }

            Text {
                textFormat: Text.PlainText
                text: cmdRoot.shortCommand
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.pixelSize: Theme.fontSizeSm
                font.weight: Theme.monoWeightBold
                color: Theme.textPrimary
                wrapMode: Text.WrapAnywhere
                Layout.fillWidth: true
            }

            // copy command chip
            Rectangle {
                height: 24
                implicitWidth: copyCmdRow.implicitWidth + 14
                radius: cmdRoot.isSharp ? 0 : 12
                scale: copyCmdMouse.pressed ? 0.94 : 1.0
                color: cmdRoot.copied
                    ? Theme.primary_overlay
                    : (copyCmdMouse.containsMouse ? Theme.tonalSurface(4) : Theme.tonalSurface(3))
                border.color: (cmdRoot.copied || copyCmdMouse.containsMouse)
                    ? Theme.alpha(Theme.primary, 0.5)
                    : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                border.width: (cmdRoot.copied || copyCmdMouse.containsMouse || Theme.isOutlined) ? 1 : 0

                Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                RowLayout {
                    id: copyCmdRow
                    anchors.centerIn: parent
                    spacing: 4

                    Text {
                        text: cmdRoot.copied ? Theme.iconCheck : Theme.iconCopy
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.primary
                    }
                    Text {
                        text: cmdRoot.copied ? "copied" : "copy cmd"
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Theme.monoWeightBold
                        color: Theme.primary
                    }
                }

                MouseArea {
                    id: copyCmdMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: cmdRoot.copyRequested()
                }
            }
        }

        Text {
            visible: cmdRoot.extractedCommand !== cmdRoot.shortCommand
            textFormat: Text.PlainText
            text: cmdRoot.extractedCommand
            font.family: Theme.fontMono
            font.variableAxes: Theme.monoAxes
            font.weight: Theme.monoWeightRegular
            font.pixelSize: Theme.fontSizeXs
            color: Theme.textSecondary
            wrapMode: Text.WrapAnywhere
            Layout.fillWidth: true
            Layout.leftMargin: 38
        }
    }
}
