import QtQuick
import QtQuick.Layouts
import ".."
import "../controls"
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

PopupPanel {
    id: root

    cardWidth: 424
    cardHeight: Math.min(Theme.popupMaxHeight ?? 720, Math.round(layoutContent.implicitHeight + (Theme.popupPadding * 2)))

    readonly property bool isSharp: Theme.widgetRadius <= 0

    function tonalCard(level) {
        return Theme.alpha(Theme.tonalSurface(level), Theme.isGlass ? Math.min(Theme.cardOpacity, 0.42 + level * 0.10) : Theme.cardOpacity);
    }

    property var device: UPower.displayDevice
    readonly property var physicalBattery: {
        let list = UPower.devices?.values ?? [];
        return list.find(d => d && d.isLaptopBattery)
            ?? list.find(d => d && d.nativePath && /^(BAT|CMB|macsmc)/i.test(d.nativePath))
            ?? device;
    }

    readonly property bool onBattery: UPower.onBattery ?? true
    readonly property int pct: Math.min(100, Math.max(0, Math.round((device?.percentage ?? 0) * 100)))
    readonly property bool isCharging: device?.state === UPowerDeviceState.Charging || device?.state === UPowerDeviceState.PendingCharge
    readonly property bool isFull: device?.state === UPowerDeviceState.FullyCharged || (pct >= 99 && !onBattery)

    // unified hardware + power profile state (tlp+acpi / acpi / cpufreq)
    property string powerBackend: "acpi"
    property string activeProfile: "balanced"
    property var availableProfiles: ["power-saver", "balanced", "performance"]
    readonly property bool isSaver: activeProfile === "power-saver"
    readonly property bool hasPerfProfile: availableProfiles.indexOf("performance") !== -1

    property string eppMode: ""
    property var eppChoices: []
    property bool turboAvailable: false
    property bool turboEnabled: true

    property string batKernelName: physicalBattery?.nativePath || ""
    property int cycleCount: 0
    property int startThresh: 0
    property int stopThresh: 100
    property real capFull: 0
    property real capDesign: 0
    property real voltageV: 0
    property string cpuLoad: "--"
    property bool hasDgpu: false
    property string dgpuState: ""
    property string dgpuControl: ""

    // hardware fanctl telemetry
    property bool fanAvailable: false
    property real cpuTemp: 0
    property real nvmeTemp: 0
    property int fanRpm: 0
    property string fanLevel: "auto"
    property string fanMode: "auto"
    property string curveProfile: "balanced"
    property int cpuMhz: 0
    property bool isCpuLocked: false
    property bool isShocking: false
    property bool autoPowerPolicy: true
    property int acOnlineState: -1

    property bool showDiagnostics: false
    property bool actionBusy: false
    property string actionError: ""

    readonly property color batAccent: {
        if (isCharging) return Theme.primary;
        if (pct <= 15) return Theme.error;
        if (pct <= 30) return Theme.warn;
        return Theme.primary;
    }

    onPctChanged: batRing.requestPaint()
    onBatAccentChanged: batRing.requestPaint()
    onStopThreshChanged: batRing.requestPaint()

    readonly property real watts: {
        let rate = Math.abs(device?.changeRate ?? physicalBattery?.changeRate ?? 0);
        return rate > 0 ? (Math.round(rate * 10) / 10) : 0.0;
    }

    readonly property real batteryHealth: {
        if (capDesign > 0 && capFull > 0) {
            return Math.min(100, Math.round((capFull / capDesign) * 1000) / 10);
        }
        if (physicalBattery?.healthSupported && physicalBattery?.healthPercentage > 0) {
            return Math.round(physicalBattery.healthPercentage * 10) / 10;
        }
        if (device?.healthSupported && device?.healthPercentage > 0) {
            return Math.round(device.healthPercentage * 10) / 10;
        }
        return -1.0;
    }

    readonly property string userTerm: Quickshell.env("TERMINAL") || "kitty"
    readonly property string batteryScript: decodeURIComponent(Qt.resolvedUrl("../scripts/battery.py").toString().replace(/^file:\/\//, ""))
    readonly property string sysmonScript: decodeURIComponent(Qt.resolvedUrl("../scripts/sysmon.zsh").toString().replace(/^file:\/\//, ""))

    function formatWh(rawVal) {
        if (!rawVal || rawVal <= 0) return "";
        // energy_* in sysfs is microWatt-hours
        let wh = rawVal > 100000 ? (rawVal / 1000000.0) : rawVal;
        return wh.toFixed(1);
    }

    function applyProbeText(text) {
        const lines = (text || "").trim().split("\n");
        for (let i = 0; i < lines.length; i++) {
            let line = lines[i].trim();
            let eq = line.indexOf("=");
            if (eq < 0) continue;
            let k = line.slice(0, eq).trim();
            let v = line.slice(eq + 1).trim();

            switch (k) {
                case "name": if (v) root.batKernelName = v; break;
                case "cycles": { let c = parseInt(v, 10); if (!isNaN(c) && c > 0) root.cycleCount = c; break; }
                case "start": { let st = parseInt(v, 10); if (!isNaN(st)) root.startThresh = st; break; }
                case "stop": { let sp = parseInt(v, 10); if (!isNaN(sp) && sp > 0) root.stopThresh = sp; break; }
                case "full": { let f = parseFloat(v); if (!isNaN(f) && f > 0) root.capFull = f; break; }
                case "design": { let d = parseFloat(v); if (!isNaN(d) && d > 0) root.capDesign = d; break; }
                case "voltage": { let vv = parseFloat(v); if (!isNaN(vv) && vv > 0) root.voltageV = vv; break; }
                case "load": if (v) root.cpuLoad = v; break;
                case "gpus": { let g = parseInt(v, 10); if (!isNaN(g)) root.hasDgpu = g > 1; break; }
                case "dgpu_state": root.dgpuState = v; break;
                case "dgpu_control": root.dgpuControl = v; break;
                case "ac_online": root.acOnlineState = (v === "1" ? 1 : 0); break;
                case "auto_power_policy": root.autoPowerPolicy = (v === "1"); break;
                case "backend": if (v) root.powerBackend = v; break;
                case "profile": if (v) root.activeProfile = v; break;
                case "choices": {
                    let arr = v.split(/\s+/).filter(Boolean);
                    if (arr.length > 0) root.availableProfiles = arr;
                    break;
                }
                case "epp": root.eppMode = v; break;
                case "epp_choices": root.eppChoices = v.split(/\s+/).filter(Boolean); break;
                case "turbo":
                    root.turboAvailable = true;
                    root.turboEnabled = (v === "1");
                    break;
                case "fan_available": root.fanAvailable = (v === "1"); break;
                case "cpu_temp": { let ct = parseFloat(v); if (!isNaN(ct)) root.cpuTemp = ct; break; }
                case "nvme_temp": { let nt = parseFloat(v); if (!isNaN(nt)) root.nvmeTemp = nt; break; }
                case "fan_rpm": { let rpm = parseInt(v, 10); if (!isNaN(rpm)) root.fanRpm = rpm; break; }
                case "fan_level": root.fanLevel = v; break;
                case "fan_mode": root.fanMode = v; break;
                case "curve_profile": root.curveProfile = v; break;
                case "cpu_mhz": { let mhz = parseInt(v, 10); if (!isNaN(mhz)) root.cpuMhz = mhz; break; }
                case "cpu_locked": root.isCpuLocked = (v === "1"); break;
                case "is_shocking": root.isShocking = (v === "1"); break;
            }
        }
    }

    Process {
        id: hwProbe
        command: ["python3", root.batteryScript, "probe"]
        stdout: StdioCollector {
            onStreamFinished: root.applyProbeText(text)
        }
    }

    Process {
        id: actionProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.actionBusy = false;
                let ok = true;
                let err = "";
                const lines = (text || "").trim().split("\n");
                for (let i = 0; i < lines.length; i++) {
                    let line = lines[i].trim();
                    let eq = line.indexOf("=");
                    if (eq < 0) continue;
                    let k = line.slice(0, eq).trim();
                    let v = line.slice(eq + 1).trim();
                    if (k === "ok") ok = (v === "true");
                    else if (k === "error") err = v;
                }
                root.actionError = ok ? "" : (err || "action rejected by system");
                root.refreshHardwareStats();
            }
        }
    }

    Timer {
        id: livePollTimer
        interval: 2500
        repeat: true
        running: root.open
        onTriggered: root.refreshHardwareStats()
    }

    function refreshHardwareStats() {
        if (!hwProbe.running) {
            hwProbe.running = true;
        }
    }

    function runBatteryAction(args) {
        root.actionError = "";
        root.actionBusy = true;
        if (actionProc.running) actionProc.running = false;
        actionProc.command = ["python3", root.batteryScript].concat(args);
        actionProc.running = true;
    }

    function switchPowerProfile(profileId) {
        if (root.availableProfiles.indexOf(profileId) === -1) return;
        root.activeProfile = profileId;
        if (typeof Settings !== "undefined" && Settings?.requestOsdShow) {
            let icon = profileId === "power-saver" ? Theme.iconMoon : (profileId === "performance" ? Theme.iconFlame : Theme.iconSparkles);
            let val = profileId === "power-saver" ? 33 : (profileId === "balanced" ? 66 : 100);
            Settings.requestOsdShow("power", icon, val, profileId.replace("power-", ""), "backend: " + root.powerBackend);
        }
        runBatteryAction(["set-profile", profileId]);
    }

    readonly property int brightnessClosestPreset: {
        let b = BrightnessService?.percent ?? 0;
        let opts = [25, 50, 75, 100];
        for (let i = 0; i < opts.length; i++) {
            if (Math.abs(b - opts[i]) <= 3) return opts[i];
        }
        return -1;
    }

    Component.onCompleted: refreshHardwareStats()

    onOpenChanged: {
        if (open) {
            root.actionError = "";
            refreshHardwareStats();
            batRing.requestPaint();
        }
    }

    component MiniActionChip: Rectangle {
        id: mc
        property string label: ""
        property string icon: ""
        property bool selected: false
        property bool danger: false
        property bool fillWidth: true
        signal clicked()

        Layout.fillWidth: fillWidth
        Layout.preferredHeight: 26
        implicitWidth: mcRow.implicitWidth + 14
        readonly property real pillR: root.isSharp ? 0 : Math.round(height / 2)
        readonly property real sqR: root.isSharp ? 0 : Math.min(pillR, 8)
        radius: selected ? sqR : pillR
        color: {
            if (mcMouse.pressed) return danger ? Theme.error : Theme.primary;
            if (selected) return danger ? Theme.error_overlay : Theme.primary_overlay;
            return mcMouse.containsMouse ? root.tonalCard(3) : root.tonalCard(2);
        }
        border.width: (selected || mcMouse.containsMouse || Theme.isOutlined) ? 1 : 0
        border.color: {
            if (selected) return danger ? Theme.error : Theme.alpha(Theme.primary, 0.72);
            if (mcMouse.containsMouse) return Theme.alpha(danger ? Theme.error : Theme.primary, 0.45);
            return Theme.widgetBorder;
        }

        Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

        RowLayout {
            id: mcRow
            anchors.centerIn: parent
            spacing: 4

            Text {
                visible: mc.icon !== "" && !Theme.isTextIconSet
                text: mc.icon
                font.family: Theme.fontIcon
                font.variableAxes: Theme.iconAxes
                font.pixelSize: Theme.fontSizeXs
                color: mcMouse.pressed
                    ? (mc.danger ? Theme.on_error : Theme.on_primary)
                    : (mc.danger ? Theme.error : (mc.selected ? Theme.primary : Theme.textSecondary))
            }

            Text {
                text: mc.label
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.pixelSize: 10
                font.weight: mc.selected ? Theme.monoWeightBold : Theme.monoWeightMedium
                color: mcMouse.pressed
                    ? (mc.danger ? Theme.on_error : Theme.on_primary)
                    : (mc.danger ? Theme.error : (mc.selected ? Theme.primary : Theme.textSecondary))
            }
        }

        MouseArea {
            id: mcMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: mc.clicked()
        }
    }

    content: Flickable {
        anchors.fill: parent
        contentWidth: width
        contentHeight: layoutContent.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: layoutContent
            width: parent.width
            spacing: Theme.popupSpacing

            // Hero header
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                ColumnLayout {
                    spacing: 1
                    Layout.fillWidth: true

                    Text {
                        text: "battery & power"
                        font.family: Theme.fontDisplay
                        font.variableAxes: Theme.displayAxes
                        font.pixelSize: Theme.fontSizeMd
                        font.weight: Theme.fontWeightBold
                        color: Theme.textPrimary
                    }

                    Text {
                        text: {
                            let devTag = root.batKernelName ? (root.batKernelName.toLowerCase() + " · ") : "";
                            return devTag + root.activeProfile + " (" + root.powerBackend + ")";
                        }
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.weight: Theme.monoWeightRegular
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.textSecondary
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                Rectangle {
                    height: 24
                    implicitWidth: badgeText.implicitWidth + 14
                    radius: root.isSharp ? 0 : Math.round(height / 2)
                    color: Theme.alpha(root.batAccent, 0.18)

                    Text {
                        id: badgeText
                        anchors.centerIn: parent
                        text: root.isFull ? "full" : (root.isCharging ? "charging" : (root.pct + "%"))
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Theme.monoWeightBold
                        color: root.batAccent
                    }
                }

                IconButton {
                    icon: Theme.iconClose
                    iconSize: Theme.fontSizeXs
                    tooltip: "close panel"
                    onClicked: root.open = false
                }
            }

            // Live hero circular ring gauge card
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: gaugeCol.implicitHeight + 24
                radius: root.isSharp ? 0 : Theme.radiusLg
                color: Theme.blend(root.tonalCard(1), root.batAccent, root.isCharging ? 0.14 : (root.pct <= 20 ? 0.10 : 0.05))
                border.width: Theme.isOutlined ? 1 : 0
                border.color: Theme.alpha(root.batAccent, root.isCharging ? 0.55 : 0.35)

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.effectsFastDuration
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.motionEffectsFast
                    }
                }

                ColumnLayout {
                    id: gaugeCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: 12
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Item {
                            Layout.preferredWidth: 66
                            Layout.preferredHeight: 66

                            Canvas {
                                id: batRing
                                anchors.fill: parent
                                property color ringAccent: root.batAccent
                                property color trackColor: Theme.alpha(Theme.on_surface, 0.11)
                                property color capColor: Theme.textPrimary
                                onRingAccentChanged: requestPaint()
                                onTrackColorChanged: requestPaint()
                                onVisibleChanged: if (visible) requestPaint()
                                onPaint: {
                                    let ctx = getContext("2d");
                                    if (!ctx) return;
                                    ctx.clearRect(0, 0, width, height);
                                    let cx = width / 2;
                                    let cy = height / 2;
                                    let r = Math.min(cx, cy) - 5;
                                    let lw = 6;
                                    ctx.lineWidth = lw;
                                    ctx.lineCap = "round";

                                    ctx.beginPath();
                                    ctx.arc(cx, cy, r, 0, Math.PI * 2);
                                    ctx.strokeStyle = trackColor.toString();
                                    ctx.stroke();

                                    let frac = Math.max(0.0, Math.min(1.0, root.pct / 100.0));
                                    if (frac > 0.005) {
                                        ctx.beginPath();
                                        ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * frac);
                                        ctx.strokeStyle = ringAccent.toString();
                                        ctx.stroke();
                                    }

                                    // charge cap notch on ring
                                    if (root.stopThresh > 0 && root.stopThresh < 100) {
                                        let ang = -Math.PI / 2 + Math.PI * 2 * (root.stopThresh / 100.0);
                                        let x1 = cx + Math.cos(ang) * (r - 5);
                                        let y1 = cy + Math.sin(ang) * (r - 5);
                                        let x2 = cx + Math.cos(ang) * (r + 5);
                                        let y2 = cy + Math.sin(ang) * (r + 5);
                                        ctx.beginPath();
                                        ctx.moveTo(x1, y1);
                                        ctx.lineTo(x2, y2);
                                        ctx.lineWidth = 2;
                                        ctx.strokeStyle = capColor.toString();
                                        ctx.stroke();
                                    }
                                }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: Theme.getBatteryIcon(root.pct, root.isCharging, root.isSaver, false)
                                font.family: Theme.fontIcon
                                font.variableAxes: Theme.iconAxes
                                font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeSm : Theme.fontSizeLg
                                color: root.batAccent
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            RowLayout {
                                spacing: 8

                                Text {
                                    text: root.pct + "%"
                                    font.family: Theme.fontDisplay
                                    font.variableAxes: Theme.displayAxes
                                    font.pixelSize: Math.round(30 * Theme.fontScale)
                                    font.weight: Theme.fontWeightBold
                                    color: root.batAccent
                                }

                                Rectangle {
                                    visible: root.watts > 0
                                    height: 22
                                    implicitWidth: wattTxt.implicitWidth + 12
                                    radius: root.isSharp ? 0 : Math.round(height / 2)
                                    color: root.tonalCard(0)
                                    Layout.alignment: Qt.AlignVCenter

                                    Text {
                                        id: wattTxt
                                        anchors.centerIn: parent
                                        text: (root.isCharging ? "+" : "-") + root.watts + " W"
                                        font.family: Theme.fontMono
                                        font.variableAxes: Theme.monoAxes
                                        font.pixelSize: 10
                                        font.weight: Theme.monoWeightBold
                                        color: root.batAccent
                                    }
                                }
                            }

                            Text {
                                text: {
                                    if (root.isFull) return "connected to ac power";
                                    if (root.isCharging) return "charging on ac power";
                                    return "running on battery";
                                }
                                font.family: Theme.fontDisplay
                                font.variableAxes: Theme.displayAxes
                                font.pixelSize: Theme.fontSizeSm
                                font.weight: Theme.fontWeightBold
                                color: Theme.textPrimary
                            }

                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: {
                                    if (root.isFull) {
                                        return Theme.getFlavor("battery_full", "cells balanced and full");
                                    }
                                    if (root.isCharging) {
                                        let sec = root.device?.timeToFull ?? root.physicalBattery?.timeToFull ?? 0;
                                        let fallback = sec > 0 ? (Theme.formatUptime(sec) + " until full") : "charging";
                                        return Theme.getFlavor("battery_charging", fallback);
                                    }
                                    let sec = root.device?.timeToEmpty ?? root.physicalBattery?.timeToEmpty ?? 0;
                                    let fallback = sec > 0 ? (Theme.formatUptime(sec) + " remaining") : "discharging";
                                    if (root.pct <= 20) return Theme.getFlavor("battery_low", fallback);
                                    return fallback;
                                }
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.weight: Theme.fontWeightRegular
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.textSecondary
                            }
                        }
                    }

                    // Thick gapped pill gauge with charge cap marker
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 10
                        readonly property real frac: Math.max(0.0, Math.min(1.0, root.pct / 100.0))
                        readonly property real trackR: root.isSharp ? 0 : Math.round(height / 2)
                        readonly property real fillW: Math.max(0, width * frac)
                        readonly property real gapPx: (fillW > 2 && fillW < width - 6) ? 3 : 0

                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: parent.fillW
                            visible: width > 1
                            radius: parent.trackR
                            color: root.batAccent

                            Behavior on width {
                                NumberAnimation {
                                    duration: Theme.spatialDefaultDuration
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Theme.motionSpatialDefault
                                }
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.leftMargin: parent.fillW + parent.gapPx
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            visible: width > 1
                            radius: parent.trackR
                            color: Theme.alpha(Theme.on_surface, Theme.isLightMode ? 0.12 : 0.14)
                        }

                        Rectangle {
                            visible: root.stopThresh > 0 && root.stopThresh < 100
                            x: Math.round(parent.width * (root.stopThresh / 100.0)) - 1
                            y: -1
                            width: 2
                            height: parent.height + 2
                            radius: root.isSharp ? 0 : 1
                            color: Theme.textPrimary
                            opacity: 0.85
                        }
                    }

                    RowLayout {
                        visible: root.voltageV > 0 || (root.capFull > 0 && root.capDesign > 0)
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            visible: root.capFull > 0 && root.capDesign > 0
                            text: root.formatWh(root.capFull) + " / " + root.formatWh(root.capDesign) + " Wh"
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.pixelSize: 10
                            color: Theme.textSecondary
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            visible: root.voltageV > 0
                            text: root.voltageV.toFixed(2) + " V"
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.pixelSize: 10
                            color: Theme.textSecondary
                        }
                    }
                }
            }

            // Hardware telemetry bento row (borderless tonal tiles)
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Repeater {
                    model: [
                        {
                            label: "health",
                            val: root.batteryHealth > 0 ? (root.batteryHealth.toFixed(1) + "%") : "--",
                            icon: Theme.iconHeart
                        },
                        {
                            label: "cycles",
                            val: root.cycleCount > 0 ? String(root.cycleCount) : "--",
                            icon: Theme.iconRefresh
                        },
                        {
                            label: "charge cap",
                            val: (root.stopThresh > 0 && root.stopThresh < 100) ? (root.startThresh + "–" + root.stopThresh + "%") : "100%",
                            icon: Theme.iconShield
                        }
                    ]

                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        implicitHeight: 58
                        radius: root.isSharp ? 0 : Theme.radiusMd
                        color: root.tonalCard(1)
                        border.width: Theme.isOutlined ? 1 : 0
                        border.color: Theme.cardBorder

                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 3

                            RowLayout {
                                Layout.alignment: Qt.AlignHCenter
                                spacing: 4

                                Text {
                                    visible: !Theme.isTextIconSet
                                    text: modelData.icon
                                    font.family: Theme.fontIcon
                                    font.variableAxes: Theme.iconAxes
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.primary
                                }

                                Text {
                                    text: modelData.label
                                    font.family: Theme.fontFamily
                                    font.variableAxes: Theme.sansAxes
                                    font.weight: Theme.fontWeightRegular
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.textSecondary
                                }
                            }

                            Text {
                                text: modelData.val
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.pixelSize: Theme.fontSizeSm
                                font.weight: Theme.monoWeightBold
                                color: Theme.textPrimary
                                Layout.alignment: Qt.AlignHCenter
                            }
                        }
                    }
                }
            }

            // Display brightness card
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: brightCol.implicitHeight + 20
                radius: root.isSharp ? 0 : Theme.radiusLg
                color: root.tonalCard(1)
                border.width: Theme.isOutlined ? 1 : 0
                border.color: Theme.cardBorder

                ColumnLayout {
                    id: brightCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: 10
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            visible: !Theme.isTextIconSet
                            text: Theme.iconSun
                            font.family: Theme.fontIcon
                            font.variableAxes: Theme.iconAxes
                            font.pixelSize: Theme.fontSizeSm
                            color: Theme.primary
                        }

                        Text {
                            text: "display brightness"
                            font.family: Theme.fontDisplay
                            font.variableAxes: Theme.displayAxes
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Theme.fontWeightBold
                            color: Theme.textSecondary
                            Layout.fillWidth: true
                        }

                        Text {
                            text: (BrightnessService?.percent ?? 0) + "%"
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Theme.monoWeightBold
                            color: Theme.primary
                        }
                    }

                    Slider {
                        Layout.fillWidth: true
                        from: 1
                        to: 100
                        stepSize: 1
                        showValue: false
                        value: BrightnessService?.percent ?? 50
                        accentColor: Theme.primary
                        onMoved: (val) => BrightnessService.setBrightnessPercent(Math.round(val))
                    }

                    ConnectedButtonGroup {
                        fillWidth: true
                        buttonHeight: 26
                        accentSelected: true
                        model: [
                            { label: "25%", value: 25 },
                            { label: "50%", value: 50 },
                            { label: "75%", value: 75 },
                            { label: "100%", value: 100 }
                        ]
                        currentValue: root.brightnessClosestPreset
                        onSelected: (val) => BrightnessService.setBrightnessPercent(val)
                    }
                }
            }

            // Power profile, intel epp, turbo & battery threshold card
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: ppdCol.implicitHeight + 20
                radius: root.isSharp ? 0 : Theme.radiusLg
                color: root.tonalCard(1)
                border.width: (root.isCpuLocked || Theme.isOutlined) ? 1 : 0
                border.color: root.isCpuLocked ? Theme.error : Theme.cardBorder

                ColumnLayout {
                    id: ppdCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: 10
                    spacing: 9

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            text: "power & cpu"
                            font.family: Theme.fontDisplay
                            font.variableAxes: Theme.displayAxes
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Theme.fontWeightBold
                            color: Theme.textSecondary
                            Layout.fillWidth: true
                        }

                        Rectangle {
                            visible: root.eppMode !== ""
                            height: 22
                            implicitWidth: eppBadgeTxt.implicitWidth + 12
                            radius: root.isSharp ? 0 : Math.round(height / 2)
                            color: Theme.primary_overlay

                            Text {
                                id: eppBadgeTxt
                                anchors.centerIn: parent
                                text: root.eppMode.replace("balance_", "bal-")
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.pixelSize: 10
                                font.weight: Theme.monoWeightMedium
                                color: Theme.primary
                            }
                        }

                        MiniActionChip {
                            visible: root.turboAvailable
                            fillWidth: false
                            icon: Theme.iconFlame
                            label: root.turboEnabled ? "turbo on" : "turbo off"
                            selected: root.turboEnabled
                            onClicked: root.runBatteryAction(["set-turbo", root.turboEnabled ? "off" : "on"])
                        }
                    }

                    // Connected expressive power profile selector pills
                    ConnectedButtonGroup {
                        fillWidth: true
                        buttonHeight: 34
                        accentSelected: true
                        model: [
                            { label: "saver", icon: Theme.isTextIconSet ? "" : Theme.iconMoon, value: "power-saver", disabled: root.availableProfiles.indexOf("power-saver") === -1 },
                            { label: "balanced", icon: Theme.isTextIconSet ? "" : Theme.iconSparkles, value: "balanced", disabled: root.availableProfiles.indexOf("balanced") === -1 },
                            { label: "perf", icon: Theme.isTextIconSet ? "" : Theme.iconFlame, value: "performance", disabled: !root.hasPerfProfile }
                        ]
                        currentValue: root.activeProfile
                        onSelected: (val) => root.switchPowerProfile(val)
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            text: "charge limit"
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.pixelSize: 10
                            color: Theme.textSecondary
                        }

                        ConnectedButtonGroup {
                            fillWidth: true
                            buttonHeight: 26
                            model: [
                                { label: "cap 80%", value: 80 },
                                { label: "travel 90%", value: 90 },
                                { label: "full 100%", value: 100 }
                            ]
                            currentValue: root.stopThresh >= 100 ? 100 : (root.stopThresh === 90 ? 90 : (root.stopThresh === 80 ? 80 : -1))
                            onSelected: (val) => {
                                if (val === 80) root.runBatteryAction(["set-thresholds", "75", "80"]);
                                else if (val === 90) root.runBatteryAction(["set-thresholds", "85", "90"]);
                                else root.runBatteryAction(["set-thresholds", "95", "100"]);
                            }
                        }
                    }

                    // actionable feedback if privilege elevation was rejected
                    Rectangle {
                        visible: root.actionError !== ""
                        Layout.fillWidth: true
                        implicitHeight: errTxt.implicitHeight + 12
                        radius: root.isSharp ? 0 : Theme.radiusSm
                        color: Theme.error_overlay

                        Text {
                            id: errTxt
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 6
                            text: root.actionError
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.pixelSize: 9
                            color: Theme.error
                            wrapMode: Text.WordWrap
                        }
                    }
                }
            }

            // Collapsible hardware thermals, fan curve & system monitors pill
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                readonly property real pillR: root.isSharp ? 0 : Math.round(height / 2)
                readonly property real sqR: root.isSharp ? 0 : Math.min(pillR, 10)
                radius: root.showDiagnostics ? sqR : pillR
                color: root.isCpuLocked
                    ? Theme.error_overlay
                    : (mouseDiag.containsMouse ? root.tonalCard(2) : root.tonalCard(1))
                border.width: (root.showDiagnostics || root.isCpuLocked || Theme.isOutlined) ? 1 : 0
                border.color: root.isCpuLocked
                    ? Theme.error
                    : (root.showDiagnostics ? Theme.alpha(Theme.primary, 0.45) : Theme.widgetBorder)

                Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        visible: !Theme.isTextIconSet
                        text: Theme.iconChevronDown
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.fontSizeXs
                        color: root.isCpuLocked ? Theme.error : Theme.primary
                        rotation: root.showDiagnostics ? 180 : 0

                        Behavior on rotation {
                            NumberAnimation {
                                duration: Theme.spatialFastDuration
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Theme.motionSpatialFast
                            }
                        }
                    }

                    Text {
                        text: {
                            if (root.isCpuLocked) return "400mhz lock detected · click to unstick";
                            let bits = [];
                            if (root.cpuTemp > 0) bits.push(root.cpuTemp.toFixed(0) + "°C");
                            if (root.fanRpm > 0) bits.push(root.fanRpm + " rpm");
                            if (root.cpuMhz > 0) bits.push(root.cpuMhz + " mhz");
                            bits.push("load " + root.cpuLoad);
                            return root.showDiagnostics ? "hide hardware & monitors" : bits.join("  ·  ");
                        }
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Theme.monoWeightMedium
                        color: root.isCpuLocked ? Theme.error : Theme.textSecondary
                    }
                }

                MouseArea {
                    id: mouseDiag
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.isCpuLocked) root.runBatteryAction(["fan-unstick"]);
                        else root.showDiagnostics = !root.showDiagnostics;
                    }
                }
            }

            // Hardware thermals, fanctl curve switcher, dGPU state & btop/nvtop launchers
            ColumnLayout {
                Layout.fillWidth: true
                visible: root.showDiagnostics
                spacing: 8

                Rectangle {
                    visible: root.fanAvailable || root.dgpuState !== ""
                    Layout.fillWidth: true
                    implicitHeight: thermCol.implicitHeight + 18
                    radius: root.isSharp ? 0 : Theme.radiusMd
                    color: root.tonalCard(1)
                    border.width: (root.isCpuLocked || Theme.isOutlined) ? 1 : 0
                    border.color: root.isCpuLocked ? Theme.error : Theme.cardBorder

                    ColumnLayout {
                        id: thermCol
                        anchors.fill: parent
                        anchors.margins: 9
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                visible: !Theme.isTextIconSet
                                text: Theme.iconThermo
                                font.family: Theme.fontIcon
                                font.variableAxes: Theme.iconAxes
                                font.pixelSize: Theme.fontSizeXs
                                color: root.cpuTemp >= 78 ? Theme.error : Theme.primary
                            }

                            Text {
                                text: {
                                    let segs = [];
                                    if (root.cpuTemp > 0) segs.push("cpu " + root.cpuTemp.toFixed(1) + "°c");
                                    if (root.nvmeTemp > 0) segs.push("nvme " + root.nvmeTemp.toFixed(0) + "°c");
                                    if (root.fanAvailable) segs.push("fan " + root.fanRpm + " rpm (" + root.fanMode + ")");
                                    if (root.acOnlineState !== -1) segs.push(root.acOnlineState === 1 ? "ac" : "bat");
                                    return segs.join(" · ");
                                }
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.pixelSize: 10
                                font.weight: Theme.monoWeightMedium
                                color: Theme.textPrimary
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }

                            Rectangle {
                                visible: root.dgpuState !== ""
                                implicitWidth: dgpuTxt.implicitWidth + 12
                                implicitHeight: 20
                                radius: root.isSharp ? 0 : Math.round(height / 2)
                                color: mouseDgpu.containsMouse
                                    ? root.tonalCard(3)
                                    : (root.dgpuState === "active" ? Theme.warn_overlay : Theme.primary_overlay)

                                Text {
                                    id: dgpuTxt
                                    anchors.centerIn: parent
                                    text: "dgpu: " + root.dgpuState + (root.dgpuControl !== "" ? (" (" + root.dgpuControl + ")") : "")
                                    font.family: Theme.fontMono
                                    font.variableAxes: Theme.monoAxes
                                    font.pixelSize: 9
                                    font.weight: Theme.monoWeightBold
                                    color: root.dgpuState === "active" ? Theme.warn : Theme.primary
                                }

                                MouseArea {
                                    id: mouseDgpu
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.runBatteryAction(["dgpu", root.dgpuControl === "on" ? "auto" : "on"])
                                }
                            }
                        }

                        RowLayout {
                            visible: root.fanAvailable
                            Layout.fillWidth: true
                            spacing: 4

                            MiniActionChip {
                                label: "auto"
                                selected: root.fanMode === "auto"
                                onClicked: root.runBatteryAction(["fan-level", "auto"])
                            }

                            MiniActionChip {
                                label: "quiet"
                                selected: root.fanMode === "curve" && root.curveProfile === "quiet"
                                onClicked: root.runBatteryAction(["fan-curve", "quiet"])
                            }

                            MiniActionChip {
                                label: "balanced"
                                selected: root.fanMode === "curve" && root.curveProfile === "balanced"
                                onClicked: root.runBatteryAction(["fan-curve", "balanced"])
                            }

                            MiniActionChip {
                                label: "aggr"
                                selected: root.fanMode === "curve" && root.curveProfile === "aggressive"
                                onClicked: root.runBatteryAction(["fan-curve", "aggressive"])
                            }

                            MiniActionChip {
                                label: "max"
                                selected: root.fanMode === "full-speed"
                                onClicked: root.runBatteryAction(["fan-level", "full-speed"])
                            }

                            MiniActionChip {
                                label: root.isShocking ? "shock..." : "unstick"
                                danger: root.isCpuLocked
                                selected: root.isCpuLocked || root.isShocking
                                onClicked: root.runBatteryAction(["fan-unstick"])
                            }

                            MiniActionChip {
                                label: root.autoPowerPolicy ? "ac/bat" : "manual"
                                selected: root.autoPowerPolicy
                                onClicked: root.runBatteryAction(["fan-policy", root.autoPowerPolicy ? "off" : "on"])
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 38
                    spacing: Theme.connectedGap

                    Rectangle {
                        visible: root.hasDgpu
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        readonly property real outerR: root.isSharp ? 0 : Math.round(height / 2)
                        readonly property real innerR: root.isSharp ? 0 : Math.min(outerR, Theme.connectedInnerRadius)
                        topLeftRadius: outerR
                        bottomLeftRadius: outerR
                        topRightRadius: mouseNvtop.containsMouse ? outerR : innerR
                        bottomRightRadius: mouseNvtop.containsMouse ? outerR : innerR
                        color: mouseNvtop.containsMouse ? root.tonalCard(2) : root.tonalCard(1)
                        border.width: (mouseNvtop.containsMouse || Theme.isOutlined) ? 1 : 0
                        border.color: mouseNvtop.containsMouse ? Theme.alpha(Theme.primary, 0.5) : Theme.widgetBorder

                        Behavior on topRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on bottomRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                visible: !Theme.isTextIconSet
                                text: Theme.iconTerminal
                                font.family: Theme.fontIcon
                                font.variableAxes: Theme.iconAxes
                                font.pixelSize: Theme.fontSizeSm
                                color: Theme.primary
                            }

                            Text {
                                text: "nvtop (gpu)"
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Theme.monoWeightBold
                                color: Theme.textPrimary
                            }
                        }

                        MouseArea {
                            id: mouseNvtop
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Quickshell.execDetached([root.userTerm, "-e", root.sysmonScript, "gpu"]);
                                root.open = false;
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        readonly property real outerR: root.isSharp ? 0 : Math.round(height / 2)
                        readonly property real innerR: root.isSharp ? 0 : Math.min(outerR, Theme.connectedInnerRadius)
                        topLeftRadius: root.hasDgpu ? (mouseBtop.containsMouse ? outerR : innerR) : outerR
                        bottomLeftRadius: root.hasDgpu ? (mouseBtop.containsMouse ? outerR : innerR) : outerR
                        topRightRadius: outerR
                        bottomRightRadius: outerR
                        color: mouseBtop.containsMouse ? root.tonalCard(2) : root.tonalCard(1)
                        border.width: (mouseBtop.containsMouse || Theme.isOutlined) ? 1 : 0
                        border.color: mouseBtop.containsMouse ? Theme.alpha(Theme.primary, 0.5) : Theme.widgetBorder

                        Behavior on topLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                visible: !Theme.isTextIconSet
                                text: Theme.iconCpu
                                font.family: Theme.fontIcon
                                font.variableAxes: Theme.iconAxes
                                font.pixelSize: Theme.fontSizeSm
                                color: Theme.primary
                            }

                            Text {
                                text: "btop · load " + root.cpuLoad
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Theme.monoWeightBold
                                color: Theme.textPrimary
                            }
                        }

                        MouseArea {
                            id: mouseBtop
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Quickshell.execDetached([root.userTerm, "-e", root.sysmonScript, "cpu"]);
                                root.open = false;
                            }
                        }
                    }
                }
            }
        }
    }
}
