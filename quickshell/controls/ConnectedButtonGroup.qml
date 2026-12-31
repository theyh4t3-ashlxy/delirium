import QtQuick
import QtQuick.Layouts
import ".."

RowLayout {
    id: root

    property var model: []
    property var currentValue
    property int buttonHeight: 28
    property bool fillWidth: false
    property bool accentSelected: false
    property bool popSelected: false
    property bool iconOnly: false
    property real maxRadius: Theme.connectedOuterRadius
    property real innerRadius: Theme.connectedInnerRadius
    property real gap: Theme.connectedGap

    signal selected(var value)

    readonly property int itemCount: Array.isArray(root.model) ? root.model.length : 0
    readonly property real outerR: Math.min(root.maxRadius, Math.round(root.buttonHeight / 2))
    readonly property real innerR: root.innerRadius <= 0 ? 0 : Math.min(outerR, Math.max(5, root.innerRadius))

    spacing: root.gap
    Layout.fillWidth: root.fillWidth

    Repeater {
        model: root.model

        delegate: Rectangle {
            id: seg
            required property var modelData
            required property int index

            readonly property bool isObj: modelData !== null && typeof modelData === "object"
            readonly property var itemVal: isObj
                ? (modelData.value !== undefined ? modelData.value : modelData)
                : modelData
            readonly property string itemLabel: root.iconOnly
                ? ""
                : (isObj && modelData.label !== undefined ? String(modelData.label) : String(modelData ?? ""))
            readonly property string itemIcon: (isObj && modelData.icon !== undefined) ? String(modelData.icon) : ""
            readonly property bool itemDisabled: Boolean(isObj && modelData.disabled)
            readonly property bool isSelected: (typeof root.currentValue === "number" && typeof itemVal === "number" && !Number.isInteger(itemVal))
                ? Math.abs(root.currentValue - itemVal) < 0.04
                : root.currentValue === itemVal
            readonly property bool isFirst: index === 0
            readonly property bool isLast: index === root.itemCount - 1
            readonly property real leftCap: ((root.popSelected && isSelected) || isFirst) ? root.outerR : root.innerR
            readonly property real rightCap: ((root.popSelected && isSelected) || isLast) ? root.outerR : root.innerR

            readonly property color baseBg: {
                if (isSelected) return root.accentSelected ? Theme.primary : Theme.primary_container;
                return Theme.widgetBg;
            }
            readonly property color fgColor: {
                if (itemDisabled) return Theme.on_surface_disabled;
                if (segMouse.pressed) return Theme.on_primary;
                if (isSelected) return root.accentSelected ? Theme.on_primary : Theme.on_primary_container;
                if (segMouse.containsMouse) return Theme.primary;
                return Theme.textSecondary;
            }

            opacity: itemDisabled ? 0.45 : 1.0
            Layout.fillWidth: root.fillWidth
            Layout.preferredHeight: root.buttonHeight
            implicitHeight: root.buttonHeight
            implicitWidth: segRow.implicitWidth + (itemLabel !== "" ? 16 : 12)

            topLeftRadius: leftCap
            bottomLeftRadius: leftCap
            topRightRadius: rightCap
            bottomRightRadius: rightCap

            color: {
                if (itemDisabled) return baseBg;
                if (segMouse.pressed) {
                    return root.accentSelected
                        ? Theme.statePress(baseBg, fgColor)
                        : Theme.primary;
                }
                if (segMouse.containsMouse) {
                    return isSelected
                        ? Theme.stateHover(baseBg, fgColor)
                        : Theme.widgetHover;
                }
                return baseBg;
            }
            border.width: (segMouse.containsMouse || Theme.isOutlined) ? 1 : 0
            border.color: {
                if (segMouse.containsMouse) return isSelected ? Theme.primary : Theme.alpha(Theme.primary, 0.55);
                if (Theme.isOutlined) return isSelected ? Theme.primary : Theme.widgetBorder;
                return "transparent";
            }

            Behavior on topLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
            Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
            Behavior on topRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
            Behavior on bottomRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
            Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

            RowLayout {
                id: segRow
                anchors.centerIn: parent
                spacing: 4

                Text {
                    visible: seg.itemIcon !== ""
                    text: seg.itemIcon
                    font.family: Theme.fontIcon
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
                    color: seg.fgColor
                }

                Text {
                    visible: seg.itemLabel !== ""
                    text: seg.itemLabel
                    textFormat: Text.PlainText
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: seg.isSelected ? Theme.fontWeightBold : Theme.fontWeightMedium
                    color: seg.fgColor
                    elide: Text.ElideRight
                    Layout.maximumWidth: root.fillWidth ? Math.max(24, seg.width - 14) : -1
                }
            }

            MouseArea {
                id: segMouse
                anchors.fill: parent
                hoverEnabled: true
                enabled: !seg.itemDisabled
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.selected(seg.itemVal)
            }
        }
    }
}
