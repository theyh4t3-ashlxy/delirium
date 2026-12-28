import QtQuick
import QtQuick.Layouts
import ".."
import "../services"

ColumnLayout {
    id: crRoot
    property string title: ""
    property var model: []
    property var currentValue
    property int buttonHeight: 28
    property bool autoSave: true
    signal selected(var value)

    width: parent ? parent.width : 0
    Layout.fillWidth: true
    spacing: 5

    Text {
        visible: crRoot.title !== ""
        text: crRoot.title
        font.family: Theme.fontFamily
        font.variableAxes: Theme.sansAxes
        font.pixelSize: Theme.fontSizeXs
        font.weight: Theme.fontWeightDemiBold
        color: Theme.textSecondary
    }

    GridLayout {
        Layout.fillWidth: true
        columns: crRoot.model.length >= 6 ? 3 : Math.max(1, crRoot.model.length)
        columnSpacing: Theme.connectedGap
        rowSpacing: 4

        Repeater {
            model: crRoot.model

            delegate: Rectangle {
                required property var modelData
                required property int index
                readonly property var itemVal: modelData && typeof modelData === "object"
                    ? (modelData.value !== undefined ? modelData.value : modelData)
                    : modelData
                readonly property string itemText: modelData && typeof modelData === "object" && modelData.label !== undefined
                    ? String(modelData.label)
                    : (typeof modelData === "number" ? (modelData === 0 ? "none" : modelData + "px") : String(modelData || ""))
                readonly property bool isSelected: (typeof crRoot.currentValue === "number" && typeof itemVal === "number" && !Number.isInteger(itemVal))
                    ? Math.abs(crRoot.currentValue - itemVal) < 0.04
                    : crRoot.currentValue === itemVal
                readonly property int colCount: crRoot.model.length >= 6 ? 3 : Math.max(1, crRoot.model.length)
                readonly property int colIdx: index % colCount
                readonly property bool isRowFirst: colIdx === 0
                readonly property bool isRowLast: (colIdx === colCount - 1) || (index === crRoot.model.length - 1)
                readonly property real outerR: Math.min(Theme.connectedOuterRadius, Math.round(crRoot.buttonHeight / 2))
                readonly property real innerR: Math.min(outerR, Theme.connectedInnerRadius)
                readonly property real leftCap: (isSelected || isRowFirst) ? outerR : innerR
                readonly property real rightCap: (isSelected || isRowLast) ? outerR : innerR

                Layout.fillWidth: true
                Layout.preferredHeight: crRoot.buttonHeight
                topLeftRadius: leftCap
                bottomLeftRadius: leftCap
                topRightRadius: rightCap
                bottomRightRadius: rightCap
                color: {
                    if (isSelected) return crMouse.pressed ? Theme.statePress(Theme.primary_overlay, Theme.primary) : (crMouse.containsMouse ? Theme.stateHover(Theme.primary_overlay, Theme.primary) : Theme.primary_overlay);
                    if (crMouse.pressed) return Theme.widgetActive;
                    if (crMouse.containsMouse) return Theme.widgetHover;
                    return Theme.widgetBg;
                }
                border.color: isSelected
                    ? Theme.alpha(Theme.primary, 0.72)
                    : (crMouse.containsMouse ? Theme.alpha(Theme.primary, 0.35) : (Theme.isOutlined ? Theme.widgetBorder : "transparent"))
                border.width: (isSelected || crMouse.containsMouse || Theme.isOutlined) ? 1 : 0

                Behavior on topLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on topRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on bottomRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                Text {
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, Math.max(0, parent.width - 10))
                    text: itemText
                    horizontalAlignment: Text.AlignHCenter
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: isSelected ? Theme.fontWeightBold : Theme.fontWeightMedium
                    color: isSelected ? Theme.primary : Theme.textSecondary
                    elide: Text.ElideRight
                }

                MouseArea {
                    id: crMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        crRoot.selected(itemVal);
                        if (crRoot.autoSave && typeof Settings !== "undefined" && Settings?.save) {
                            Settings.save();
                        }
                    }
                }
            }
        }
    }
}
