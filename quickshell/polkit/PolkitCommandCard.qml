import QtQuick
import QtQuick.Layouts
import ".."

Rectangle {
    id: cmdRoot

    property string shortCommand: ""
    property string extractedCommand: ""
    property bool copied: false

    signal copyRequested()

    implicitHeight: cmdBoxCol.implicitHeight + 18
    radius: Theme.radiusMd
    color: Theme.widgetBg
    border.color: Theme.alpha(Theme.primary, 0.28)
    border.width: 1

    ColumnLayout {
        id: cmdBoxCol
        anchors.fill: parent
        anchors.margins: 10
        spacing: 4

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: Theme.iconTerminal
                font.family: Theme.fontIcon
                font.variableAxes: Theme.iconAxes
                font.pixelSize: Theme.fontSizeSm
                color: Theme.primary
            }

            Text {
                text: cmdRoot.shortCommand
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.pixelSize: Theme.fontSizeSm
                font.weight: Theme.monoWeightBold
                color: Theme.textPrimary
                elide: Text.ElideRight
                Layout.fillWidth: true
            }

            // copy command chip
            Rectangle {
                height: 22
                implicitWidth: copyCmdRow.implicitWidth + 12
                radius: Theme.radiusPill
                color: cmdRoot.copied ? Theme.primary_overlay : Theme.pillBg
                border.color: Theme.alpha(Theme.primary, 0.40)
                border.width: 1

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
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: cmdRoot.copyRequested()
                }
            }
        }

        Text {
            visible: cmdRoot.extractedCommand !== cmdRoot.shortCommand
            text: cmdRoot.extractedCommand
            font.family: Theme.fontMono
            font.variableAxes: Theme.monoAxes
            font.weight: Theme.monoWeightRegular
            font.pixelSize: Theme.fontSizeXs
            color: Theme.on_surface_disabled
            elide: Text.ElideMiddle
            Layout.fillWidth: true
        }
    }
}
