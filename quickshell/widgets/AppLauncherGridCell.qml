// AppLauncherGridCell.qml — bento icon grid cell delegate for AppLauncher
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import ".."
import "launcherHelpers.mjs" as LHelpers

Item {
    id: gridCell

    required property var modelData
    required property int index

    property bool isSelected: false
    property bool isPinned: false
    property string textCase: "lower"
    property string iconSource: ""

    readonly property var app: modelData
    readonly property bool isHovered: gridMouse.containsMouse

    signal hoveredIndex(int idx)
    signal launchRequested(int idx, var app, bool forceTerminal)
    signal actionsRequested(var app)
    signal pinToggleRequested(var app)

    Rectangle {
        anchors.fill: parent
        anchors.margins: 4
        radius: gridCell.isSelected ? Theme.radiusLg : Theme.radiusMd
        color: gridCell.isSelected
            ? Theme.blend(Theme.cardBg, Theme.primary, 0.16)
            : (gridCell.isHovered ? Theme.widgetHover : Theme.cardBg)
        border.color: gridCell.isSelected
            ? Theme.alpha(Theme.primary, 0.65)
            : (gridCell.isHovered ? Theme.alpha(Theme.primary, 0.3) : Theme.cardBorder)
        border.width: 1

        Behavior on radius { NumberAnimation { duration: Theme.animFast } }
        Behavior on color { ColorAnimation { duration: Theme.animFast; easing.type: Theme.animColorEasing } }
        Behavior on border.color { ColorAnimation { duration: Theme.animFast; easing.type: Theme.animColorEasing } }

        Text {
            visible: gridCell.isPinned
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 6
            text: Theme.iconHeart
            font.family: Theme.fontIcon
            font.variableAxes: Theme.iconAxes
            font.pixelSize: 9
            color: Theme.primary
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 8
            spacing: 6

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 42
                Layout.preferredHeight: 42
                radius: Theme.radiusMd
                color: gridCell.isSelected ? Theme.primary_overlay : Theme.widgetBg
                border.color: Theme.isGlass ? Theme.glassHighlight : Theme.widgetBorder
                border.width: 1

                IconImage {
                    anchors.centerIn: parent
                    width: 28
                    height: 28
                    source: gridCell.iconSource
                    scale: (gridCell.isSelected || gridCell.isHovered) ? 1.1 : 1.0
                    Behavior on scale { NumberAnimation { duration: Theme.expressiveFast; easing.type: Theme.animExpressiveEasing } }
                }
            }

            Text {
                text: LHelpers.fmtText(gridCell.app?.name ?? "", gridCell.textCase)
                font.family: Theme.fontFamily
                font.variableAxes: Theme.sansAxes
                font.pixelSize: Theme.fontSizeXs
                font.weight: gridCell.isSelected ? Theme.fontWeightBold : Theme.fontWeightMedium
                color: gridCell.isSelected ? Theme.primary : Theme.textPrimary
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }

        MouseArea {
            id: gridMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            cursorShape: Qt.PointingHandCursor
            onEntered: gridCell.hoveredIndex(gridCell.index)
            onClicked: (mouse) => {
                if (mouse.button === Qt.LeftButton) {
                    gridCell.launchRequested(gridCell.index, gridCell.app, Boolean(mouse.modifiers & Qt.ShiftModifier));
                } else if (mouse.button === Qt.RightButton) {
                    gridCell.actionsRequested(gridCell.app);
                } else if (mouse.button === Qt.MiddleButton) {
                    gridCell.pinToggleRequested(gridCell.app);
                }
            }
        }
    }
}
