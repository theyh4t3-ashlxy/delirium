import QtQuick
import QtQuick.Layouts
import ".."
import "../services"

ColumnLayout {
    id: cgRoot
    property string title: ""
    property int columns: 2
    property var model: []
    property var currentValue
    property int buttonHeight: 28
    property bool autoSave: true
    signal selected(var value)

    readonly property bool isSharp: Theme.widgetRadius <= 0

    width: parent ? parent.width : 0
    Layout.fillWidth: true
    spacing: 5

    Text {
        visible: cgRoot.title !== ""
        text: cgRoot.title
        font.family: Theme.fontFamily
        font.variableAxes: Theme.sansAxes
        font.pixelSize: Theme.fontSizeXs
        font.weight: Theme.fontWeightDemiBold
        color: Theme.textSecondary
    }

    Grid {
        id: choiceGrid
        width: parent.width
        Layout.fillWidth: true
        columns: Math.max(1, cgRoot.columns)
        rowSpacing: Theme.connectedGap + 2
        columnSpacing: Theme.connectedGap + 2

        Repeater {
            model: cgRoot.model

            delegate: Rectangle {
                required property var modelData
                readonly property var itemVal: modelData && typeof modelData === "object"
                    ? (modelData.value !== undefined ? modelData.value : (modelData.id !== undefined ? modelData.id : modelData))
                    : modelData
                readonly property string itemText: modelData && typeof modelData === "object" && modelData.label !== undefined
                    ? String(modelData.label)
                    : String(modelData || "")
                readonly property bool isSelected: (typeof cgRoot.currentValue === "number" && typeof itemVal === "number" && !Number.isInteger(itemVal))
                    ? Math.abs(cgRoot.currentValue - itemVal) < 0.04
                    : cgRoot.currentValue === itemVal
                readonly property real maxR: Math.round(height / 2)
                readonly property color baseBg: isSelected
                    ? Theme.primary_overlay
                    : ((Theme.isGlass || Theme.isOled) ? Theme.widgetBg : Theme.tonalSurface(2))

                width: Math.max(1, (choiceGrid.width - choiceGrid.columnSpacing * (choiceGrid.columns - 1)) / choiceGrid.columns)
                height: cgRoot.buttonHeight
                radius: cgRoot.isSharp
                    ? 0
                    : (isSelected ? maxR : Math.min(maxR, Theme.connectedInnerRadius + 2))
                color: {
                    if (cgMouse.pressed) return Theme.statePress(baseBg, isSelected ? Theme.primary : Theme.on_surface);
                    if (cgMouse.containsMouse) return Theme.stateHover(baseBg, isSelected ? Theme.primary : Theme.on_surface);
                    return baseBg;
                }
                border.color: isSelected
                    ? Theme.alpha(Theme.primary, Theme.isOutlined ? 0.80 : 0.55)
                    : (cgMouse.containsMouse ? Theme.alpha(Theme.primary, 0.35) : (Theme.isOutlined ? Theme.widgetBorder : "transparent"))
                border.width: (isSelected || cgMouse.containsMouse || Theme.isOutlined) ? 1 : 0

                Behavior on radius {
                    NumberAnimation {
                        duration: Theme.spatialFastDuration
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.motionSpatialFast
                    }
                }
                Behavior on color {
                    ColorAnimation {
                        duration: Theme.effectsFastDuration
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.motionEffectsFast
                    }
                }
                Behavior on border.color {
                    ColorAnimation {
                        duration: Theme.effectsFastDuration
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.motionEffectsFast
                    }
                }

                Text {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: itemText
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: isSelected ? Theme.fontWeightBold : Theme.fontWeightMedium
                    color: isSelected ? Theme.primary : (cgMouse.containsMouse ? Theme.on_surface : Theme.textSecondary)
                    elide: Text.ElideRight

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.effectsFastDuration
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Theme.motionEffectsFast
                        }
                    }
                }

                MouseArea {
                    id: cgMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        cgRoot.selected(itemVal);
                        if (cgRoot.autoSave && typeof Settings !== "undefined" && Settings?.save) {
                            Settings.save();
                        }
                    }
                }
            }
        }
    }
}
