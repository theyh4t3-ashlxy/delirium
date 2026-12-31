// WallpaperChip.qml — reusable filter/action pill chip for WallpaperBrowser
import QtQuick
import QtQuick.Layouts
import ".."

Rectangle {
    id: chipRoot
    property bool selected: false
    property string label: ""
    property string icon: ""
    property string swatchColor: ""
    property real chipHeight: 26
    property real chipRadius: Theme.radiusPill
    property bool morphOnSelect: true
    property int fontSize: Theme.fontSizeXs
    property bool fillWidth: false
    readonly property bool isSharp: Theme.widgetRadius === 0
    readonly property real maxCap: isSharp ? 0 : Math.round(chipHeight / 2)
    readonly property real resolvedRadius: isSharp
        ? 0
        : (morphOnSelect && selected
            ? Math.min(maxCap, Math.max(6, Math.round(chipHeight * 0.34)))
            : Math.min(chipRadius, maxCap))
    readonly property bool hasSwatch: swatchColor !== ""
    readonly property color chipAccent: hasSwatch ? swatchColor : Theme.primary
    property color activeBg: hasSwatch ? Theme.alpha(swatchColor, 0.22) : Theme.primary_overlay
    property color inactiveBg: Theme.tonalSurface(2)
    property color activeFg: hasSwatch ? swatchColor : Theme.primary
    property color inactiveFg: Theme.on_surface_variant
    signal clicked()

    Layout.fillWidth: fillWidth
    Layout.preferredHeight: chipHeight
    Layout.preferredWidth: fillWidth ? -1 : (chipRow.implicitWidth + 20)
    implicitHeight: chipHeight
    implicitWidth: chipRow.implicitWidth + 20
    radius: resolvedRadius
    scale: chipMouse.pressed ? 0.96 : 1.0
    color: {
        if (chipMouse.pressed) return selected ? Theme.statePress(activeBg, activeFg) : Theme.statePress(inactiveBg, chipAccent);
        if (chipMouse.containsMouse) return selected ? Theme.stateHover(activeBg, activeFg) : Theme.tonalSurface(3);
        return selected ? activeBg : inactiveBg;
    }
    border.color: selected
        ? chipAccent
        : (chipMouse.containsMouse
            ? Theme.alpha(chipAccent, 0.42)
            : (hasSwatch ? Theme.alpha(chipAccent, 0.35) : (Theme.isOutlined ? Theme.widgetBorder : "transparent")))
    border.width: (selected || chipMouse.containsMouse || hasSwatch || Theme.isOutlined) ? 1 : 0

    Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
    Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
    Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

    RowLayout {
        id: chipRow
        anchors.centerIn: parent
        width: Math.min(implicitWidth, Math.max(0, chipRoot.width - 12))
        spacing: 5

        Rectangle {
            visible: chipRoot.hasSwatch
            Layout.preferredWidth: 7
            Layout.preferredHeight: 7
            radius: chipRoot.isSharp ? 0 : 4
            color: chipRoot.chipAccent
        }

        Text {
            visible: chipRoot.icon !== "" && (!Theme.isTextIconSet || chipRoot.label === "")
            text: chipRoot.icon
            font.family: Theme.fontIcon
            font.variableAxes: Theme.iconAxes
            font.pixelSize: chipRoot.fontSize
            color: chipRoot.selected ? chipRoot.activeFg : (chipRoot.hasSwatch ? chipRoot.chipAccent : chipRoot.inactiveFg)
        }

        Text {
            visible: chipRoot.label !== ""
            Layout.fillWidth: chipRoot.fillWidth
            text: chipRoot.label
            textFormat: Text.PlainText
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
            font.family: Theme.fontFamily
            font.variableAxes: Theme.sansAxes
            font.pixelSize: chipRoot.fontSize
            font.weight: chipRoot.selected ? Theme.fontWeightBold : Theme.fontWeightRegular
            color: chipRoot.selected ? chipRoot.activeFg : chipRoot.inactiveFg
        }
    }

    MouseArea {
        id: chipMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: chipRoot.clicked()
    }
}
