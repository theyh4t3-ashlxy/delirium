// LockSurfaceContent.qml — shared lockscreen visual canvas for WlSessionLockSurface and preview harnesses
import QtQuick
import QtQuick.Layouts
import ".."
import "../controls"
import "../corners"

Rectangle {
    id: screenCanvas

    property var lockRoot: null
    property var lockSurface: null
    property var lock: null
    property var peakMonitor: null

    property alias pwInput: passwordBlock.pwInput
    property alias mediaBlock: mediaBlock
    readonly property bool hasStudioInputFocus: Boolean(optionsCardLoader.item?.hasInputFocus)

    color: lockRoot ? lockRoot.uiSurfaceBase : "#0d0e12"
    clip: true

    focus: true
    Keys.forwardTo: (passwordBlock && passwordBlock.pwInput && !(lockSurface?.optionsOpen ?? false))
        ? [passwordBlock.pwInput]
        : []

    readonly property bool isDeepFocused: (lockRoot?.sharedPassword?.length ?? 0) > 0
        || (lockSurface?.optionsOpen ?? false)
        || (lockRoot?.isChecking ?? false)
    readonly property bool activeVisual: (lockSurface?.entered ?? false) && !(lockRoot?.unlocking ?? false)
    readonly property int transMs: Math.round(320 * (lockRoot?.lockAnimFactor ?? 1.0))

    opacity: activeVisual ? 1.0 : 0.0
    Behavior on opacity { NumberAnimation { duration: Math.max(90, screenCanvas.transMs); easing.type: Theme.animEasing } }

    MouseArea {
        id: bgMouseArea
        anchors.fill: parent
        z: -1
        hoverEnabled: true
        property real zenAnchorX: -1
        property real zenAnchorY: -1

        Connections {
            target: lockRoot
            function onZenModeChanged() {
                bgMouseArea.zenAnchorX = -1;
                bgMouseArea.zenAnchorY = -1;
            }
        }

        onEntered: {
            if (!lockRoot.zenMode && lockSurface?.claimSurfaceFocus) lockSurface.claimSurfaceFocus();
        }
        onPositionChanged: mouse => {
            if (!lockRoot.zenMode) {
                if (lockRoot.autoZenIdle && lockSurface?.wakeFromZen) lockSurface.wakeFromZen();
                return;
            }
            // Ignore synthetic hover-leave/enter events right after hiding UI under the pointer
            if (Date.now() - lockRoot._zenEnteredMs < 550) return;
            if (zenAnchorX < 0 || zenAnchorY < 0) {
                zenAnchorX = mouse.x;
                zenAnchorY = mouse.y;
                return;
            }
            if (Math.hypot(mouse.x - zenAnchorX, mouse.y - zenAnchorY) >= 18) {
                if (lockSurface?.wakeFromZen) lockSurface.wakeFromZen();
            }
        }
        onClicked: {
            if (lockSurface?.wakeFromZen) lockSurface.wakeFromZen();
            if (lockSurface) {
                lockSurface.optionsOpen = false;
                lockSurface.pendingPowerAction = "";
            }
            if (lockSurface?.claimSurfaceFocus) lockSurface.claimSurfaceFocus();
        }
    }

    Image {
        id: baseWall
        anchors.fill: parent
        source: {
            let wp = "";
            if (!lockRoot.wallpaperSync && lockRoot.localWallpaperOverride !== "") {
                wp = lockRoot.localWallpaperOverride;
            } else {
                wp = (typeof WallpaperService !== "undefined" ? WallpaperService?.currentWallpaperPath : "")
                    || lockRoot.localWallpaperOverride || "";
            }
            if (!wp || wp === "" || /\.(mp4|webm|mkv|mov)$/i.test(wp)) {
                wp = (typeof WallpaperService !== "undefined" ? WallpaperService?.currWallStatic : "")
                    || (lockRoot.homeDir + "/.curr_wall_static.jpg");
            }
            if (!wp) return "";
            let url = wp.startsWith("file://") ? wp : (wp.startsWith("/") ? ("file://" + wp) : "");
            return (url !== "" && lockRoot.isSafeLocalFileUrl(url)) ? url : "";
        }
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        scale: {
            if (!lockSurface.entered) {
                if (lockRoot.lockTransition === "zoom-snap") return 1.14;
                if (lockRoot.lockTransition === "curtain-fade") return 1.06;
                return 1.02;
            }
            return screenCanvas.isDeepFocused ? lockRoot.focusZoom : 1.0;
        }

        Behavior on scale {
            NumberAnimation {
                duration: Math.max(120, Math.round(420 * lockRoot.lockAnimFactor))
                easing.type: Theme.animEasing
            }
        }
    }

    Image {
        anchors.fill: parent
        source: (lockRoot.albumArtBackdrop && lockSurface.safeArtImageUrl !== "") ? lockSurface.safeArtImageUrl : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        opacity: (lockRoot.albumArtBackdrop && lockSurface.playerIsPlaying && status === Image.Ready) ? 0.55 : 0.0
        scale: screenCanvas.isDeepFocused ? (lockRoot.focusZoom + 0.08) : 1.08
        visible: opacity > 0.001

        Behavior on opacity { NumberAnimation { duration: Theme.expressiveSlow; easing.type: Theme.animEasing } }
        Behavior on scale { NumberAnimation { duration: Theme.expressiveSlow; easing.type: Theme.animEasing } }
    }

    // light/dark backdrop scrim
    Rectangle {
        anchors.fill: parent
        color: lockRoot.uiScrimColor
        opacity: {
            let base = lockRoot.scrimDim + (screenCanvas.isDeepFocused ? 0.08 : 0.0);
            if (lockRoot.isLight) return Math.min(0.96, Math.max(0.32, base + 0.14));
            return Math.min(0.96, base);
        }
        Behavior on color { ColorAnimation { duration: Theme.animSlow; easing.type: Theme.animColorEasing } }
        Behavior on opacity { NumberAnimation { duration: Theme.animSlow; easing.type: Theme.animEasing } }
    }

    // optional tactile architectural texture overlay (dots matrix or fine grid)
    Canvas {
        id: texCanvas
        anchors.fill: parent
        visible: lockRoot.backdropTexture !== "none"
        opacity: lockRoot.backdropTexOpacity
        property string curMode: lockRoot.backdropTexture
        property int texSpacing: lockRoot.backdropTexSpacing
        property color inkColor: lockRoot.uiTextPrimary
        onCurModeChanged: requestPaint()
        onTexSpacingChanged: requestPaint()
        onInkColorChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            let ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            if (curMode === "none" || width <= 0 || height <= 0) return;
            ctx.fillStyle = inkColor;
            ctx.strokeStyle = inkColor;
            if (curMode === "dots") {
                const step = Math.max(8, texSpacing);
                const off = Math.floor(step * 0.5);
                for (let y = off; y < height; y += step) {
                    for (let x = off; x < width; x += step) {
                        ctx.fillRect(x, y, 1.5, 1.5);
                    }
                }
            } else if (curMode === "grid") {
                const step = Math.max(12, texSpacing * 2);
                ctx.lineWidth = 1;
                ctx.beginPath();
                for (let x = 0; x < width; x += step) {
                    ctx.moveTo(x + 0.5, 0);
                    ctx.lineTo(x + 0.5, height);
                }
                for (let y = 0; y < height; y += step) {
                    ctx.moveTo(0, y + 0.5);
                    ctx.lineTo(width, y + 0.5);
                }
                ctx.stroke();
            }
        }
    }

    // ambient audio-reactive radial glow orbs (painted once per color/size change, animated via transform/opacity)
    Item {
        anchors.fill: parent
        visible: lockRoot.ambientOrbs
        opacity: lockSurface.entered ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: Math.max(120, Math.round(380 * lockRoot.lockAnimFactor)) } }

        Canvas {
            id: orbPrimary
            readonly property real baseSize: Math.min(parent.width, parent.height) * 0.62
            width: Math.max(64, Math.round(baseSize))
            height: width
            x: centerStage.x - width * 0.30 + Math.sin(lockRoot.wavePhase * 0.25) * 32
            y: centerStage.y - height * 0.25 + Math.cos(lockRoot.wavePhase * 0.20) * 24
            scale: (1.0 + lockSurface.liveAudioPeak * 0.22) * lockRoot.orbScale
            opacity: Math.min(1.0, ((lockRoot.isLight ? 0.90 : 0.85) + (lockSurface.liveAudioPeak * 0.15)) * lockRoot.orbOpacity)
            property color orbColor: lockSurface.artAccent
            property bool lightMode: lockRoot.isLight
            onOrbColorChanged: requestPaint()
            onLightModeChanged: requestPaint()
            onWidthChanged: requestPaint()
            onPaint: {
                let ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                if (width <= 0) return;
                let r = width * 0.5;
                let g = ctx.createRadialGradient(r, r, 0, r, r, r);
                let peak = lightMode ? 0.26 : 0.22;
                g.addColorStop(0.0, Theme.alpha(orbColor, peak));
                g.addColorStop(0.45, Theme.alpha(orbColor, peak * 0.38));
                g.addColorStop(1.0, Theme.alpha(orbColor, 0.0));
                ctx.fillStyle = g;
                ctx.fillRect(0, 0, width, height);
            }
            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutQuad } }
        }

        Canvas {
            id: orbTertiary
            readonly property real baseSize: Math.min(parent.width, parent.height) * 0.54
            width: Math.max(64, Math.round(baseSize))
            height: width
            x: centerStage.x + centerStage.width * 0.25 - Math.cos(lockRoot.wavePhase * 0.22) * 28
            y: centerStage.y + centerStage.height * 0.20 + Math.sin(lockRoot.wavePhase * 0.18) * 28
            scale: (1.0 + lockSurface.liveAudioPeak * 0.18) * lockRoot.orbScale
            opacity: Math.min(1.0, ((lockRoot.isLight ? 0.85 : 0.80) + (lockSurface.liveAudioPeak * 0.15)) * lockRoot.orbOpacity)
            property color orbColor: lockRoot.uiTertiary
            property bool lightMode: lockRoot.isLight
            onOrbColorChanged: requestPaint()
            onLightModeChanged: requestPaint()
            onWidthChanged: requestPaint()
            onPaint: {
                let ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                if (width <= 0) return;
                let r = width * 0.5;
                let g = ctx.createRadialGradient(r, r, 0, r, r, r);
                let peak = lightMode ? 0.22 : 0.18;
                g.addColorStop(0.0, Theme.alpha(orbColor, peak));
                g.addColorStop(0.45, Theme.alpha(orbColor, peak * 0.35));
                g.addColorStop(1.0, Theme.alpha(orbColor, 0.0));
                ctx.fillStyle = g;
                ctx.fillRect(0, 0, width, height);
            }
            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutQuad } }
        }
    }

    // vignette framing
    Rectangle {
        id: vigRect
        anchors.fill: parent
        visible: lockRoot.vignetteStrength > 0.01
        opacity: lockRoot.vignetteStrength

        readonly property color vigColor: lockRoot.isLight
            ? Theme.blend(Qt.rgba(0.84, 0.82, 0.88, 1.0), lockRoot.uiAccent, 0.16)
            : Theme.shadow

        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.alpha(vigRect.vigColor, lockRoot.isLight ? 0.65 : 0.75) }
            GradientStop { position: 0.22; color: "transparent" }
            GradientStop { position: 0.78; color: "transparent" }
            GradientStop { position: 1.0; color: Theme.alpha(vigRect.vigColor, lockRoot.isLight ? 0.75 : 0.85) }
        }
    }

    // alignment snap crosshairs
    Rectangle {
        visible: lockRoot.freeDragMode && stageDragMouse.pressed && lockSurface.snappedX
        width: 1
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        x: parent.width / 2
        color: Theme.alpha(lockRoot.uiAccent, 0.55)
    }
    Rectangle {
        visible: lockRoot.freeDragMode && stageDragMouse.pressed && lockSurface.snappedY
        height: 1
        anchors.left: parent.left
        anchors.right: parent.right
        y: parent.height / 2
        color: Theme.alpha(lockRoot.uiAccent, 0.55)
    }

    // top-left user session pill (modularized)
    LockSessionPill {
        root: lockRoot
        lockSurface: screenCanvas.lockSurface
        lock: screenCanvas.lock
    }

    SequentialAnimation {
        id: surpriseBurstAnim
        NumberAnimation { target: lockSurface; property: "stageBurstScale"; from: 1.0; to: 0.95; duration: 85; easing.type: Easing.OutQuad }
        NumberAnimation { target: lockSurface; property: "stageBurstScale"; from: 0.95; to: 1.0; duration: 250; easing.type: Easing.OutBack }
    }

    // subtle corner hover zone so if the user hides statusBar, they can still open the studio!
    MouseArea {
        id: cornerRevealHover
        anchors.top: parent.top
        anchors.right: parent.right
        width: 160
        height: 80
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        visible: !lockRoot.showStatusBar
    }

    // top-right hardware & studio bar (modularized)
    LockStatusBar {
        id: statusBar
        root: lockRoot
        lockSurface: screenCanvas.lockSurface
        cornerHover: cornerRevealHover
        burstAnim: surpriseBurstAnim
    }

    // main movable & reorderable stage
    Item {
        id: centerStage
        width: Math.min(lockRoot.stageWidth, Math.max(280, screenCanvas.width - 48))
        height: totalStageHeight

        readonly property var orderList: (lockRoot.stackOrder || "clock,media,password").split(",")
        readonly property int blockGap: lockRoot.stageBlockGap

        function blockHeight(name: string): real {
            if (name === "clock") return clockBlock.visible ? clockBlock.implicitHeight : 0;
            if (name === "media") return mediaBlock.visible ? mediaBlock.implicitHeight : 0;
            if (name === "password") return lockRoot.zenMode ? 0 : passwordBlock.implicitHeight;
            return 0;
        }

        function blockY(name: string): real {
            let yPos = dragHandlePill.visible ? (dragHandlePill.height + 12) : 0;
            for (let i = 0; i < orderList.length; i++) {
                let cur = orderList[i];
                if (cur === name) break;
                let h = blockHeight(cur);
                if (h > 0) yPos += h + blockGap;
            }
            return yPos;
        }

        readonly property real totalStageHeight: {
            let total = dragHandlePill.visible ? (dragHandlePill.height + 12) : 0;
            let count = 0;
            for (let i = 0; i < orderList.length; i++) {
                let h = blockHeight(orderList[i]);
                if (h > 0) {
                    total += h;
                    count++;
                }
            }
            if (count > 1) total += (count - 1) * blockGap;
            return total;
        }

        x: {
            let availW = Math.max(1, screenCanvas.width - width);
            if (lockRoot.layoutPosition === "left") return 64;
            if (lockRoot.layoutPosition === "right") return Math.max(64, screenCanvas.width - width - 64);
            if (lockRoot.layoutPosition === "custom") {
                return Math.max(24, Math.min(screenCanvas.width - width - 24, lockRoot.customNormX * availW));
            }
            return availW / 2;
        }

        y: {
            let availH = Math.max(1, screenCanvas.height - height);
            if (lockRoot.layoutPosition === "top") return 88;
            if (lockRoot.layoutPosition === "bottom") return Math.max(88, screenCanvas.height - height - 100);
            if (lockRoot.layoutPosition === "custom") {
                return Math.max(64, Math.min(screenCanvas.height - height - 88, lockRoot.customNormY * availH));
            }
            return availH / 2;
        }

        Behavior on width { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on x {
            enabled: !stageDragMouse.pressed
            NumberAnimation { duration: Theme.spatialDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialDefault }
        }
        Behavior on y {
            enabled: !stageDragMouse.pressed
            NumberAnimation { duration: Theme.spatialDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialDefault }
        }

        scale: {
            if (lockSurface.entered) return lockSurface.stageBurstScale;
            if (lockRoot.lockTransition === "zoom-snap") return 0.84;
            if (lockRoot.lockTransition === "curtain-fade") return 0.96;
            if (lockRoot.lockTransition === "hyprland") return lockRoot.unlocking ? 0.88 : 0.84;
            return 0.93;
        }
        opacity: lockSurface.entered ? 1.0 : 0.0

        transform: Translate {
            y: {
                if (lockSurface.entered) return 0;
                if (lockRoot.lockTransition === "slide-up") return 56;
                if (lockRoot.lockTransition === "editorial-stagger") return 28;
                if (lockRoot.lockTransition === "curtain-fade") return -24;
                if (lockRoot.lockTransition === "hyprland") return lockRoot.unlocking ? 10 : 20;
                return 12;
            }
            Behavior on y {
                NumberAnimation {
                    duration: lockRoot.lockTransition === "hyprland"
                        ? Math.round((lockSurface.entered ? 260 : 190) * (lockRoot.lockAnimSpeed === "hyprland" ? 1.0 : lockRoot.lockAnimFactor))
                        : Math.max(100, screenCanvas.transMs)
                    easing.type: lockRoot.lockTransition === "hyprland"
                        ? Easing.BezierSpline
                        : (lockRoot.lockTransition === "slide-up" ? Easing.OutBack : Theme.animEasingEntrance)
                    easing.bezierCurve: lockSurface.entered
                        ? (Theme?.motionHyprlandIn ?? [0.18, 0.00, 0.36, 0.99, 1.0, 1.0])
                        : (Theme?.motionHyprlandOut ?? [0.23, 0.83, 0.70, 0.99, 1.0, 1.0])
                }
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: lockRoot.lockTransition === "hyprland"
                    ? Math.round((lockSurface.entered ? 260 : 190) * (lockRoot.lockAnimSpeed === "hyprland" ? 1.0 : lockRoot.lockAnimFactor))
                    : Math.max(100, screenCanvas.transMs)
                easing.type: lockRoot.lockTransition === "hyprland"
                    ? Easing.BezierSpline
                    : (lockRoot.lockTransition === "zoom-snap" ? Easing.OutBack : Theme.animEasingEntrance)
                easing.bezierCurve: lockSurface.entered
                    ? (Theme?.motionHyprlandIn ?? [0.18, 0.00, 0.36, 0.99, 1.0, 1.0])
                    : (Theme?.motionHyprlandOut ?? [0.23, 0.83, 0.70, 0.99, 1.0, 1.0])
            }
        }
        Behavior on opacity {
            NumberAnimation {
                duration: lockRoot.lockTransition === "hyprland"
                    ? Math.round((lockSurface.entered ? 260 : 190) * (lockRoot.lockAnimSpeed === "hyprland" ? 1.0 : lockRoot.lockAnimFactor))
                    : Math.max(90, Math.round(screenCanvas.transMs * 0.8))
                easing.type: lockRoot.lockTransition === "hyprland" ? Easing.BezierSpline : Easing.OutCubic
                easing.bezierCurve: lockSurface.entered
                    ? (Theme?.motionHyprlandIn ?? [0.18, 0.00, 0.36, 0.99, 1.0, 1.0])
                    : (Theme?.motionHyprlandOut ?? [0.23, 0.83, 0.70, 0.99, 1.0, 1.0])
            }
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: -14
            radius: lockRoot.uiRadiusXl
            color: stageDragMouse.pressed ? Theme.alpha(lockRoot.uiAccent, 0.08) : "transparent"
            border.color: lockRoot.freeDragMode ? Theme.alpha(lockRoot.uiAccent, 0.55) : "transparent"
            border.width: lockRoot.freeDragMode ? 1 : 0
            visible: lockRoot.freeDragMode && !lockRoot.zenMode
        }

        // drag handle pill with center-snap logic
        Rectangle {
            id: dragHandlePill
            readonly property bool isSharp: (lockRoot?.shapePreset === "sharp") || ((lockRoot?.shapePreset ?? "theme") === "theme" && Theme.widgetRadius === 0)
            visible: lockRoot.freeDragMode && !lockRoot.zenMode
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            height: 28
            implicitWidth: dragHandleRow.implicitWidth + 20
            radius: isSharp ? 0 : Math.min(lockRoot.uiRadiusPill, Math.round(height / 2))
            color: stageDragMouse.pressed ? lockRoot.uiAccent : lockRoot.uiPillBg
            border.color: lockRoot.uiAccent
            border.width: (stageDragMouse.pressed || Theme.isOutlined) ? 1 : 0

            RowLayout {
                id: dragHandleRow
                anchors.centerIn: parent
                spacing: 6

                Text {
                    text: Theme.iconGrid
                    font.family: Theme.fontIcon
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: Theme.fontSizeXs
                    color: stageDragMouse.pressed ? lockRoot.uiOnAccent : lockRoot.uiAccent
                }

                Text {
                    text: lockRoot.fmtText("drag stage (snaps to 50%) • double-click to center")
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Theme.monoWeightBold
                    color: stageDragMouse.pressed ? lockRoot.uiOnAccent : lockRoot.uiTextPrimary
                }
            }

            MouseArea {
                id: stageDragMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                property point pressOffset: Qt.point(0, 0)

                onPressed: (mouse) => {
                    let globalPt = mapToItem(screenCanvas, mouse.x, mouse.y);
                    pressOffset = Qt.point(globalPt.x - centerStage.x, globalPt.y - centerStage.y);
                }
                onPositionChanged: (mouse) => {
                    if (!pressed) return;
                    let globalPt = mapToItem(screenCanvas, mouse.x, mouse.y);
                    let availW = Math.max(1, screenCanvas.width - centerStage.width);
                    let availH = Math.max(1, screenCanvas.height - centerStage.height);
                    let newX = Math.max(24, Math.min(screenCanvas.width - centerStage.width - 24, globalPt.x - pressOffset.x));
                    let newY = Math.max(64, Math.min(screenCanvas.height - centerStage.height - 88, globalPt.y - pressOffset.y));

                    let nx = newX / availW;
                    let ny = newY / availH;

                    if (Math.abs(nx - 0.5) < 0.025) { nx = 0.5; lockSurface.snappedX = true; }
                    else { lockSurface.snappedX = false; }

                    if (Math.abs(ny - 0.5) < 0.025) { ny = 0.5; lockSurface.snappedY = true; }
                    else { lockSurface.snappedY = false; }

                    lockRoot.customNormX = nx;
                    lockRoot.customNormY = ny;
                    lockRoot.layoutPosition = "custom";
                    lockRoot.saveSandbox();
                }
                onReleased: {
                    lockSurface.snappedX = false;
                    lockSurface.snappedY = false;
                    if (lockSurface?.claimSurfaceFocus) lockSurface.claimSurfaceFocus();
                }
                onDoubleClicked: {
                    lockRoot.layoutPosition = "center";
                    lockRoot.customNormX = 0.5;
                    lockRoot.customNormY = 0.5;
                    lockRoot.saveSandbox();
                }
            }
        }

        // clock, date & quote block (modularized)
        LockClockCard {
            id: clockBlock
            root: lockRoot
            lockSurface: screenCanvas.lockSurface
            stage: centerStage
        }

        // media player card with live waveforms (modularized)
        LockMediaCard {
            id: mediaBlock
            root: lockRoot
            lockSurface: screenCanvas.lockSurface
            stage: centerStage
            peakMonitor: screenCanvas.peakMonitor
        }

        // password input pill (modularized)
        LockAuthCard {
            id: passwordBlock
            root: lockRoot
            lockSurface: screenCanvas.lockSurface
            stage: centerStage
        }
    }

    // bottom power dock (modularized)
    LockPowerDock {
        root: lockRoot
        lockSurface: screenCanvas.lockSurface
    }

    // tabbed lock screen studio drawer (lazy-loaded on studio open, strictly layered above stage)
    Loader {
        id: optionsCardLoader
        anchors.fill: parent
        z: 100
        active: lockSurface?.optionsOpen ?? false
        asynchronous: false
        source: "LockStudioDrawer.qml"
        onLoaded: {
            item.root = lockRoot;
            item.lockSurface = screenCanvas.lockSurface;
            item.statusBarItem = statusBar;
            item.burstAnim = surpriseBurstAnim;
        }
    }

    // concave screen corners
    ConcaveCorner {
        anchors.top: parent.top
        anchors.left: parent.left
        radiusX: Theme.screenCornerRadius
        radiusY: Theme.screenCornerRadius
        fillColor: Theme.cornerFill
        flipX: false
        flipY: false
        visible: lockRoot.showScreenCorners && Theme.screenCornerRadius > 0
        z: 120
    }

    ConcaveCorner {
        anchors.top: parent.top
        anchors.right: parent.right
        radiusX: Theme.screenCornerRadius
        radiusY: Theme.screenCornerRadius
        fillColor: Theme.cornerFill
        flipX: true
        flipY: false
        visible: lockRoot.showScreenCorners && Theme.screenCornerRadius > 0
        z: 120
    }

    ConcaveCorner {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        radiusX: Theme.screenCornerRadius
        radiusY: Theme.screenCornerRadius
        fillColor: Theme.cornerFill
        flipX: false
        flipY: true
        visible: lockRoot.showScreenCorners && Theme.screenCornerRadius > 0
        z: 120
    }

    ConcaveCorner {
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        radiusX: Theme.screenCornerRadius
        radiusY: Theme.screenCornerRadius
        fillColor: Theme.cornerFill
        flipX: true
        flipY: true
        visible: lockRoot.showScreenCorners && Theme.screenCornerRadius > 0
        z: 120
    }
}
