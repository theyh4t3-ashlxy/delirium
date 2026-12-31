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

    readonly property bool isSharp: Theme.widgetRadius <= 0
    readonly property int cellR: isSharp ? 0 : (gridCell.isSelected ? Theme.radiusLg : Theme.radiusMd)

    Rectangle {
        anchors.fill: parent
        anchors.margins: 4
        radius: gridCell.cellR
        color: gridCell.isSelected
            ? Theme.blend(Theme.tonalSurface(2), Theme.primary, 0.18)
            : (gridCell.isHovered
                ? (Theme.isGlass ? Theme.widgetHover : Theme.tonalSurface(3))
                : (Theme.isGlass ? Theme.cardBg : Theme.tonalSurface(1)))
        border.color: gridCell.isSelected
            ? Theme.alpha(Theme.primary, 0.65)
            : (gridCell.isHovered ? Theme.alpha(Theme.primary, 0.32) : (Theme.isOutlined ? Theme.cardBorder : "transparent"))
        border.width: (gridCell.isSelected || gridCell.isHovered || Theme.isOutlined) ? 1 : 0

        Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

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
                radius: gridCell.isSharp ? 0 : Math.min(21, Math.max(Theme.radiusSm, Theme.innerRadius(gridCell.cellR, 8)))
                color: gridCell.isSelected
                    ? Theme.primary_overlay
                    : (Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(2))
                border.color: Theme.isGlass ? Theme.glassHighlight : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                border.width: (Theme.isGlass || Theme.isOutlined) ? 1 : 0

                Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                IconImage {
                    anchors.centerIn: parent
                    width: 28
                    height: 28
                    source: gridCell.iconSource
                    scale: (gridCell.isSelected || gridCell.isHovered) ? 1.1 : 1.0
                    Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                }
            }

            Text {
                text: LHelpers.fmtText(gridCell.app?.name ?? "", gridCell.textCase)
                textFormat: Text.PlainText
                font.family: Theme.fontFamily
                font.variableAxes: Theme.sansAxes
                font.pixelSize: Theme.fontSizeXs
                font.weight: gridCell.isSelected ? Theme.fontWeightBold : Theme.fontWeightMedium
                color: gridCell.isSelected ? Theme.primary : Theme.textPrimary
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                Layout.fillWidth: true

                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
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
