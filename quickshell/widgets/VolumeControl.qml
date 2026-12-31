import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import ".."
import "../controls"
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Pipewire

BarPill {
    id: volRoot

    readonly property bool isSharp: Theme.widgetRadius <= 0

    function tonalCard(level) {
        return Theme.alpha(Theme.tonalSurface(level), Theme.isGlass ? Math.min(Theme.cardOpacity, 0.42 + level * 0.10) : Theme.cardOpacity);
    }

    active: popup.open
    hovered: vMouse.containsMouse
    pressed: vMouse.pressed
    clip: true
    normalBg: volRoot.muted ? (Theme.isBarPills ? Theme.widgetBg : Theme.alpha(Theme.on_surface, 0.08)) : Theme.barPillBg
    implicitWidth: Theme.isVertical
        ? pillSize
        : Math.max(pillSize, volIcon.implicitWidth + ((vMouse.containsMouse || popup.open) ? (5 + volText.implicitWidth) : 0) + 20)

    Behavior on implicitWidth {
        NumberAnimation {
            duration: Theme.spatialFastDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.motionSpatialFast
        }
    }

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource

    // separate real hardware sinks from apps like cava/discord pretending to be speakers
    readonly property var outputDevices: {
        if (!Pipewire.nodes?.values) return [];
        return Pipewire.nodes.values.filter(n => n && !n.isStream && n.isSink && n.audio);
    }

    readonly property var inputDevices: {
        if (!Pipewire.nodes?.values) return [];
        return Pipewire.nodes.values.filter(n => n && !n.isStream && !n.isSink && n.audio);
    }

    // apps actually making noise right now
    readonly property var appStreams: {
        if (!Pipewire.nodes?.values) return [];
        return Pipewire.nodes.values.filter(n => n && n.isStream && !n.isSink && n.audio);
    }

    // apps actively capturing audio from a mic/input
    readonly property var captureStreams: {
        if (!Pipewire.nodes?.values) return [];
        return Pipewire.nodes.values.filter(n => n && n.isStream && n.isSink && n.audio);
    }

    readonly property var outputDeviceItems: {
        let out = [];
        for (let i = 0; i < outputDevices.length; i++) {
            let d = outputDevices[i];
            if (!d) continue;
            out.push({
                id: d.id,
                value: d.id,
                label: (d.description || d.nickname || d.name || ("sink " + d.id)).toLowerCase(),
                node: d
            });
        }
        return out;
    }

    readonly property var inputDeviceItems: {
        let out = [];
        for (let i = 0; i < inputDevices.length; i++) {
            let d = inputDevices[i];
            if (!d) continue;
            out.push({
                id: d.id,
                value: d.id,
                label: (d.description || d.nickname || d.name || ("input " + d.id)).toLowerCase(),
                node: d
            });
        }
        return out;
    }

    /*
    quickshell refuses to populate .audio or .properties unless the node is
    Explicitly tracked here, so throw the whole party into PwObjectTracker
    */
    PwObjectTracker {
        objects: [
            volRoot.sink,
            volRoot.source,
            ...volRoot.outputDevices,
            ...volRoot.inputDevices,
            ...volRoot.appStreams,
            ...volRoot.captureStreams
        ].filter(Boolean)
    }

    readonly property bool ready: sink?.ready ?? false
    readonly property real vol: (ready && sink?.audio) ? sink.audio.volume : 0
    readonly property bool muted: (ready && sink?.audio) ? sink.audio.muted : true
    property bool micBoost: (source?.audio?.volume ?? 0) > 1.01
    property bool showAudioSettings: false
    readonly property real maxVolRatio: Math.max(1.0, (Settings?.volumeMax ?? 100) / 100.0)
    readonly property real micMaxRatio: (micBoost || ((source?.audio?.volume ?? 0) > 1.01)) ? 1.5 : 1.0
    readonly property bool isOverdriven: !muted && vol > 1.005
    readonly property string mixerScript: decodeURIComponent(Qt.resolvedUrl("../scripts/open-mixer.zsh").toString().replace(/^file:\/\//, ""))

    readonly property var outputPresetModel: {
        let arr = [
            { label: "mute", value: -1 },
            { label: "25%", value: 0.25 },
            { label: "50%", value: 0.5 },
            { label: "75%", value: 0.75 },
            { label: "100%", value: 1.0 }
        ];
        if (volRoot.maxVolRatio >= 1.24) arr.push({ label: "125%", value: 1.25 });
        return arr;
    }

    readonly property real activeOutputPreset: {
        if (volRoot.muted) return -1;
        for (let i = 1; i < volRoot.outputPresetModel.length; i++) {
            let v = volRoot.outputPresetModel[i].value;
            if (Math.abs(volRoot.vol - v) < 0.03) return v;
        }
        return -99;
    }

    readonly property real activeMicPreset: {
        let mMuted = volRoot.source?.audio?.muted ?? true;
        let mVol = volRoot.source?.audio?.volume ?? 0;
        if (mMuted) return -1;
        let opts = [0.5, 1.0, 1.5];
        for (let i = 0; i < opts.length; i++) {
            if (Math.abs(mVol - opts[i]) < 0.04) return opts[i];
        }
        return -99;
    }

    function setDefaultDeviceById(devId, isInput) {
        if (devId === null || devId === undefined) return;
        let list = isInput ? inputDevices : outputDevices;
        let target = list.find(d => d && d.id === devId);
        if (!target) return;
        if (isInput) {
            Pipewire.preferredDefaultAudioSource = target;
        } else {
            Pipewire.preferredDefaultAudioSink = target;
        }
        if (target.id) {
            Quickshell.execDetached(["wpctl", "set-default", String(target.id)]);
        }
    }

    function routeStream(streamNode, targetDevId, isCapture) {
        if (!streamNode || !streamNode.id || targetDevId === null || targetDevId === undefined) return;
        let list = isCapture ? inputDevices : outputDevices;
        let target = list.find(d => d && d.id === targetDevId);
        let serial = target?.properties?.["object.serial"] ?? targetDevId;
        Quickshell.execDetached(["pw-metadata", "-n", "default", String(streamNode.id), "target.object", String(serial)]);
    }

    component MuteMorphBtn: Rectangle {
        id: mb
        property string icon: ""
        property bool mutedState: false
        property bool overdriven: false
        property int size: 32
        signal clicked()

        Layout.preferredWidth: size
        Layout.preferredHeight: size
        implicitWidth: size
        implicitHeight: size

        readonly property real pillR: volRoot.isSharp ? 0 : Math.round(height / 2)
        readonly property real sqR: volRoot.isSharp ? 0 : Math.min(pillR, Math.max(6, Math.round(height * 0.28)))
        readonly property color activeTint: mutedState ? Theme.error : (overdriven ? Theme.warn : Theme.primary)

        radius: mutedState ? sqR : pillR
        color: {
            if (mbMa.pressed) return Theme.statePress(mutedState ? Theme.error_overlay : volRoot.tonalCard(2), activeTint);
            if (mbMa.containsMouse) return Theme.stateHover(mutedState ? Theme.error_overlay : volRoot.tonalCard(2), activeTint);
            return mutedState ? Theme.error_overlay : volRoot.tonalCard(2);
        }
        border.width: (mutedState || mbMa.containsMouse || Theme.isOutlined) ? 1 : 0
        border.color: mutedState ? Theme.alpha(Theme.error, 0.55) : (mbMa.containsMouse ? Theme.alpha(activeTint, 0.45) : Theme.widgetBorder)
        scale: mbMa.pressed ? 0.92 : 1.0

        Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

        Text {
            anchors.centerIn: parent
            text: mb.icon
            font.family: Theme.fontIcon
            font.variableAxes: Theme.iconAxes
            font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Math.round(mb.size * 0.46)
            color: mb.mutedState ? Theme.error : (mb.overdriven ? Theme.warn : Theme.primary)

            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
        }

        MouseArea {
            id: mbMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: mb.clicked()
        }
    }

    component ExpressiveLevelBar: Item {
        id: eb
        property real level: 0.0
        property real maxRatio: 1.0
        property bool mutedState: false
        property bool showNotch: false
        property int trackHeight: 10
        property color normalAccent: Theme.primary
        signal seeked(real nextVal)
        signal wheeled(real delta)

        Layout.fillWidth: true
        implicitHeight: Math.max(22, trackHeight + 12)

        readonly property bool isHot: !mutedState && level > 1.005
        readonly property color accentCol: mutedState ? Theme.on_surface_disabled : (isHot ? Theme.warn : normalAccent)
        readonly property real frac: Math.min(1.0, Math.max(0.0, level / Math.max(0.01, maxRatio)))
        property real curTrackH: (ebMa.containsMouse || ebMa.pressed) ? (trackHeight + 2) : trackHeight
        readonly property real trackR: volRoot.isSharp ? 0 : Math.round(curTrackH / 2)
        readonly property real handleW: ebMa.pressed ? 3 : 4
        readonly property real handleH: ebMa.pressed ? (curTrackH + 14) : (ebMa.containsMouse ? (curTrackH + 12) : (curTrackH + 10))
        readonly property real gapPx: 4
        readonly property real hx: Math.max(handleW / 2, Math.min(width - handleW / 2, width * frac))

        Behavior on curTrackH { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }

        // Active fill track
        Rectangle {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            height: eb.curTrackH
            width: Math.max(0, eb.hx - eb.handleW / 2 - eb.gapPx)
            visible: width > 1
            radius: eb.trackR
            color: eb.accentCol

            Behavior on width {
                enabled: !ebMa.pressed
                NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast }
            }
            Behavior on color {
                ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast }
            }
        }

        // Inactive track (rounded gap after handle)
        Rectangle {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: eb.curTrackH
            width: Math.max(0, eb.width - (eb.hx + eb.handleW / 2 + eb.gapPx))
            visible: width > 1
            radius: eb.trackR
            color: Theme.alpha(Theme.on_surface, Theme.isLightMode ? 0.12 : 0.14)

            Behavior on width {
                enabled: !ebMa.pressed
                NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast }
            }
        }

        // 100% unity gain notch when preamp > 100% is enabled
        Rectangle {
            visible: eb.showNotch && eb.maxRatio > 1.01
            x: Math.round(eb.width * (1.0 / eb.maxRatio)) - 1
            anchors.verticalCenter: parent.verticalCenter
            width: 2
            height: eb.curTrackH + 4
            radius: volRoot.isSharp ? 0 : 1
            color: Theme.on_surface_variant
            opacity: 0.45
        }

        // Crisp vertical pill handle bar
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            x: eb.hx - width / 2
            width: eb.handleW
            height: eb.handleH
            radius: volRoot.isSharp ? 0 : Math.round(width / 2)
            color: eb.mutedState ? Theme.on_surface_variant : eb.accentCol

            Behavior on x {
                enabled: !ebMa.pressed
                NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast }
            }
            Behavior on height { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
            Behavior on width { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
        }

        MouseArea {
            id: ebMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            preventStealing: true

            function emitPos(px) {
                if (width <= 0) return;
                eb.seeked(Math.max(0.0, Math.min(eb.maxRatio, (px / width) * eb.maxRatio)));
            }

            onPressed: (mouse) => emitPos(mouse.x)
            onPositionChanged: (mouse) => { if (pressed) emitPos(mouse.x); }
            onWheel: (wheel) => {
                if (wheel.angleDelta.y === 0) return;
                let step = (Settings?.volumeStep ?? 5) / 100.0;
                eb.wheeled(wheel.angleDelta.y > 0 ? step : -step);
            }
        }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 4

        Text {
            id: volIcon
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: Theme.getVolumeIcon(volRoot.vol, volRoot.muted)
            font.family: Theme.fontIcon
            font.variableAxes: Theme.iconAxes
            font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeMd
            color: popup.open
                ? Theme.primary
                : (volRoot.muted ? Theme.on_surface_disabled : (volRoot.isOverdriven ? Theme.warn : Theme.on_surface))

            Behavior on color {
                ColorAnimation {
                    duration: Theme.effectsFastDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.motionEffectsFast
                }
            }
        }

        Text {
            id: volText
            anchors.verticalCenter: parent.verticalCenter
            verticalAlignment: Text.AlignVCenter
            visible: !Theme.isVertical && (vMouse.containsMouse || popup.open || opacity > 0.01)
            opacity: (vMouse.containsMouse || popup.open) ? 1.0 : 0.0
            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.effectsFastDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.motionEffectsFast
                }
            }
            text: {
                if (volRoot.muted) return Theme.getVibe(Theme.kaoAnger + " shh", "muted", "muted");
                let pct = Math.round(volRoot.vol * 100);
                if (pct > 100) return Theme.getVibe(Theme.kaoPanic + " " + pct + "%", pct + "%", pct + "%");
                return pct + "%";
            }
            font.family: Theme.fontFamily
            font.variableAxes: Theme.sansAxes
            font.weight: Theme.fontWeightRegular
            font.pixelSize: Theme.fontSizeXs
            color: popup.open
                ? Theme.primary
                : (volRoot.muted ? Theme.on_surface_disabled : (volRoot.isOverdriven ? Theme.warn : Theme.on_surface))
        }
    }

    function syncAnchor() {
        const coords = volRoot.mapToItem(null, 0, 0);
        if (!coords) return;
        popup.targetRelativeX = coords.x + (volRoot.width / 2);
        popup.targetRelativeY = coords.y + (volRoot.height / 2);
    }

    HoverFlyoutHandler {
        popup: popup
        mouseArea: vMouse
        updatePos: () => volRoot.syncAnchor()
    }

    MouseArea {
        id: vMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor

        onClicked: (mouse) => {
            if (mouse.button === Qt.LeftButton) {
                volRoot.syncAnchor();
                if (!popup.open) {
                    popup.pinned = true;
                    popup.open = true;
                } else if (!popup.pinned) {
                    popup.pinned = true;
                } else {
                    popup.pinned = false;
                    popup.open = false;
                }
            } else if (mouse.button === Qt.RightButton) {
                if (volRoot.ready && volRoot.sink?.audio) {
                    volRoot.sink.audio.muted = !volRoot.sink.audio.muted;
                }
            } else if (mouse.button === Qt.MiddleButton) {
                Quickshell.execDetached([volRoot.mixerScript]);
            }
        }

        onWheel: (wheel) => {
            if (volRoot.ready && volRoot.sink?.audio) {
                let step = (Settings?.volumeStep ?? 5) / 100.0;
                let next = volRoot.sink.audio.volume + (wheel.angleDelta.y > 0 ? step : -step);
                volRoot.sink.audio.volume = Math.max(0.0, Math.min(volRoot.maxVolRatio, next));
                if (wheel.angleDelta.y > 0 && volRoot.sink.audio.muted) {
                    volRoot.sink.audio.muted = false;
                }
            }
        }
    }

    Connections {
        target: Settings
        function onRequestVolumeToggle() {
            volRoot.syncAnchor();
            popup.open = !popup.open;
        }
        function onRequestVolumeOpen() {
            volRoot.syncAnchor();
            popup.open = true;
        }
        function onRequestVolumeClose() {
            popup.open = false;
        }
    }

    PopupPanel {
        id: popup
        screen: volRoot.barScreen
        cardWidth: 428
        cardHeight: Math.max(Theme.popupMinHeight, Math.min(Theme.popupMaxHeight, volContentLayout.implicitHeight + (Theme.popupPadding * 2)))
        onOpenChanged: {
            if (!open) volRoot.showAudioSettings = false;
        }

        content: ColumnLayout {
            id: volContentLayout
            anchors.fill: parent
            spacing: Theme.popupSpacing

            // Top hero header
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 38
                    Layout.preferredHeight: 38
                    radius: volRoot.isSharp ? 0 : (volRoot.muted ? Math.min(Math.round(height / 2), 10) : Math.round(height / 2))
                    color: volRoot.muted
                        ? volRoot.tonalCard(2)
                        : (volRoot.isOverdriven ? Theme.warn_overlay : Theme.primary_overlay)

                    Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                    Text {
                        anchors.centerIn: parent
                        text: Theme.getVolumeIcon(volRoot.vol, volRoot.muted)
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeSm : Theme.fontSizeLg
                        color: volRoot.muted ? Theme.on_surface_variant : (volRoot.isOverdriven ? Theme.warn : Theme.primary)
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: "audio & mixer"
                        font.family: Theme.fontDisplay
                        font.variableAxes: Theme.displayAxes
                        font.pixelSize: Theme.fontSizeMd
                        font.weight: Theme.fontWeightBold
                        color: Theme.on_surface
                    }

                    Text {
                        Layout.fillWidth: true
                        text: {
                            if (volRoot.muted) return Theme.getFlavor("volume_muted", "output muted");
                            if (volRoot.isOverdriven) return Theme.getFlavor("volume_high", "overdriving preamp past 100%");
                            if (volRoot.appStreams.length > 0) return Theme.getFlavor("media_playing", volRoot.appStreams.length + " active audio stream(s)");
                            return Theme.getFlavor("media_quiet", "pipewire graph idle");
                        }
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.weight: Theme.fontWeightRegular
                        font.pixelSize: Theme.fontSizeXs
                        color: volRoot.isOverdriven ? Theme.warn : Theme.on_surface_variant
                        elide: Text.ElideRight
                    }
                }

                Rectangle {
                    height: 24
                    implicitWidth: headVolTxt.implicitWidth + 14
                    radius: volRoot.isSharp ? 0 : Math.round(height / 2)
                    color: volRoot.muted
                        ? volRoot.tonalCard(2)
                        : (volRoot.isOverdriven ? Theme.warn_overlay : Theme.primary_overlay)

                    Text {
                        id: headVolTxt
                        anchors.centerIn: parent
                        text: volRoot.muted ? "muted" : (Math.round(volRoot.vol * 100) + "%")
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Theme.monoWeightBold
                        color: volRoot.muted ? Theme.on_surface_variant : (volRoot.isOverdriven ? Theme.warn : Theme.primary)
                    }
                }

                IconButton {
                    icon: Theme.iconSettings
                    iconSize: Theme.fontSizeSm
                    highlighted: volRoot.showAudioSettings
                    tooltip: "audio step & ceiling"
                    onClicked: volRoot.showAudioSettings = !volRoot.showAudioSettings
                }

                IconButton {
                    icon: Theme.iconSliders
                    iconSize: Theme.fontSizeSm
                    tooltip: "open external mixer"
                    onClicked: Quickshell.execDetached([volRoot.mixerScript])
                }

                IconButton {
                    icon: Theme.iconClose
                    iconSize: Theme.fontSizeXs
                    tooltip: "close panel"
                    onClicked: popup.open = false
                }
            }

            // Collapsible audio preferences (moved out of QuickSettings)
            Rectangle {
                Layout.fillWidth: true
                visible: volRoot.showAudioSettings
                implicitHeight: audioPrefsCol.implicitHeight + 20
                radius: volRoot.isSharp ? 0 : Theme.radiusLg
                color: volRoot.tonalCard(1)
                border.width: Theme.isOutlined ? 1 : 0
                border.color: Theme.alpha(Theme.primary, 0.45)

                ColumnLayout {
                    id: audioPrefsCol
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    Text {
                        text: "audio limits & step"
                        font.family: Theme.fontDisplay
                        font.variableAxes: Theme.displayAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Theme.fontWeightBold
                        color: Theme.primary
                    }

                    SliderRow {
                        Layout.fillWidth: true
                        title: "volume scroll step"
                        from: 1
                        to: 15
                        stepSize: 1
                        value: Settings?.volumeStep ?? 5
                        formatter: (v) => Math.round(v) + "%"
                        onMoved: (val) => {
                            if (Settings) Settings.volumeStep = val;
                        }
                    }

                    SliderRow {
                        Layout.fillWidth: true
                        title: "max volume ceiling"
                        from: 100
                        to: 200
                        stepSize: 5
                        value: Settings?.volumeMax ?? 100
                        formatter: (v) => Math.round(v) + "%"
                        onMoved: (val) => {
                            if (Settings) Settings.volumeMax = val;
                        }
                    }
                }
            }

            // Master output card
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: outCol.implicitHeight + 22
                radius: volRoot.isSharp ? 0 : Theme.radiusLg
                color: volRoot.isOverdriven
                    ? Theme.blend(volRoot.tonalCard(1), Theme.warn, 0.08)
                    : volRoot.tonalCard(1)
                border.width: (volRoot.isOverdriven || Theme.isOutlined) ? 1 : 0
                border.color: volRoot.isOverdriven ? Theme.warn : Theme.cardBorder

                ColumnLayout {
                    id: outCol
                    anchors.fill: parent
                    anchors.margins: 11
                    spacing: 9

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            text: "output"
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Theme.fontWeightBold
                            color: volRoot.isOverdriven ? Theme.warn : Theme.primary
                        }

                        Text {
                            text: ((volRoot.sink?.description || volRoot.sink?.nickname || volRoot.sink?.name || "default output")).toLowerCase()
                            textFormat: Text.PlainText
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.weight: Theme.fontWeightRegular
                            font.pixelSize: Theme.fontSizeXs
                            color: Theme.on_surface_variant
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        Text {
                            text: Math.round(volRoot.vol * 100) + "%"
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.pixelSize: Theme.fontSizeSm
                            font.weight: Theme.monoWeightBold
                            color: volRoot.muted
                                ? Theme.on_surface_disabled
                                : (volRoot.isOverdriven ? Theme.warn : Theme.primary)
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        MuteMorphBtn {
                            size: 32
                            icon: Theme.getVolumeIcon(volRoot.vol, volRoot.muted)
                            mutedState: volRoot.muted
                            overdriven: volRoot.isOverdriven
                            onClicked: {
                                if (volRoot.sink?.audio) volRoot.sink.audio.muted = !volRoot.sink.audio.muted;
                            }
                        }

                        ExpressiveLevelBar {
                            level: volRoot.vol
                            maxRatio: volRoot.maxVolRatio
                            mutedState: volRoot.muted
                            showNotch: true
                            trackHeight: 12
                            normalAccent: Theme.primary
                            onSeeked: (nextVal) => {
                                if (!volRoot.sink?.audio) return;
                                volRoot.sink.audio.volume = nextVal;
                                if (volRoot.sink.audio.muted && nextVal > 0) volRoot.sink.audio.muted = false;
                            }
                            onWheeled: (delta) => {
                                if (!volRoot.sink?.audio) return;
                                let next = volRoot.sink.audio.volume + delta;
                                volRoot.sink.audio.volume = Math.max(0.0, Math.min(volRoot.maxVolRatio, next));
                                if (delta > 0 && volRoot.sink.audio.muted) volRoot.sink.audio.muted = false;
                            }
                        }
                    }

                    ConnectedButtonGroup {
                        fillWidth: true
                        buttonHeight: 26
                        accentSelected: true
                        model: volRoot.outputPresetModel
                        currentValue: volRoot.activeOutputPreset
                        onSelected: (val) => {
                            if (!volRoot.sink?.audio) return;
                            if (val < 0) {
                                volRoot.sink.audio.muted = !volRoot.sink.audio.muted;
                            } else {
                                volRoot.sink.audio.volume = val;
                                volRoot.sink.audio.muted = false;
                            }
                        }
                    }

                    Dropdown {
                        Layout.fillWidth: true
                        visible: volRoot.outputDeviceItems.length > 0
                        icon: Theme.iconHeadphones
                        placeholder: "select output device..."
                        model: volRoot.outputDeviceItems
                        currentValue: volRoot.sink?.id ?? null
                        onActivated: (_, devId) => volRoot.setDefaultDeviceById(devId, false)
                    }
                }
            }

            // Microphone input card
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: micCol.implicitHeight + 22
                radius: volRoot.isSharp ? 0 : Theme.radiusLg
                color: volRoot.tonalCard(1)
                border.width: Theme.isOutlined ? 1 : 0
                border.color: Theme.cardBorder

                readonly property bool micMuted: volRoot.source?.audio?.muted ?? true
                readonly property real micVol: volRoot.source?.audio?.volume ?? 0

                ColumnLayout {
                    id: micCol
                    anchors.fill: parent
                    anchors.margins: 11
                    spacing: 9

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            text: "microphone"
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Theme.fontWeightBold
                            color: Theme.primary
                        }

                        Text {
                            text: ((volRoot.source?.description || volRoot.source?.nickname || volRoot.source?.name || "default mic")).toLowerCase()
                            textFormat: Text.PlainText
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.weight: Theme.fontWeightRegular
                            font.pixelSize: Theme.fontSizeXs
                            color: Theme.on_surface_variant
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        Text {
                            text: Math.round((volRoot.source?.audio?.volume ?? 0) * 100) + "%"
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.pixelSize: Theme.fontSizeSm
                            font.weight: Theme.monoWeightBold
                            color: (volRoot.source?.audio?.muted ?? false)
                                ? Theme.on_surface_disabled
                                : ((volRoot.source?.audio?.volume ?? 0) > 1.01 ? Theme.warn : Theme.primary)
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        MuteMorphBtn {
                            size: 32
                            icon: (volRoot.source?.audio?.muted ?? false) ? Theme.iconMicMute : Theme.iconMic
                            mutedState: volRoot.source?.audio?.muted ?? false
                            overdriven: (volRoot.source?.audio?.volume ?? 0) > 1.01
                            onClicked: {
                                if (volRoot.source?.audio) volRoot.source.audio.muted = !volRoot.source.audio.muted;
                            }
                        }

                        ExpressiveLevelBar {
                            level: volRoot.source?.audio?.volume ?? 0
                            maxRatio: volRoot.micMaxRatio
                            mutedState: volRoot.source?.audio?.muted ?? false
                            showNotch: true
                            trackHeight: 12
                            normalAccent: Theme.primary
                            onSeeked: (nextVal) => {
                                if (!volRoot.source?.audio) return;
                                volRoot.source.audio.volume = nextVal;
                                if (volRoot.source.audio.muted && nextVal > 0) volRoot.source.audio.muted = false;
                            }
                            onWheeled: (delta) => {
                                if (!volRoot.source?.audio) return;
                                let next = volRoot.source.audio.volume + delta;
                                volRoot.source.audio.volume = Math.max(0.0, Math.min(volRoot.micMaxRatio, next));
                                if (delta > 0 && volRoot.source.audio.muted) volRoot.source.audio.muted = false;
                            }
                        }
                    }

                    ConnectedButtonGroup {
                        fillWidth: true
                        buttonHeight: 26
                        accentSelected: true
                        model: [
                            { label: "mute", value: -1 },
                            { label: "50%", value: 0.5 },
                            { label: "100%", value: 1.0 },
                            { label: "boost 150%", value: 1.5 }
                        ]
                        currentValue: volRoot.activeMicPreset
                        onSelected: (val) => {
                            if (!volRoot.source?.audio) return;
                            if (val < 0) {
                                volRoot.source.audio.muted = !volRoot.source.audio.muted;
                            } else {
                                volRoot.micBoost = val > 1.0;
                                volRoot.source.audio.volume = val;
                                volRoot.source.audio.muted = false;
                            }
                        }
                    }

                    Dropdown {
                        Layout.fillWidth: true
                        visible: volRoot.inputDeviceItems.length > 0
                        icon: Theme.iconMic
                        placeholder: "select microphone..."
                        model: volRoot.inputDeviceItems
                        currentValue: volRoot.source?.id ?? null
                        onActivated: (_, devId) => volRoot.setDefaultDeviceById(devId, true)
                    }
                }
            }

            // Per-application playback & capture mixer + live sink/mic routing
            ColumnLayout {
                Layout.fillWidth: true
                visible: volRoot.appStreams.length > 0 || volRoot.captureStreams.length > 0
                spacing: 6

                Text {
                    text: {
                        let p = [];
                        if (volRoot.appStreams.length > 0) p.push(volRoot.appStreams.length + " playback");
                        if (volRoot.captureStreams.length > 0) p.push(volRoot.captureStreams.length + " recording");
                        return "active applications (" + p.join(", ") + ")";
                    }
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Theme.fontWeightBold
                    color: Theme.primary
                }

                Flickable {
                    Layout.fillWidth: true
                    implicitHeight: Math.min(220, streamCol.implicitHeight)
                    contentHeight: streamCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: streamCol
                        width: parent.width
                        spacing: 6

                        Repeater {
                            model: volRoot.appStreams

                            delegate: Rectangle {
                                id: streamCard
                                required property var modelData

                                Layout.fillWidth: true
                                implicitHeight: streamCardCol.implicitHeight + 16
                                readonly property real outerR: volRoot.isSharp ? 0 : Theme.radiusMd
                                radius: outerR
                                color: volRoot.tonalCard(1)
                                border.width: Theme.isOutlined ? 1 : 0
                                border.color: Theme.cardBorder

                                PwNodeLinkTracker {
                                    id: linkTracker
                                    node: streamCard.modelData
                                }

                                readonly property var routedSink: {
                                    const lgs = linkTracker.linkGroups || [];
                                    for (let i = 0; i < lgs.length; i++) {
                                        if (lgs[i] && lgs[i].target) return lgs[i].target;
                                    }
                                    return volRoot.sink;
                                }

                                readonly property string appName: {
                                    let p = modelData?.properties;
                                    let n = (p ? (p["application.name"] || p["media.name"]) : "") || modelData?.description || modelData?.name || "stream";
                                    return n.toLowerCase();
                                }
                                readonly property string appIconSource: {
                                    let p = modelData?.properties;
                                    let candidate = (p ? (p["application.icon-name"] || p["application.process.binary"] || p["application.name"]) : "") || modelData?.name || "";
                                    return Theme.resolveAppIcon ? Theme.resolveAppIcon(candidate) : "";
                                }
                                readonly property real streamVol: modelData?.audio?.volume ?? 1.0
                                readonly property bool streamMuted: modelData?.audio?.muted ?? false

                                ColumnLayout {
                                    id: streamCardCol
                                    anchors.fill: parent
                                    anchors.margins: 8
                                    spacing: 6

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        Rectangle {
                                            Layout.preferredWidth: 26
                                            Layout.preferredHeight: 26
                                            radius: volRoot.isSharp ? 0 : Math.min(Math.round(height / 2), Theme.innerRadius(streamCard.outerR, 8))
                                            color: volRoot.tonalCard(2)

                                            IconImage {
                                                id: sIcon
                                                anchors.centerIn: parent
                                                width: 16
                                                height: 16
                                                source: streamCard.appIconSource
                                                visible: source !== "" && status !== Image.Error
                                            }

                                            Text {
                                                anchors.centerIn: parent
                                                visible: !sIcon.visible
                                                text: streamCard.streamMuted ? Theme.iconVolMute : Theme.iconMusic
                                                font.family: Theme.fontIcon
                                                font.variableAxes: Theme.iconAxes
                                                font.pixelSize: 12
                                                color: streamCard.streamMuted ? Theme.on_surface_disabled : Theme.primary
                                            }
                                        }

                                        Text {
                                            text: streamCard.appName
                                            textFormat: Text.PlainText
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.pixelSize: Theme.fontSizeXs
                                            font.weight: Theme.fontWeightDemiBold
                                            color: streamCard.streamMuted ? Theme.on_surface_disabled : Theme.on_surface
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }

                                        Dropdown {
                                            Layout.preferredWidth: 148
                                            visible: volRoot.outputDeviceItems.length > 1
                                            placeholder: "output..."
                                            model: volRoot.outputDeviceItems
                                            currentValue: streamCard.routedSink?.id ?? volRoot.sink?.id ?? null
                                            onActivated: (_, targetSinkId) => volRoot.routeStream(streamCard.modelData, targetSinkId, false)
                                        }

                                        MuteMorphBtn {
                                            size: 24
                                            icon: streamCard.streamMuted ? Theme.iconVolMute : Theme.iconVolHigh
                                            mutedState: streamCard.streamMuted
                                            overdriven: streamCard.streamVol > 1.005
                                            onClicked: {
                                                if (streamCard.modelData?.audio) {
                                                    streamCard.modelData.audio.muted = !streamCard.modelData.audio.muted;
                                                }
                                            }
                                        }
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        ExpressiveLevelBar {
                                            level: streamCard.streamVol
                                            maxRatio: volRoot.maxVolRatio
                                            mutedState: streamCard.streamMuted
                                            trackHeight: 8
                                            normalAccent: Theme.secondary
                                            onSeeked: (nextVal) => {
                                                if (!streamCard.modelData?.audio) return;
                                                streamCard.modelData.audio.volume = nextVal;
                                                if (streamCard.modelData.audio.muted && nextVal > 0) streamCard.modelData.audio.muted = false;
                                            }
                                            onWheeled: (delta) => {
                                                if (!streamCard.modelData?.audio) return;
                                                let next = streamCard.modelData.audio.volume + delta;
                                                streamCard.modelData.audio.volume = Math.max(0.0, Math.min(volRoot.maxVolRatio, next));
                                                if (delta > 0 && streamCard.modelData.audio.muted) streamCard.modelData.audio.muted = false;
                                            }
                                        }

                                        Text {
                                            text: Math.round(streamCard.streamVol * 100) + "%"
                                            font.family: Theme.fontMono
                                            font.variableAxes: Theme.monoAxes
                                            font.weight: Theme.monoWeightBold
                                            font.pixelSize: Theme.fontSizeXs
                                            color: streamCard.streamMuted ? Theme.on_surface_disabled : (streamCard.streamVol > 1.005 ? Theme.warn : Theme.on_surface_variant)
                                            Layout.preferredWidth: 38
                                            horizontalAlignment: Text.AlignRight
                                        }
                                    }
                                }
                            }
                        }

                        Repeater {
                            model: volRoot.captureStreams

                            delegate: Rectangle {
                                id: capCard
                                required property var modelData

                                Layout.fillWidth: true
                                implicitHeight: 40
                                radius: volRoot.isSharp ? 0 : Theme.radiusMd
                                color: Theme.blend(volRoot.tonalCard(1), Theme.tertiary, 0.08)
                                border.width: Theme.isOutlined ? 1 : 0
                                border.color: Theme.alpha(Theme.tertiary, 0.45)

                                PwNodeLinkTracker {
                                    id: capLinkTracker
                                    node: capCard.modelData
                                }

                                readonly property var routedSource: {
                                    const lgs = capLinkTracker.linkGroups || [];
                                    for (let i = 0; i < lgs.length; i++) {
                                        if (lgs[i] && lgs[i].source) return lgs[i].source;
                                    }
                                    return volRoot.source;
                                }

                                readonly property string appName: {
                                    let p = modelData?.properties;
                                    return ((p ? (p["application.name"] || p["media.name"]) : "") || modelData?.description || modelData?.name || "mic stream").toLowerCase();
                                }
                                readonly property bool capMuted: modelData?.audio?.muted ?? false

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 8
                                    spacing: 8

                                    Text {
                                        visible: !Theme.isTextIconSet
                                        text: capCard.capMuted ? Theme.iconMicMute : Theme.iconMic
                                        font.family: Theme.fontIcon
                                        font.variableAxes: Theme.iconAxes
                                        font.pixelSize: 12
                                        color: capCard.capMuted ? Theme.error : Theme.tertiary
                                    }

                                    Text {
                                        text: capCard.appName
                                        textFormat: Text.PlainText
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightMedium
                                        color: capCard.capMuted ? Theme.on_surface_disabled : Theme.on_surface
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    Dropdown {
                                        Layout.preferredWidth: 148
                                        visible: volRoot.inputDeviceItems.length > 1
                                        placeholder: "mic..."
                                        model: volRoot.inputDeviceItems
                                        currentValue: capCard.routedSource?.id ?? volRoot.source?.id ?? null
                                        onActivated: (_, targetSrcId) => volRoot.routeStream(capCard.modelData, targetSrcId, true)
                                    }

                                    MuteMorphBtn {
                                        size: 24
                                        icon: capCard.capMuted ? Theme.iconMicMute : Theme.iconMic
                                        mutedState: capCard.capMuted
                                        onClicked: {
                                            if (capCard.modelData?.audio) capCard.modelData.audio.muted = !capCard.modelData.audio.muted;
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
