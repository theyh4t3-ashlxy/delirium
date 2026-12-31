// ScratchBlock.qml - Material You studio widget card styled to match Theme.qml
import QtQuick
import QtQuick.Layouts
import ".."
import "../services"

Item {
    id: root

    required property string blockId
    property string zoneId: "left"
    property int index: 0
    property bool isDragged: false
    property bool isVisibleInBar: true

    signal dragStarted(real mouseX, real mouseY)
    signal dragUpdated(real globalX, real globalY)
    signal dragFinished()
    signal dragCanceled()
    signal shiftZoneRequested(string targetZone)
    signal moveStepRequested(int delta)
    signal visibilityToggled()
    signal removeRequested()

    readonly property var blockInfo: PresetService?.getBlockInfo(root.blockId)
    readonly property color blockColor: root.blockInfo?.color ?? (Theme?.primary ?? "#a8d292")
    readonly property string blockName: root.blockInfo?.name ?? root.blockId
    readonly property string blockIcon: root.blockInfo?.icon ?? (Theme?.iconGrid ?? "\uE9B0")
    readonly property string blockCategory: root.blockInfo?.category ?? "tools"

    readonly property bool isSharp: (Theme?.widgetRadius ?? 0) <= 0
    readonly property int cardRadius: isSharp ? 0 : (Theme?.radiusMd ?? 8)
    readonly property int chipRadius: isSharp ? 0 : Theme.innerRadius(cardRadius, 2)

    implicitWidth: 320
    implicitHeight: 44
    height: 44

    Rectangle {
        id: cardBg
        anchors.fill: parent
        radius: root.cardRadius
        readonly property color baseBg: (Theme?.isGlass || Theme?.isOled)
            ? (Theme?.surface_container ?? "#1d211a")
            : Theme.tonalSurface(2)
        color: {
            if (root.isDragged) return Theme.alpha(Theme?.surface_container_highest ?? "#36343b", 0.65);
            if (blockMouse.containsMouse) return Theme.stateHover(baseBg, root.blockColor);
            return baseBg;
        }
        border.width: (root.isDragged || blockMouse.containsMouse || Theme?.isOutlined) ? 1 : 0
        border.color: {
            if (root.isDragged) return Theme?.primary ?? "#a8d292";
            if (blockMouse.containsMouse) return Theme.alpha(root.blockColor, 0.55);
            return Theme?.isOutlined ? (Theme?.cardBorder ?? "transparent") : "transparent";
        }

        Behavior on color {
            ColorAnimation {
                duration: Theme?.effectsFastDuration ?? 150
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme?.motionEffectsFast ?? [0.31, 0.94, 0.34, 1.0, 1.0, 1.0]
            }
        }
        Behavior on border.color {
            ColorAnimation {
                duration: Theme?.effectsFastDuration ?? 150
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme?.motionEffectsFast ?? [0.31, 0.94, 0.34, 1.0, 1.0, 1.0]
            }
        }

        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: 4
            anchors.topMargin: Math.max(4, Math.min(8, root.cardRadius))
            anchors.bottomMargin: Math.max(4, Math.min(8, root.cardRadius))
            width: 3
            radius: root.isSharp ? 0 : 1.5
            color: root.blockColor
            opacity: root.isVisibleInBar ? 1.0 : 0.35
        }
    }

    MouseArea {
        id: blockMouse
        anchors.fill: parent
        hoverEnabled: true
        preventStealing: pressedLocal || root.isDragged
        cursorShape: root.isDragged ? Qt.ClosedHandCursor : Qt.OpenHandCursor

        property real pressX: 0
        property real pressY: 0
        property bool pressedLocal: false

        onPressed: (mouse) => {
            if (mouse.button !== Qt.LeftButton) return;
            pressX = mouse.x;
            pressY = mouse.y;
            pressedLocal = true;
        }

        onPositionChanged: (mouse) => {
            if (!pressedLocal) return;
            if (!root.isDragged) {
                if (Math.hypot(mouse.x - pressX, mouse.y - pressY) > 5) {
                    root.dragStarted(mouse.x, mouse.y);
                }
            } else {
                let p = root.mapToItem(null, mouse.x, mouse.y);
                root.dragUpdated(p.x, p.y);
            }
        }

        onReleased: {
            if (root.isDragged) root.dragFinished();
            pressedLocal = false;
        }

        onCanceled: {
            if (root.isDragged) root.dragCanceled();
            pressedLocal = false;
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 8
        spacing: 8

        // Drag grip handle
        Text {
            text: "⠿"
            font.family: Theme?.fontFamily
            font.variableAxes: Theme?.sansAxes ?? ({})
            font.weight: Theme?.fontWeightRegular ?? Font.Normal
            font.pixelSize: 13
            color: Theme?.on_surface_variant ?? "#888888"
        }

        // Category icon badge
        Rectangle {
            Layout.preferredWidth: 26
            Layout.preferredHeight: 26
            radius: root.isSharp ? 0 : Math.min(Math.round(height / 2), root.chipRadius)
            color: Theme.alpha(root.blockColor, 0.16)
            border.color: Theme?.isOutlined ? Theme.alpha(root.blockColor, 0.45) : "transparent"
            border.width: Theme?.isOutlined ? 1 : 0

            Text {
                anchors.centerIn: parent
                text: root.blockIcon
                font.family: Theme?.fontIcon
                font.variableAxes: Theme?.iconAxes ?? ({})
                font.pixelSize: 12
                color: root.blockColor
            }
        }

        // Title and category subtitle
        ColumnLayout {
            spacing: 1
            Layout.fillWidth: true

            Text {
                text: root.blockName
                font.family: Theme?.fontFamily
                font.variableAxes: Theme?.sansAxes ?? ({})
                font.pixelSize: 11
                font.weight: Theme?.fontWeightDemiBold ?? Font.DemiBold
                color: root.isVisibleInBar ? (Theme?.on_surface ?? "#ffffff") : (Theme?.on_surface_variant ?? "#888888")
                elide: Text.ElideRight
                Layout.fillWidth: true
            }

            Text {
                text: root.blockCategory
                font.family: Theme?.fontFamily
                font.variableAxes: Theme?.sansAxes ?? ({})
                font.weight: Theme?.fontWeightRegular ?? Font.Normal
                font.pixelSize: 9
                color: Theme?.on_surface_variant ?? "#888888"
            }
        }

        // Action controls
        RowLayout {
            spacing: 3
            opacity: blockMouse.containsMouse ? 1.0 : 0.75

            // Shift Left
            Rectangle {
                visible: root.zoneId === "center" || root.zoneId === "right"
                Layout.preferredWidth: 24
                Layout.preferredHeight: 24
                radius: root.isSharp ? 0 : Math.min(Math.round(height / 2), root.chipRadius)
                readonly property color btnBase: (Theme?.isGlass || Theme?.isOled) ? (Theme?.surface_container_low ?? "#191d17") : Theme.tonalSurface(3)
                color: shiftLMouse.pressed ? Theme.statePress(btnBase, Theme.on_surface) : (shiftLMouse.containsMouse ? Theme.stateHover(btnBase, Theme.on_surface) : btnBase)
                border.width: (shiftLMouse.containsMouse || Theme?.isOutlined) ? 1 : 0
                border.color: Theme?.outline_variant ?? "#43483e"

                Behavior on color { ColorAnimation { duration: Theme?.effectsFastDuration ?? 150; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme?.motionEffectsFast ?? [0.31, 0.94, 0.34, 1.0, 1.0, 1.0] } }

                Text {
                    anchors.centerIn: parent
                    text: Theme?.iconChevronLeft ?? "<"
                    font.family: Theme?.fontIcon
                    font.variableAxes: Theme?.iconAxes ?? ({})
                    font.pixelSize: Theme?.isTextIconSet ? 9 : 12
                    color: Theme?.on_surface ?? "#ffffff"
                }

                MouseArea {
                    id: shiftLMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.shiftZoneRequested(root.zoneId === "right" ? "center" : "left")
                }
            }

            // Move Up
            Rectangle {
                visible: root.index > 0
                Layout.preferredWidth: 24
                Layout.preferredHeight: 24
                radius: root.isSharp ? 0 : Math.min(Math.round(height / 2), root.chipRadius)
                readonly property color btnBase: (Theme?.isGlass || Theme?.isOled) ? (Theme?.surface_container_low ?? "#191d17") : Theme.tonalSurface(3)
                color: upMouse.pressed ? Theme.statePress(btnBase, Theme.on_surface) : (upMouse.containsMouse ? Theme.stateHover(btnBase, Theme.on_surface) : btnBase)
                border.width: (upMouse.containsMouse || Theme?.isOutlined) ? 1 : 0
                border.color: Theme?.outline_variant ?? "#43483e"

                Behavior on color { ColorAnimation { duration: Theme?.effectsFastDuration ?? 150; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme?.motionEffectsFast ?? [0.31, 0.94, 0.34, 1.0, 1.0, 1.0] } }

                Text {
                    anchors.centerIn: parent
                    text: Theme?.iconChevronUp ?? "^"
                    font.family: Theme?.fontIcon
                    font.variableAxes: Theme?.iconAxes ?? ({})
                    font.pixelSize: Theme?.isTextIconSet ? 9 : 12
                    color: Theme?.on_surface ?? "#ffffff"
                }

                MouseArea {
                    id: upMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.moveStepRequested(-1)
                }
            }

            // Move Down
            Rectangle {
                Layout.preferredWidth: 24
                Layout.preferredHeight: 24
                radius: root.isSharp ? 0 : Math.min(Math.round(height / 2), root.chipRadius)
                readonly property color btnBase: (Theme?.isGlass || Theme?.isOled) ? (Theme?.surface_container_low ?? "#191d17") : Theme.tonalSurface(3)
                color: downMouse.pressed ? Theme.statePress(btnBase, Theme.on_surface) : (downMouse.containsMouse ? Theme.stateHover(btnBase, Theme.on_surface) : btnBase)
                border.width: (downMouse.containsMouse || Theme?.isOutlined) ? 1 : 0
                border.color: Theme?.outline_variant ?? "#43483e"

                Behavior on color { ColorAnimation { duration: Theme?.effectsFastDuration ?? 150; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme?.motionEffectsFast ?? [0.31, 0.94, 0.34, 1.0, 1.0, 1.0] } }

                Text {
                    anchors.centerIn: parent
                    text: Theme?.iconChevronDown ?? "v"
                    font.family: Theme?.fontIcon
                    font.variableAxes: Theme?.iconAxes ?? ({})
                    font.pixelSize: Theme?.isTextIconSet ? 9 : 12
                    color: Theme?.on_surface ?? "#ffffff"
                }

                MouseArea {
                    id: downMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.moveStepRequested(1)
                }
            }

            // Shift Right
            Rectangle {
                visible: root.zoneId === "left" || root.zoneId === "center"
                Layout.preferredWidth: 24
                Layout.preferredHeight: 24
                radius: root.isSharp ? 0 : Math.min(Math.round(height / 2), root.chipRadius)
                readonly property color btnBase: (Theme?.isGlass || Theme?.isOled) ? (Theme?.surface_container_low ?? "#191d17") : Theme.tonalSurface(3)
                color: shiftRMouse.pressed ? Theme.statePress(btnBase, Theme.on_surface) : (shiftRMouse.containsMouse ? Theme.stateHover(btnBase, Theme.on_surface) : btnBase)
                border.width: (shiftRMouse.containsMouse || Theme?.isOutlined) ? 1 : 0
                border.color: Theme?.outline_variant ?? "#43483e"

                Behavior on color { ColorAnimation { duration: Theme?.effectsFastDuration ?? 150; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme?.motionEffectsFast ?? [0.31, 0.94, 0.34, 1.0, 1.0, 1.0] } }

                Text {
                    anchors.centerIn: parent
                    text: Theme?.iconChevronRight ?? ">"
                    font.family: Theme?.fontIcon
                    font.variableAxes: Theme?.iconAxes ?? ({})
                    font.pixelSize: Theme?.isTextIconSet ? 9 : 12
                    color: Theme?.on_surface ?? "#ffffff"
                }

                MouseArea {
                    id: shiftRMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.shiftZoneRequested(root.zoneId === "left" ? "center" : "right")
                }
            }

            // Eye visibility toggle
            Rectangle {
                Layout.preferredWidth: Theme?.isTextIconSet ? Math.max(24, eyeTxt.implicitWidth + 12) : 24
                Layout.preferredHeight: 24
                radius: root.isSharp ? 0 : Math.min(Math.round(height / 2), root.chipRadius)
                readonly property color btnBase: root.isVisibleInBar
                    ? ((Theme?.isGlass || Theme?.isOled) ? (Theme?.surface_container_low ?? "#191d17") : Theme.tonalSurface(3))
                    : Theme.error_overlay
                color: eyeMouse.pressed
                    ? Theme.statePress(btnBase, root.isVisibleInBar ? Theme.on_surface : Theme.error)
                    : (eyeMouse.containsMouse ? Theme.stateHover(btnBase, root.isVisibleInBar ? Theme.on_surface : Theme.error) : btnBase)
                border.width: (!root.isVisibleInBar || eyeMouse.containsMouse || Theme?.isOutlined) ? 1 : 0
                border.color: root.isVisibleInBar ? (Theme?.outline_variant ?? "#43483e") : (Theme?.error ?? "#ffb4ab")

                Behavior on color { ColorAnimation { duration: Theme?.effectsFastDuration ?? 150; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme?.motionEffectsFast ?? [0.31, 0.94, 0.34, 1.0, 1.0, 1.0] } }

                Text {
                    id: eyeTxt
                    anchors.centerIn: parent
                    text: root.isVisibleInBar ? (Theme?.iconEye ?? "\uE8F4") : (Theme?.iconEyeOff ?? "\uE8F5")
                    font.family: Theme?.fontIcon
                    font.variableAxes: Theme?.iconAxes ?? ({})
                    font.pixelSize: Theme?.isTextIconSet ? 9 : 12
                    color: root.isVisibleInBar ? (Theme?.on_surface ?? "#ffffff") : (Theme?.error ?? "#ffb4ab")
                }

                MouseArea {
                    id: eyeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.visibilityToggled()
                }
            }

            // Remove / detach
            Rectangle {
                Layout.preferredWidth: 24
                Layout.preferredHeight: 24
                radius: root.isSharp ? 0 : Math.min(Math.round(height / 2), root.chipRadius)
                readonly property color btnBase: (Theme?.isGlass || Theme?.isOled) ? (Theme?.surface_container_low ?? "#191d17") : Theme.tonalSurface(3)
                color: rmMouse.containsMouse ? (Theme?.error_container ?? "#93000a") : btnBase
                border.width: (rmMouse.containsMouse || Theme?.isOutlined) ? 1 : 0
                border.color: rmMouse.containsMouse ? (Theme?.error ?? "#ffb4ab") : (Theme?.outline_variant ?? "#43483e")

                Behavior on color { ColorAnimation { duration: Theme?.effectsFastDuration ?? 150; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme?.motionEffectsFast ?? [0.31, 0.94, 0.34, 1.0, 1.0, 1.0] } }

                Text {
                    anchors.centerIn: parent
                    text: Theme?.iconClose ?? "x"
                    font.family: Theme?.fontIcon
                    font.variableAxes: Theme?.iconAxes ?? ({})
                    font.pixelSize: Theme?.isTextIconSet ? 9 : 11
                    color: rmMouse.containsMouse ? (Theme?.on_error_container ?? "#ffffff") : (Theme?.on_surface_variant ?? "#888888")
                }

                MouseArea {
                    id: rmMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.removeRequested()
                }
            }
        }
    }
}
