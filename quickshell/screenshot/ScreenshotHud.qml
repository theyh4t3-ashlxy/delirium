import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import ".."
import "../controls"

PanelWindow {
    id: hudRoot

    required property var modelData
    screen: modelData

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
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    readonly property bool isTargetMonitor: {
        let cap = ScreenshotService.lastCapture;
        if (ScreenshotService.hudMode === "capture" && cap && cap.screenName) {
            return cap.screenName === hudRoot.screen.name;
        }
        let focused = ScreenshotService.getFocusedScreen ? ScreenshotService.getFocusedScreen() : null;
        return !focused || focused.name === hudRoot.screen.name;
    }

    readonly property bool activeOnScreen: ScreenshotService.hudVisible && isTargetMonitor
    visible: activeOnScreen || hudCard.opacity > 0.01

    mask: Region {
        item: activeOnScreen ? hudCard : null
    }

    readonly property string barPos: (Settings?.barPosition ?? "top").toLowerCase()
    readonly property bool barBottom: barPos === "bottom"
    readonly property int barOffset: Theme.barHeight + ((Settings?.barFloating ?? false) ? ((Settings?.barMargin ?? 0) > 0 ? Settings.barMargin : 8) + 8 : 8)

    property bool justCopied: false
    property int remainingMs: 5200
    readonly property int totalDurationMs: {
        if (ScreenshotService.hudMode === "capture") return 5600;
        if (ScreenshotService.hudMode === "scan") return 8500;
        return 3200;
    }

    Timer {
        id: copiedFlashTimer
        interval: 1200
        onTriggered: hudRoot.justCopied = false
    }

    Timer {
        id: hudTickTimer
        interval: 80
        repeat: true
        running: hudRoot.activeOnScreen && !cardHoverMouse.containsMouse && !btnAreaGuard
        onTriggered: {
            hudRoot.remainingMs -= interval;
            if (hudRoot.remainingMs <= 0) {
                ScreenshotService.dismissHud();
            }
        }
    }

    property bool btnAreaGuard: false

    Connections {
        target: ScreenshotService
        function onHudVisibleChanged() {
            if (ScreenshotService.hudVisible) {
                hudRoot.justCopied = false;
                hudRoot.remainingMs = hudRoot.totalDurationMs;
            }
        }
        function onLastCaptureChanged() {
            hudRoot.justCopied = false;
            hudRoot.remainingMs = hudRoot.totalDurationMs;
        }
        function onPickedColorHexChanged() {
            hudRoot.remainingMs = hudRoot.totalDurationMs;
        }
        function onHudScanTextChanged() {
            hudRoot.justCopied = false;
            hudRoot.remainingMs = hudRoot.totalDurationMs;
        }
        function onHudModeChanged() {
            hudRoot.remainingMs = hudRoot.totalDurationMs;
        }
    }

    readonly property bool isSharp: Theme.widgetRadius <= 0
    readonly property int hudR: Theme.popupRadius <= 0 ? 0 : Theme.radiusLg
    readonly property int innerFrameR: isSharp ? 0 : Math.max(Theme.radiusSm, Theme.innerRadius(hudR, 10))
    readonly property int chipOuterR: isSharp ? 0 : 14
    readonly property int chipInnerR: isSharp ? 0 : Theme.connectedInnerRadius

    component HudActionChip: Rectangle {
        id: chip
        property string icon: ""
        property string label: ""
        property bool accent: false
        property bool danger: false
        property bool connected: false
        property bool isFirst: true
        property bool isLast: true
        signal clicked()

        readonly property real leftCap: (!connected || isFirst || accent || chipMouse.containsMouse || chipMouse.pressed) ? hudRoot.chipOuterR : hudRoot.chipInnerR
        readonly property real rightCap: (!connected || isLast || accent || chipMouse.containsMouse || chipMouse.pressed) ? hudRoot.chipOuterR : hudRoot.chipInnerR

        height: 28
        implicitWidth: chipRow.implicitWidth + (label !== "" ? 14 : 10)
        topLeftRadius: leftCap
        bottomLeftRadius: leftCap
        topRightRadius: rightCap
        bottomRightRadius: rightCap
        color: {
            if (chipMouse.pressed) return danger ? Theme.error : Theme.primary;
            if (chipMouse.containsMouse) return danger ? Theme.error_overlay : (accent ? Theme.stateHover(Theme.primary_overlay, Theme.primary) : Theme.tonalSurface(4));
            return accent ? Theme.primary_overlay : (Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(3));
        }
        border.width: (chipMouse.containsMouse || accent || Theme.isOutlined) ? 1 : 0
        border.color: {
            if (chipMouse.containsMouse) return danger ? Theme.error : Theme.primary;
            if (accent) return Theme.alpha(Theme.primary, 0.55);
            return Theme.isOutlined ? Theme.widgetBorder : "transparent";
        }

        Behavior on topLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on topRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on bottomRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

        RowLayout {
            id: chipRow
            anchors.centerIn: parent
            spacing: 4

            Text {
                visible: chip.icon !== ""
                text: chip.icon
                font.family: Theme.fontIcon
                font.variableAxes: Theme.iconAxes
                font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
                color: chipMouse.pressed
                    ? (chip.danger ? Theme.on_error : Theme.on_primary)
                    : (chip.danger ? Theme.error : (chip.accent || chipMouse.containsMouse ? Theme.primary : Theme.on_surface))
            }

            Text {
                visible: chip.label !== ""
                text: chip.label
                font.family: Theme.fontFamily
                font.variableAxes: Theme.sansAxes
                font.pixelSize: Theme.fontSizeXs
                font.weight: chip.accent ? Theme.fontWeightBold : Theme.fontWeightMedium
                color: chipMouse.pressed
                    ? (chip.danger ? Theme.on_error : Theme.on_primary)
                    : (chip.danger ? Theme.error : (chip.accent || chipMouse.containsMouse ? Theme.primary : Theme.on_surface))
            }
        }

        MouseArea {
            id: chipMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: hudRoot.btnAreaGuard = true
            onExited: hudRoot.btnAreaGuard = false
            onClicked: chip.clicked()
        }
    }

    Rectangle {
        id: hudCard
        readonly property var cap: ScreenshotService.lastCapture
        readonly property bool isCaptureMode: ScreenshotService.hudMode === "capture" && cap !== null
        readonly property bool isColorMode: ScreenshotService.hudMode === "color"
        readonly property bool isScanMode: ScreenshotService.hudMode === "scan"

        width: (isCaptureMode || isScanMode) ? 436 : 296
        height: contentCol.implicitHeight + 22
        radius: hudRoot.hudR
        color: Theme.popupBg
        border.color: Theme.isOutlined ? Theme.popupBorderColor : (Theme.isGlass ? Theme.glassBorder : "transparent")
        border.width: (Theme.isOutlined || Theme.isGlass) ? Theme.popupBorderWidth : 0
        clip: true

        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 18
        anchors.bottomMargin: hudRoot.barBottom ? (hudRoot.barOffset + 12) : 20

        opacity: hudRoot.activeOnScreen ? 1.0 : 0.0
        scale: hudRoot.activeOnScreen ? 1.0 : 0.94
        transformOrigin: Item.BottomRight

        transform: Translate {
            y: hudRoot.activeOnScreen ? 0 : 14
            Behavior on y { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        }

        Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
        Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }

        MouseArea {
            id: cardHoverMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.MiddleButton | Qt.RightButton
            onClicked: (mouse) => {
                if (mouse.button === Qt.MiddleButton || mouse.button === Qt.RightButton) {
                    ScreenshotService.dismissHud();
                }
            }
        }

        ColumnLayout {
            id: contentCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            spacing: 9

            // capture mode body
            RowLayout {
                visible: hudCard.isCaptureMode
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 88
                    Layout.preferredHeight: 60
                    radius: hudRoot.innerFrameR
                    color: Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(2)
                    border.color: thumbMouse.containsMouse ? Theme.primary : (Theme.isOutlined ? Theme.outline_variant : "transparent")
                    border.width: (thumbMouse.containsMouse || Theme.isOutlined) ? 1 : 0
                    clip: true

                    Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                    Image {
                        anchors.fill: parent
                        source: hudCard.cap && (hudCard.cap.previewPath || hudCard.cap.destPath)
                            ? ("file://" + (hudCard.cap.previewPath || hudCard.cap.destPath))
                            : ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        smooth: true
                        cache: false
                        scale: thumbMouse.containsMouse ? 1.04 : 1.0

                        Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    }

                    MouseArea {
                        id: thumbMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: hudRoot.btnAreaGuard = true
                        onExited: hudRoot.btnAreaGuard = false
                        onClicked: {
                            let target = hudCard.cap?.destPath || hudCard.cap?.previewPath;
                            if (target) Quickshell.execDetached(["xdg-open", "--", target]);
                            ScreenshotService.dismissHud();
                        }
                    }
                }

                ColumnLayout {
                    id: metaCol
                    Layout.fillWidth: true
                    spacing: 3

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            text: hudRoot.justCopied
                                ? "copied to clipboard"
                                : (hudCard.cap?.prettified ? "prettified capture" : "screenshot ready")
                            font.family: Theme.fontDisplay
                            font.variableAxes: Theme.displayAxes
                            font.pixelSize: Theme.fontSizeSm
                            font.weight: Theme.fontWeightBold
                            color: hudRoot.justCopied ? Theme.primary : Theme.on_surface
                            Layout.fillWidth: true
                        }

                        IconButton {
                            icon: Theme.iconClose
                            iconSize: 12
                            implicitWidth: 22
                            implicitHeight: 22
                            onClicked: ScreenshotService.dismissHud()
                        }
                    }

                    Rectangle {
                        height: 18
                        implicitWidth: Math.min(metaCol.width, metaTxt.implicitWidth + 10)
                        radius: hudRoot.isSharp ? 0 : 9
                        color: Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(2)

                        Text {
                            id: metaTxt
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, metaCol.width - 10)
                            text: {
                                if (!hudCard.cap) return "";
                                let dims = hudCard.cap.width + " × " + hudCard.cap.height;
                                let fmt = String(hudCard.cap.format || "png").toUpperCase();
                                let sz = hudCard.cap.sizeText ? (" • " + hudCard.cap.sizeText) : "";
                                let clipState = hudCard.cap.saved ? "saved + clip" : "clipboard only";
                                return dims + " • " + fmt + sz + " • " + clipState;
                            }
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.pixelSize: 10
                            color: Theme.on_surface_variant
                            elide: Text.ElideRight
                        }
                    }
                }
            }

            // connected action strip matching ScreenshotActions aesthetic
            RowLayout {
                visible: hudCard.isCaptureMode
                Layout.fillWidth: true
                spacing: 6

                RowLayout {
                    spacing: Theme.connectedGap

                    HudActionChip {
                        icon: Theme.iconEdit
                        label: "annotate"
                        accent: true
                        connected: true
                        isFirst: true
                        isLast: false
                        onClicked: {
                            let p = hudCard.cap?.destPath || hudCard.cap?.previewPath;
                            if (p) ScreenshotService.editFile(p);
                        }
                    }

                    HudActionChip {
                        visible: !(hudCard.cap?.prettified ?? false)
                        icon: Theme.iconFrame
                        label: "prettify"
                        connected: true
                        isFirst: false
                        isLast: false
                        onClicked: {
                            let p = hudCard.cap?.destPath || hudCard.cap?.previewPath;
                            if (p) ScreenshotService.runQuickPrettify(p);
                        }
                    }

                    HudActionChip {
                        icon: Theme.iconPin
                        label: "pin"
                        connected: true
                        isFirst: Boolean(hudCard.cap?.prettified)
                        isLast: false
                        onClicked: {
                            ScreenshotService.pinLast();
                            ScreenshotService.dismissHud();
                        }
                    }

                    HudActionChip {
                        icon: Theme.iconCopy
                        label: hudRoot.justCopied ? "copied" : "copy"
                        connected: true
                        isFirst: false
                        isLast: false
                        onClicked: {
                            let p = hudCard.cap?.previewPath || hudCard.cap?.destPath;
                            if (p) {
                                Quickshell.execDetached(["python3", ScreenshotService.scriptPath, "copy", p]);
                                hudRoot.justCopied = true;
                                copiedFlashTimer.restart();
                            }
                        }
                    }

                    HudActionChip {
                        icon: Theme.iconText
                        label: "ocr"
                        connected: true
                        isFirst: false
                        isLast: false
                        onClicked: {
                            let p = hudCard.cap?.previewPath || hudCard.cap?.destPath;
                            if (p) ScreenshotService.submitScan(p, "ocr", false);
                        }
                    }

                    HudActionChip {
                        icon: Theme.iconQr
                        label: "qr"
                        connected: true
                        isFirst: false
                        isLast: true
                        onClicked: {
                            let p = hudCard.cap?.previewPath || hudCard.cap?.destPath;
                            if (p) ScreenshotService.submitScan(p, "qr", false);
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                HudActionChip {
                    visible: Boolean(hudCard.cap?.saved && hudCard.cap?.destPath)
                    icon: Theme.iconTrash
                    danger: true
                    onClicked: {
                        let p = hudCard.cap?.destPath;
                        if (p) {
                            Quickshell.execDetached(["rm", "-f", "--", p]);
                            ScreenshotService.captureCompleted({});
                        }
                        ScreenshotService.dismissHud();
                    }
                }
            }

            // picked color mode body
            RowLayout {
                visible: hudCard.isColorMode
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    radius: hudRoot.innerFrameR
                    color: ScreenshotService.pickedColorHex || Theme.primary
                    border.color: Theme.isOutlined ? Theme.outline_variant : "transparent"
                    border.width: Theme.isOutlined ? 1 : 0
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: ScreenshotService.pickedColorHex
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeMd
                        font.weight: Theme.monoWeightBold
                        color: Theme.primary
                    }

                    Text {
                        text: "color copied to clipboard"
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.pixelSize: 10
                        color: Theme.on_surface_variant
                    }
                }

                IconButton {
                    icon: Theme.iconClose
                    iconSize: 12
                    implicitWidth: 22
                    implicitHeight: 22
                    onClicked: ScreenshotService.dismissHud()
                }
            }

            // ocr / qr scan result mode body
            ColumnLayout {
                visible: hudCard.isScanMode
                Layout.fillWidth: true
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: ScreenshotService.hudScanKind === "qr" ? Theme.iconQr : Theme.iconText
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.fontSizeMd
                        color: Theme.primary
                    }

                    Text {
                        text: ScreenshotService.hudScanKind === "qr" ? "qr decoded & copied" : "ocr text copied"
                        font.family: Theme.fontDisplay
                        font.variableAxes: Theme.displayAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Theme.fontWeightBold
                        color: Theme.on_surface
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        spacing: Theme.connectedGap

                        HudActionChip {
                            visible: ScreenshotService.hudScanUrl !== ""
                            icon: Theme.iconExternalLink
                            label: "open url"
                            accent: true
                            connected: true
                            isFirst: true
                            isLast: false
                            onClicked: {
                                let url = String(ScreenshotService.hudScanUrl || "").trim();
                                if (/^(https?:\/\/|mailto:)/i.test(url)) {
                                    Quickshell.execDetached(["xdg-open", "--", url]);
                                }
                                ScreenshotService.dismissHud();
                            }
                        }

                        HudActionChip {
                            icon: Theme.iconCopy
                            label: hudRoot.justCopied ? "copied" : "copy"
                            connected: ScreenshotService.hudScanUrl !== ""
                            isFirst: false
                            isLast: true
                            onClicked: {
                                ScreenshotService.copyText(ScreenshotService.hudScanText);
                                hudRoot.justCopied = true;
                                copiedFlashTimer.restart();
                            }
                        }
                    }

                    IconButton {
                        icon: Theme.iconClose
                        iconSize: 12
                        implicitWidth: 22
                        implicitHeight: 22
                        onClicked: ScreenshotService.dismissHud()
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: Math.min(84, scanTxt.implicitHeight + 14)
                    radius: hudRoot.innerFrameR
                    color: Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(2)
                    border.color: Theme.isOutlined ? Theme.outline_variant : "transparent"
                    border.width: Theme.isOutlined ? 1 : 0

                    Text {
                        id: scanTxt
                        anchors.fill: parent
                        anchors.margins: 7
                        text: ScreenshotService.hudScanText
                        textFormat: Text.PlainText
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: 10
                        color: Theme.on_surface
                        wrapMode: Text.WrapAnywhere
                        maximumLineCount: 4
                        elide: Text.ElideRight
                    }
                }
            }

            // message fallback mode body
            RowLayout {
                visible: !hudCard.isCaptureMode && !hudCard.isColorMode && !hudCard.isScanMode
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: Theme.iconScreenshot
                    font.family: Theme.fontIcon
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: Theme.fontSizeMd
                    color: Theme.primary
                }

                Text {
                    text: ScreenshotService.hudMessage
                    textFormat: Text.PlainText
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.pixelSize: Theme.fontSizeXs
                    color: Theme.on_surface
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }

                IconButton {
                    icon: Theme.iconClose
                    iconSize: 12
                    implicitWidth: 22
                    implicitHeight: 22
                    onClicked: ScreenshotService.dismissHud()
                }
            }
        }

        // smooth pill-capped timeout countdown bar
        Rectangle {
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            height: 3
            radius: hudRoot.isSharp ? 0 : 2
            width: Math.max(0, Math.min(parent.width, parent.width * (hudRoot.remainingMs / Math.max(1, hudRoot.totalDurationMs))))
            color: Theme.primary
            opacity: 0.85

            Behavior on width {
                enabled: hudRoot.activeOnScreen && hudRoot.remainingMs < hudRoot.totalDurationMs
                NumberAnimation { duration: 80; easing.type: Easing.Linear }
            }
        }
    }
}
