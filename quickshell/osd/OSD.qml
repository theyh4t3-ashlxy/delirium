// OSD.qml
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import ".."
import "../services"

PanelWindow {
    id: osdRoot
    required property var modelData
    screen: modelData
    color: "transparent"

    readonly property var root: osdRoot
    readonly property bool showing: revealed || osdCard.opacity > 0.001
    visible: root.showing

    // avoid popping up underneath a bottom docked bar
    readonly property bool barAtBottom: (Settings?.barPosition ?? "top") === "bottom"
    readonly property int bottomBarMargin: (Settings?.barFloating ?? false) ? (((Settings?.barMargin ?? 0) > 0 ? Settings.barMargin : 8) + 8) : 0

    anchors {
        bottom: true
    }
    margins {
        bottom: barAtBottom ? (Theme.barHeight + bottomBarMargin + 48) : 72
    }

    implicitWidth: Math.max(380, osdCard.width + 44)
    implicitHeight: 100

    WlrLayershell.namespace: "quickshell:osd"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    mask: Region {
        item: osdRoot.showing ? osdCard : null
    }

    property bool _ready: false
    property bool revealed: false
    property string osdType: "volume"
    property string osdSubtitle: ""
    property string osdIcon: Theme.iconVolHigh
    property int osdValue: 50
    property string osdLabel: "50%"

    readonly property bool isVolume: osdType.startsWith("volume")
    readonly property bool isMic: osdType === "mic"
    readonly property bool isBrightness: osdType === "brightness"
    readonly property bool isOverAmp: isVolume && osdValue > 100
    readonly property bool isMuted: (isMic && (source?.audio?.muted ?? false)) ||
                                    (isVolume && (sink?.audio?.muted ?? false))

    readonly property real maxVolPct: Math.max(100, Settings?.volumeMax ?? 100)
    readonly property real effectiveMaxScale: isVolume ? Math.max(maxVolPct, osdValue > 100 ? 150 : 100) : 100.0
    readonly property int stepPct: Math.max(1, Settings?.volumeStep ?? 5)

    readonly property bool isKaomoji: Theme.isTextIconSet || osdIcon.length > 2
    readonly property color activeColor: isMuted
        ? Theme.error
        : (isOverAmp ? Theme.warn : Theme.primary)
    readonly property color activeContainer: isMuted
        ? Theme.error_container
        : (isOverAmp ? Theme.warn_container : Theme.primary_container)
    readonly property color onActiveContainer: isMuted
        ? Theme.on_error_container
        : (isOverAmp ? Theme.on_warn_container : Theme.on_primary_container)
    readonly property color activeOverlay: isMuted
        ? Theme.error_overlay
        : (isOverAmp ? Theme.warn_overlay : Theme.primary_overlay)
    readonly property real levelRatio: Math.min(1.0, Math.max(0.0, osdValue / effectiveMaxScale))

    property var sink: Pipewire.defaultAudioSink
    property var source: Pipewire.defaultAudioSource
    PwObjectTracker { objects: [osdRoot.sink, osdRoot.source] }

    Timer {
        id: initTimer
        interval: 1200
        running: true
        repeat: false
        onTriggered: osdRoot._ready = true
    }

    Timer {
        id: dismissTimer
        interval: 1800
        repeat: false
        onTriggered: osdRoot.revealed = false
    }

    function isTargetMonitor() {
        if (!osdRoot.screen || Quickshell.screens.length <= 1) return true;
        const focused = Hyprland?.focusedMonitor?.name;
        return !focused || osdRoot.screen.name === focused;
    }

    function getVolumeSubtitle(vol, muted, devName) {
        let fallback = (devName || "audio output").toLowerCase();
        if (muted) return Theme.getFlavor("volume_muted", fallback);
        if (vol >= 85) return Theme.getFlavor("volume_high", fallback);
        return fallback;
    }

    function getBrightnessSubtitle(pct) {
        if (pct >= 85) return Theme.getFlavor("brightness_high", "display backlight");
        if (pct <= 25) return Theme.getFlavor("brightness_low", "display backlight");
        return "display backlight";
    }

    function show(type, icon, value, label, subtitle) {
        if (!_ready || !isTargetMonitor()) return;
        osdType = type;
        osdIcon = icon;
        osdValue = Math.max(0, value);
        osdLabel = label;
        osdSubtitle = subtitle ?? "";
        revealed = true;
        if (!cardMouseArea.containsMouse && !sliderDragArea.pressed) {
            dismissTimer.restart();
        }
    }

    function setLevelFromRatio(ratio) {
        let clamped = Math.min(1.0, Math.max(0.0, ratio));
        if (osdRoot.isVolume && osdRoot.sink?.audio) {
            if (osdRoot.sink.audio.muted) osdRoot.sink.audio.muted = false;
            osdRoot.sink.audio.volume = clamped * (osdRoot.effectiveMaxScale / 100.0);
        } else if (osdRoot.isMic && osdRoot.source?.audio) {
            if (osdRoot.source.audio.muted) osdRoot.source.audio.muted = false;
            osdRoot.source.audio.volume = clamped;
        } else if (osdRoot.isBrightness && typeof BrightnessService !== "undefined") {
            let pct = Math.max(1, Math.round(clamped * 100));
            if (BrightnessService.setBrightnessPercent) {
                BrightnessService.setBrightnessPercent(pct);
            }
        }
    }

    function stepLevel(direction) {
        let stepRatio = (direction > 0 ? osdRoot.stepPct : -osdRoot.stepPct) / 100.0;
        if (osdRoot.isVolume && osdRoot.sink?.audio) {
            let maxRatio = osdRoot.effectiveMaxScale / 100.0;
            osdRoot.sink.audio.volume = Math.min(maxRatio, Math.max(0, osdRoot.sink.audio.volume + stepRatio));
        } else if (osdRoot.isMic && osdRoot.source?.audio) {
            osdRoot.source.audio.volume = Math.min(1.0, Math.max(0, osdRoot.source.audio.volume + stepRatio));
        } else if (osdRoot.isBrightness && typeof BrightnessService !== "undefined") {
            let step = direction > 0 ? osdRoot.stepPct : -osdRoot.stepPct;
            let nextPct = Math.min(100, Math.max(1, osdRoot.osdValue + step));
            if (BrightnessService.setBrightnessPercent) {
                BrightnessService.setBrightnessPercent(nextPct);
            }
        }
    }

    onOsdIconChanged: iconPopAnim.restart()

    onSinkChanged: {
        if (!osdRoot._ready || !osdRoot.sink?.audio) return;
        let vRatio = osdRoot.sink.audio.volume;
        let vol = Math.round(vRatio * 100);
        let m = osdRoot.sink.audio.muted;
        let icon = Theme.getVolumeIcon(vRatio, m);
        let devName = osdRoot.sink.description || osdRoot.sink.name || "";
        osdRoot.show(vol > 100 ? "volume boost" : "volume", icon, m ? 0 : vol, m ? "muted" : (vol + "%"), osdRoot.getVolumeSubtitle(vol, m, devName));
    }

    Connections {
        target: osdRoot.sink?.audio ?? null
        function onVolumeChanged() {
            if (!osdRoot._ready || !osdRoot.sink?.audio) return;
            let vRatio = osdRoot.sink.audio.volume;
            let vol = Math.round(vRatio * 100);
            let m = osdRoot.sink.audio.muted;
            let icon = Theme.getVolumeIcon(vRatio, m);
            let type = vol > 100 ? "volume boost" : "volume";
            let devName = osdRoot.sink?.description || osdRoot.sink?.name || "";
            osdRoot.show(type, icon, vol, m ? "muted" : (vol + "%"), osdRoot.getVolumeSubtitle(vol, m, devName));
        }
        function onMutedChanged() {
            if (!osdRoot._ready || !osdRoot.sink?.audio) return;
            let m = osdRoot.sink.audio.muted;
            let vRatio = osdRoot.sink.audio.volume;
            let vol = Math.round(vRatio * 100);
            let icon = Theme.getVolumeIcon(vRatio, m);
            let devName = osdRoot.sink?.description || osdRoot.sink?.name || "";
            osdRoot.show("volume", icon, m ? 0 : vol, m ? "muted" : (vol + "%"), osdRoot.getVolumeSubtitle(vol, m, devName));
        }
    }

    Connections {
        target: osdRoot.source?.audio ?? null
        function onVolumeChanged() {
            if (!osdRoot._ready || !osdRoot.source?.audio) return;
            let vRatio = osdRoot.source.audio.volume;
            let vol = Math.round(vRatio * 100);
            let m = osdRoot.source.audio.muted;
            let icon = m ? Theme.iconMicMute : Theme.iconMic;
            let devName = (osdRoot.source?.description || osdRoot.source?.name || "microphone").toLowerCase();
            osdRoot.show("mic", icon, vol, m ? "muted" : (vol + "%"), devName);
        }
        function onMutedChanged() {
            if (!osdRoot._ready || !osdRoot.source?.audio) return;
            let m = osdRoot.source.audio.muted;
            let vRatio = osdRoot.source.audio.volume ?? 1.0;
            let vol = Math.round(vRatio * 100);
            let devName = (osdRoot.source?.description || osdRoot.source?.name || "microphone").toLowerCase();
            osdRoot.show("mic", m ? Theme.iconMicMute : Theme.iconMic, m ? 0 : vol, m ? "muted" : (vol + "%"), devName);
        }
    }

    Connections {
        target: typeof BrightnessService !== "undefined" ? BrightnessService : null
        function onBrightnessChanged(pct) {
            if (!osdRoot._ready) return;
            osdRoot.show("brightness", Theme.getBrightnessIcon(pct), pct, pct + "%", osdRoot.getBrightnessSubtitle(pct));
        }
    }

    Connections {
        target: typeof Settings !== "undefined" ? Settings : null
        function onRequestOsdShow(t, icon, val, lbl, sub) {
            if (!osdRoot._ready) return;
            osdRoot.show(t, icon, val, lbl, sub);
        }
    }

    Rectangle {
        id: osdCard
        anchors.centerIn: parent
        anchors.verticalCenterOffset: osdRoot.revealed ? 0 : 18
        width: Math.max(296, Math.min(368, 248 + iconBadge.width))
        height: 62
        radius: Theme.widgetRadius === 0 ? 0 : Math.min(Theme.radiusPill, Math.round(height / 2))
        color: Theme.popupBg
        border.color: osdRoot.isMuted
            ? Theme.error
            : (osdRoot.isOverAmp ? Theme.warn : (Theme.isGlass ? Theme.glassBorder : Theme.popupBorderColor))
        border.width: (Theme.isOutlined || Theme.isOled || osdRoot.isMuted || osdRoot.isOverAmp)
            ? Math.max(1, Theme.popupBorderWidth)
            : (Theme.isGlass ? 1 : 0)

        opacity: osdRoot.revealed ? 1.0 : 0.0
        scale: osdRoot.revealed ? (cardMouseArea.containsMouse ? 1.02 : 1.0) : 0.90

        Behavior on width { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
        Behavior on opacity {
            NumberAnimation {
                duration: Theme.effectsFastDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.motionEffectsFast
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: osdRoot.revealed ? Theme.spatialDefaultDuration : Theme.effectsDefaultDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: osdRoot.revealed ? Theme.motionSpatialDefault : Theme.motionEffectsDefault
            }
        }
        Behavior on anchors.verticalCenterOffset {
            NumberAnimation {
                duration: osdRoot.revealed ? Theme.spatialDefaultDuration : Theme.effectsDefaultDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: osdRoot.revealed ? Theme.motionSpatialDefault : Theme.motionEffectsDefault
            }
        }

        // ambient underglow matching StatusBar & WelcomeWizard
        Rectangle {
            visible: Theme.isTinted || Theme.isOutlined || osdRoot.isOverAmp || osdRoot.isMuted
            anchors.fill: parent
            anchors.margins: -4
            radius: Theme.widgetRadius === 0 ? 0 : (parent.radius + 4)
            color: Theme.alpha(osdRoot.activeColor, 0.20)
            z: -2
            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
        }

        // clamp radius to height/2 so Theme.radiusPill (9999) doesn't turn width negative
        Rectangle {
            visible: Theme.isGlass && (Theme?.popupGlassHighlight ?? true)
            anchors.top: parent.top
            anchors.topMargin: 1
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.max(0, parent.width - (Math.min(parent.radius, parent.height / 2) * 1.4))
            height: 1
            color: Theme.glassHighlight
        }

        MouseArea {
            id: cardMouseArea
            anchors.fill: parent
            hoverEnabled: true
            onEntered: dismissTimer.stop()
            onExited: if (osdRoot.revealed && !sliderDragArea.pressed) dismissTimer.restart()
            onWheel: (wheel) => {
                if (wheel.angleDelta.y === 0) return;
                if (!cardMouseArea.containsMouse) dismissTimer.restart();
                osdRoot.stepLevel(wheel.angleDelta.y);
            }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 16
            anchors.topMargin: 10
            anchors.bottomMargin: 10
            spacing: 12

            // dynamic icon / kaomoji badge (click to toggle mute)
            Rectangle {
                id: iconBadge
                Layout.preferredWidth: osdRoot.isKaomoji ? Math.max(42, iconText.implicitWidth + 18) : 42
                Layout.preferredHeight: 42
                width: Layout.preferredWidth
                height: 42
                radius: Theme.widgetRadius === 0 ? 0 : Math.min(Math.round(height / 2), Theme.innerRadius(osdCard.radius, 10))
                color: iconMouse.pressed
                    ? Theme.statePress(osdRoot.activeContainer, osdRoot.onActiveContainer)
                    : (iconMouse.containsMouse ? Theme.stateHover(osdRoot.activeContainer, osdRoot.onActiveContainer) : osdRoot.activeContainer)
                border.color: (Theme.isOutlined || iconMouse.containsMouse) ? osdRoot.activeColor : "transparent"
                border.width: (Theme.isOutlined || iconMouse.containsMouse) ? 1 : 0

                Behavior on Layout.preferredWidth { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                SequentialAnimation {
                    id: iconPopAnim
                    NumberAnimation { target: iconText; property: "scale"; to: 1.18; duration: Math.max(60, Math.round(Theme.effectsFastDuration * 0.6)); easing.type: Easing.OutQuad }
                    NumberAnimation { target: iconText; property: "scale"; to: 1.0; duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast }
                }

                Text {
                    id: iconText
                    anchors.centerIn: parent
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: osdRoot.osdIcon
                    font.family: osdRoot.isKaomoji ? Theme.fontFamily : Theme.fontIcon
                    font.variableAxes: osdRoot.isKaomoji ? (Theme?.sansAxes ?? ({})) : (Theme?.iconAxes ?? ({}))
                    font.pixelSize: osdRoot.isKaomoji ? Theme.fontSizeXs : Theme.fontSizeLg
                    font.weight: osdRoot.isKaomoji ? (Theme?.fontWeightBold ?? Font.Bold) : (Theme?.fontWeightRegular ?? Font.Normal)
                    color: osdRoot.onActiveContainer
                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                }

                MouseArea {
                    id: iconMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: (osdRoot.isVolume || osdRoot.isMic) ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (osdRoot.isVolume && osdRoot.sink?.audio) {
                            osdRoot.sink.audio.muted = !osdRoot.sink.audio.muted;
                        } else if (osdRoot.isMic && osdRoot.source?.audio) {
                            osdRoot.source.audio.muted = !osdRoot.source.audio.muted;
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: osdRoot.osdType
                        textFormat: Text.PlainText
                        font.family: Theme.fontDisplay
                        font.variableAxes: Theme.displayAxes
                        font.pixelSize: Theme.fontSizeSm
                        font.weight: Theme.fontWeightBold
                        color: osdRoot.isOverAmp ? Theme.warn : Theme.on_surface
                    }

                    Text {
                        visible: osdRoot.osdSubtitle !== ""
                        Layout.fillWidth: true
                        text: "· " + osdRoot.osdSubtitle
                        textFormat: Text.PlainText
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.weight: Theme.fontWeightRegular
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.on_surface_variant
                        elide: Text.ElideRight
                    }

                    Item {
                        visible: osdRoot.osdSubtitle === ""
                        Layout.fillWidth: true
                    }

                    Text {
                        text: osdRoot.osdLabel
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeSm
                        font.weight: Theme.monoWeightBold
                        color: osdRoot.activeColor
                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                    }
                }

                // M3 Expressive gapped active/inactive track with vertical pill handle
                Item {
                    id: trackContainer
                    Layout.fillWidth: true
                    Layout.preferredHeight: 16

                    readonly property bool hot: sliderDragArea.containsMouse || sliderDragArea.pressed
                    readonly property real trackH: hot ? 10 : 8
                    readonly property real trackR: Theme.widgetRadius === 0 ? 0 : (trackH / 2)
                    readonly property real handleW: sliderDragArea.pressed ? 3 : 4
                    readonly property real handleH: hot ? 16 : 14
                    readonly property real gapHalf: 5
                    readonly property real rawRatio: osdRoot.levelRatio
                    property real shownRatio: rawRatio

                    Behavior on shownRatio {
                        enabled: !sliderDragArea.pressed
                        NumberAnimation {
                            duration: Theme.spatialFastDuration
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Theme.motionSpatialFast
                        }
                    }

                    readonly property real handleCenterX: Math.max(handleW / 2, Math.min(width - handleW / 2, width * Math.max(0.0, Math.min(1.0, shownRatio))))
                    readonly property real activeW: Math.max(0, handleCenterX - gapHalf)
                    readonly property real inactiveX: Math.min(width, handleCenterX + gapHalf)
                    readonly property real inactiveW: Math.max(0, width - inactiveX)

                    // active filled segment
                    Rectangle {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: trackContainer.activeW
                        height: trackContainer.trackH
                        radius: trackContainer.trackR
                        color: osdRoot.activeColor
                        visible: width > 1

                        Behavior on height { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                    }

                    // inactive tonal segment
                    Rectangle {
                        x: trackContainer.inactiveX
                        anchors.verticalCenter: parent.verticalCenter
                        width: trackContainer.inactiveW
                        height: trackContainer.trackH
                        radius: trackContainer.trackR
                        color: Theme.alpha(osdRoot.activeColor, Theme.isLightMode ? 0.18 : 0.22)
                        visible: width > 1

                        Behavior on height { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                    }

                    // end stop dot at far right of inactive segment
                    Rectangle {
                        anchors.right: parent.right
                        anchors.rightMargin: 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: 4
                        height: 4
                        radius: Theme.widgetRadius === 0 ? 0 : 2
                        color: osdRoot.activeColor
                        visible: trackContainer.inactiveW > 10
                    }

                    // 100% unity notch when over-amplification is enabled
                    Rectangle {
                        visible: osdRoot.isVolume && osdRoot.effectiveMaxScale > 100.0
                        x: Math.round(parent.width * (100.0 / osdRoot.effectiveMaxScale)) - 1
                        anchors.verticalCenter: parent.verticalCenter
                        width: 2
                        height: trackContainer.trackH + 2
                        radius: Theme.widgetRadius === 0 ? 0 : 1
                        color: osdRoot.osdValue >= 100
                            ? Theme.alpha(Theme.surface, 0.72)
                            : Theme.alpha(Theme.on_surface_variant, 0.50)
                    }

                    // expressive vertical pill handle bar
                    Rectangle {
                        x: trackContainer.handleCenterX - (width / 2)
                        anchors.verticalCenter: parent.verticalCenter
                        width: trackContainer.handleW
                        height: trackContainer.handleH
                        radius: Theme.widgetRadius === 0 ? 0 : (width / 2)
                        color: osdRoot.activeColor

                        Behavior on width { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on height { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                    }

                    MouseArea {
                        id: sliderDragArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPressed: (mouse) => {
                            dismissTimer.stop();
                            osdRoot.setLevelFromRatio(mouse.x / width);
                        }
                        onPositionChanged: (mouse) => {
                            if (pressed) {
                                osdRoot.setLevelFromRatio(mouse.x / width);
                            }
                        }
                        onReleased: {
                            if (!cardMouseArea.containsMouse) {
                                dismissTimer.restart();
                            }
                        }
                    }
                }
            }
        }
    }
}
