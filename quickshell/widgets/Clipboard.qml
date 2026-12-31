import QtQuick
import QtQuick.Layouts
import ".."
import "../controls"
import "../theme/confFormat.mjs" as ConfFmt
import Quickshell
import Quickshell.Io

BarPill {
    id: root

    readonly property string dataDir: (Quickshell.env("XDG_DATA_HOME") || ((Quickshell.env("HOME") || "") + "/.local/share")) + "/quickshell"
    readonly property string pinsFilePath: dataDir + "/clip_pins.conf"
    readonly property string scriptPath: decodeURIComponent(Qt.resolvedUrl("../scripts/clipboard.py").toString().replace(/^file:\/\//, ""))

    property var clipEntries: []
    property var pinEntries: []
    property string searchFilter: ""
    property string activeFilter: "all" // "all" | "text" | "images" | "links" | "pinned"
    property int selectedIndex: 0
    property bool copiedFeedback: false
    property bool showSnippetEditor: false
    property string editingPinId: ""
    property var _thumbQueue: []
    property string _fetchingThumbId: ""
    property bool busyAction: false
    property string statusError: ""

    // inline confirmation state (asks before wiping, launching urls, or copying escapes)
    property string confirmKind: "" // "" | "wipe" | "open" | "copy-escape"
    property string confirmTitle: ""
    property string confirmDetail: ""
    property var confirmArgs: []
    property bool confirmKeepOpen: false

    readonly property bool isSharp: Theme.widgetRadius <= 0
    readonly property real cardOuterR: isSharp ? 0 : Math.min(Theme.radiusLg, 16)
    readonly property real innerPreviewR: isSharp ? 0 : Theme.innerRadius(cardOuterR, 8)

    function pillR(h) {
        return root.isSharp ? 0 : Math.round(h / 2);
    }

    function surfaceTier(level) {
        if (Theme.isGlass) {
            if (level <= 1) return Theme.alpha(Theme.surface_container_low, 0.56);
            if (level === 2) return Theme.alpha(Theme.surface_container, 0.64);
            return Theme.alpha(Theme.surface_container_high, 0.74);
        }
        return Theme.tonalSurface(level);
    }

    function kindIcon(kind) {
        if (kind === "image") return Theme.iconWallpaper;
        if (kind === "link") return Theme.iconGlobe;
        return Theme.iconNote;
    }

    active: popup.open
    hovered: clipMouse.containsMouse
    pressed: clipMouse.pressed
    clip: true
    implicitWidth: Theme.isVertical ? pillSize : Math.max(pillSize, clipRow.implicitWidth + 20)

    readonly property var visibleEntries: {
        let q = root.searchFilter.trim().toLowerCase();
        let f = root.activeFilter;
        let out = [];

        function matchItem(item, isPinned) {
            if (f === "pinned" && !isPinned) return false;
            if (f === "text" && item.kind !== "text") return false;
            if (f === "images" && item.kind !== "image") return false;
            if (f === "links" && item.kind !== "link") return false;
            if (q !== "") {
                let hay = (item.preview + " " + item.meta + " " + (item.label || "") + " " + (item.text || "")).toLowerCase();
                if (!hay.includes(q)) return false;
            }
            return true;
        }

        for (let i = 0; i < root.pinEntries.length; i++) {
            let p = root.pinEntries[i];
            if (matchItem(p, true)) {
                out.push({
                    uid: "pin:" + p.id,
                    id: p.id,
                    kind: p.kind || "text",
                    preview: p.preview || p.text || "",
                    meta: p.meta || "",
                    thumb: p.thumb || "",
                    text: p.text || "",
                    label: p.label || "",
                    pinned: true
                });
            }
        }
        if (f !== "pinned") {
            for (let i = 0; i < root.clipEntries.length; i++) {
                let c = root.clipEntries[i];
                if (matchItem(c, false)) {
                    out.push({
                        uid: "clip:" + c.id,
                        id: c.id,
                        kind: c.kind || "text",
                        preview: c.preview || "",
                        meta: c.meta || "",
                        thumb: c.thumb || "",
                        text: "",
                        label: "",
                        pinned: false
                    });
                }
            }
        }
        return out;
    }

    onVisibleEntriesChanged: {
        if (root.visibleEntries.length === 0) {
            root.selectedIndex = 0;
        } else if (root.selectedIndex >= root.visibleEntries.length) {
            root.selectedIndex = root.visibleEntries.length - 1;
        }
    }

    function fileUrl(path) {
        if (!path) return "";
        return "file://" + encodeURI(path).replace(/#/g, "%23").replace(/\?/g, "%3F");
    }

    function clearConfirm() {
        root.confirmKind = "";
        root.confirmTitle = "";
        root.confirmDetail = "";
        root.confirmArgs = [];
        root.confirmKeepOpen = false;
    }

    function applyClipList(raw) {
        let recs = ConfFmt.parseRecords(raw || "", "clip");
        let list = Array.isArray(recs) ? recs : [];
        root.clipEntries = list;
        let q = [];
        for (let i = 0; i < list.length; i++) {
            let item = list[i];
            if (item && item.kind === "image" && (!item.thumb || item.thumb === "")) {
                q.push(item.id);
            }
        }
        root._thumbQueue = q;
        root._drainThumbQueue();
    }

    function _drainThumbQueue() {
        if (thumbProc.running || root._thumbQueue.length === 0) return;
        let nextId = root._thumbQueue.shift();
        root._fetchingThumbId = nextId;
        thumbProc.command = ["python3", root.scriptPath, "--kv", "thumb", nextId];
        thumbProc.running = true;
    }

    function applyThumbResult(raw) {
        let kv = ConfFmt.parseFlatConf(raw || "");
        let cid = ConfFmt.unescapeField(kv.id || root._fetchingThumbId || "");
        let tpath = ConfFmt.unescapeField(kv.thumb || "");
        root._fetchingThumbId = "";
        if (cid && tpath) {
            let updated = [];
            for (let i = 0; i < root.clipEntries.length; i++) {
                let c = root.clipEntries[i];
                if (c && c.id === cid) {
                    updated.push(Object.assign({}, c, { thumb: tpath }));
                } else {
                    updated.push(c);
                }
            }
            root.clipEntries = updated;
        }
        root._drainThumbQueue();
    }

    function formatTtlChip(sec) {
        let s = Number(sec || 0);
        if (s <= 0) return "ttl: off";
        if (s < 3600) return "ttl: " + Math.round(s / 60) + "m";
        return "ttl: " + Math.round(s / 3600) + "h";
    }

    function cycleAutoExpireTtl() {
        if (!Settings) return;
        let steps = [0, 900, 3600, 86400];
        let cur = Settings.clipAutoExpireSeconds ?? 0;
        let idx = steps.indexOf(cur);
        let next = steps[(idx + 1) % steps.length];
        Settings.clipAutoExpireSeconds = next;
        if (Settings.save) Settings.save();
        runClipAction(["ttl", String(next), "--yes"], false);
    }

    function openSnippetModal(entry) {
        root.clearConfirm();
        root.statusError = "";
        if (entry && entry.pinned && entry.kind !== "image") {
            root.editingPinId = entry.id || "";
            snippetLabelInput.text = entry.label || "";
            snippetBodyInput.text = entry.text || entry.preview || "";
        } else {
            root.editingPinId = "";
            snippetLabelInput.text = "";
            snippetBodyInput.text = "";
        }
        root.showSnippetEditor = true;
        snippetLabelInput.forceActiveFocus();
    }

    function saveSnippetModal() {
        let lbl = snippetLabelInput.text.trim();
        let body = snippetBodyInput.text;
        if (body.trim() === "") return;
        // put --label= before '--' so snippets starting with '-' or containing '--label' never get eaten
        if (root.editingPinId !== "") {
            runClipAction(["edit-pin", "--label=" + lbl, "--", root.editingPinId, body], false);
        } else {
            runClipAction(["add-pin", "--label=" + lbl, "--", body], false);
        }
        root.showSnippetEditor = false;
    }

    function applyPins(raw) {
        let recs = ConfFmt.parseRecords(raw || "", "pin");
        root.pinEntries = Array.isArray(recs) ? recs : [];
    }

    function refreshHistory() {
        pinsFile.reload();
        if (!listProc.running) {
            listProc.command = ["python3", root.scriptPath, "--kv", "list", "80"];
            listProc.running = true;
        }
    }

    function runClipAction(args, closeAfter) {
        if (root.busyAction) return;
        root.busyAction = true;
        root.statusError = "";
        actionProc.command = ["python3", root.scriptPath, "--kv"].concat(args);
        actionProc.running = true;
        if (closeAfter) {
            popup.pinned = false;
            popup.open = false;
        }
    }

    function requestWipe() {
        if (root.visibleEntries.length === 0 && root.clipEntries.length === 0) return;
        root.statusError = "";
        root.confirmKind = "wipe";
        root.confirmTitle = "wipe all clipboard history?";
        root.confirmDetail = "pinned items & snippets will be kept; unpinned history is permanently erased.";
        root.confirmArgs = ["wipe", "--yes"];
        root.confirmKeepOpen = false;
    }

    function requestOpenUrl(entry) {
        if (!entry) return;
        root.statusError = "";
        root.confirmKind = "open";
        root.confirmTitle = "open untrusted clipboard url?";
        root.confirmDetail = entry.preview || entry.text || "";
        root.confirmArgs = [entry.pinned ? "open-pin" : "open", entry.id, "--yes"];
        root.confirmKeepOpen = true;
    }

    function copyEntry(entry, keepOpen, forceYes) {
        if (!entry || copyProc.running) return;
        root.statusError = "";
        let args = [entry.pinned ? "copy-pin" : "copy", entry.id];
        if (forceYes) args.push("--yes");
        copyProc._pendingArgs = args.slice();
        copyProc._pendingPreview = entry.preview || "";
        copyProc._keepOpen = Boolean(keepOpen);
        copyProc._wasForced = Boolean(forceYes);
        copyProc.command = ["python3", root.scriptPath, "--kv"].concat(args);
        copyProc.running = true;
    }

    function togglePinEntry(entry) {
        if (!entry) return;
        if (entry.pinned) runClipAction(["unpin", entry.id], false);
        else runClipAction(["pin", entry.id], false);
    }

    function removeEntry(entry) {
        if (!entry) return;
        if (entry.pinned) runClipAction(["unpin", entry.id], false);
        else runClipAction(["delete", entry.id], false);
    }

    Timer {
        id: copiedTimer
        interval: 1200
        onTriggered: root.copiedFeedback = false
    }

    Process {
        id: ensureWatchProc
        command: ["python3", root.scriptPath, "--kv", "ensure-watch"]
    }

    Process {
        id: syncTtlProc
        command: ["python3", root.scriptPath, "--kv", "ttl", String(Settings?.clipAutoExpireSeconds ?? 0), "--yes"]
    }

    Process {
        id: listProc
        command: ["python3", root.scriptPath, "--kv", "list", "80"]
        stdout: StdioCollector {
            onStreamFinished: root.applyClipList(text)
        }
    }

    Process {
        id: thumbProc
        stdout: StdioCollector {
            onStreamFinished: root.applyThumbResult(text)
        }
    }

    Process {
        id: actionProc
        property string _errBuf: ""
        onStarted: _errBuf = ""
        stderr: StdioCollector {
            onStreamFinished: actionProc._errBuf = (text || "").trim()
        }
        onExited: (code) => {
            root.busyAction = false;
            if (code !== 0 && actionProc._errBuf !== "") {
                let lines = actionProc._errBuf.split("\n").map(s => s.trim()).filter(Boolean);
                root.statusError = lines.length > 0 ? lines[lines.length - 1] : actionProc._errBuf;
            }
            root.refreshHistory();
        }
    }

    Process {
        id: copyProc
        property var _pendingArgs: []
        property string _pendingPreview: ""
        property bool _keepOpen: false
        property bool _wasForced: false
        property string _errBuf: ""
        onStarted: _errBuf = ""
        stderr: StdioCollector {
            onStreamFinished: copyProc._errBuf = (text || "").trim()
        }
        onExited: (code) => {
            if (code === 0) {
                root.clearConfirm();
                root.copiedFeedback = true;
                copiedTimer.restart();
                if (!_keepOpen) {
                    popup.pinned = false;
                    popup.open = false;
                }
            } else if (!_wasForced && _errBuf.includes("confirmation required")) {
                root.confirmKind = "copy-escape";
                root.confirmTitle = "entry contains raw terminal escapes";
                root.confirmDetail = _pendingPreview || "pasting raw escape bytes into a terminal can spoof or trigger commands.";
                root.confirmArgs = _pendingArgs.concat(["--yes"]);
                root.confirmKeepOpen = _keepOpen;
            } else if (_errBuf !== "") {
                let lines = _errBuf.split("\n").map(s => s.trim()).filter(Boolean);
                root.statusError = lines.length > 0 ? lines[lines.length - 1] : _errBuf;
            }
        }
    }

    FileView {
        id: pinsFile
        path: root.pinsFilePath
        watchChanges: true
        printErrors: false
        // reload() is async; onLoaded will apply text() once the refreshed file is ready
        onFileChanged: reload()
        onLoaded: root.applyPins(text())
    }

    Component.onCompleted: {
        ensureWatchProc.running = true;
        if ((Settings?.clipAutoExpireSeconds ?? 0) > 0) syncTtlProc.running = true;
        pinsFile.reload();
    }

    Row {
        id: clipRow
        anchors.centerIn: parent
        spacing: 4

        Text {
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: Theme.iconClipboard
            font.family: Theme.fontIcon
            font.variableAxes: Theme.iconAxes
            font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeMd
            color: (popup.open || root.copiedFeedback) ? Theme.primary : Theme.on_surface
            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
        }

        Text {
            visible: !Theme.isVertical && root.pinEntries.length > 0
            anchors.verticalCenter: parent.verticalCenter
            verticalAlignment: Text.AlignVCenter
            text: String(root.pinEntries.length)
            font.family: Theme.fontMono
            font.variableAxes: Theme.monoAxes
            font.pixelSize: 10
            font.weight: Theme.monoWeightBold
            color: popup.open ? Theme.primary : Theme.on_surface_variant
        }
    }

    HoverFlyoutHandler {
        popup: popup
        mouseArea: clipMouse
        updatePos: () => {
            root.anchorToPopup(popup);
            root.refreshHistory();
            root.searchFilter = "";
            root.selectedIndex = 0;
        }
    }

    MouseArea {
        id: clipMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: (mouse) => {
            root.anchorToPopup(popup);
            if (mouse.button === Qt.RightButton) {
                if (root.visibleEntries.length > 0) root.copyEntry(root.visibleEntries[0], true, false);
                return;
            }
            if (!popup.open) {
                popup.pinned = true;
                popup.open = true;
            } else if (!popup.pinned) {
                popup.pinned = true;
            } else {
                popup.pinned = false;
                popup.open = false;
            }
            if (popup.open) {
                root.refreshHistory();
                root.searchFilter = "";
                root.selectedIndex = 0;
                clipInput.text = "";
                clipInput.forceActiveFocus();
            }
        }
    }

    Connections {
        target: Settings
        function onRequestClipboardToggle() {
            root.anchorToPopup(popup);
            popup.pinned = !popup.open;
            popup.open = !popup.open;
            if (popup.open) {
                root.refreshHistory();
                root.searchFilter = "";
                root.selectedIndex = 0;
                clipInput.text = "";
                clipInput.forceActiveFocus();
            }
        }
        function onRequestClipboardOpen() {
            root.anchorToPopup(popup);
            popup.pinned = true;
            popup.open = true;
            root.refreshHistory();
            root.searchFilter = "";
            root.selectedIndex = 0;
            clipInput.text = "";
            clipInput.forceActiveFocus();
        }
        function onRequestClipboardClose() {
            popup.pinned = false;
            popup.open = false;
        }
    }

    PopupPanel {
        id: popup
        wantsFocus: true
        cardWidth: 416
        cardHeight: 528

        onOpenChanged: {
            if (!open) {
                root.clearConfirm();
                root.statusError = "";
                root.showSnippetEditor = false;
            }
        }

        content: ColumnLayout {
            anchors.fill: parent
            spacing: 10
            Keys.onPressed: (event) => {
                if (event.key === Qt.Key_Escape) {
                    if (root.confirmKind !== "") {
                        root.clearConfirm();
                    } else if (root.showSnippetEditor) {
                        root.showSnippetEditor = false;
                        clipInput.forceActiveFocus();
                    } else {
                        popup.pinned = false;
                        popup.open = false;
                    }
                    event.accepted = true;
                }
            }

            // Header
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "clipboard"
                    font.family: Theme.fontDisplay
                    font.variableAxes: Theme.displayAxes
                    font.pixelSize: Theme.fontSizeLg
                    font.weight: Theme.fontWeightBold
                    color: Theme.on_surface
                }

                Rectangle {
                    Layout.preferredHeight: 22
                    implicitWidth: countTxt.implicitWidth + 14
                    radius: root.pillR(22)
                    color: root.copiedFeedback ? Theme.primary : root.surfaceTier(2)
                    border.color: Theme.isOutlined ? (root.copiedFeedback ? Theme.primary : Theme.widgetBorder) : "transparent"
                    border.width: Theme.isOutlined ? 1 : 0

                    Behavior on implicitWidth { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                    Text {
                        id: countTxt
                        anchors.centerIn: parent
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: root.copiedFeedback
                            ? "copied"
                            : (root.visibleEntries.length + (root.pinEntries.length > 0 ? (" · " + root.pinEntries.length + " pin") : ""))
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.weight: root.copiedFeedback ? Theme.monoWeightBold : Theme.monoWeightRegular
                        font.pixelSize: 10
                        color: root.copiedFeedback ? Theme.on_primary : Theme.on_surface_variant
                    }
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    readonly property bool ttlOn: (Settings?.clipAutoExpireSeconds ?? 0) > 0
                    Layout.preferredHeight: 24
                    implicitWidth: ttlTxt.implicitWidth + 14
                    radius: root.isSharp ? 0 : (ttlOn ? 8 : 12)
                    color: ttlMouse.containsMouse
                        ? Theme.primary_overlay
                        : (ttlOn ? Theme.alpha(Theme.primary, 0.16) : root.surfaceTier(2))
                    border.color: Theme.isOutlined ? (ttlOn ? Theme.primary : Theme.widgetBorder) : "transparent"
                    border.width: Theme.isOutlined ? 1 : 0

                    Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                    Text {
                        id: ttlTxt
                        anchors.centerIn: parent
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: root.formatTtlChip(Settings?.clipAutoExpireSeconds ?? 0)
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Theme.monoWeightBold
                        color: parent.ttlOn ? Theme.primary : Theme.on_surface_variant
                    }

                    MouseArea {
                        id: ttlMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.cycleAutoExpireTtl()
                    }
                }

                Rectangle {
                    Layout.preferredHeight: 24
                    implicitWidth: newSnipTxt.implicitWidth + 14
                    radius: root.isSharp ? 0 : (root.showSnippetEditor ? 8 : 12)
                    color: root.showSnippetEditor
                        ? Theme.primary
                        : (newSnipMouse.containsMouse ? Theme.primary_overlay : root.surfaceTier(2))
                    border.color: Theme.isOutlined ? (root.showSnippetEditor ? Theme.primary : Theme.widgetBorder) : "transparent"
                    border.width: Theme.isOutlined ? 1 : 0

                    Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                    Text {
                        id: newSnipTxt
                        anchors.centerIn: parent
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: root.showSnippetEditor ? "back" : "+ snippet"
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Theme.monoWeightBold
                        color: root.showSnippetEditor ? Theme.on_primary : (newSnipMouse.containsMouse ? Theme.primary : Theme.on_surface)
                    }

                    MouseArea {
                        id: newSnipMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.showSnippetEditor) {
                                root.showSnippetEditor = false;
                                clipInput.forceActiveFocus();
                            } else {
                                root.openSnippetModal(null);
                            }
                        }
                    }
                }

                IconButton {
                    icon: Theme.iconRefresh
                    iconSize: Theme.fontSizeSm
                    implicitWidth: 26
                    implicitHeight: 26
                    tooltip: "refresh cliphist"
                    onClicked: root.refreshHistory()
                }

                IconButton {
                    icon: Theme.iconTrash
                    iconSize: Theme.fontSizeSm
                    implicitWidth: 26
                    implicitHeight: 26
                    iconColor: Theme.error
                    enabled: !root.busyAction
                    tooltip: "wipe cliphist history (keeps pinned)"
                    onClicked: root.requestWipe()
                }

                IconButton {
                    icon: Theme.iconClose
                    iconSize: Theme.fontSizeSm
                    implicitWidth: 26
                    implicitHeight: 26
                    tooltip: "close"
                    onClicked: {
                        popup.pinned = false;
                        popup.open = false;
                    }
                }
            }

            // Dismissible error banner
            Rectangle {
                visible: root.statusError !== ""
                Layout.fillWidth: true
                implicitHeight: Math.max(30, clipErrTxt.implicitHeight + 12)
                radius: root.isSharp ? 0 : Theme.radiusSm
                color: Theme.error_overlay
                border.color: Theme.isOutlined ? Theme.error : "transparent"
                border.width: Theme.isOutlined ? 1 : 0

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 6
                    spacing: 6

                    Text {
                        id: clipErrTxt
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

            // Inline confirmation card for wipes, untrusted urls & terminal escapes
            Rectangle {
                visible: root.confirmKind !== ""
                Layout.fillWidth: true
                implicitHeight: confirmCol.implicitHeight + 20
                radius: root.cardOuterR
                color: root.confirmKind === "wipe" ? Theme.error_overlay : Theme.warn_overlay
                border.color: root.confirmKind === "wipe" ? Theme.alpha(Theme.error, 0.55) : Theme.alpha(Theme.warn, 0.55)
                border.width: 1

                ColumnLayout {
                    id: confirmCol
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    Text {
                        text: root.confirmTitle
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Theme.fontWeightBold
                        color: root.confirmKind === "wipe" ? Theme.error : Theme.warn
                        Layout.fillWidth: true
                    }

                    Text {
                        visible: root.confirmDetail !== ""
                        text: root.confirmDetail
                        textFormat: Text.PlainText
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.on_surface
                        wrapMode: Text.WrapAnywhere
                        maximumLineCount: 3
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Item { Layout.fillWidth: true }

                        Rectangle {
                            Layout.preferredHeight: 26
                            implicitWidth: cNoTxt.implicitWidth + 16
                            radius: root.pillR(26)
                            color: cNoMouse.containsMouse ? root.surfaceTier(3) : root.surfaceTier(2)

                            Text {
                                id: cNoTxt
                                anchors.centerIn: parent
                                text: "cancel"
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.on_surface_variant
                            }

                            MouseArea {
                                id: cNoMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.clearConfirm()
                            }
                        }

                        Rectangle {
                            Layout.preferredHeight: 26
                            implicitWidth: cYesTxt.implicitWidth + 18
                            radius: root.pillR(26)
                            color: root.confirmKind === "wipe" ? Theme.error : Theme.primary

                            Text {
                                id: cYesTxt
                                anchors.centerIn: parent
                                text: root.confirmKind === "wipe"
                                    ? "wipe all"
                                    : (root.confirmKind === "open" ? "open link" : "copy anyway")
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Theme.monoWeightBold
                                color: root.confirmKind === "wipe" ? Theme.on_error : Theme.on_primary
                            }

                            MouseArea {
                                anchors.fill: parent
                                enabled: !root.busyAction
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    let kind = root.confirmKind;
                                    let args = root.confirmArgs.slice();
                                    let keepOpen = root.confirmKeepOpen;
                                    root.clearConfirm();
                                    if (kind === "copy-escape") {
                                        if (!copyProc.running) {
                                            copyProc._pendingArgs = args;
                                            copyProc._keepOpen = keepOpen;
                                            copyProc._wasForced = true;
                                            copyProc.command = ["python3", root.scriptPath, "--kv"].concat(args);
                                            copyProc.running = true;
                                        }
                                    } else {
                                        root.runClipAction(args, false);
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Search Capsule
            Rectangle {
                visible: !root.showSnippetEditor
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                color: clipInput.activeFocus ? root.surfaceTier(3) : root.surfaceTier(2)
                radius: root.pillR(height)
                border.color: clipInput.activeFocus ? Theme.primary : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                border.width: (clipInput.activeFocus || Theme.isOutlined) ? 1 : 0

                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 10
                    spacing: 8

                    Text {
                        text: Theme.iconSearch
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
                        color: clipInput.activeFocus ? Theme.primary : Theme.on_surface_variant

                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                    }

                    TextInput {
                        id: clipInput
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        verticalAlignment: TextInput.AlignVCenter
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.weight: Theme.fontWeightRegular
                        font.pixelSize: Theme.fontSizeSm
                        color: Theme.on_surface
                        selectionColor: Theme.primary_container
                        selectedTextColor: Theme.on_primary_container
                        focus: popup.open && !root.showSnippetEditor
                        onTextChanged: {
                            root.searchFilter = text;
                            root.selectedIndex = 0;
                        }
                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            text: "search clipboard history..."
                            font: parent.font
                            color: Theme.on_surface_disabled
                            visible: parent.text.length === 0
                        }
                        Keys.onPressed: (event) => {
                            let list = root.visibleEntries;
                            if (event.key === Qt.Key_Escape) {
                                if (root.confirmKind !== "") {
                                    root.clearConfirm();
                                } else {
                                    popup.pinned = false;
                                    popup.open = false;
                                }
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Down || (event.key === Qt.Key_Tab && !(event.modifiers & Qt.ShiftModifier))) {
                                if (list.length > 0) root.selectedIndex = Math.min(list.length - 1, root.selectedIndex + 1);
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) {
                                if (list.length > 0) root.selectedIndex = Math.max(0, root.selectedIndex - 1);
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                if (list.length > 0) {
                                    let idx = Math.max(0, Math.min(list.length - 1, root.selectedIndex));
                                    root.copyEntry(list[idx], Boolean(event.modifiers & Qt.ShiftModifier), false);
                                }
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Delete && (event.modifiers & Qt.ShiftModifier)) {
                                if (list.length > 0) {
                                    let idx = Math.max(0, Math.min(list.length - 1, root.selectedIndex));
                                    root.removeEntry(list[idx]);
                                }
                                event.accepted = true;
                            }
                        }
                    }

                    IconButton {
                        visible: clipInput.text.length > 0
                        icon: Theme.iconClose
                        iconSize: 12
                        implicitWidth: 22
                        implicitHeight: 22
                        onClicked: {
                            clipInput.text = "";
                            clipInput.forceActiveFocus();
                        }
                    }
                }
            }

            // Connected Filter Chips
            ConnectedButtonGroup {
                visible: !root.showSnippetEditor
                Layout.fillWidth: true
                fillWidth: true
                accentSelected: true
                buttonHeight: 28
                model: [
                    { value: "all", label: "all" },
                    { value: "text", label: "text" },
                    { value: "images", label: "images" },
                    { value: "links", label: "links" },
                    { value: "pinned", label: "pinned" }
                ]
                currentValue: root.activeFilter
                onSelected: (val) => {
                    root.activeFilter = val;
                    root.selectedIndex = 0;
                }
            }

            // Snippet Create/Edit Card
            Rectangle {
                visible: root.showSnippetEditor
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: root.cardOuterR
                color: root.surfaceTier(1)
                border.color: Theme.isOutlined ? Theme.primary : "transparent"
                border.width: Theme.isOutlined ? 1 : 0

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 10

                    Text {
                        text: root.editingPinId !== "" ? "edit snippet" : "new saved snippet"
                        font.family: Theme.fontDisplay
                        font.variableAxes: Theme.displayAxes
                        font.pixelSize: Theme.fontSizeSm
                        font.weight: Theme.fontWeightBold
                        color: Theme.primary
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        radius: root.isSharp ? 0 : Theme.innerRadius(root.cardOuterR, 8)
                        color: snippetLabelInput.activeFocus ? root.surfaceTier(3) : root.surfaceTier(2)
                        border.color: snippetLabelInput.activeFocus ? Theme.primary : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                        border.width: (snippetLabelInput.activeFocus || Theme.isOutlined) ? 1 : 0

                        TextInput {
                            id: snippetLabelInput
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            verticalAlignment: TextInput.AlignVCenter
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.pixelSize: Theme.fontSizeXs
                            color: Theme.on_surface
                            selectByMouse: true

                            Text {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                text: "label (optional, e.g. ssh, template, url)"
                                font: parent.font
                                color: Theme.on_surface_disabled
                                visible: parent.text.length === 0
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: root.isSharp ? 0 : Theme.innerRadius(root.cardOuterR, 8)
                        color: snippetBodyInput.activeFocus ? root.surfaceTier(3) : root.surfaceTier(2)
                        border.color: snippetBodyInput.activeFocus ? Theme.primary : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                        border.width: (snippetBodyInput.activeFocus || Theme.isOutlined) ? 1 : 0
                        clip: true

                        Flickable {
                            anchors.fill: parent
                            anchors.margins: 10
                            contentWidth: width
                            contentHeight: Math.max(height, snippetBodyInput.paintedHeight)
                            clip: true

                            TextEdit {
                                id: snippetBodyInput
                                width: parent.width
                                height: Math.max(parent.height, paintedHeight)
                                wrapMode: TextEdit.Wrap
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.on_surface
                                selectByMouse: true

                                Text {
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    text: "snippet text or command..."
                                    font: parent.font
                                    color: Theme.on_surface_disabled
                                    visible: parent.text.length === 0
                                }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Item { Layout.fillWidth: true }

                        Rectangle {
                            Layout.preferredHeight: 30
                            implicitWidth: snipCancelTxt.implicitWidth + 18
                            radius: root.pillR(30)
                            color: snipCancelMouse.containsMouse ? root.surfaceTier(3) : root.surfaceTier(2)

                            Text {
                                id: snipCancelTxt
                                anchors.centerIn: parent
                                text: "cancel"
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.pixelSize: 10
                                color: Theme.on_surface_variant
                            }

                            MouseArea {
                                id: snipCancelMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.showSnippetEditor = false;
                                    clipInput.forceActiveFocus();
                                }
                            }
                        }

                        Rectangle {
                            readonly property bool ready: snippetBodyInput.text.trim() !== ""
                            Layout.preferredHeight: 30
                            implicitWidth: snipSaveTxt.implicitWidth + 22
                            radius: root.pillR(30)
                            color: ready
                                ? (snipSaveMouse.containsMouse ? Theme.stateHover(Theme.primary, Theme.on_primary) : Theme.primary)
                                : root.surfaceTier(2)
                            scale: snipSaveMouse.pressed ? 0.94 : 1.0

                            Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                            Text {
                                id: snipSaveTxt
                                anchors.centerIn: parent
                                text: root.editingPinId !== "" ? "update" : "save snippet"
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.pixelSize: 10
                                font.weight: Theme.monoWeightBold
                                color: parent.ready ? Theme.on_primary : Theme.on_surface_disabled
                            }

                            MouseArea {
                                id: snipSaveMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: !root.busyAction && snippetBodyInput.text.trim() !== ""
                                cursorShape: snippetBodyInput.text.trim() !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: root.saveSnippetModal()
                            }
                        }
                    }
                }
            }

            // Tonal Clipboard Cards List
            FlickList {
                id: clipList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                visible: !root.showSnippetEditor && root.visibleEntries.length > 0

                Repeater {
                    model: root.visibleEntries

                    delegate: Rectangle {
                        id: clipDelegate
                        required property var modelData
                        required property int index

                        readonly property bool isSelected: index === root.selectedIndex
                        readonly property bool isImage: modelData.kind === "image" && modelData.thumb !== ""

                        width: clipList.width
                        implicitHeight: col.implicitHeight + 20
                        color: isSelected
                            ? Theme.primary_overlay
                            : (cMouse.pressed ? root.surfaceTier(3) : (cMouse.containsMouse ? root.surfaceTier(2) : root.surfaceTier(1)))
                        radius: root.cardOuterR
                        border.color: isSelected
                            ? Theme.primary
                            : (cMouse.containsMouse ? Theme.alpha(Theme.primary, 0.35) : (modelData.pinned ? Theme.alpha(Theme.primary, 0.38) : (Theme.isOutlined ? Theme.cardBorder : "transparent")))
                        border.width: (isSelected || cMouse.containsMouse || modelData.pinned || Theme.isOutlined) ? 1 : 0
                        clip: true

                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        MouseArea {
                            id: cMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (mouse) => {
                                root.selectedIndex = clipDelegate.index;
                                if (mouse.button === Qt.RightButton) {
                                    root.removeEntry(clipDelegate.modelData);
                                } else if (mouse.button === Qt.MiddleButton) {
                                    root.togglePinEntry(clipDelegate.modelData);
                                } else {
                                    root.copyEntry(clipDelegate.modelData, Boolean(mouse.modifiers & Qt.ShiftModifier), false);
                                }
                            }
                        }

                        ColumnLayout {
                            id: col
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 10
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                // Type Badge Pill
                                Rectangle {
                                    Layout.preferredHeight: 20
                                    implicitWidth: badgeRow.implicitWidth + 12
                                    radius: root.pillR(20)
                                    color: clipDelegate.modelData.pinned
                                        ? Theme.primary
                                        : (clipDelegate.modelData.kind === "link"
                                            ? Theme.tertiary_overlay
                                            : (clipDelegate.modelData.kind === "image" ? Theme.primary_overlay : root.surfaceTier(2)))

                                    RowLayout {
                                        id: badgeRow
                                        anchors.centerIn: parent
                                        spacing: 4

                                        Text {
                                            visible: !Theme.isTextIconSet
                                            text: clipDelegate.modelData.pinned ? Theme.iconPin : root.kindIcon(clipDelegate.modelData.kind)
                                            font.family: Theme.fontIcon
                                            font.variableAxes: Theme.iconAxes
                                            font.pixelSize: 10
                                            color: clipDelegate.modelData.pinned
                                                ? Theme.on_primary
                                                : (clipDelegate.modelData.kind === "link" ? Theme.tertiary : (clipDelegate.modelData.kind === "image" ? Theme.primary : Theme.on_surface_variant))
                                        }

                                        Text {
                                            text: clipDelegate.modelData.label !== ""
                                                ? clipDelegate.modelData.label
                                                : (clipDelegate.modelData.pinned ? ("pin · " + clipDelegate.modelData.kind) : clipDelegate.modelData.kind)
                                            textFormat: Text.PlainText
                                            font.family: Theme.fontMono
                                            font.variableAxes: Theme.monoAxes
                                            font.pixelSize: Theme.fontSizeXs
                                            font.weight: Theme.monoWeightBold
                                            color: clipDelegate.modelData.pinned
                                                ? Theme.on_primary
                                                : (clipDelegate.modelData.kind === "link" ? Theme.tertiary : (clipDelegate.modelData.kind === "image" ? Theme.primary : Theme.on_surface_variant))
                                        }
                                    }
                                }

                                Text {
                                    visible: clipDelegate.modelData.meta !== "" && clipDelegate.modelData.kind === "image"
                                    text: clipDelegate.modelData.meta
                                    textFormat: Text.PlainText
                                    font.family: Theme.fontMono
                                    font.variableAxes: Theme.monoAxes
                                    font.weight: Theme.monoWeightRegular
                                    font.pixelSize: 10
                                    color: Theme.on_surface_variant
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                Item {
                                    visible: !(clipDelegate.modelData.meta !== "" && clipDelegate.modelData.kind === "image")
                                    Layout.fillWidth: true
                                }

                                Text {
                                    visible: cMouse.containsMouse
                                    text: "copy"
                                    font.family: Theme.fontFamily
                                    font.variableAxes: Theme.sansAxes
                                    font.weight: Theme.fontWeightMedium
                                    font.pixelSize: 10
                                    color: Theme.primary
                                }

                                Rectangle {
                                    visible: clipDelegate.modelData.kind === "link"
                                    Layout.preferredWidth: 22
                                    Layout.preferredHeight: 22
                                    radius: root.pillR(height)
                                    color: openLinkMouse.containsMouse ? Theme.primary_overlay : "transparent"

                                    Text {
                                        anchors.centerIn: parent
                                        text: Theme.iconExternalLink
                                        font.family: Theme.fontIcon
                                        font.variableAxes: Theme.iconAxes
                                        font.pixelSize: Theme.isTextIconSet ? 9 : 12
                                        color: Theme.primary
                                    }

                                    MouseArea {
                                        id: openLinkMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.requestOpenUrl(clipDelegate.modelData)
                                    }
                                }

                                Rectangle {
                                    visible: clipDelegate.modelData.pinned && clipDelegate.modelData.kind !== "image"
                                    Layout.preferredWidth: 22
                                    Layout.preferredHeight: 22
                                    radius: root.pillR(height)
                                    color: editMouse.containsMouse ? Theme.primary_overlay : "transparent"

                                    Text {
                                        anchors.centerIn: parent
                                        text: Theme.iconEdit
                                        font.family: Theme.fontIcon
                                        font.variableAxes: Theme.iconAxes
                                        font.pixelSize: Theme.isTextIconSet ? 9 : 12
                                        color: editMouse.containsMouse ? Theme.primary : Theme.on_surface_variant
                                    }

                                    MouseArea {
                                        id: editMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.openSnippetModal(clipDelegate.modelData)
                                    }
                                }

                                Rectangle {
                                    Layout.preferredWidth: 22
                                    Layout.preferredHeight: 22
                                    radius: root.pillR(height)
                                    color: pinMouse.containsMouse
                                        ? Theme.primary_overlay
                                        : (clipDelegate.modelData.pinned ? Theme.alpha(Theme.primary, 0.16) : "transparent")

                                    Text {
                                        anchors.centerIn: parent
                                        text: Theme.iconPin
                                        font.family: Theme.fontIcon
                                        font.variableAxes: Theme.iconAxes
                                        font.pixelSize: Theme.isTextIconSet ? 9 : 12
                                        color: clipDelegate.modelData.pinned ? Theme.primary : Theme.on_surface_variant
                                    }

                                    MouseArea {
                                        id: pinMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        enabled: !root.busyAction
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.togglePinEntry(clipDelegate.modelData)
                                    }
                                }

                                Rectangle {
                                    Layout.preferredWidth: 22
                                    Layout.preferredHeight: 22
                                    radius: root.pillR(height)
                                    color: delMouse.containsMouse ? Theme.error_overlay : "transparent"

                                    Text {
                                        anchors.centerIn: parent
                                        text: Theme.iconClose
                                        font.family: Theme.fontIcon
                                        font.variableAxes: Theme.iconAxes
                                        font.pixelSize: Theme.isTextIconSet ? 9 : 12
                                        color: delMouse.containsMouse ? Theme.error : Theme.on_surface_variant
                                    }

                                    MouseArea {
                                        id: delMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        enabled: !root.busyAction
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.removeEntry(clipDelegate.modelData)
                                    }
                                }
                            }

                            // Concentric Image Preview Frame
                            Rectangle {
                                visible: clipDelegate.isImage
                                Layout.fillWidth: true
                                Layout.preferredHeight: 102
                                radius: root.innerPreviewR
                                color: root.surfaceTier(2)
                                clip: true

                                Image {
                                    anchors.fill: parent
                                    anchors.margins: 4
                                    source: clipDelegate.isImage ? root.fileUrl(clipDelegate.modelData.thumb) : ""
                                    fillMode: Image.PreserveAspectFit
                                    asynchronous: true
                                    smooth: true
                                }
                            }

                            Text {
                                visible: !clipDelegate.isImage
                                text: clipDelegate.modelData.preview
                                textFormat: Text.PlainText
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.weight: Theme.monoWeightRegular
                                font.pixelSize: Theme.fontSizeXs
                                color: clipDelegate.isSelected ? Theme.primary : Theme.on_surface
                                wrapMode: Text.WrapAnywhere
                                maximumLineCount: 4
                                elide: Text.ElideRight
                                Layout.fillWidth: true

                                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                            }
                        }
                    }
                }
            }

            // Empty State
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: !root.showSnippetEditor && root.visibleEntries.length === 0
                radius: root.cardOuterR
                color: root.surfaceTier(1)
                border.color: Theme.isOutlined ? Theme.cardBorder : "transparent"
                border.width: Theme.isOutlined ? 1 : 0

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 10

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 52
                        Layout.preferredHeight: 52
                        radius: root.pillR(52)
                        color: root.surfaceTier(2)

                        Text {
                            anchors.centerIn: parent
                            text: Theme.iconClipboard
                            font.family: Theme.fontIcon
                            font.variableAxes: Theme.iconAxes
                            font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeSm : Theme.fontSizeTitle
                            color: Theme.primary
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.searchFilter.length > 0 ? "no matching clips" : "clipboard history is empty"
                        font.family: Theme.fontDisplay
                        font.variableAxes: Theme.displayAxes
                        font.weight: Theme.fontWeightBold
                        font.pixelSize: Theme.fontSizeSm
                        color: Theme.on_surface
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.searchFilter.length > 0 ? "try a different filter or search query" : "copy something to start building history"
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.on_surface_variant
                    }
                }
            }

            // Tidy Footer Hints
            RowLayout {
                visible: !root.showSnippetEditor
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "enter: copy · shift+enter: keep"
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.pixelSize: Theme.fontSizeXs
                    color: Theme.on_surface_variant
                    opacity: 0.78
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }

                Text {
                    text: "mid: pin · right: del"
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.pixelSize: Theme.fontSizeXs
                    color: Theme.on_surface_variant
                    opacity: 0.78
                }
            }
        }
    }
}
