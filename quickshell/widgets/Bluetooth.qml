// Bluetooth.qml
import QtQuick
import QtQuick.Layouts
import ".."
import "../controls"
import "../theme/barHelpers.mjs" as BarHelpers
import "../theme/confFormat.mjs" as ConfFmt
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Hyprland

BarPill {
    id: root

    readonly property bool isSharp: Theme.widgetRadius <= 0

    function tonalCard(level) {
        return Theme.alpha(Theme.tonalSurface(level), Theme.isGlass ? Math.min(Theme.cardOpacity, 0.42 + level * 0.10) : Theme.cardOpacity);
    }

    readonly property bool isFloatingBar: (Settings?.barFloating ?? false) || Theme.isIslands
    readonly property int effectiveBarMargin: isFloatingBar ? ((Settings?.barMargin > 0) ? Settings.barMargin : 8) : 0

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool isPowered: adapter ? adapter.enabled : false
    readonly property bool isDiscovering: adapter ? adapter.discovering : false
    property bool pairedOnlyFilter: false

    readonly property var rawDevices: (root.isPowered && root.adapter?.devices?.values) ? root.adapter.devices.values : []

    function isRealDeviceName(name, addr) {
        if (!name) return false;
        let trimmed = name.trim();
        if (trimmed === "" || trimmed === addr) return false;
        return !/^([0-9a-fA-F]{2}[:-]){5}[0-9a-fA-F]{2}$/.test(trimmed);
    }

    readonly property var sortedDevices: {
        let list = [];
        for (let i = 0; i < rawDevices.length; i++) {
            let d = rawDevices[i];
            if (!d) continue;
            if (root.pairedOnlyFilter && !d.paired && !d.connected) continue;
            if (!d.connected && !d.paired && !root.isRealDeviceName(d.name, d.address)) continue;
            list.push(d);
        }
        list.sort((a, b) => {
            if (a.connected !== b.connected) return a.connected ? -1 : 1;
            if (a.paired !== b.paired) return a.paired ? -1 : 1;
            return (a.name || a.address || "").localeCompare(b.name || b.address || "");
        });
        return list;
    }

    readonly property var connectedDevices: sortedDevices.filter(d => d.connected)
    readonly property bool hasConnectedDevice: connectedDevices.length > 0
    readonly property var primaryDevice: hasConnectedDevice ? connectedDevices[0] : null
    readonly property string primaryDeviceName: primaryDevice ? (primaryDevice.name || "connected").toLowerCase() : ""
    readonly property int primaryBatteryPct: primaryDevice ? getDeviceBatteryPct(primaryDevice) : -1

    // WirePlumber BlueZ audio profile map keyed by normalized MAC/name
    property var audioProfilesByAddr: ({})

    Timer {
        id: profileRefreshDelayTimer
        interval: 900
        repeat: false
        onTriggered: root.refreshAudioProfiles()
    }

    function refreshAudioProfiles() {
        if (!root.isPowered || !root.hasConnectedDevice) {
            root.audioProfilesByAddr = ({});
            return;
        }
        let py = "import json, subprocess\n" +
            "def esc(s): return s.replace('\\\\','\\\\\\\\').replace('\\n','\\\\n').replace('=','\\\\e').replace(',','\\\\c').replace(';','\\\\s').replace('|','\\\\p')\n" +
            "try:\n" +
            "  objs = json.loads(subprocess.check_output(['pw-dump'], text=True, timeout=3))\n" +
            "  out = []\n" +
            "  for o in objs:\n" +
            "    if o.get('type') != 'PipeWire:Interface:Device': continue\n" +
            "    props = o.get('info', {}).get('props', {})\n" +
            "    if props.get('device.api') != 'bluez5': continue\n" +
            "    oid = str(o.get('id', ''))\n" +
            "    mac = str(props.get('api.bluez5.address', '')).upper()\n" +
            "    params = o.get('info', {}).get('params', {})\n" +
            "    ep = params.get('EnumProfile') or []\n" +
            "    pr = params.get('Profile') or []\n" +
            "    cur_name = pr[0].get('name', '') if pr else ''\n" +
            "    pitems = []\n" +
            "    for p in ep:\n" +
            "      pname = p.get('name', '')\n" +
            "      if pname in ('off', ''): continue\n" +
            "      pitems.append(f\"{p.get('index', 0)}:{pname}:{p.get('description', pname)}\")\n" +
            "    out.append((oid, mac, cur_name, '|'.join(pitems)))\n" +
            "  print(f'count={len(out)}')\n" +
            "  for i, (oid, mac, cur_n, plist) in enumerate(out):\n" +
            "    print(f'btp.{i}.id={oid}')\n" +
            "    print(f'btp.{i}.mac={esc(mac)}')\n" +
            "    print(f'btp.{i}.cur={esc(cur_n)}')\n" +
            "    print(f'btp.{i}.profiles={esc(plist)}')\n" +
            "except Exception:\n" +
            "  print('count=0')\n";
        if (btProfileProc.running) btProfileProc.running = false;
        btProfileProc.command = ["python3", "-c", py];
        btProfileProc.running = true;
    }

    Process {
        id: btProfileProc
        stdout: StdioCollector {
            onStreamFinished: {
                let recs = ConfFmt.parseRecords(text || "", "btp") || [];
                let map = {};
                for (let i = 0; i < recs.length; i++) {
                    let r = recs[i];
                    if (!r || !r.mac) continue;
                    let list = [];
                    let rawP = String(r.profiles || "").split("|").filter(Boolean);
                    for (let j = 0; j < rawP.length; j++) {
                        let cols = rawP[j].split(":");
                        if (cols.length >= 2) {
                            list.push({
                                index: parseInt(cols[0], 10) || 0,
                                name: cols[1],
                                desc: cols.slice(2).join(":") || cols[1]
                            });
                        }
                    }
                    map[r.mac.toUpperCase()] = { id: r.id, cur: r.cur || "", list: list };
                }
                root.audioProfilesByAddr = map;
            }
        }
    }

    active: popup.open
    hovered: btMouse.containsMouse
    pressed: btMouse.pressed
    clip: true

    implicitWidth: {
        if (Theme.isVertical) return pillSize;
        if (btMouse.containsMouse || popup.open || root.hasConnectedDevice) return Math.max(pillSize, btRow.implicitWidth + 20);
        return Math.max(pillSize, btRow.implicitWidth + 16);
    }

    Behavior on implicitWidth {
        NumberAnimation {
            duration: Theme.spatialFastDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.motionSpatialFast
        }
    }

    function getDeviceBatteryPct(dev) {
        if (!dev || !dev.connected) return -1;
        if (dev.batteryAvailable !== undefined && !dev.batteryAvailable) return -1;
        let b = dev.battery;
        if (b === undefined || b === null || isNaN(b) || b <= 0) return -1;
        return b <= 1.0 ? Math.round(b * 100) : Math.round(b);
    }

    function getDeviceIcon(dev) {
        if (!dev) return Theme.iconBluetooth;
        let n = ((dev.name ?? "") + " " + (dev.icon ?? "") + " " + (dev.iconName ?? "")).toLowerCase();
        if (n.includes("headphone") || n.includes("headset") || n.includes("buds") || n.includes("airpods")
            || n.includes("audio") || n.includes("jlab") || n.includes("studio") || n.includes("soundcore")
            || n.includes("sony") || n.includes("bose") || n.includes("beats") || n.includes("wh-") || n.includes("wf-")) {
            return Theme.iconHeadphones;
        }
        if (n.includes("keyboard") || n.includes("keychron") || n.includes("hhkb")) {
            return Theme.iconKeyboard;
        }
        return dev.connected ? Theme.iconBluetoothConnected : Theme.iconBluetooth;
    }

    function shortProfileLabel(name) {
        let s = String(name || "").toLowerCase();
        if (s.indexOf("a2dp") !== -1) return "hi-fi a2dp";
        if (s.indexOf("headset") !== -1) return "mic hfp";
        return s.slice(0, 14);
    }

    function syncAnchor() {
        BarHelpers.syncPopupAnchor(root, popup, Theme.isVertical, root.effectiveBarMargin);
    }

    Row {
        id: btRow
        anchors.centerIn: parent
        spacing: 6

        Text {
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: root.isPowered ? (root.hasConnectedDevice ? Theme.iconBluetoothConnected : Theme.iconBluetooth) : Theme.iconBluetoothOff
            font.family: Theme.fontIcon
            font.variableAxes: Theme.iconAxes
            font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
            color: !root.isPowered ? Theme.on_surface_variant : (root.hasConnectedDevice || popup.open || btMouse.containsMouse ? Theme.primary : Theme.on_surface)

            Behavior on color {
                ColorAnimation {
                    duration: Theme.effectsFastDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.motionEffectsFast
                }
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: !Theme.isVertical && (root.hasConnectedDevice || btMouse.containsMouse || popup.open)
            text: !root.isPowered ? "off" : (root.hasConnectedDevice ? root.primaryDeviceName : "bluetooth")
            textFormat: Text.PlainText
            font.family: Theme.fontFamily
            font.variableAxes: Theme.sansAxes
            font.pixelSize: Theme.fontSizeSm
            font.weight: Theme.fontWeightMedium
            color: Theme.on_surface
        }
    }

    HoverFlyoutHandler {
        popup: popup
        mouseArea: btMouse
        updatePos: () => root.syncAnchor()
    }

    MouseArea {
        id: btMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                if (root.adapter) root.adapter.enabled = !root.adapter.enabled;
                return;
            }
            if (mouse.button === Qt.MiddleButton) {
                if (root.adapter && root.isPowered) root.adapter.discovering = !root.adapter.discovering;
                return;
            }
            root.syncAnchor();
            if (!popup.open) {
                popup.pinned = true;
                popup.open = true;
            } else if (!popup.pinned) {
                popup.pinned = true;
            } else {
                popup.pinned = false;
                popup.open = false;
            }
        }
    }

    Connections {
        target: Settings
        function onRequestBluetoothToggle() {
            root.syncAnchor();
            popup.open = !popup.open;
        }
        function onRequestBluetoothOpen() {
            root.syncAnchor();
            popup.open = true;
        }
        function onRequestBluetoothClose() {
            popup.open = false;
        }
    }

    PopupPanel {
        id: popup
        screen: root.barScreen
        cardWidth: 428
        cardHeight: (root.isPowered && root.sortedDevices.length > 0)
            ? Math.min(540, Math.max(280, (root.hasConnectedDevice ? 202 : 136) + Math.min(340, devCol.implicitHeight)))
            : 300

        onOpenChanged: {
            if (open) root.refreshAudioProfiles();
        }

        content: ColumnLayout {
            anchors.fill: parent
            spacing: Theme.popupSpacing

            // Header
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 38
                    Layout.preferredHeight: 38
                    radius: root.isSharp ? 0 : (root.isPowered ? Math.round(height / 2) : Math.min(Math.round(height / 2), 10))
                    color: !root.isPowered ? root.tonalCard(2) : Theme.primary_overlay

                    Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                    Text {
                        anchors.centerIn: parent
                        text: root.isPowered ? (root.hasConnectedDevice ? Theme.iconBluetoothConnected : Theme.iconBluetooth) : Theme.iconBluetoothOff
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeSm : Theme.fontSizeLg
                        color: root.isPowered ? Theme.primary : Theme.on_surface_variant
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: "bluetooth & audio"
                        font.family: Theme.fontDisplay
                        font.variableAxes: Theme.displayAxes
                        font.pixelSize: Theme.fontSizeMd
                        font.weight: Theme.fontWeightBold
                        color: Theme.on_surface
                    }

                    Text {
                        text: {
                            if (!root.isPowered) return "adapter powered down · radio silence";
                            if (root.isDiscovering) return "scanning nearby airwaves...";
                            if (root.hasConnectedDevice) return root.connectedDevices.length + " connected · " + root.primaryDeviceName;
                            return root.sortedDevices.length + " known device" + (root.sortedDevices.length === 1 ? "" : "s");
                        }
                        textFormat: Text.PlainText
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.weight: Theme.fontWeightRegular
                        font.pixelSize: Theme.fontSizeXs
                        color: root.isDiscovering ? Theme.warn : Theme.on_surface_variant
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                Rectangle {
                    height: 24
                    implicitWidth: statusText.implicitWidth + 14
                    radius: root.isSharp ? 0 : Math.round(height / 2)
                    color: !root.isPowered ? root.tonalCard(2) : (root.isDiscovering ? Theme.warn_overlay : Theme.primary_overlay)

                    Text {
                        id: statusText
                        anchors.centerIn: parent
                        text: !root.isPowered ? "off" : (root.isDiscovering ? "scanning" : (root.hasConnectedDevice ? (root.connectedDevices.length + " linked") : "ready"))
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Theme.monoWeightBold
                        color: !root.isPowered ? Theme.on_surface_variant : (root.isDiscovering ? Theme.warn : Theme.primary)
                    }
                }

                ToggleSwitch {
                    checked: root.isPowered
                    onToggled: {
                        if (root.adapter) root.adapter.enabled = !root.adapter.enabled;
                    }
                }

                IconButton {
                    icon: Theme.iconClose
                    iconSize: Theme.fontSizeXs
                    tooltip: "close panel"
                    onClicked: popup.open = false
                }
            }

            // Crisp connected hero card when at least one device is linked
            Rectangle {
                id: heroBtCard
                visible: root.isPowered && root.hasConnectedDevice
                Layout.fillWidth: true
                implicitHeight: heroBtRow.implicitHeight + 20
                readonly property real outerR: root.isSharp ? 0 : Theme.radiusLg
                radius: outerR
                color: Theme.blend(root.tonalCard(1), Theme.primary, Theme.isLightMode ? 0.10 : 0.14)
                border.width: Theme.isOutlined ? 1 : 0
                border.color: Theme.alpha(Theme.primary, 0.5)

                RowLayout {
                    id: heroBtRow
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 10

                    Rectangle {
                        Layout.preferredWidth: 36
                        Layout.preferredHeight: 36
                        radius: root.isSharp ? 0 : Math.min(Math.round(height / 2), Theme.innerRadius(heroBtCard.outerR, 10))
                        color: Theme.alpha(Theme.primary, 0.22)

                        Text {
                            anchors.centerIn: parent
                            text: root.getDeviceIcon(root.primaryDevice)
                            font.family: Theme.fontIcon
                            font.variableAxes: Theme.iconAxes
                            font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeMd
                            color: Theme.primary
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            text: root.primaryDeviceName
                            textFormat: Text.PlainText
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.pixelSize: Theme.fontSizeSm
                            font.weight: Theme.fontWeightBold
                            color: Theme.primary
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        Text {
                            text: root.primaryBatteryPct >= 0
                                ? ("connected · battery " + root.primaryBatteryPct + "%")
                                : "active link · tap to manage"
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.pixelSize: 10
                            color: root.primaryBatteryPct >= 0 && root.primaryBatteryPct <= 20 ? Theme.error : Theme.on_surface_variant
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    Rectangle {
                        visible: root.primaryBatteryPct >= 0
                        height: 22
                        implicitWidth: heroBatTxt.implicitWidth + 12
                        radius: root.isSharp ? 0 : Math.round(height / 2)
                        color: root.tonalCard(0)

                        Text {
                            id: heroBatTxt
                            anchors.centerIn: parent
                            text: root.primaryBatteryPct + "%"
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.pixelSize: 10
                            font.weight: Theme.monoWeightBold
                            color: Theme.getBatteryColor(root.primaryBatteryPct, false)
                        }
                    }

                    Rectangle {
                        height: 28
                        implicitWidth: heroDiscTxt.implicitWidth + 14
                        radius: root.isSharp ? 0 : Math.round(height / 2)
                        color: heroDiscMa.containsMouse ? Theme.error_overlay : root.tonalCard(0)

                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        Text {
                            id: heroDiscTxt
                            anchors.centerIn: parent
                            text: "disconnect"
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Theme.fontWeightBold
                            color: heroDiscMa.containsMouse ? Theme.error : Theme.on_surface
                        }

                        MouseArea {
                            id: heroDiscMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.primaryDevice?.disconnect) root.primaryDevice.disconnect();
                                profileRefreshDelayTimer.restart();
                            }
                        }
                    }
                }
            }

            // Main devices card
            Rectangle {
                id: listCard
                Layout.fillWidth: true
                Layout.fillHeight: true
                readonly property real outerR: root.isSharp ? 0 : Theme.radiusLg
                radius: outerR
                color: root.tonalCard(1)
                border.width: Theme.isOutlined ? 1 : 0
                border.color: Theme.cardBorder
                clip: true

                // Subtle scanning progress bar inset inside top corners
                Item {
                    id: scanBarWrap
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.leftMargin: root.isSharp ? 0 : listCard.outerR
                    anchors.rightMargin: root.isSharp ? 0 : listCard.outerR
                    anchors.topMargin: 2
                    height: 3
                    visible: root.isDiscovering
                    z: 2
                    clip: true

                    Rectangle {
                        id: scanBarTrack
                        anchors.fill: parent
                        radius: root.isSharp ? 0 : Math.round(height / 2)
                        color: Theme.alpha(Theme.primary, 0.14)
                    }

                    Rectangle {
                        id: scanRunner
                        width: Math.max(48, parent.width * 0.28)
                        height: parent.height
                        radius: root.isSharp ? 0 : Math.round(height / 2)
                        color: Theme.primary
                        x: -width

                        SequentialAnimation on x {
                            running: root.isDiscovering
                            loops: Animation.Infinite
                            NumberAnimation {
                                from: -scanRunner.width
                                to: scanBarWrap.width
                                duration: 1250
                                easing.type: Easing.InOutCubic
                            }
                        }
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            text: "devices (" + root.sortedDevices.length + ")"
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.pixelSize: Theme.fontSizeSm
                            font.weight: Theme.fontWeightBold
                            color: Theme.on_surface
                        }

                        Item { Layout.fillWidth: true }

                        ConnectedButtonGroup {
                            visible: root.isPowered
                            buttonHeight: 24
                            model: [
                                { label: "all", value: false },
                                { label: "paired", value: true }
                            ]
                            currentValue: root.pairedOnlyFilter
                            onSelected: (val) => root.pairedOnlyFilter = Boolean(val)
                        }

                        Rectangle {
                            visible: root.isPowered && root.adapter !== null
                            height: 24
                            implicitWidth: discTxt.implicitWidth + 12
                            radius: root.isSharp ? 0 : ((root.adapter?.discoverable) ? Math.min(Math.round(height / 2), 7) : Math.round(height / 2))
                            color: root.adapter?.discoverable ? Theme.primary_overlay : root.tonalCard(2)

                            Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                            Text {
                                id: discTxt
                                anchors.centerIn: parent
                                text: root.adapter?.discoverable ? "visible" : "hidden"
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.pixelSize: 10
                                font.weight: root.adapter?.discoverable ? Theme.monoWeightBold : Theme.monoWeightRegular
                                color: root.adapter?.discoverable ? Theme.primary : Theme.on_surface_variant
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.adapter) root.adapter.discoverable = !root.adapter.discoverable;
                                }
                            }
                        }

                        Rectangle {
                            visible: root.isPowered && root.adapter !== null
                            height: 24
                            implicitWidth: scanChipRow.implicitWidth + 14
                            radius: root.isSharp ? 0 : (root.isDiscovering ? Math.min(Math.round(height / 2), 7) : Math.round(height / 2))
                            color: root.isDiscovering ? Theme.primary : (scanMouse.containsMouse ? root.tonalCard(3) : root.tonalCard(2))

                            Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                            RowLayout {
                                id: scanChipRow
                                anchors.centerIn: parent
                                spacing: 4

                                Text {
                                    visible: !Theme.isTextIconSet
                                    text: Theme.iconRefresh
                                    font.family: Theme.fontIcon
                                    font.variableAxes: Theme.iconAxes
                                    font.pixelSize: Theme.fontSizeXs
                                    color: root.isDiscovering ? Theme.on_primary : Theme.on_surface_variant

                                    RotationAnimator on rotation {
                                        running: root.isDiscovering
                                        from: 0
                                        to: 360
                                        duration: 1400
                                        loops: Animation.Infinite
                                    }
                                }

                                Text {
                                    text: root.isDiscovering ? "stop" : "scan"
                                    font.family: Theme.fontFamily
                                    font.variableAxes: Theme.sansAxes
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: root.isDiscovering ? Theme.fontWeightBold : Theme.fontWeightMedium
                                    color: root.isDiscovering ? Theme.on_primary : Theme.on_surface_variant
                                }
                            }

                            MouseArea {
                                id: scanMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.adapter) root.adapter.discovering = !root.adapter.discovering;
                                }
                            }
                        }
                    }

                    Flickable {
                        id: devFlick
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        contentWidth: width
                        contentHeight: devCol.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds
                        visible: root.isPowered && root.sortedDevices.length > 0

                        Column {
                            id: devCol
                            width: devFlick.width
                            spacing: 6

                            Repeater {
                                model: root.sortedDevices

                                delegate: Rectangle {
                                    id: btDeviceDelegate
                                    required property var modelData
                                    property bool menuOpen: false
                                    readonly property int batPct: root.getDeviceBatteryPct(modelData)
                                    readonly property string addrKey: String(modelData?.address || "").toUpperCase()
                                    readonly property var wpProfInfo: root.audioProfilesByAddr[addrKey] ?? null
                                    readonly property bool hasAudioProfiles: Boolean(modelData?.connected && wpProfInfo && wpProfInfo.list && wpProfInfo.list.length > 1)
                                    readonly property bool hasMenuActions: Boolean(modelData?.paired || modelData?.connected)
                                    readonly property real rowOuterR: root.isSharp ? 0 : Math.min(Theme.radiusMd, Theme.innerRadius(listCard.outerR, 10))

                                    width: devCol.width
                                    implicitHeight: devInnerCol.implicitHeight + 16
                                    radius: rowOuterR
                                    color: modelData.connected
                                        ? Theme.primary_overlay
                                        : (dMouse.containsMouse ? root.tonalCard(3) : root.tonalCard(2))
                                    border.width: (modelData.connected || dMouse.containsMouse || btDeviceDelegate.menuOpen || Theme.isOutlined) ? 1 : 0
                                    border.color: modelData.connected
                                        ? Theme.alpha(Theme.primary, 0.55)
                                        : (dMouse.containsMouse ? Theme.alpha(Theme.primary, 0.35) : Theme.widgetBorder)

                                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                                    Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                    MouseArea {
                                        id: dMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (modelData.connected) {
                                                if (modelData.disconnect) modelData.disconnect();
                                            } else {
                                                if (modelData.connect) modelData.connect();
                                            }
                                            profileRefreshDelayTimer.restart();
                                        }
                                    }

                                    ColumnLayout {
                                        id: devInnerCol
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        spacing: 7

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 10

                                            Rectangle {
                                                Layout.preferredWidth: 34
                                                Layout.preferredHeight: 34
                                                radius: root.isSharp
                                                    ? 0
                                                    : (modelData.connected
                                                        ? Math.round(height / 2)
                                                        : Math.min(Math.round(height / 2), Math.max(6, Theme.innerRadius(btDeviceDelegate.rowOuterR, 8))))
                                                color: modelData.connected ? Theme.alpha(Theme.primary, 0.22) : root.tonalCard(1)

                                                Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: root.getDeviceIcon(modelData)
                                                    font.family: Theme.fontIcon
                                                    font.variableAxes: Theme.iconAxes
                                                    font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeMd
                                                    color: modelData.connected ? Theme.primary : Theme.on_surface_variant
                                                }
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 2

                                                Text {
                                                    text: (modelData.name || modelData.address || "unknown device").toLowerCase()
                                                    textFormat: Text.PlainText
                                                    font.family: Theme.fontFamily
                                                    font.variableAxes: Theme.sansAxes
                                                    font.pixelSize: Theme.fontSizeSm
                                                    font.weight: modelData.connected ? Theme.fontWeightBold : Theme.fontWeightDemiBold
                                                    color: modelData.connected ? Theme.primary : Theme.on_surface
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }

                                                RowLayout {
                                                    spacing: 5

                                                    Text {
                                                        text: {
                                                            if (modelData.pairing) return "pairing...";
                                                            if (modelData.connected) return "connected";
                                                            return modelData.paired ? "paired" : "available";
                                                        }
                                                        font.family: Theme.fontMono
                                                        font.variableAxes: Theme.monoAxes
                                                        font.pixelSize: 10
                                                        color: modelData.connected ? Theme.primary : Theme.on_surface_variant
                                                    }

                                                    Text {
                                                        visible: modelData.trusted
                                                        text: "· trusted"
                                                        font.family: Theme.fontMono
                                                        font.variableAxes: Theme.monoAxes
                                                        font.pixelSize: 10
                                                        color: Theme.on_surface_variant
                                                    }

                                                    Text {
                                                        visible: btDeviceDelegate.batPct >= 0
                                                        text: "· " + btDeviceDelegate.batPct + "%"
                                                        font.family: Theme.fontMono
                                                        font.variableAxes: Theme.monoAxes
                                                        font.pixelSize: 10
                                                        font.weight: Theme.monoWeightBold
                                                        color: Theme.getBatteryColor(btDeviceDelegate.batPct, false)
                                                    }
                                                }
                                            }

                                            // SplitButton for paired/connected devices, single pill for unpaired discovery
                                            SplitButton {
                                                visible: btDeviceDelegate.hasMenuActions
                                                buttonHeight: 28
                                                isAccent: modelData.connected
                                                filled: false
                                                checked: btDeviceDelegate.menuOpen
                                                label: {
                                                    if (modelData.pairing) return "cancel";
                                                    if (modelData.connected) return "linked";
                                                    return "connect";
                                                }
                                                onClicked: {
                                                    if (modelData.pairing && modelData.cancelPair) {
                                                        modelData.cancelPair();
                                                    } else if (modelData.connected && modelData.disconnect) {
                                                        modelData.disconnect();
                                                    } else if (modelData.connect) {
                                                        modelData.connect();
                                                    }
                                                    profileRefreshDelayTimer.restart();
                                                }
                                                onTrailingClicked: btDeviceDelegate.menuOpen = !btDeviceDelegate.menuOpen
                                            }

                                            Rectangle {
                                                visible: !btDeviceDelegate.hasMenuActions
                                                height: 28
                                                implicitWidth: pairActTxt.implicitWidth + 16
                                                radius: root.isSharp ? 0 : Math.round(height / 2)
                                                color: pairActMa.containsMouse ? Theme.primary : Theme.primary_overlay

                                                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                                Text {
                                                    id: pairActTxt
                                                    anchors.centerIn: parent
                                                    text: modelData.pairing ? "cancel" : "pair"
                                                    font.family: Theme.fontFamily
                                                    font.variableAxes: Theme.sansAxes
                                                    font.pixelSize: Theme.fontSizeXs
                                                    font.weight: Theme.fontWeightBold
                                                    color: pairActMa.containsMouse ? Theme.on_primary : Theme.primary
                                                }

                                                MouseArea {
                                                    id: pairActMa
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        if (modelData.pairing && modelData.cancelPair) {
                                                            modelData.cancelPair();
                                                        } else if (modelData.pair) {
                                                            modelData.pair();
                                                        }
                                                        profileRefreshDelayTimer.restart();
                                                    }
                                                }
                                            }
                                        }

                                        // Inline expanded menu actions (trust / disconnect / forget)
                                        RowLayout {
                                            visible: btDeviceDelegate.menuOpen && btDeviceDelegate.hasMenuActions
                                            Layout.fillWidth: true
                                            spacing: Theme.connectedGap

                                            Rectangle {
                                                Layout.fillWidth: true
                                                height: 26
                                                readonly property real outerR: root.isSharp ? 0 : Math.round(height / 2)
                                                readonly property real innerR: root.isSharp ? 0 : Math.min(outerR, Theme.connectedInnerRadius)
                                                topLeftRadius: outerR
                                                bottomLeftRadius: outerR
                                                topRightRadius: modelData.trusted ? outerR : innerR
                                                bottomRightRadius: modelData.trusted ? outerR : innerR
                                                color: modelData.trusted ? Theme.primary_overlay : root.tonalCard(1)

                                                RowLayout {
                                                    anchors.centerIn: parent
                                                    spacing: 4
                                                    Text {
                                                        visible: !Theme.isTextIconSet
                                                        text: Theme.iconShield
                                                        font.family: Theme.fontIcon
                                                        font.variableAxes: Theme.iconAxes
                                                        font.pixelSize: 11
                                                        color: modelData.trusted ? Theme.primary : Theme.on_surface_variant
                                                    }
                                                    Text {
                                                        text: modelData.trusted ? "trusted" : "trust"
                                                        font.family: Theme.fontMono
                                                        font.variableAxes: Theme.monoAxes
                                                        font.pixelSize: 10
                                                        font.weight: modelData.trusted ? Theme.monoWeightBold : Theme.monoWeightMedium
                                                        color: modelData.trusted ? Theme.primary : Theme.on_surface_variant
                                                    }
                                                }

                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: modelData.trusted = !modelData.trusted
                                                }
                                            }

                                            Rectangle {
                                                visible: modelData.connected
                                                Layout.fillWidth: true
                                                height: 26
                                                readonly property real outerR: root.isSharp ? 0 : Math.round(height / 2)
                                                readonly property real innerR: root.isSharp ? 0 : Math.min(outerR, Theme.connectedInnerRadius)
                                                topLeftRadius: innerR
                                                bottomLeftRadius: innerR
                                                topRightRadius: outerR
                                                bottomRightRadius: outerR
                                                color: menuDiscMa.containsMouse ? Theme.error_overlay : root.tonalCard(1)

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "disconnect"
                                                    font.family: Theme.fontMono
                                                    font.variableAxes: Theme.monoAxes
                                                    font.pixelSize: 10
                                                    font.weight: Theme.monoWeightBold
                                                    color: menuDiscMa.containsMouse ? Theme.error : Theme.on_surface
                                                }

                                                MouseArea {
                                                    id: menuDiscMa
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        if (modelData.disconnect) modelData.disconnect();
                                                        btDeviceDelegate.menuOpen = false;
                                                        profileRefreshDelayTimer.restart();
                                                    }
                                                }
                                            }

                                            Rectangle {
                                                visible: modelData.paired && !modelData.connected && modelData.forget !== undefined
                                                Layout.fillWidth: true
                                                height: 26
                                                readonly property real outerR: root.isSharp ? 0 : Math.round(height / 2)
                                                readonly property real innerR: root.isSharp ? 0 : Math.min(outerR, Theme.connectedInnerRadius)
                                                topLeftRadius: innerR
                                                bottomLeftRadius: innerR
                                                topRightRadius: outerR
                                                bottomRightRadius: outerR
                                                color: forgetMa.containsMouse ? Theme.error_overlay : root.tonalCard(1)

                                                RowLayout {
                                                    anchors.centerIn: parent
                                                    spacing: 4
                                                    Text {
                                                        visible: !Theme.isTextIconSet
                                                        text: Theme.iconTrash
                                                        font.family: Theme.fontIcon
                                                        font.variableAxes: Theme.iconAxes
                                                        font.pixelSize: 11
                                                        color: forgetMa.containsMouse ? Theme.error : Theme.on_surface_variant
                                                    }
                                                    Text {
                                                        text: "forget"
                                                        font.family: Theme.fontMono
                                                        font.variableAxes: Theme.monoAxes
                                                        font.pixelSize: 10
                                                        font.weight: Theme.monoWeightBold
                                                        color: forgetMa.containsMouse ? Theme.error : Theme.on_surface_variant
                                                    }
                                                }

                                                MouseArea {
                                                    id: forgetMa
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        if (modelData.forget) modelData.forget();
                                                        btDeviceDelegate.menuOpen = false;
                                                    }
                                                }
                                            }
                                        }

                                        // BlueZ PipeWire profile switcher (A2DP Hi-Fi vs HFP Mic)
                                        RowLayout {
                                            visible: btDeviceDelegate.hasAudioProfiles
                                            Layout.fillWidth: true
                                            spacing: 6

                                            Text {
                                                text: "codec"
                                                font.family: Theme.fontMono
                                                font.variableAxes: Theme.monoAxes
                                                font.pixelSize: 10
                                                color: Theme.on_surface_variant
                                            }

                                            ConnectedButtonGroup {
                                                buttonHeight: 22
                                                accentSelected: true
                                                model: {
                                                    let src = btDeviceDelegate.wpProfInfo ? btDeviceDelegate.wpProfInfo.list : [];
                                                    return src.map(p => ({ label: root.shortProfileLabel(p.name), value: p.index, name: p.name }));
                                                }
                                                currentValue: {
                                                    let info = btDeviceDelegate.wpProfInfo;
                                                    if (!info || !info.list) return -1;
                                                    for (let i = 0; i < info.list.length; i++) {
                                                        if (info.list[i].name === info.cur) return info.list[i].index;
                                                    }
                                                    return -1;
                                                }
                                                onSelected: (profIdx) => {
                                                    let cid = btDeviceDelegate.wpProfInfo?.id;
                                                    if (cid) {
                                                        Quickshell.execDetached(["wpctl", "set-profile", String(cid), String(profIdx)]);
                                                        profileRefreshDelayTimer.restart();
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: !root.isPowered || root.sortedDevices.length === 0

                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 8

                            Rectangle {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: 52
                                Layout.preferredHeight: 52
                                radius: root.isSharp ? 0 : Math.round(height / 2)
                                color: root.tonalCard(2)

                                Text {
                                    anchors.centerIn: parent
                                    text: !root.isPowered ? Theme.iconBluetoothOff : Theme.iconBluetooth
                                    font.family: Theme.fontIcon
                                    font.variableAxes: Theme.iconAxes
                                    font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeMd : Theme.fontSizeTitle
                                    color: root.isDiscovering ? Theme.primary : Theme.on_surface_variant
                                }
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: !root.isPowered
                                    ? "bluetooth is disabled"
                                    : (root.isDiscovering ? "searching for nearby devices..." : "no matching devices found")
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.pixelSize: Theme.fontSizeSm
                                font.weight: Theme.fontWeightBold
                                color: Theme.on_surface
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: !root.isPowered
                                    ? (Theme.kaoSleepy + " flip the switch above or right-click the bar icon")
                                    : (Theme.kaoEmpty + " hit 'scan' to wake up the adapter")
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.weight: Theme.fontWeightRegular
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.on_surface_variant
                            }
                        }
                    }
                }
            }
        }
    }
}
