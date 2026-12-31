// NetworkStatus.qml
import QtQuick
import QtQuick.Layouts
import ".."
import "../controls"
import "../services"
import "../theme/barHelpers.mjs" as BarHelpers
import "../theme/confFormat.mjs" as ConfFmt
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Hyprland

BarPill {
    id: root

    readonly property bool isSharp: Theme.widgetRadius <= 0

    function tonalCard(level) {
        return Theme.alpha(Theme.tonalSurface(level), Theme.isGlass ? Math.min(Theme.cardOpacity, 0.42 + level * 0.10) : Theme.cardOpacity);
    }

    readonly property bool isFloatingBar: (Settings?.barFloating ?? false) || Theme.isIslands
    readonly property int effectiveBarMargin: isFloatingBar ? ((Settings?.barMargin > 0) ? Settings.barMargin : 8) : 0

    readonly property string activeSsidLower: (NetworkService.activeSsid || "").toLowerCase()
    readonly property int activeSignalPct: {
        let s = NetworkService.signalStrength ?? 0;
        return Math.round(s <= 1.0 && s > 0 ? s * 100 : s);
    }
    readonly property string netIcon: Theme.getWifiIcon(
        root.activeSignalPct,
        NetworkService.wifiEnabled && NetworkService.isWifiConnected,
        NetworkService.isWiredConnected
    )

    readonly property var rawNetworks: (NetworkService.wifiEnabled && NetworkService.wifiDevice?.networks?.values)
        ? NetworkService.wifiDevice.networks.values
        : []

    readonly property var sortedNetworks: {
        let list = [];
        for (let i = 0; i < rawNetworks.length; i++) {
            let n = rawNetworks[i];
            if (!n) continue;
            if (!n.connected && (!n.name || n.name.trim() === "")) continue;
            list.push(n);
        }
        list.sort((a, b) => {
            if (!!a.connected !== !!b.connected) return a.connected ? -1 : 1;
            return (b.signalStrength ?? 0) - (a.signalStrength ?? 0);
        });
        return list;
    }

    // backend networkmanager telemetry via network.py (--kv forces stable key=value output)
    readonly property string netScript: decodeURIComponent(Qt.resolvedUrl("../scripts/network.py").toString().replace(/^file:\/\//, ""))
    property string activeTab: "wifi" // wifi | vpn | hotspot
    property string ifaceName: ""
    property string ip4Addr: ""
    property string gatewayAddr: ""
    property string dnsAddr: ""
    property real rxRateBps: 0
    property real txRateBps: 0
    property string _lastIface: ""
    property real _lastRxBytes: -1
    property real _lastTxBytes: -1
    property real _lastSampleMs: 0
    property bool hotspotActive: false
    property string hotspotName: ""
    property var vpnProfiles: []
    property var savedProfiles: []
    property bool showSavedManager: false
    property string statusError: ""
    property bool busyAction: false

    // wi-fi / hotspot qr sheet state
    property bool showQrSheet: false
    property string qrSsid: ""
    property string qrPassword: ""
    property bool qrRevealPass: false
    property var qrRows: []
    property bool qrCopied: false

    readonly property bool anyVpnActive: {
        for (let i = 0; i < vpnProfiles.length; i++) {
            if (vpnProfiles[i].active === "true") return true;
        }
        return false;
    }

    function sanitizeDisplay(text) {
        return String(text ?? "").replace(/\x1b(?:\][^\x07\x1b]*(?:\x07|\x1b\\)|\[[0-?]*[ -/]*[@-~]|[@-Z\\-_])/g, "").replace(/[\x00-\x1f\x7f-\x9f]/g, " ");
    }

    function parseKv(text) {
        let raw = ConfFmt.parseFlatConf(text || "");
        let out = {};
        for (let k in raw) out[k] = ConfFmt.unescapeField(raw[k]);
        return out;
    }

    function formatSpeed(bps) {
        if (!bps || bps < 1024) return Math.round(bps || 0) + " B/s";
        if (bps < 1024 * 1024) return (bps / 1024).toFixed(1) + " KB/s";
        return (bps / (1024 * 1024)).toFixed(2) + " MB/s";
    }

    function resetRateBaseline() {
        root.rxRateBps = 0;
        root.txRateBps = 0;
        root._lastRxBytes = -1;
        root._lastTxBytes = -1;
        root._lastSampleMs = 0;
    }

    Component.onCompleted: root.refreshNetStatus()

    Process {
        id: netProbeProc
        command: ["python3", root.netScript, "--kv", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                let kv = root.parseKv(text);
                let nextIface = kv.iface || "";
                // switching wifi <-> ethernet changes byte counters; reset so we don't spike to 2 GB/s
                if (nextIface !== root._lastIface) {
                    root.resetRateBaseline();
                    root._lastIface = nextIface;
                }

                root.ifaceName = root.sanitizeDisplay(nextIface);
                root.ip4Addr = root.sanitizeDisplay(kv.ip4 || "");
                root.gatewayAddr = root.sanitizeDisplay(kv.gateway || "");
                root.dnsAddr = root.sanitizeDisplay(kv.dns || "");
                root.hotspotActive = (kv.hotspot_active === "true");
                root.hotspotName = root.sanitizeDisplay(kv.hotspot_name || "");
                root.vpnProfiles = ConfFmt.parseRecords(text || "", "vpn") || [];
                root.savedProfiles = ConfFmt.parseRecords(text || "", "saved") || [];

                let nowMs = Date.now();
                let rx = parseFloat(kv.rx_bytes || "0") || 0;
                let tx = parseFloat(kv.tx_bytes || "0") || 0;
                if (root._lastSampleMs > 0 && root._lastRxBytes >= 0 && nowMs > root._lastSampleMs) {
                    let dt = (nowMs - root._lastSampleMs) / 1000.0;
                    root.rxRateBps = Math.max(0, (rx - root._lastRxBytes) / dt);
                    root.txRateBps = Math.max(0, (tx - root._lastTxBytes) / dt);
                }
                root._lastRxBytes = rx;
                root._lastTxBytes = tx;
                root._lastSampleMs = nowMs;
            }
        }
    }

    Process {
        id: netActProc
        property string _pendingPassword: ""
        property bool _sendPassword: false
        stdinEnabled: true
        onStarted: {
            if (_sendPassword) {
                const pw = _pendingPassword;
                _pendingPassword = "";
                _sendPassword = false;
                write(pw + "\n");
            }
        }
        onExited: {
            if (!running) {
                _pendingPassword = "";
                _sendPassword = false;
            }
            root.busyAction = false;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                root.busyAction = false;
                let kv = root.parseKv(text);
                root.statusError = (kv.ok === "false") ? (kv.error || "command failed") : "";
                root.refreshNetStatus();
                if (root.activeTab === "hotspot" && kv.ok === "true" && kv.active === "true") {
                    if (kv.password && Settings) {
                        Settings.hotspotPassword = kv.password;
                    }
                    root.fetchWifiQr(kv.ssid || "", kv.password || "");
                }
            }
        }
    }

    // passes wi-fi passwords over stdin to network.py so secrets stay off argv
    Process {
        id: wifiConnectProc
        property string _pendingPassword: ""
        property bool _sendPassword: false
        stdinEnabled: true
        onStarted: {
            if (_sendPassword) {
                const pw = _pendingPassword;
                _pendingPassword = "";
                _sendPassword = false;
                write(pw + "\n");
            }
        }
        onExited: (code) => {
            _pendingPassword = "";
            _sendPassword = false;
            root.busyAction = false;
            if (code === 0) {
                root.statusError = "";
                NetworkService.rescan();
                root.refreshNetStatus();
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                let msg = (text || "").trim();
                if (msg !== "") {
                    let lines = msg.split("\n").map(s => s.trim()).filter(Boolean);
                    root.statusError = lines.length > 0 ? lines[lines.length - 1] : msg;
                }
            }
        }
    }

    Process {
        id: qrProc
        property string _pendingPassword: ""
        property bool _sendPassword: false
        stdinEnabled: true
        onStarted: {
            if (_sendPassword) {
                const pw = _pendingPassword;
                _pendingPassword = "";
                _sendPassword = false;
                write(pw + "\n");
            }
        }
        onExited: {
            if (!running) {
                _pendingPassword = "";
                _sendPassword = false;
            }
        }
        stdout: StdioCollector {
            onStreamFinished: {
                let kv = root.parseKv(text);
                if (kv.ok === "true" && kv.rows) {
                    root.qrSsid = root.sanitizeDisplay(kv.ssid || "");
                    root.qrPassword = kv.password || "";
                    root.qrRevealPass = false;
                    root.qrRows = kv.rows.split("|").filter(Boolean);
                    root.showQrSheet = true;
                    root.statusError = "";
                    Qt.callLater(() => qrCanvas.requestPaint());
                } else {
                    root.statusError = kv.error || "could not build wi-fi qr";
                }
            }
        }
    }

    // fast 2s polling while popup is open; gentle 15s background check so bar vpn/hotspot badges stay fresh
    Timer {
        id: pollTimer
        interval: popup.open ? 2000 : 15000
        repeat: true
        running: true
        onTriggered: root.refreshNetStatus()
    }

    Timer {
        id: qrCopyTimer
        interval: 1200
        onTriggered: root.qrCopied = false
    }

    function refreshNetStatus() {
        if (!netProbeProc.running) netProbeProc.running = true;
    }

    function runNetCmd(args, rawPassword) {
        if (root.busyAction) return;
        root.busyAction = true;
        root.statusError = "";
        let list = args || [];
        const hasPw = (rawPassword !== undefined && rawPassword !== "");
        let cmd = ["python3", root.netScript, "--kv"];
        if (list.length > 0) {
            cmd.push(list[0]);
            if (hasPw) cmd.push("--password-stdin");
            cmd.push("--");
            for (let i = 1; i < list.length; i++) cmd.push(list[i]);
        }
        netActProc._pendingPassword = hasPw ? String(rawPassword) : "";
        netActProc._sendPassword = hasPw;
        netActProc.command = cmd;
        netActProc.running = true;
    }

    function connectWifi(ssid, rawPassword) {
        if (!ssid || root.busyAction) return;
        root.busyAction = true;
        root.statusError = "";
        // don't .trim() passwords — leading/trailing spaces can be intentional
        const hasPw = Boolean(rawPassword && rawPassword.length > 0);
        wifiConnectProc._pendingPassword = hasPw ? rawPassword : "";
        wifiConnectProc._sendPassword = hasPw;
        let cmd = ["python3", root.netScript, "--kv", "connect"];
        if (hasPw) cmd.push("--password-stdin");
        cmd.push("--", ssid);
        wifiConnectProc.command = cmd;
        wifiConnectProc.running = true;
    }

    function fetchWifiQr(targetOverride, passOverride) {
        const hasPw = (passOverride !== undefined && passOverride !== "");
        let cmd = ["python3", root.netScript, "--kv", "qr"];
        if (hasPw) cmd.push("--password-stdin");
        cmd.push("--");
        if (targetOverride) cmd.push(targetOverride);
        if (qrProc.running) qrProc.running = false;
        qrProc._pendingPassword = hasPw ? String(passOverride) : "";
        qrProc._sendPassword = hasPw;
        qrProc.command = cmd;
        qrProc.running = true;
    }

    active: popup.open
    hovered: netMouse.containsMouse
    pressed: netMouse.pressed
    clip: true

    implicitWidth: {
        if (Theme.isVertical) return pillSize;
        if (netMouse.containsMouse || popup.open || root.anyVpnActive || root.hotspotActive) return Math.max(pillSize, netRow.implicitWidth + 20);
        return Math.max(pillSize, netRow.implicitWidth + 16);
    }

    Behavior on implicitWidth {
        NumberAnimation {
            duration: Theme.spatialFastDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.motionSpatialFast
        }
    }

    function isTargetMonitorActive() {
        return BarHelpers.isTargetMonitorActive(root.barScreen, root.barMonitor, Quickshell.screens.length, Hyprland.focusedMonitor);
    }

    function updatePopupPosition() {
        BarHelpers.syncPopupAnchor(root, popup, Theme.isVertical, root.effectiveBarMargin);
    }

    function togglePopup() {
        updatePopupPosition();
        if (!popup.open) {
            popup.pinned = true;
            popup.open = true;
            NetworkService.rescan();
            refreshNetStatus();
        } else if (!popup.pinned) {
            popup.pinned = true;
        } else {
            popup.pinned = false;
            popup.open = false;
        }
    }

    function getConnectionText() {
        if (root.hotspotActive) return "wi-fi hotspot broadcasting" + (root.hotspotName ? (" · " + root.hotspotName.toLowerCase()) : "");
        if (root.anyVpnActive) return "vpn tunnel active · " + (root.ip4Addr || root.ifaceName);
        if (!NetworkService.isConnected) return Theme.getFlavor("network_off", "disconnected · offline");
        if (NetworkService.isWiredConnected) return Theme.getFlavor("network_on", "wired ethernet · link up");

        let txt = "connected · " + root.activeSignalPct + "% signal";
        if (NetworkService.rawActiveSsid && NetworkService.rawActiveSsid !== NetworkService.activeSsid) {
            txt += " (" + NetworkService.rawActiveSsid.toLowerCase() + ")";
        }
        return Theme.getFlavor("network_on", txt);
    }

    function toSignalPct(sig) {
        if (!sig || isNaN(sig)) return 0;
        return Math.round(sig <= 1.0 ? sig * 100 : sig);
    }

    Row {
        id: netRow
        anchors.centerIn: parent
        spacing: 5

        Text {
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: root.hotspotActive ? Theme.iconRadio : root.netIcon
            font.family: Theme.fontIcon
            font.variableAxes: Theme.iconAxes
            font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
            color: root.hotspotActive
                ? Theme.warn
                : (!NetworkService.isConnected
                    ? Theme.on_surface_variant
                    : (popup.open || netMouse.containsMouse || root.anyVpnActive ? Theme.primary : Theme.on_surface))

            Behavior on color {
                ColorAnimation {
                    duration: Theme.effectsFastDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.motionEffectsFast
                }
            }
        }

        Text {
            visible: !Theme.isVertical && root.anyVpnActive
            anchors.verticalCenter: parent.verticalCenter
            text: Theme.iconShield
            font.family: Theme.fontIcon
            font.variableAxes: Theme.iconAxes
            font.pixelSize: Theme.fontSizeXs
            color: Theme.primary
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: !Theme.isVertical && (netMouse.containsMouse || popup.open || root.hotspotActive)
            text: {
                if (root.hotspotActive) return "hotspot";
                if (!NetworkService.isConnected) return "offline";
                if (NetworkService.isWiredConnected) return "ethernet";
                return root.activeSsidLower || "wi-fi";
            }
            textFormat: Text.PlainText
            font.family: Theme.fontFamily
            font.variableAxes: Theme.sansAxes
            font.pixelSize: Theme.fontSizeSm
            font.weight: Theme.fontWeightMedium
            color: root.hotspotActive ? Theme.warn : Theme.on_surface
            elide: Text.ElideRight
            maximumLineCount: 1
            width: Math.min(implicitWidth, 140)
        }
    }

    HoverFlyoutHandler {
        popup: popup
        mouseArea: netMouse
        updatePos: () => {
            root.updatePopupPosition();
            NetworkService.rescan();
            root.refreshNetStatus();
        }
    }

    // left click opens menu, right click toggles wifi power, middle click rescans
    MouseArea {
        id: netMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                NetworkService.toggleWifi();
                return;
            }
            if (mouse.button === Qt.MiddleButton) {
                NetworkService.rescan();
                return;
            }
            root.togglePopup();
        }
    }

    Connections {
        target: Settings
        function onRequestNetworkToggle() { if (root.isTargetMonitorActive()) root.togglePopup(); }
        function onRequestNetworkOpen() {
            if (!root.isTargetMonitorActive()) return;
            root.updatePopupPosition();
            popup.pinned = true;
            popup.open = true;
            NetworkService.rescan();
            root.refreshNetStatus();
        }
        function onRequestNetworkClose() { popup.open = false; }
        function onRequestNetworkTab(tabName) {
            if (!root.isTargetMonitorActive()) return;
            let t = String(tabName || "wifi").toLowerCase();
            if (t === "vpn" || t === "hotspot" || t === "wifi") {
                root.activeTab = t;
            }
            root.showQrSheet = false;
            root.updatePopupPosition();
            popup.pinned = true;
            popup.open = true;
            NetworkService.rescan();
            root.refreshNetStatus();
        }
    }

    PopupPanel {
        id: popup
        screen: root.barScreen
        cardWidth: 428
        cardHeight: 556

        onOpenChanged: {
            if (open) {
                root.statusError = "";
                root.resetRateBaseline();
                root.refreshNetStatus();
            } else {
                root.showQrSheet = false;
                root.qrRevealPass = false;
            }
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
                    radius: root.isSharp ? 0 : (NetworkService.isConnected ? Math.round(height / 2) : Math.min(Math.round(height / 2), 10))
                    color: root.hotspotActive ? Theme.warn_overlay : (!NetworkService.isConnected ? root.tonalCard(2) : Theme.primary_overlay)

                    Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                    Text {
                        anchors.centerIn: parent
                        text: root.hotspotActive ? Theme.iconRadio : root.netIcon
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeSm : Theme.fontSizeLg
                        color: root.hotspotActive ? Theme.warn : (NetworkService.isConnected ? Theme.primary : Theme.on_surface_variant)
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: "network & wi-fi"
                        font.family: Theme.fontDisplay
                        font.variableAxes: Theme.displayAxes
                        font.pixelSize: Theme.fontSizeMd
                        font.weight: Theme.fontWeightBold
                        color: Theme.on_surface
                    }

                    Text {
                        text: root.getConnectionText()
                        textFormat: Text.PlainText
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.weight: Theme.fontWeightRegular
                        font.pixelSize: Theme.fontSizeXs
                        color: root.hotspotActive ? Theme.warn : Theme.on_surface_variant
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                Rectangle {
                    height: 24
                    implicitWidth: statusText.implicitWidth + 14
                    radius: root.isSharp ? 0 : Math.round(height / 2)
                    color: !NetworkService.isConnected ? root.tonalCard(2) : (root.hotspotActive ? Theme.warn_overlay : Theme.primary_overlay)

                    Text {
                        id: statusText
                        anchors.centerIn: parent
                        text: !NetworkService.isConnected
                            ? "offline"
                            : (NetworkService.isWiredConnected ? "wired" : (root.activeSignalPct + "%"))
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Theme.monoWeightBold
                        color: !NetworkService.isConnected ? Theme.on_surface_variant : (root.hotspotActive ? Theme.warn : Theme.primary)
                    }
                }

                ToggleSwitch {
                    checked: NetworkService.wifiEnabled
                    onToggled: NetworkService.toggleWifi()
                }

                IconButton {
                    icon: Theme.iconClose
                    iconSize: Theme.fontSizeXs
                    tooltip: "close panel"
                    onClicked: popup.open = false
                }
            }

            // Connected segmented tabs: wi-fi | vpn | hotspot
            ConnectedButtonGroup {
                fillWidth: true
                buttonHeight: 32
                accentSelected: true
                model: [
                    { id: "wifi", value: "wifi", label: "wi-fi", icon: Theme.isTextIconSet ? "" : Theme.iconWifi },
                    { id: "vpn", value: "vpn", label: root.anyVpnActive ? "vpn (on)" : (root.vpnProfiles.length > 0 ? ("vpn · " + root.vpnProfiles.length) : "vpn"), icon: Theme.isTextIconSet ? "" : Theme.iconShield },
                    { id: "hotspot", value: "hotspot", label: root.hotspotActive ? "hotspot (on)" : "hotspot", icon: Theme.isTextIconSet ? "" : Theme.iconRadio }
                ]
                currentValue: root.activeTab
                onSelected: (val) => {
                    // don't hijack the hotspot tab with the qr sheet so the stop button stays one click away
                    root.activeTab = String(val);
                    root.showQrSheet = false;
                }
            }

            // Dismissible error banner for nmcli / script errors
            Rectangle {
                visible: root.statusError !== ""
                Layout.fillWidth: true
                implicitHeight: Math.max(28, netErrTxt.implicitHeight + 10)
                radius: root.isSharp ? 0 : Theme.radiusSm
                color: Theme.error_overlay

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 4
                    spacing: 6

                    Text {
                        id: netErrTxt
                        Layout.fillWidth: true
                        text: root.statusError
                        textFormat: Text.PlainText
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.error
                        wrapMode: Text.WordWrap
                    }

                    IconButton {
                        icon: Theme.iconClose
                        iconSize: 10
                        tooltip: "dismiss"
                        onClicked: root.statusError = ""
                    }
                }
            }

            // Inline wi-fi qr share sheet
            Rectangle {
                id: qrSheet
                visible: root.showQrSheet
                Layout.fillWidth: true
                Layout.fillHeight: true
                readonly property real outerR: root.isSharp ? 0 : Theme.radiusLg
                radius: outerR
                color: root.tonalCard(1)
                border.width: Theme.isOutlined ? 1 : 0
                border.color: Theme.primary

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: "wi-fi share qr: " + root.qrSsid
                            textFormat: Text.PlainText
                            font.family: Theme.fontDisplay
                            font.variableAxes: Theme.displayAxes
                            font.pixelSize: Theme.fontSizeSm
                            font.weight: Theme.fontWeightBold
                            color: Theme.primary
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }

                        IconButton {
                            icon: Theme.iconClose
                            iconSize: Theme.fontSizeXs
                            tooltip: "back"
                            onClicked: root.showQrSheet = false
                        }
                    }

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 216
                        Layout.preferredHeight: 216
                        radius: root.isSharp ? 0 : Theme.innerRadius(qrSheet.outerR, 6)
                        // Functional high-contrast quiet zone so mobile scanners can read the QR matrix
                        color: "#ffffff"

                        Canvas {
                            id: qrCanvas
                            anchors.fill: parent
                            anchors.margins: 12
                            onVisibleChanged: if (visible) requestPaint()
                            onWidthChanged: if (visible && width > 0) requestPaint()
                            onHeightChanged: if (visible && height > 0) requestPaint()
                            onPaint: {
                                let ctx = getContext("2d");
                                if (!ctx) return;
                                ctx.fillStyle = "#ffffff";
                                ctx.fillRect(0, 0, width, height);
                                let rows = root.qrRows || [];
                                let n = rows.length;
                                if (n <= 0 || width <= 0 || height <= 0) return;
                                let cell = Math.max(1, Math.floor(Math.min(width, height) / n));
                                let offX = Math.floor((width - cell * n) / 2);
                                let offY = Math.floor((height - cell * n) / 2);
                                ctx.fillStyle = "#090a10";
                                for (let r = 0; r < n; r++) {
                                    let rowStr = rows[r];
                                    for (let c = 0; c < rowStr.length; c++) {
                                        if (rowStr.charAt(c) === "1") {
                                            ctx.fillRect(offX + c * cell, offY + r * cell, cell, cell);
                                        }
                                    }
                                }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            Layout.fillWidth: true
                            height: 32
                            radius: root.isSharp ? 0 : Theme.radiusSm
                            color: root.tonalCard(0)

                            Text {
                                anchors.centerIn: parent
                                width: parent.width - 14
                                text: root.qrPassword !== ""
                                    ? ("pass: " + (root.qrRevealPass ? root.qrPassword : "•".repeat(Math.min(root.qrPassword.length, 14))))
                                    : "open network (no password)"
                                textFormat: Text.PlainText
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.pixelSize: 10
                                color: Theme.on_surface
                                elide: Text.ElideMiddle
                                horizontalAlignment: Text.AlignHCenter
                            }
                        }

                        IconButton {
                            visible: root.qrPassword !== ""
                            icon: root.qrRevealPass ? Theme.iconEyeOff : Theme.iconEye
                            iconSize: Theme.fontSizeXs
                            tooltip: root.qrRevealPass ? "hide password" : "reveal password"
                            onClicked: root.qrRevealPass = !root.qrRevealPass
                        }

                        Rectangle {
                            visible: root.qrPassword !== ""
                            height: 32
                            implicitWidth: cpPassTxt.implicitWidth + 18
                            radius: root.isSharp ? 0 : Math.round(height / 2)
                            color: root.qrCopied ? Theme.primary : Theme.primary_overlay

                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                            Text {
                                id: cpPassTxt
                                anchors.centerIn: parent
                                text: root.qrCopied ? "copied" : "copy pass"
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Theme.fontWeightBold
                                color: root.qrCopied ? Theme.on_primary : Theme.primary
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    // '--' keeps passwords starting with '-' from looking like wl-copy flags
                                    Quickshell.execDetached(["wl-copy", "--", root.qrPassword]);
                                    root.qrCopied = true;
                                    qrCopyTimer.restart();
                                }
                            }
                        }
                    }
                }
            }

            // Wi-Fi tab
            ColumnLayout {
                visible: root.activeTab === "wifi" && !root.showQrSheet
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 8

                // Connected hero status card + ip/dns/speed telemetry
                Rectangle {
                    id: activeCard
                    Layout.fillWidth: true
                    readonly property real outerR: root.isSharp ? 0 : Theme.radiusLg
                    implicitHeight: isRenamingActive
                        ? (activeRenameRow.implicitHeight + 20)
                        : (activeHeroCol.implicitHeight + 20)
                    color: NetworkService.isConnected
                        ? Theme.blend(root.tonalCard(1), Theme.primary, Theme.isLightMode ? 0.10 : 0.14)
                        : root.tonalCard(1)
                    radius: outerR
                    border.width: Theme.isOutlined ? 1 : 0
                    border.color: NetworkService.isConnected ? Theme.alpha(Theme.primary, 0.55) : Theme.cardBorder
                    clip: true

                    property bool isRenamingActive: false
                    property bool menuOpen: false

                    Behavior on implicitHeight { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                    ColumnLayout {
                        id: activeHeroCol
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.margins: 10
                        spacing: 6
                        visible: !activeCard.isRenamingActive

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Rectangle {
                                Layout.preferredWidth: 36
                                Layout.preferredHeight: 36
                                radius: root.isSharp ? 0 : Math.min(Math.round(height / 2), Theme.innerRadius(activeCard.outerR, 10))
                                color: NetworkService.isConnected ? Theme.alpha(Theme.primary, 0.22) : root.tonalCard(2)

                                Text {
                                    anchors.centerIn: parent
                                    text: NetworkService.isWiredConnected
                                        ? Theme.iconEthernet
                                        : (NetworkService.isWifiConnected ? Theme.iconWifiHigh : Theme.iconWifiOff)
                                    font.family: Theme.fontIcon
                                    font.variableAxes: Theme.iconAxes
                                    font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeMd
                                    color: NetworkService.isConnected ? Theme.primary : Theme.on_surface_variant
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                Text {
                                    text: !NetworkService.isConnected
                                        ? "not connected"
                                        : (NetworkService.isWiredConnected ? "ethernet connection" : (root.activeSsidLower || "connected"))
                                    textFormat: Text.PlainText
                                    font.family: Theme.fontFamily
                                    font.variableAxes: Theme.sansAxes
                                    font.pixelSize: Theme.fontSizeSm
                                    font.weight: Theme.fontWeightBold
                                    color: NetworkService.isConnected ? Theme.primary : Theme.on_surface
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                }

                                Text {
                                    text: !NetworkService.isConnected
                                        ? "no active network interface"
                                        : (NetworkService.isWiredConnected
                                            ? ("wired interface active" + (root.ifaceName ? (" · " + root.ifaceName) : ""))
                                            : ("signal " + root.activeSignalPct + "%" + (root.ifaceName ? (" · " + root.ifaceName) : "")))
                                    font.family: Theme.fontMono
                                    font.variableAxes: Theme.monoAxes
                                    font.pixelSize: 10
                                    color: Theme.on_surface_variant
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }

                            // Connected actions SplitButton (click disconnects, trailing menu toggles alias/qr)
                            SplitButton {
                                visible: NetworkService.isWifiConnected
                                buttonHeight: 28
                                isAccent: true
                                checked: activeCard.menuOpen
                                label: "linked"
                                onClicked: {
                                    const iface = NetworkService.wifiDevice?.name;
                                    if (iface) Quickshell.execDetached(["nmcli", "dev", "disconnect", "iface", iface]);
                                }
                                onTrailingClicked: activeCard.menuOpen = !activeCard.menuOpen
                            }
                        }

                        // Expandable connected action strip (rename alias | qr | disconnect)
                        RowLayout {
                            visible: NetworkService.isWifiConnected && activeCard.menuOpen
                            Layout.fillWidth: true
                            spacing: Theme.connectedGap

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 26
                                height: 26
                                readonly property real outerR: root.isSharp ? 0 : Math.round(height / 2)
                                readonly property real innerR: root.isSharp ? 0 : Math.min(outerR, Theme.connectedInnerRadius)
                                topLeftRadius: outerR
                                bottomLeftRadius: outerR
                                topRightRadius: innerR
                                bottomRightRadius: innerR
                                color: aliasMa.containsMouse ? root.tonalCard(3) : root.tonalCard(0)

                                RowLayout {
                                    anchors.centerIn: parent
                                    spacing: 4
                                    Text {
                                        visible: !Theme.isTextIconSet
                                        text: Theme.iconEdit
                                        font.family: Theme.fontIcon; font.variableAxes: Theme.iconAxes; font.pixelSize: 10
                                        color: Theme.primary
                                    }
                                    Text {
                                        text: "alias"
                                        font.family: Theme.fontMono; font.variableAxes: Theme.monoAxes; font.pixelSize: 10
                                        color: Theme.on_surface
                                    }
                                }

                                MouseArea {
                                    id: aliasMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        aliasEditInput.text = Settings?.getNetworkAlias(NetworkService.rawActiveSsid) || "";
                                        activeCard.isRenamingActive = true;
                                        activeCard.menuOpen = false;
                                        aliasEditInput.forceActiveFocus();
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 26
                                height: 26
                                radius: root.isSharp ? 0 : Math.min(Math.round(height / 2), Theme.connectedInnerRadius)
                                color: qrBtnMa.containsMouse ? root.tonalCard(3) : root.tonalCard(0)

                                RowLayout {
                                    anchors.centerIn: parent
                                    spacing: 4
                                    Text {
                                        visible: !Theme.isTextIconSet
                                        text: Theme.iconQr
                                        font.family: Theme.fontIcon; font.variableAxes: Theme.iconAxes; font.pixelSize: 10
                                        color: Theme.primary
                                    }
                                    Text {
                                        text: "share qr"
                                        font.family: Theme.fontMono; font.variableAxes: Theme.monoAxes; font.pixelSize: 10
                                        color: Theme.on_surface
                                    }
                                }

                                MouseArea {
                                    id: qrBtnMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        activeCard.menuOpen = false;
                                        root.fetchWifiQr();
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 26
                                height: 26
                                readonly property real outerR: root.isSharp ? 0 : Math.round(height / 2)
                                readonly property real innerR: root.isSharp ? 0 : Math.min(outerR, Theme.connectedInnerRadius)
                                topLeftRadius: innerR
                                bottomLeftRadius: innerR
                                topRightRadius: outerR
                                bottomRightRadius: outerR
                                color: discMouse.containsMouse ? Theme.error_overlay : root.tonalCard(0)

                                Text {
                                    anchors.centerIn: parent
                                    text: "disconnect"
                                    font.family: Theme.fontMono; font.variableAxes: Theme.monoAxes; font.pixelSize: 10
                                    font.weight: Theme.monoWeightBold
                                    color: discMouse.containsMouse ? Theme.error : Theme.on_surface
                                }

                                MouseArea {
                                    id: discMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const iface = NetworkService.wifiDevice?.name;
                                        if (iface) Quickshell.execDetached(["nmcli", "dev", "disconnect", "iface", iface]);
                                        activeCard.menuOpen = false;
                                    }
                                }
                            }
                        }

                        // live ipv4 / gateway / speed strip
                        RowLayout {
                            id: activeTelemetryRow
                            visible: NetworkService.isConnected && root.ip4Addr !== "" && !activeCard.menuOpen
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: "ip " + root.ip4Addr + (root.gatewayAddr ? (" · gw " + root.gatewayAddr) : "")
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.pixelSize: 10
                                color: Theme.on_surface_variant
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            Text {
                                text: "↓" + root.formatSpeed(root.rxRateBps) + "  ↑" + root.formatSpeed(root.txRateBps)
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.pixelSize: 10
                                font.weight: Theme.monoWeightBold
                                color: Theme.primary
                            }
                        }

                        RowLayout {
                            id: activeDnsRow
                            visible: activeTelemetryRow.visible && root.dnsAddr !== ""
                            Layout.fillWidth: true

                            Text {
                                text: "dns " + root.dnsAddr
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.pixelSize: 10
                                color: Theme.on_surface_variant
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }
                    }

                    // inline alias editor
                    RowLayout {
                        id: activeRenameRow
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.margins: 10
                        spacing: 6
                        visible: activeCard.isRenamingActive

                        Rectangle {
                            Layout.fillWidth: true
                            height: 34
                            radius: root.isSharp ? 0 : Theme.radiusSm
                            color: root.tonalCard(0)
                            border.width: (aliasEditInput.activeFocus || Theme.isOutlined) ? 1 : 0
                            border.color: aliasEditInput.activeFocus ? Theme.primary : Theme.widgetBorder

                            TextInput {
                                id: aliasEditInput
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                verticalAlignment: TextInput.AlignVCenter
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.on_surface
                                selectByMouse: true
                                onAccepted: {
                                    Settings?.setNetworkAlias(NetworkService.rawActiveSsid, text);
                                    activeCard.isRenamingActive = false;
                                }
                            }
                        }

                        IconButton {
                            icon: Theme.iconCheck
                            iconSize: Theme.fontSizeXs
                            tooltip: "save alias"
                            onClicked: {
                                Settings?.setNetworkAlias(NetworkService.rawActiveSsid, aliasEditInput.text);
                                activeCard.isRenamingActive = false;
                            }
                        }
                        IconButton {
                            icon: Theme.iconTrash
                            iconSize: Theme.fontSizeXs
                            tooltip: "reset"
                            onClicked: {
                                Settings?.setNetworkAlias(NetworkService.rawActiveSsid, "");
                                activeCard.isRenamingActive = false;
                            }
                        }
                        IconButton {
                            icon: Theme.iconClose
                            iconSize: Theme.fontSizeXs
                            tooltip: "cancel"
                            onClicked: activeCard.isRenamingActive = false
                        }
                    }
                }

                // Available networks + saved profiles toggle card
                Rectangle {
                    id: netListCard
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    readonly property real outerR: root.isSharp ? 0 : Theme.radiusLg
                    radius: outerR
                    color: root.tonalCard(1)
                    border.width: Theme.isOutlined ? 1 : 0
                    border.color: Theme.cardBorder
                    clip: true

                    // Subtle scanning indicator bar inset inside top corners
                    Item {
                        id: wifiScanWrap
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.leftMargin: root.isSharp ? 0 : netListCard.outerR
                        anchors.rightMargin: root.isSharp ? 0 : netListCard.outerR
                        anchors.topMargin: 2
                        height: 3
                        visible: root.busyAction || (NetworkService.wifiEnabled && !root.showSavedManager && root.sortedNetworks.length === 0)
                        z: 2
                        clip: true

                        Rectangle {
                            anchors.fill: parent
                            radius: root.isSharp ? 0 : Math.round(height / 2)
                            color: Theme.alpha(Theme.primary, 0.14)
                        }

                        Rectangle {
                            id: wifiScanRunner
                            width: Math.max(48, parent.width * 0.28)
                            height: parent.height
                            radius: root.isSharp ? 0 : Math.round(height / 2)
                            color: Theme.primary
                            x: -width

                            SequentialAnimation on x {
                                running: root.busyAction || (NetworkService.wifiEnabled && !root.showSavedManager && root.sortedNetworks.length === 0)
                                loops: Animation.Infinite
                                NumberAnimation {
                                    from: -wifiScanRunner.width
                                    to: wifiScanWrap.width
                                    duration: 1200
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
                                text: root.showSavedManager
                                    ? ("saved profiles (" + root.savedProfiles.length + ")")
                                    : ("wireless networks (" + root.sortedNetworks.length + ")")
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.pixelSize: Theme.fontSizeSm
                                font.weight: Theme.fontWeightBold
                                color: Theme.on_surface
                                Layout.fillWidth: true
                            }

                            ConnectedButtonGroup {
                                buttonHeight: 24
                                model: [
                                    { label: "nearby", value: false },
                                    { label: "saved (" + root.savedProfiles.length + ")", value: true }
                                ]
                                currentValue: root.showSavedManager
                                onSelected: (val) => root.showSavedManager = Boolean(val)
                            }

                            IconButton {
                                visible: NetworkService.wifiEnabled && !root.showSavedManager
                                icon: Theme.iconRefresh
                                iconSize: Theme.fontSizeXs
                                tooltip: "rescan"
                                onClicked: NetworkService.rescan()
                            }

                            IconButton {
                                icon: Theme.iconTerminal
                                iconSize: Theme.fontSizeXs
                                tooltip: "open nmtui"
                                onClicked: {
                                    Quickshell.execDetached(["kitty", "-e", "nmtui"]);
                                    popup.open = false;
                                }
                            }
                        }

                        // saved profiles manager list (also shows & manages custom network aliases)
                        ListView {
                            id: savedList
                            visible: root.showSavedManager
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 5
                            boundsBehavior: Flickable.StopAtBounds
                            model: root.savedProfiles

                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool isAct: modelData.active === "true"
                                readonly property string rawName: modelData.name || ""
                                readonly property string aliasVal: (Settings?.networkAliases && Settings.networkAliases[rawName]) ? Settings.networkAliases[rawName] : ""
                                width: savedList.width
                                height: aliasVal !== "" ? 48 : 42
                                radius: root.isSharp ? 0 : Math.min(Theme.radiusMd, Theme.innerRadius(netListCard.outerR, 10))
                                color: isAct ? Theme.primary_overlay : root.tonalCard(2)
                                border.width: (isAct || Theme.isOutlined) ? 1 : 0
                                border.color: isAct ? Theme.alpha(Theme.primary, 0.55) : Theme.widgetBorder

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 8
                                    spacing: 8

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1

                                        Text {
                                            text: (aliasVal !== "" ? aliasVal : rawName).toLowerCase()
                                            textFormat: Text.PlainText
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.pixelSize: Theme.fontSizeXs
                                            font.weight: isAct ? Theme.fontWeightBold : Theme.fontWeightMedium
                                            color: isAct ? Theme.primary : Theme.on_surface
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            visible: aliasVal !== ""
                                            text: "ssid: " + rawName.toLowerCase()
                                            textFormat: Text.PlainText
                                            font.family: Theme.fontMono
                                            font.variableAxes: Theme.monoAxes
                                            font.pixelSize: Theme.fontSizeXs
                                            color: Theme.on_surface_variant
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                        }
                                    }

                                    IconButton {
                                        visible: aliasVal !== ""
                                        icon: Theme.iconEdit
                                        iconSize: 11
                                        tooltip: "clear custom alias"
                                        onClicked: Settings?.setNetworkAlias(rawName, "")
                                    }

                                    IconButton {
                                        icon: Theme.iconQr
                                        iconSize: 12
                                        tooltip: "qr code"
                                        onClicked: root.fetchWifiQr(modelData.uuid || modelData.name)
                                    }

                                    IconButton {
                                        icon: Theme.iconTrash
                                        iconSize: 11
                                        enabled: !root.busyAction
                                        opacity: root.busyAction ? 0.5 : 1.0
                                        tooltip: "forget network"
                                        onClicked: root.runNetCmd(["forget", modelData.uuid || modelData.name])
                                    }
                                }
                            }
                        }

                        // orphaned custom network aliases (saved for networks not currently in savedProfiles)
                        ColumnLayout {
                            id: aliasStripCol
                            readonly property var orphanAliasKeys: {
                                const aliases = Settings?.networkAliases || ({});
                                const savedSet = {};
                                for (let i = 0; i < root.savedProfiles.length; i++) {
                                    const nm = root.savedProfiles[i]?.name;
                                    if (nm) savedSet[nm] = true;
                                }
                                return Object.keys(aliases).filter(k => aliases[k] && !savedSet[k]);
                            }
                            visible: root.showSavedManager && orphanAliasKeys.length > 0
                            Layout.fillWidth: true
                            spacing: 4

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.leftMargin: 6
                                Layout.rightMargin: 6
                                Layout.preferredHeight: 1
                                color: Theme.isOutlined
                                    ? Theme.widgetBorder
                                    : Theme.alpha(Theme.outline_variant, Theme.isLightMode ? 0.34 : 0.24)
                            }

                            Text {
                                text: "other saved aliases (" + aliasStripCol.orphanAliasKeys.length + ")"
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.on_surface_variant
                            }

                            Flickable {
                                Layout.fillWidth: true
                                Layout.preferredHeight: Math.min(96, aliasRowsCol.implicitHeight)
                                contentWidth: width
                                contentHeight: aliasRowsCol.implicitHeight
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds

                                ColumnLayout {
                                    id: aliasRowsCol
                                    width: parent.width
                                    spacing: 4

                                    Repeater {
                                        model: aliasStripCol.orphanAliasKeys
                                        delegate: Rectangle {
                                            required property string modelData
                                            Layout.fillWidth: true
                                            implicitHeight: 30
                                            radius: root.isSharp ? 0 : Theme.radiusSm
                                            color: root.tonalCard(2)

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 8
                                                anchors.rightMargin: 4
                                                spacing: 6

                                                Text {
                                                    text: (Settings.networkAliases[modelData] || "") + " (" + modelData + ")"
                                                    textFormat: Text.PlainText
                                                    font.family: Theme.fontMono
                                                    font.variableAxes: Theme.monoAxes
                                                    font.pixelSize: Theme.fontSizeXs
                                                    color: Theme.on_surface_variant
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }

                                                IconButton {
                                                    icon: Theme.iconTrash
                                                    iconSize: 10
                                                    implicitWidth: 22
                                                    implicitHeight: 22
                                                    tooltip: "remove alias"
                                                    onClicked: Settings?.setNetworkAlias(modelData, "")
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // nearby wi-fi list
                        ListView {
                            id: netList
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 6
                            bottomMargin: 6
                            boundsBehavior: Flickable.StopAtBounds
                            visible: !root.showSavedManager && NetworkService.wifiEnabled && root.sortedNetworks.length > 0
                            model: root.sortedNetworks

                            delegate: Rectangle {
                                id: netItem
                                required property var modelData
                                readonly property bool isItemConnected: modelData.connected || false
                                readonly property string networkName: modelData.name || ""
                                readonly property int sigPct: root.toSignalPct(modelData.signalStrength)
                                readonly property bool isSecured: (modelData.security !== undefined && modelData.security !== 0) || (modelData.flags !== undefined && modelData.flags > 0)
                                readonly property string aliasName: Settings?.getNetworkAlias(networkName) || ""
                                readonly property string displayName: (aliasName !== "" ? aliasName : (networkName !== "" ? networkName : "hidden network")).toLowerCase()
                                readonly property real rowOuterR: root.isSharp ? 0 : Math.min(Theme.radiusMd, Theme.innerRadius(netListCard.outerR, 10))

                                property bool isExpanded: false

                                width: netList.width
                                height: netRowCol.implicitHeight + 16
                                color: isItemConnected
                                    ? Theme.primary_overlay
                                    : (itemHover.containsMouse ? root.tonalCard(3) : root.tonalCard(2))
                                radius: rowOuterR
                                border.width: (isItemConnected || netItem.isExpanded || itemHover.containsMouse || Theme.isOutlined) ? 1 : 0
                                border.color: (isItemConnected || netItem.isExpanded)
                                    ? Theme.alpha(Theme.primary, 0.58)
                                    : (itemHover.containsMouse ? Theme.alpha(Theme.primary, 0.35) : Theme.widgetBorder)
                                clip: true

                                Behavior on height {
                                    NumberAnimation {
                                        duration: Theme.spatialFastDuration
                                        easing.type: Easing.BezierSpline
                                        easing.bezierCurve: Theme.motionSpatialFast
                                    }
                                }
                                Behavior on color {
                                    ColorAnimation {
                                        duration: Theme.effectsFastDuration
                                        easing.type: Easing.BezierSpline
                                        easing.bezierCurve: Theme.motionEffectsFast
                                    }
                                }

                                onIsExpandedChanged: {
                                    if (isExpanded && !isItemConnected) pwdInput.forceActiveFocus();
                                }

                                MouseArea {
                                    id: itemHover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: if (!netItem.isItemConnected) netItem.isExpanded = !netItem.isExpanded
                                }

                                ColumnLayout {
                                    id: netRowCol
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: 8
                                    spacing: 6

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 10

                                        Rectangle {
                                            Layout.preferredWidth: 34
                                            Layout.preferredHeight: 34
                                            radius: root.isSharp
                                                ? 0
                                                : (netItem.isItemConnected
                                                    ? Math.round(height / 2)
                                                    : Math.min(Math.round(height / 2), Math.max(6, Theme.innerRadius(netItem.rowOuterR, 8))))
                                            color: netItem.isItemConnected ? Theme.alpha(Theme.primary, 0.22) : root.tonalCard(1)

                                            Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }

                                            Text {
                                                anchors.centerIn: parent
                                                text: Theme.getWifiIcon(netItem.sigPct, true, false)
                                                font.family: Theme.fontIcon
                                                font.variableAxes: Theme.iconAxes
                                                font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeMd
                                                color: netItem.isItemConnected ? Theme.primary : Theme.on_surface_variant
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2

                                            Text {
                                                text: netItem.displayName
                                                textFormat: Text.PlainText
                                                font.family: Theme.fontFamily
                                                font.variableAxes: Theme.sansAxes
                                                font.pixelSize: Theme.fontSizeSm
                                                font.weight: netItem.isItemConnected ? Theme.fontWeightBold : Theme.fontWeightDemiBold
                                                color: netItem.isItemConnected ? Theme.primary : Theme.on_surface
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }

                                            RowLayout {
                                                spacing: 4
                                                Text {
                                                    text: (netItem.isItemConnected ? "connected · " : "") + netItem.sigPct + "% signal" + (netItem.isSecured && !netItem.isItemConnected ? " · secured" : "")
                                                    font.family: Theme.fontMono
                                                    font.variableAxes: Theme.monoAxes
                                                    font.pixelSize: Theme.fontSizeXs
                                                    color: netItem.isItemConnected ? Theme.primary : Theme.on_surface_variant
                                                }
                                            }
                                        }

                                        IconButton {
                                            icon: netItem.isItemConnected ? Theme.iconClose : Theme.iconChevronDown
                                            iconSize: Theme.fontSizeXs
                                            rotation: (!netItem.isItemConnected && netItem.isExpanded) ? 180 : 0
                                            onClicked: {
                                                if (netItem.isItemConnected) {
                                                    const iface = NetworkService.wifiDevice?.name;
                                                    if (iface) Quickshell.execDetached(["nmcli", "dev", "disconnect", "iface", iface]);
                                                } else {
                                                    netItem.isExpanded = !netItem.isExpanded;
                                                }
                                            }

                                            Behavior on rotation {
                                                NumberAnimation {
                                                    duration: Theme.spatialFastDuration
                                                    easing.type: Easing.BezierSpline
                                                    easing.bezierCurve: Theme.motionSpatialFast
                                                }
                                            }
                                        }
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6
                                        visible: netItem.isExpanded && !netItem.isItemConnected

                                        Rectangle {
                                            Layout.fillWidth: true
                                            height: 32
                                            radius: root.isSharp ? 0 : Theme.radiusSm
                                            color: root.tonalCard(0)
                                            border.width: (pwdInput.activeFocus || Theme.isOutlined) ? 1 : 0
                                            border.color: pwdInput.activeFocus ? Theme.primary : Theme.widgetBorder

                                            TextInput {
                                                id: pwdInput
                                                anchors.fill: parent
                                                anchors.leftMargin: 10
                                                anchors.rightMargin: 10
                                                verticalAlignment: TextInput.AlignVCenter
                                                echoMode: showPwdBtn.showPassword ? TextInput.Normal : TextInput.Password
                                                font.family: Theme.fontFamily
                                                font.variableAxes: Theme.sansAxes
                                                font.pixelSize: Theme.fontSizeXs
                                                color: Theme.on_surface
                                                selectByMouse: true

                                                Text {
                                                    anchors.fill: parent
                                                    verticalAlignment: Text.AlignVCenter
                                                    text: netItem.isSecured ? "password (blank if saved)..." : "open network"
                                                    font: parent.font
                                                    color: Theme.on_surface_disabled
                                                    visible: pwdInput.text === ""
                                                }

                                                onAccepted: connectBtnMouse.clicked(null)
                                            }
                                        }

                                        IconButton {
                                            id: showPwdBtn
                                            visible: netItem.isSecured
                                            property bool showPassword: false
                                            icon: showPassword ? Theme.iconEyeOff : Theme.iconEye
                                            iconSize: Theme.fontSizeXs
                                            onClicked: showPassword = !showPassword
                                        }

                                        Rectangle {
                                            height: 32
                                            implicitWidth: connTxt.implicitWidth + 18
                                            radius: root.isSharp ? 0 : Math.round(height / 2)
                                            opacity: root.busyAction ? 0.55 : 1.0
                                            color: connectBtnMouse.containsMouse ? Theme.stateHover(Theme.primary, Theme.on_primary) : Theme.primary

                                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                            Text {
                                                id: connTxt
                                                anchors.centerIn: parent
                                                text: root.busyAction ? "..." : "connect"
                                                font.family: Theme.fontFamily
                                                font.variableAxes: Theme.sansAxes
                                                font.pixelSize: Theme.fontSizeXs
                                                font.weight: Theme.fontWeightBold
                                                color: Theme.on_primary
                                            }

                                            MouseArea {
                                                id: connectBtnMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                enabled: !root.busyAction
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    const target = netItem.networkName;
                                                    if (!target) return;
                                                    root.connectWifi(target, pwdInput.text);
                                                    pwdInput.text = "";
                                                    netItem.isExpanded = false;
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
                            visible: !root.showSavedManager && (!NetworkService.wifiEnabled || root.sortedNetworks.length === 0)

                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: 6

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: !NetworkService.wifiEnabled ? "wi-fi is turned off" : "scanning for wireless networks..."
                                    font.family: Theme.fontFamily
                                    font.variableAxes: Theme.sansAxes
                                    font.pixelSize: Theme.fontSizeSm
                                    font.weight: Theme.fontWeightBold
                                    color: Theme.on_surface
                                }

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: !NetworkService.wifiEnabled
                                        ? "flip the switch above or right-click the bar icon"
                                        : "searching local ssids in range..."
                                    font.family: Theme.fontFamily
                                    font.variableAxes: Theme.sansAxes
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.on_surface_variant
                                }
                            }
                        }
                    }
                }
            }

            // VPN tab
            Rectangle {
                id: vpnCard
                visible: root.activeTab === "vpn" && !root.showQrSheet
                Layout.fillWidth: true
                Layout.fillHeight: true
                readonly property real outerR: root.isSharp ? 0 : Theme.radiusLg
                radius: outerR
                color: root.tonalCard(1)
                border.width: Theme.isOutlined ? 1 : 0
                border.color: Theme.cardBorder

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: "vpn & wireguard tunnels"
                            font.family: Theme.fontDisplay
                            font.variableAxes: Theme.displayAxes
                            font.pixelSize: Theme.fontSizeSm
                            font.weight: Theme.fontWeightBold
                            color: Theme.on_surface
                            Layout.fillWidth: true
                        }

                        IconButton {
                            icon: Theme.iconTerminal
                            iconSize: Theme.fontSizeXs
                            tooltip: "manage in nmtui"
                            onClicked: {
                                Quickshell.execDetached(["kitty", "-e", "nmtui"]);
                                popup.open = false;
                            }
                        }
                    }

                    ListView {
                        id: vpnList
                        visible: root.vpnProfiles.length > 0
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 6
                        boundsBehavior: Flickable.StopAtBounds
                        model: root.vpnProfiles

                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool isAct: modelData.active === "true"
                            width: vpnList.width
                            height: 54
                            radius: root.isSharp ? 0 : Math.min(Theme.radiusMd, Theme.innerRadius(vpnCard.outerR, 10))
                            color: isAct ? Theme.primary_overlay : root.tonalCard(2)
                            border.width: (isAct || Theme.isOutlined) ? 1 : 0
                            border.color: isAct ? Theme.alpha(Theme.primary, 0.55) : Theme.widgetBorder

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 10

                                Text {
                                    text: Theme.iconShield
                                    font.family: Theme.fontIcon
                                    font.variableAxes: Theme.iconAxes
                                    font.pixelSize: Theme.fontSizeMd
                                    color: isAct ? Theme.primary : Theme.on_surface_variant
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Text {
                                        text: (modelData.name || "").toLowerCase()
                                        textFormat: Text.PlainText
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeSm
                                        font.weight: isAct ? Theme.fontWeightBold : Theme.fontWeightMedium
                                        color: isAct ? Theme.primary : Theme.on_surface
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    Text {
                                        text: modelData.type + (isAct ? " · tunnel up" : " · inactive")
                                        font.family: Theme.fontMono
                                        font.variableAxes: Theme.monoAxes
                                        font.pixelSize: 10
                                        color: isAct ? Theme.primary : Theme.on_surface_variant
                                    }
                                }

                                ToggleSwitch {
                                    enabled: !root.busyAction
                                    opacity: root.busyAction ? 0.55 : 1.0
                                    checked: isAct
                                    onToggled: root.runNetCmd(["vpn", isAct ? "down" : "up", modelData.uuid || modelData.name])
                                }
                            }
                        }
                    }

                    Item {
                        visible: root.vpnProfiles.length === 0
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        ColumnLayout {
                            anchors.centerIn: parent
                            width: parent.width - 24
                            spacing: 6

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: Theme.iconShield
                                font.family: Theme.fontIcon
                                font.variableAxes: Theme.iconAxes
                                font.pixelSize: Theme.fontSizeTitle
                                color: Theme.on_surface_variant
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: "no vpn profiles found"
                                font.family: Theme.fontDisplay
                                font.variableAxes: Theme.displayAxes
                                font.pixelSize: Theme.fontSizeSm
                                font.weight: Theme.fontWeightBold
                                color: Theme.on_surface
                            }

                            Text {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                                text: "import an openvpn or wireguard config via nmcli / nmtui and it appears here for one-click toggling"
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.on_surface_variant
                            }
                        }
                    }
                }
            }

            // Hotspot tab
            Rectangle {
                id: hotspotTab
                visible: root.activeTab === "hotspot" && !root.showQrSheet
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: root.isSharp ? 0 : Theme.radiusLg
                color: root.hotspotActive
                    ? Theme.blend(root.tonalCard(1), Theme.warn, 0.10)
                    : root.tonalCard(1)
                border.width: (root.hotspotActive || Theme.isOutlined) ? 1 : 0
                border.color: root.hotspotActive ? Theme.warn : Theme.cardBorder

                readonly property bool hsPassValid: {
                    let len = hsPassIn.text.length;
                    return len === 0 || (len >= 8 && len <= 63);
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Rectangle {
                            Layout.preferredWidth: 36
                            Layout.preferredHeight: 36
                            radius: root.isSharp ? 0 : (root.hotspotActive ? Math.round(height / 2) : 10)
                            color: root.hotspotActive ? Theme.warn_overlay : Theme.primary_overlay

                            Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }

                            Text {
                                anchors.centerIn: parent
                                text: Theme.iconRadio
                                font.family: Theme.fontIcon
                                font.variableAxes: Theme.iconAxes
                                font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeSm : Theme.fontSizeLg
                                color: root.hotspotActive ? Theme.warn : Theme.primary
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                text: root.hotspotActive ? "hotspot active" : "wi-fi access point"
                                font.family: Theme.fontDisplay
                                font.variableAxes: Theme.displayAxes
                                font.pixelSize: Theme.fontSizeSm
                                font.weight: Theme.fontWeightBold
                                color: root.hotspotActive ? Theme.warn : Theme.on_surface
                            }

                            Text {
                                text: root.hotspotActive
                                    ? ("broadcasting " + (root.hotspotName || hsSsidIn.text.trim() || "hotspot").toLowerCase())
                                    : "configure ssid and passphrase"
                                textFormat: Text.PlainText
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.pixelSize: 10
                                color: Theme.on_surface_variant
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }

                        Rectangle {
                            height: 32
                            implicitWidth: hsBtnTxt.implicitWidth + 20
                            radius: root.isSharp ? 0 : (root.hotspotActive ? Math.min(Math.round(height / 2), 9) : Math.round(height / 2))
                            opacity: (root.busyAction || (!root.hotspotActive && !hotspotTab.hsPassValid)) ? 0.55 : 1.0
                            color: root.hotspotActive ? Theme.error : Theme.primary

                            Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                            Text {
                                id: hsBtnTxt
                                anchors.centerIn: parent
                                text: root.busyAction
                                    ? (root.hotspotActive ? "stopping..." : "starting...")
                                    : (root.hotspotActive ? "stop" : "start ap")
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Theme.fontWeightBold
                                color: root.hotspotActive ? Theme.on_error : Theme.on_primary
                            }

                            MouseArea {
                                anchors.fill: parent
                                enabled: !root.busyAction && (root.hotspotActive || hotspotTab.hsPassValid)
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    let s = hsSsidIn.text || "quickshell-ap";
                                    let p = hsPassIn.text || "";
                                    if (Settings) {
                                        Settings.hotspotSsid = s;
                                        if (p !== "") Settings.hotspotPassword = p;
                                    }
                                    let args = ["hotspot", root.hotspotActive ? "off" : "on", s];
                                    let pw = (!root.hotspotActive && p !== "") ? p : "";
                                    root.runNetCmd(args, pw);
                                }
                            }
                        }
                    }

                    Text {
                        text: "hotspot ssid"
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.pixelSize: 10
                        color: Theme.on_surface_variant
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        radius: root.isSharp ? 0 : Theme.radiusSm
                        color: root.tonalCard(0)
                        border.width: (hsSsidIn.activeFocus || Theme.isOutlined) ? 1 : 0
                        border.color: hsSsidIn.activeFocus ? Theme.primary : Theme.widgetBorder

                        TextInput {
                            id: hsSsidIn
                            anchors.fill: parent
                            anchors.margins: 9
                            verticalAlignment: TextInput.AlignVCenter
                            text: Settings?.hotspotSsid || "quickshell-ap"
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.pixelSize: Theme.fontSizeXs
                            color: Theme.on_surface
                            selectByMouse: true
                        }
                    }

                    Text {
                        text: {
                            let len = hsPassIn.text.length;
                            if (len === 0) return "wpa2 passphrase (blank = auto-generate 16 chars)";
                            if (len < 8) return "wpa2 passphrase (need " + (8 - len) + " more chars)";
                            if (len > 63) return "wpa2 passphrase (max 63 chars)";
                            return "wpa2 passphrase (" + len + " chars)";
                        }
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.pixelSize: 10
                        color: hotspotTab.hsPassValid ? Theme.on_surface_variant : Theme.error
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 34
                            radius: root.isSharp ? 0 : Theme.radiusSm
                            color: root.tonalCard(0)
                            border.width: (hsPassIn.activeFocus || Theme.isOutlined) ? 1 : 0
                            border.color: hsPassIn.activeFocus ? Theme.primary : Theme.widgetBorder

                            TextInput {
                                id: hsPassIn
                                anchors.fill: parent
                                anchors.margins: 9
                                verticalAlignment: TextInput.AlignVCenter
                                echoMode: hsShowPassBtn.reveal ? TextInput.Normal : TextInput.Password
                                text: Settings?.hotspotPassword || ""
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.on_surface
                                selectByMouse: true
                            }
                        }

                        IconButton {
                            id: hsShowPassBtn
                            property bool reveal: false
                            icon: reveal ? Theme.iconEyeOff : Theme.iconEye
                            iconSize: Theme.fontSizeXs
                            tooltip: reveal ? "hide passphrase" : "reveal passphrase"
                            onClicked: reveal = !reveal
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        radius: root.isSharp ? 0 : Math.round(height / 2)
                        color: hsQrMouse.containsMouse ? Theme.primary_overlay : root.tonalCard(2)
                        border.width: (hsQrMouse.containsMouse || Theme.isOutlined) ? 1 : 0
                        border.color: hsQrMouse.containsMouse ? Theme.alpha(Theme.primary, 0.5) : Theme.widgetBorder

                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                visible: !Theme.isTextIconSet
                                text: Theme.iconQr
                                font.family: Theme.fontIcon
                                font.variableAxes: Theme.iconAxes
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.primary
                            }

                            Text {
                                text: "generate hotspot qr code"
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Theme.fontWeightBold
                                color: hsQrMouse.containsMouse ? Theme.primary : Theme.on_surface
                            }
                        }

                        MouseArea {
                            id: hsQrMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.fetchWifiQr(hsSsidIn.text || "quickshell-ap", hsPassIn.text || "")
                        }
                    }

                    Item { Layout.fillHeight: true }
                }
            }
        }
    }
}
