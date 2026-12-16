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

    active: popup.open
    hovered: vMouse.containsMouse
    pressed: vMouse.pressed
    clip: true
    normalBg: volRoot.muted ? (Theme.isBarPills ? Theme.widgetBg : Theme.alpha(Theme.on_surface, 0.08)) : Theme.barPillBg
    implicitWidth: Theme.isVertical
        ? pillSize
        : Math.max(pillSize, volIcon.implicitWidth + ((vMouse.containsMouse || popup.open) ? (4 + volText.implicitWidth) : 0) + 20)

    Behavior on implicitWidth { NumberAnimation { duration: Theme.animFast; easing.type: Theme.animEasing } }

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
    readonly property real maxVolRatio: Math.max(1.0, (Settings?.volumeMax ?? 150) / 100.0)
    readonly property real micMaxRatio: (micBoost || ((source?.audio?.volume ?? 0) > 1.01)) ? 1.5 : 1.0
    readonly property bool isOverdriven: !muted && vol > 1.005
    readonly property string mixerScript: decodeURIComponent(Qt.resolvedUrl("../scripts/open-mixer.zsh").toString().replace(/^file:\/\//, ""))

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
            font.pixelSize: Theme.fontSizeMd
            color: popup.open
                ? Theme.primary
                : (volRoot.muted ? Theme.on_surface_disabled : (volRoot.isOverdriven ? Theme.warn : Theme.on_surface))
        }

        Text {
            id: volText
            anchors.verticalCenter: parent.verticalCenter
            verticalAlignment: Text.AlignVCenter
            visible: !Theme.isVertical && (vMouse.containsMouse || popup.open || opacity > 0.01)
            opacity: (vMouse.containsMouse || popup.open) ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: Theme.animFast; easing.type: Theme.animEasing } }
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
        cardWidth: 424
        cardHeight: Math.max(Theme.popupMinHeight, Math.min(Theme.popupMaxHeight, volContentLayout.implicitHeight + (Theme.popupPadding * 2)))

        content: ColumnLayout {
            id: volContentLayout
            anchors.fill: parent
            spacing: Theme.popupSpacing

            // top header with reactive pipewire commentary
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    radius: Theme.radiusMd
                    color: volRoot.muted
                        ? Theme.widgetBg
                        : (volRoot.isOverdriven ? Theme.warn_overlay : Theme.primary_overlay)
                    border.color: volRoot.muted
                        ? Theme.widgetBorder
                        : Theme.alpha(volRoot.isOverdriven ? Theme.warn : Theme.primary, 0.4)
                    border.width: 1

                    Behavior on color { ColorAnimation { duration: Theme.animFast; easing.type: Theme.animColorEasing } }

                    Text {
                        anchors.centerIn: parent
                        text: Theme.getVolumeIcon(volRoot.vol, volRoot.muted)
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.fontSizeLg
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
                    radius: Theme.radiusPill
                    color: volRoot.muted
                        ? Theme.widgetBg
                        : (volRoot.isOverdriven ? Theme.warn_overlay : Theme.primary_overlay)
                    border.color: volRoot.muted
                        ? Theme.widgetBorder
                        : Theme.alpha(volRoot.isOverdriven ? Theme.warn : Theme.primary, 0.5)
                    border.width: 1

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

            Rectangle {
                Layout.fillWidth: true
                height: Theme.popupDividerHeight
                color: Theme.cardBorder
            }

            // master output card
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: outCol.implicitHeight + (Theme.popupCardPadding * 2) + 4
                radius: Theme.radiusMd
                color: Theme.cardBg
                border.color: volRoot.isOverdriven ? Theme.warn : Theme.cardBorder
                border.width: 1

                ColumnLayout {
                    id: outCol
                    anchors.fill: parent
                    anchors.margins: Theme.popupCardPadding + 2
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            text: "output"
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Theme.fontWeightBold
                            color: Theme.primary
                        }

                        Text {
                            text: ((volRoot.sink?.description || volRoot.sink?.nickname || volRoot.sink?.name || "default output")).toLowerCase()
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

                        IconButton {
                            icon: Theme.getVolumeIcon(volRoot.vol, volRoot.muted)
                            iconSize: Theme.fontSizeMd
                            tooltip: "toggle output mute"
                            onClicked: {
                                if (volRoot.sink?.audio) volRoot.sink.audio.muted = !volRoot.sink.audio.muted;
                            }
                        }

                        // track with a 100% tick mark if volumeMax allows overdriving past 100%
                        Item {
                            id: volTrack
                            Layout.fillWidth: true
                            height: 20

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width
                                height: 8
                                radius: Theme.radiusPill
                                color: Theme.pillBg
                                border.color: Theme.pillBorder
                                border.width: 1

                                Rectangle {
                                    width: parent.width * Math.min(1.0, Math.max(0.0, volRoot.vol / volRoot.maxVolRatio))
                                    height: parent.height
                                    radius: Theme.radiusPill
                                    color: volRoot.muted
                                        ? Theme.on_surface_disabled
                                        : (volRoot.isOverdriven ? Theme.warn : Theme.primary)

                                    Behavior on width { NumberAnimation { duration: 40 } }
                                    Behavior on color { ColorAnimation { duration: Theme.animFast } }
                                }

                                // subtle notch showing where 100% sits when max volume is > 100%
                                Rectangle {
                                    visible: volRoot.maxVolRatio > 1.01
                                    x: parent.width * (1.0 / volRoot.maxVolRatio)
                                    width: 2
                                    height: parent.height
                                    color: Theme.on_surface_variant
                                    opacity: 0.45
                                }

                                Rectangle {
                                    id: outThumb
                                    readonly property real frac: Math.min(1.0, Math.max(0.0, volRoot.vol / volRoot.maxVolRatio))
                                    x: Math.max(0, Math.min(parent.width - width, (parent.width - width) * frac))
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 14
                                    height: 14
                                    radius: 7
                                    color: volRoot.muted ? Theme.on_surface_variant : (volRoot.isOverdriven ? Theme.warn : Theme.primary)
                                    border.color: Theme.popupBg
                                    border.width: 2
                                    scale: outTrackMa.pressed ? 1.18 : (outTrackMa.containsMouse ? 1.08 : 1.0)
                                    Behavior on scale { NumberAnimation { duration: Theme.animFast } }
                                    Behavior on x { NumberAnimation { duration: 40 } }
                                }
                            }

                            MouseArea {
                                id: outTrackMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                preventStealing: true

                                function applySinkVolume(posX) {
                                    if (!volRoot.sink?.audio || width <= 0) return;
                                    const clamped = Math.max(0.0, Math.min(volRoot.maxVolRatio, (posX / width) * volRoot.maxVolRatio));
                                    volRoot.sink.audio.volume = clamped;
                                    if (volRoot.sink.audio.muted && clamped > 0) volRoot.sink.audio.muted = false;
                                }

                                onPressed: (mouse) => applySinkVolume(mouse.x)
                                onPositionChanged: (mouse) => { if (pressed) applySinkVolume(mouse.x); }
                                onWheel: (wheel) => {
                                    if (!volRoot.sink?.audio || wheel.angleDelta.y === 0) return;
                                    let step = (Settings?.volumeStep ?? 5) / 100.0;
                                    let next = volRoot.sink.audio.volume + (wheel.angleDelta.y > 0 ? step : -step);
                                    volRoot.sink.audio.volume = Math.max(0.0, Math.min(volRoot.maxVolRatio, next));
                                    if (wheel.angleDelta.y > 0 && volRoot.sink.audio.muted) volRoot.sink.audio.muted = false;
                                }
                            }
                        }
                    }

                    // quick presets that actually light up when you're near that percentage
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.popupCardGap

                        Repeater {
                            model: [
                                { label: "mute", val: 0.0, mute: true },
                                { label: "25%", val: 0.25, mute: false },
                                { label: "50%", val: 0.5, mute: false },
                                { label: "75%", val: 0.75, mute: false },
                                { label: "100%", val: 1.0, mute: false },
                                { label: "125%", val: 1.25, mute: false }
                            ].filter(p => p.mute || p.val <= volRoot.maxVolRatio + 0.01)

                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                height: 22
                                radius: Theme.radiusPill

                                readonly property bool isActive: modelData.mute
                                    ? volRoot.muted
                                    : (!volRoot.muted && Math.abs(volRoot.vol - modelData.val) < 0.03)

                                color: isActive
                                    ? Theme.primary
                                    : (presetMouse.containsMouse ? Theme.pillHover : Theme.pillBg)
                                border.color: isActive ? "transparent" : Theme.pillBorder
                                border.width: isActive ? 0 : 1

                                Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                Text {
                                    text: modelData.label
                                    font.family: Theme.fontFamily
                                    font.variableAxes: Theme.sansAxes
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: isActive ? Theme.fontWeightBold : Theme.fontWeightMedium
                                    color: isActive ? Theme.on_primary : Theme.on_surface
                                    anchors.centerIn: parent
                                }

                                MouseArea {
                                    id: presetMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (volRoot.sink?.audio) {
                                            if (modelData.mute) {
                                                volRoot.sink.audio.muted = !volRoot.sink.audio.muted;
                                            } else {
                                                volRoot.sink.audio.volume = modelData.val;
                                                volRoot.sink.audio.muted = false;
                                            }
                                        }
                                    }
                                }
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

            // microphone input card
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: micCol.implicitHeight + (Theme.popupCardPadding * 2) + 4
                radius: Theme.radiusMd
                color: Theme.cardBg
                border.color: Theme.cardBorder
                border.width: 1

                readonly property bool micMuted: volRoot.source?.audio?.muted ?? true
                readonly property real micVol: volRoot.source?.audio?.volume ?? 0

                ColumnLayout {
                    id: micCol
                    anchors.fill: parent
                    anchors.margins: Theme.popupCardPadding + 2
                    spacing: 6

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
                            color: (volRoot.source?.audio?.muted ?? false) ? Theme.on_surface_disabled : Theme.primary
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        IconButton {
                            icon: (volRoot.source?.audio?.muted ?? false) ? Theme.iconMicMute : Theme.iconMic
                            iconSize: Theme.fontSizeMd
                            tooltip: "toggle microphone mute"
                            onClicked: {
                                if (volRoot.source?.audio) volRoot.source.audio.muted = !volRoot.source.audio.muted;
                            }
                        }

                        Item {
                            Layout.fillWidth: true
                            height: 20

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width
                                height: 8
                                radius: Theme.radiusPill
                                color: Theme.pillBg
                                border.color: Theme.pillBorder
                                border.width: 1

                                Rectangle {
                                    width: parent.width * Math.min(1.0, Math.max(0.0, (volRoot.source?.audio?.volume ?? 0) / volRoot.micMaxRatio))
                                    height: parent.height
                                    radius: Theme.radiusPill
                                    color: (volRoot.source?.audio?.muted ?? false)
                                        ? Theme.on_surface_disabled
                                        : ((volRoot.source?.audio?.volume ?? 0) > 1.01 ? Theme.warn : Theme.primary)

                                    Behavior on width { NumberAnimation { duration: 40 } }
                                }

                                Rectangle {
                                    readonly property real frac: Math.min(1.0, Math.max(0.0, (volRoot.source?.audio?.volume ?? 0) / volRoot.micMaxRatio))
                                    x: Math.max(0, Math.min(parent.width - width, (parent.width - width) * frac))
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 14
                                    height: 14
                                    radius: 7
                                    color: (volRoot.source?.audio?.muted ?? false) ? Theme.on_surface_variant : ((volRoot.source?.audio?.volume ?? 0) > 1.01 ? Theme.warn : Theme.primary)
                                    border.color: Theme.popupBg
                                    border.width: 2
                                    scale: micTrackMa.pressed ? 1.18 : (micTrackMa.containsMouse ? 1.08 : 1.0)
                                    Behavior on scale { NumberAnimation { duration: Theme.animFast } }
                                    Behavior on x { NumberAnimation { duration: 40 } }
                                }
                            }

                            MouseArea {
                                id: micTrackMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                preventStealing: true

                                function applyMicVolume(posX) {
                                    if (!volRoot.source?.audio || width <= 0) return;
                                    const clamped = Math.max(0.0, Math.min(volRoot.micMaxRatio, (posX / width) * volRoot.micMaxRatio));
                                    volRoot.source.audio.volume = clamped;
                                    if (volRoot.source.audio.muted && clamped > 0) volRoot.source.audio.muted = false;
                                }

                                onPressed: (mouse) => applyMicVolume(mouse.x)
                                onPositionChanged: (mouse) => { if (pressed) applyMicVolume(mouse.x); }
                                onWheel: (wheel) => {
                                    if (!volRoot.source?.audio || wheel.angleDelta.y === 0) return;
                                    let step = (Settings?.volumeStep ?? 5) / 100.0;
                                    let next = volRoot.source.audio.volume + (wheel.angleDelta.y > 0 ? step : -step);
                                    volRoot.source.audio.volume = Math.max(0.0, Math.min(volRoot.micMaxRatio, next));
                                    if (wheel.angleDelta.y > 0 && volRoot.source.audio.muted) volRoot.source.audio.muted = false;
                                }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: [
                                { label: "mute", val: -1, boost: false },
                                { label: "50%", val: 0.5, boost: false },
                                { label: "100%", val: 1.0, boost: false },
                                { label: "boost 150%", val: 1.5, boost: true }
                            ]

                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool micMuted: volRoot.source?.audio?.muted ?? true
                                readonly property real curVol: volRoot.source?.audio?.volume ?? 0
                                readonly property bool isActive: modelData.val < 0
                                    ? micMuted
                                    : (!micMuted && Math.abs(curVol - modelData.val) < 0.04)

                                Layout.fillWidth: true
                                height: 22
                                radius: Theme.radiusPill
                                color: isActive
                                    ? (modelData.boost ? Theme.warn : Theme.primary)
                                    : (micPresetMouse.containsMouse ? Theme.pillHover : Theme.pillBg)
                                border.color: isActive ? "transparent" : Theme.pillBorder
                                border.width: isActive ? 0 : 1

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.label
                                    font.family: Theme.fontFamily
                                    font.variableAxes: Theme.sansAxes
                                    font.pixelSize: 10
                                    font.weight: isActive ? Theme.fontWeightBold : Theme.fontWeightMedium
                                    color: isActive ? (modelData.boost ? Theme.on_warn_container : Theme.on_primary) : Theme.on_surface_variant
                                }

                                MouseArea {
                                    id: micPresetMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (!volRoot.source?.audio) return;
                                        if (modelData.val < 0) {
                                            volRoot.source.audio.muted = !volRoot.source.audio.muted;
                                        } else {
                                            volRoot.micBoost = modelData.boost || modelData.val > 1.0;
                                            volRoot.source.audio.volume = modelData.val;
                                            volRoot.source.audio.muted = false;
                                        }
                                    }
                                }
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

            // per-application playback & capture mixer + live sink/mic routing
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
                    implicitHeight: Math.min(200, streamCol.implicitHeight)
                    contentHeight: streamCol.implicitHeight
                    clip: true

                    ColumnLayout {
                        id: streamCol
                        width: parent.width
                        spacing: Theme.popupCardGap

                        Repeater {
                            model: volRoot.appStreams

                            delegate: Rectangle {
                                id: streamCard
                                required property var modelData

                                Layout.fillWidth: true
                                implicitHeight: streamCardCol.implicitHeight + 12
                                radius: Theme.radiusSm
                                color: Theme.cardBg
                                border.color: Theme.cardBorder
                                border.width: 1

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
                                    anchors.margins: 6
                                    spacing: 5

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Rectangle {
                                            Layout.preferredWidth: 22
                                            Layout.preferredHeight: 22
                                            radius: Theme.radiusXs
                                            color: Theme.pillBg

                                            IconImage {
                                                id: sIcon
                                                anchors.centerIn: parent
                                                width: 14
                                                height: 14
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
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.pixelSize: Theme.fontSizeXs
                                            font.weight: Theme.fontWeightMedium
                                            color: streamCard.streamMuted ? Theme.on_surface_disabled : Theme.on_surface
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }

                                        Dropdown {
                                            Layout.preferredWidth: 150
                                            visible: volRoot.outputDeviceItems.length > 1
                                            placeholder: "output..."
                                            model: volRoot.outputDeviceItems
                                            currentValue: streamCard.routedSink?.id ?? volRoot.sink?.id ?? null
                                            onActivated: (_, targetSinkId) => volRoot.routeStream(streamCard.modelData, targetSinkId, false)
                                        }

                                        Rectangle {
                                            Layout.preferredWidth: 22
                                            Layout.preferredHeight: 22
                                            radius: Theme.radiusSm
                                            color: streamCard.streamMuted
                                                ? Theme.error_overlay
                                                : (sMuteMouse.containsMouse ? Theme.pillHover : Theme.pillBg)
                                            border.color: streamCard.streamMuted ? Theme.error : Theme.pillBorder
                                            border.width: 1

                                            Text {
                                                anchors.centerIn: parent
                                                text: streamCard.streamMuted ? Theme.iconVolMute : Theme.iconVolHigh
                                                font.family: Theme.fontIcon
                                                font.variableAxes: Theme.iconAxes
                                                font.pixelSize: 12
                                                color: streamCard.streamMuted ? Theme.error : Theme.on_surface_variant
                                            }

                                            MouseArea {
                                                id: sMuteMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    if (streamCard.modelData?.audio) {
                                                        streamCard.modelData.audio.muted = !streamCard.modelData.audio.muted;
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        Item {
                                            Layout.fillWidth: true
                                            height: 16

                                            Rectangle {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: parent.width
                                                height: 6
                                                radius: Theme.radiusPill
                                                color: Theme.pillBg

                                                Rectangle {
                                                    width: parent.width * Math.min(1.0, Math.max(0.0, streamCard.streamVol / volRoot.maxVolRatio))
                                                    height: parent.height
                                                    radius: Theme.radiusPill
                                                    color: streamCard.streamMuted
                                                        ? Theme.on_surface_disabled
                                                        : (streamCard.streamVol > 1.005 ? Theme.warn : Theme.secondary)
                                                }
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                preventStealing: true

                                                function setStreamVol(px) {
                                                    if (!streamCard.modelData?.audio || width <= 0) return;
                                                    let v = Math.max(0.0, Math.min(volRoot.maxVolRatio, (px / width) * volRoot.maxVolRatio));
                                                    streamCard.modelData.audio.volume = v;
                                                    if (streamCard.modelData.audio.muted && v > 0) streamCard.modelData.audio.muted = false;
                                                }

                                                onPressed: (mouse) => setStreamVol(mouse.x)
                                                onPositionChanged: (mouse) => { if (pressed) setStreamVol(mouse.x); }
                                                onWheel: (wheel) => {
                                                    if (!streamCard.modelData?.audio || wheel.angleDelta.y === 0) return;
                                                    let step = (Settings?.volumeStep ?? 5) / 100.0;
                                                    let next = streamCard.modelData.audio.volume + (wheel.angleDelta.y > 0 ? step : -step);
                                                    streamCard.modelData.audio.volume = Math.max(0.0, Math.min(volRoot.maxVolRatio, next));
                                                    if (wheel.angleDelta.y > 0 && streamCard.modelData.audio.muted) streamCard.modelData.audio.muted = false;
                                                }
                                            }
                                        }

                                        Text {
                                            text: Math.round(streamCard.streamVol * 100) + "%"
                                            font.family: Theme.fontMono
                                            font.variableAxes: Theme.monoAxes
                                            font.weight: Theme.monoWeightRegular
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
                                implicitHeight: 36
                                radius: Theme.radiusSm
                                color: Theme.cardBg
                                border.color: Theme.alpha(Theme.tertiary, 0.35)
                                border.width: 1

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
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    spacing: 6

                                    Text {
                                        text: capCard.capMuted ? Theme.iconMicMute : Theme.iconMic
                                        font.family: Theme.fontIcon
                                        font.variableAxes: Theme.iconAxes
                                        font.pixelSize: 12
                                        color: capCard.capMuted ? Theme.error : Theme.tertiary
                                    }

                                    Text {
                                        text: capCard.appName
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeXs
                                        color: capCard.capMuted ? Theme.on_surface_disabled : Theme.on_surface
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    Dropdown {
                                        Layout.preferredWidth: 150
                                        visible: volRoot.inputDeviceItems.length > 1
                                        placeholder: "mic..."
                                        model: volRoot.inputDeviceItems
                                        currentValue: capCard.routedSource?.id ?? volRoot.source?.id ?? null
                                        onActivated: (_, targetSrcId) => volRoot.routeStream(capCard.modelData, targetSrcId, true)
                                    }

                                    IconButton {
                                        icon: capCard.capMuted ? Theme.iconMicMute : Theme.iconMic
                                        iconSize: 12
                                        highlighted: capCard.capMuted
                                        tooltip: capCard.capMuted ? "unmute app mic" : "mute app mic"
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
