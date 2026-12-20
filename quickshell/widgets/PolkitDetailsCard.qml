import QtQuick
import QtQuick.Layouts
import ".."

Rectangle {
    id: detailsRoot

    property string actionId: ""
    property string cookie: ""
    property bool copied: false

    signal copyRequested()

    implicitHeight: detailsCol.implicitHeight + 20
    radius: Theme.radiusMd
    color: Theme.widgetBg
    border.color: Theme.widgetBorder
    border.width: 1

    ColumnLayout {
        id: detailsCol
        anchors.fill: parent
        anchors.margins: 10
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: "action id:"
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.pixelSize: Theme.fontSizeXs
                font.weight: Theme.monoWeightBold
                color: Theme.textSecondary
            }

            Text {
                text: detailsRoot.actionId || "n/a"
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.weight: Theme.monoWeightRegular
                font.pixelSize: Theme.fontSizeXs
                color: Theme.textPrimary
                elide: Text.ElideMiddle
                Layout.fillWidth: true
            }

            Rectangle {
                height: 22
                implicitWidth: copyIdRow.implicitWidth + 12
                radius: Theme.radiusPill
                color: detailsRoot.copied ? Theme.primary_overlay : Theme.pillBg
                border.color: Theme.alpha(Theme.primary, 0.45)
                border.width: 1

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
                    anchors.fill: parent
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
                text: "cookie:"
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.pixelSize: Theme.fontSizeXs
                font.weight: Theme.monoWeightBold
                color: Theme.textSecondary
            }

            Text {
                text: detailsRoot.cookie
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
}
