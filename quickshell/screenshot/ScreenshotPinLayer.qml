import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import ".."
import "../controls"

PanelWindow {
    id: pinRoot

    required property var modelData
    readonly property var pinData: modelData

    screen: {
        let screens = Quickshell.screens || [];
        for (let i = 0; i < screens.length; i++) {
            if (screens[i].name === pinData.screenName) return screens[i];
        }
        return ScreenshotService.getFocusedScreen ? (ScreenshotService.getFocusedScreen() || screens[0]) : screens[0];
    }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"
    focusable: false
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "quickshell:screenshot"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    mask: Region {
        item: pinCard
    }

    readonly property real cardScale: Math.max(0.35, Math.min(3.0, Number(pinData.scale ?? 1.0)))
    readonly property real baseW: Math.max(120, Number(pinData.width ?? 420))
    readonly property real baseH: Math.max(80, Number(pinData.height ?? 280))
    readonly property real targetW: Math.max(120, Math.min(pinRoot.width - 24, Math.round(baseW * cardScale)))
    readonly property real targetH: Math.max(80, Math.min(pinRoot.height - 24, Math.round(baseH * cardScale)))

    property real cardX: pinData.x >= 0
        ? pinData.x
        : Math.max(20, Math.round((pinRoot.width - targetW) / 2))
    property real cardY: pinData.y >= 0
        ? pinData.y
        : Math.max(48, Math.round((pinRoot.height - targetH) / 2))

    property bool justCopied: false
    readonly property bool isSharp: Theme.widgetRadius <= 0
    readonly property int frameR: isSharp ? 0 : Theme.radiusMd
    readonly property int barR: isSharp ? 0 : 15
    readonly property int btnOuterR: isSharp ? 0 : Math.max(Theme.radiusSm, Theme.innerRadius(barR, 3))
    readonly property int btnInnerR: isSharp ? 0 : Math.min(btnOuterR, Math.max(5, Theme.connectedInnerRadius))
    readonly property bool showControls: dragMouse.containsMouse || toolbarHover.containsMouse || ctrlFocusGuard > 0
    property int ctrlFocusGuard: 0

    function safeFileUrl(rawPath) {
        let p = String(rawPath || "").trim();
        if (!p) return "";
        if (typeof ScreenshotService !== "undefined" && ScreenshotService?.validateImagePath) {
            let valid = ScreenshotService.validateImagePath(p);
            if (!valid) return "";
            p = valid;
        }
        return "file://" + p.split("/").map(encodeURIComponent).join("/");
    }

    Timer {
        id: copyTimer
        interval: 1000
        onTriggered: pinRoot.justCopied = false
    }

    component PinCtrlBtn: Rectangle {
        id: ctrl
        property string icon: ""
        property string label: ""
        property bool danger: false
        property bool isFirst: false
        property bool isLast: false
        signal clicked()

        readonly property real leftCap: isFirst ? pinRoot.btnOuterR : pinRoot.btnInnerR
        readonly property real rightCap: isLast ? pinRoot.btnOuterR : pinRoot.btnInnerR

        height: 24
        implicitWidth: row.implicitWidth + (label !== "" ? 12 : 9)
        topLeftRadius: leftCap
        bottomLeftRadius: leftCap
        topRightRadius: rightCap
        bottomRightRadius: rightCap
        color: {
            if (m.pressed) return danger ? Theme.error : Theme.primary;
            if (m.containsMouse) return danger ? Theme.error_overlay : Theme.primary_overlay;
            return Theme.alpha(Theme.tonalSurface(2), 0.72);
        }
        border.width: (m.containsMouse || Theme.isOutlined) ? 1 : 0
        border.color: m.containsMouse ? (danger ? Theme.error : Theme.primary) : (Theme.isOutlined ? Theme.outline_variant : "transparent")

        Behavior on topLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on topRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on bottomRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: 3

            Text {
                visible: ctrl.icon !== ""
                text: ctrl.icon
                font.family: Theme.fontIcon
                font.variableAxes: Theme.iconAxes
                font.pixelSize: 11
                color: m.pressed ? (ctrl.danger ? Theme.on_error : Theme.on_primary) : (ctrl.danger ? Theme.error : (m.containsMouse ? Theme.primary : Theme.on_surface))
            }

            Text {
                visible: ctrl.label !== ""
                text: ctrl.label
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.pixelSize: 9
                font.weight: Theme.monoWeightBold
                color: m.pressed ? (ctrl.danger ? Theme.on_error : Theme.on_primary) : (ctrl.danger ? Theme.error : (m.containsMouse ? Theme.primary : Theme.on_surface))
            }
        }

        MouseArea {
            id: m
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: pinRoot.ctrlFocusGuard += 1
            onExited: pinRoot.ctrlFocusGuard = Math.max(0, pinRoot.ctrlFocusGuard - 1)
            onClicked: ctrl.clicked()
        }
    }

    ClippingRectangle {
        id: pinCard
        x: Math.max(4, Math.min(pinRoot.width - width - 4, pinRoot.cardX))
        y: Math.max(4, Math.min(pinRoot.height - height - 4, pinRoot.cardY))
        width: pinRoot.targetW
        height: pinRoot.targetH
        radius: pinRoot.frameR
        color: Theme.surface_container_lowest
        border.width: (pinRoot.showControls || dragMouse.pressed || Theme.isOutlined) ? (dragMouse.pressed ? 2 : 1) : 0
        border.color: (pinRoot.showControls || dragMouse.pressed) ? Theme.primary : (Theme.isOutlined ? Theme.outline_variant : "transparent")
        opacity: Number(pinData.opacity ?? 1.0)

        Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

        Image {
            anchors.fill: parent
            anchors.margins: pinCard.border.width
            source: pinRoot.safeFileUrl(pinData.path)
            fillMode: Image.PreserveAspectFit
            smooth: true
            cache: false
        }

        // full-card drag + scroll-to-zoom + middle-click close
        MouseArea {
            id: dragMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor

            property real pressOriginX: 0
            property real pressOriginY: 0
            property real startCardX: 0
            property real startCardY: 0

            onPressed: (mouse) => {
                if (mouse.button === Qt.MiddleButton) {
                    ScreenshotService.unpin(pinData.id);
                    return;
                }
                if (mouse.button === Qt.RightButton) {
                    let cur = Number(pinData.opacity ?? 1.0);
                    let nxt = cur > 0.85 ? 0.72 : (cur > 0.55 ? 0.42 : 1.0);
                    ScreenshotService.updatePin(pinData.id, { opacity: nxt });
                    return;
                }
                pressOriginX = pinCard.x + mouse.x;
                pressOriginY = pinCard.y + mouse.y;
                startCardX = pinCard.x;
                startCardY = pinCard.y;
            }

            onPositionChanged: (mouse) => {
                if (!(mouse.buttons & Qt.LeftButton)) return;
                let gx = pinCard.x + mouse.x;
                let gy = pinCard.y + mouse.y;
                let nx = startCardX + (gx - pressOriginX);
                let ny = startCardY + (gy - pressOriginY);
                pinRoot.cardX = Math.max(4, Math.min(pinRoot.width - pinCard.width - 4, nx));
                pinRoot.cardY = Math.max(4, Math.min(pinRoot.height - pinCard.height - 4, ny));
            }

            onReleased: (mouse) => {
                if (mouse.button === Qt.LeftButton) {
                    ScreenshotService.updatePin(pinData.id, { x: pinRoot.cardX, y: pinRoot.cardY });
                }
            }

            onWheel: (wheel) => {
                let delta = wheel.angleDelta.y > 0 ? 0.1 : -0.1;
                let nxt = Math.max(0.35, Math.min(3.0, Math.round((pinRoot.cardScale + delta) * 100) / 100));
                ScreenshotService.updatePin(pinData.id, { scale: nxt, x: pinCard.x, y: pinCard.y });
            }
        }

        // floating hover toolbar with expressive spatial reveal & connected pills
        Rectangle {
            id: pinToolbar
            visible: opacity > 0.01
            opacity: pinRoot.showControls ? 1.0 : 0.0
            scale: pinRoot.showControls ? 1.0 : 0.90
            transformOrigin: Item.TopRight
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 8
            height: 30
            implicitWidth: ctrlRow.implicitWidth + 6
            radius: pinRoot.barR
            color: Theme.alpha(Theme.surface_container_highest, 0.92)
            border.color: Theme.isOutlined ? Theme.outline_variant : (Theme.isGlass ? Theme.glassBorder : "transparent")
            border.width: (Theme.isOutlined || Theme.isGlass) ? 1 : 0
            z: 5

            Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
            Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }

            MouseArea {
                id: toolbarHover
                anchors.fill: parent
                hoverEnabled: true
                z: -1
            }

            RowLayout {
                id: ctrlRow
                anchors.centerIn: parent
                spacing: Theme.connectedGap

                PinCtrlBtn {
                    isFirst: true
                    label: Math.round(pinRoot.cardScale * 100) + "%"
                    onClicked: ScreenshotService.updatePin(pinData.id, { scale: 1.0 })
                }

                PinCtrlBtn {
                    icon: Theme.iconEye
                    label: Math.round(Number(pinData.opacity ?? 1.0) * 100) + "%"
                    onClicked: {
                        let cur = Number(pinData.opacity ?? 1.0);
                        let nxt = cur > 0.85 ? 0.72 : (cur > 0.55 ? 0.42 : 1.0);
                        ScreenshotService.updatePin(pinData.id, { opacity: nxt });
                    }
                }

                PinCtrlBtn {
                    icon: Theme.iconCopy
                    label: pinRoot.justCopied ? "ok" : ""
                    onClicked: {
                        Quickshell.execDetached(["python3", ScreenshotService.scriptPath, "copy", pinData.path]);
                        pinRoot.justCopied = true;
                        copyTimer.restart();
                    }
                }

                PinCtrlBtn {
                    icon: Theme.iconEdit
                    onClicked: ScreenshotService.editFile(pinData.path)
                }

                PinCtrlBtn {
                    icon: Theme.iconFrame
                    onClicked: ScreenshotService.runQuickPrettify(pinData.path)
                }

                PinCtrlBtn {
                    isLast: true
                    icon: Theme.iconClose
                    danger: true
                    onClicked: ScreenshotService.unpin(pinData.id)
                }
            }
        }
    }
}
