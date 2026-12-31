// QuickSettings.qml — global appearance (popups, typography, icons), behavior, keybinds & system
import QtQuick
import QtQuick.Layouts
import ".."
import "../controls"
import "../theme/barHelpers.mjs" as BarHelpers
import "../theme/confFormat.mjs" as ConfFmt
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Hyprland

BarPill {
    id: root

    readonly property bool isSharp: Theme.widgetRadius <= 0

    function tonalCard(level) {
        return Theme.alpha(Theme.tonalSurface(level), Theme.isGlass ? Math.min(Theme.cardOpacity, 0.42 + level * 0.10) : Theme.cardOpacity);
    }

    readonly property bool isFloatingBar: (Settings?.barFloating ?? false) || Theme.isIslands
    readonly property int effectiveBarMargin: isFloatingBar ? ((Settings?.barMargin > 0) ? Settings.barMargin : 8) : 0

    active: popup.open
    hovered: qsMouse.containsMouse
    pressed: qsMouse.pressed
    implicitWidth: {
        if (Theme.isVertical) return pillSize;
        return (qsMouse.containsMouse || popup.open) ? (qsRow.implicitWidth + 20) : pillSize;
    }
    clip: true

    Behavior on implicitWidth {
        NumberAnimation {
            duration: Theme.spatialFastDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.motionSpatialFast
        }
    }

    property string activeTab: "style"
    property string fontTarget: "sans"
    property string fontSearchQuery: ""
    property bool variableFontsOnly: false
    property bool showResetConfirm: false
    property string activeShell: "quickshell"
    property bool fontsLoaded: false
    property var allFonts: []
    property var fontMetaMap: ({})

    readonly property var _mergedSansSpec: {
        let a = Theme.sansVarAxes || ({});
        let d = Theme.displayVarAxes || ({});
        return Object.assign({}, d, a);
    }
    readonly property bool hasWdthAxis: _mergedSansSpec.wdth !== undefined
    readonly property bool hasRondAxis: _mergedSansSpec.ROND !== undefined
    readonly property bool hasSlantAxis: _mergedSansSpec.slnt !== undefined
    readonly property bool hasOpszAxis: _mergedSansSpec.opsz !== undefined
    readonly property bool hasMonoWghtAxis: (Theme.monoVarAxes || ({})).wght !== undefined
    readonly property bool hasMonoWdthAxis: (Theme.monoVarAxes || ({})).wdth !== undefined

    function axisLabelSummary(spec) {
        if (!spec) return "static";
        let keys = Object.keys(spec);
        return keys.length > 0 ? keys.join(" · ") : "static";
    }

    readonly property string userHome: Quickshell.env("HOME") || ""
    readonly property string cacheDir: Quickshell.env("XDG_CACHE_HOME") || (userHome + "/.cache")
    readonly property string configDir: Quickshell.env("XDG_CONFIG_HOME") || (userHome + "/.config")

    function saveSettings() {
        if (Settings?.save) Settings.save();
    }

    function fmtIdleSecs(sec) {
        const s = Math.max(0, Math.round(sec));
        if (s < 60) return s + "s";
        const m = Math.floor(s / 60);
        const rem = s % 60;
        return rem === 0 ? (m + "m") : (m + "m " + rem + "s");
    }

    function ensureFontsLoaded() {
        if (root.fontsLoaded) return;
        root.fontsLoaded = true;
        try {
            const raw = Qt.fontFamilies();
            if (raw && raw.length > 0) {
                root.allFonts = Array.from(raw).sort((a, b) => a.localeCompare(b, undefined, { sensitivity: "base" }));
            }
        } catch (e) {
            root.allFonts = [];
        }
        if (fontMetaProc.running) fontMetaProc.running = false;
        fontMetaProc.running = true;
    }

    Process {
        id: fontMetaProc
        command: ["python3", Theme.fontsScriptPath, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const recs = ConfFmt.parseRecords(text || "", "font");
                if (!recs || recs.length === 0) return;
                let map = {};
                for (let i = 0; i < recs.length; i++) {
                    let r = recs[i];
                    if (!r || !r.family) continue;
                    let axesStr = r.axes || "";
                    let tags = [];
                    if (axesStr) {
                        let parts = axesStr.split(";");
                        for (let j = 0; j < parts.length; j++) {
                            let tag = parts[j].split(":")[0];
                            if (tag) tags.push(tag);
                        }
                    }
                    map[r.family.trim().toLowerCase()] = {
                        isVar: r.isVar === "true" && tags.length > 0,
                        tags: tags.join(" ")
                    };
                }
                root.fontMetaMap = map;
            }
        }
    }

    readonly property bool usingMaterialIcons: Settings.iconSet === "material"
        || Settings.iconSet === "material-rounded"
        || Settings.iconSet === "rounded"
        || Settings.iconSet === "material-outlined"
        || Settings.iconSet === "outlined"
        || Settings.iconSet === "material-sharp"
        || Settings.iconSet === "sharp"

    readonly property string activeTabTitle: ({
        style: "appearance",
        behavior: "behavior",
        security: "security & auth",
        keybinds: "keybinds",
        advanced: "system"
    })[root.activeTab] || "settings"

    readonly property string activeTabSubtitle: ({
        style: "presets, popups, typography, and studio links",
        behavior: "flyout hover, flavor, and owning widget links",
        security: "lockscreen, pam, sddm greeter, and polkit dialog",
        keybinds: "view and manage your shell shortcuts",
        advanced: "shell profiles, welcome guide, and recovery"
    })[root.activeTab] || ""

    onActiveTabChanged: {
        if (root.activeTab === "style") root.ensureFontsLoaded();
        if (root.activeTab === "style" && flickStyle) flickStyle.contentY = 0;
        else if (root.activeTab === "behavior" && flickBehavior) flickBehavior.contentY = 0;
        else if (root.activeTab === "security" && flickSecurity) flickSecurity.contentY = 0;
        else if (root.activeTab === "advanced" && flickAdvanced) flickAdvanced.contentY = 0;
    }

    FileView {
        id: shellWatcher
        printErrors: false
        path: root.cacheDir + "/current_shell"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const s = text().trim();
            if (s === "brain_shell" || s === "quickshell") {
                root.activeShell = s;
            }
        }
    }

    Process {
        id: switchProc
        function switchShell(target) {
            if (!target) return;
            if (running) running = false;
            command = [root.userHome + "/.local/bin/cli", "shell", target];
            running = true;
        }
        function restartCurrent() {
            Quickshell.execDetached([root.userHome + "/.local/bin/cli", "shell", "restart"]);
        }
        onExited: shellWatcher.reload()
    }

    readonly property var filteredFonts: {
        const q = (fontSearchQuery || "").trim().toLowerCase();
        const varOnly = root.variableFontsOnly;
        const meta = root.fontMetaMap;
        return allFonts.filter(f => {
            if (!f) return false;
            if (q && !f.toLowerCase().includes(q)) return false;
            if (varOnly) {
                const m = meta[f.toLowerCase()];
                if (!m || !m.isVar) return false;
            }
            return true;
        });
    }

    function isTargetMonitorActive() {
        return BarHelpers.isTargetMonitorActive(root.barScreen, root.barMonitor, Quickshell.screens.length, Hyprland.focusedMonitor);
    }

    function updatePopupPos() {
        BarHelpers.syncPopupAnchor(root, popup, Theme.isVertical, root.effectiveBarMargin);
    }

    // bar pill content
    Row {
        id: qsRow
        anchors.centerIn: parent
        spacing: 6

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Theme.iconSettings
            font.family: Theme.fontIcon
            font.variableAxes: Theme.iconAxes
            font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
            color: popup.open || qsMouse.containsMouse ? Theme.primary : Theme.textPrimary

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
            visible: !Theme.isVertical && (qsMouse.containsMouse || popup.open)
            text: "settings"
            font.family: Theme.fontFamily
            font.variableAxes: Theme.sansAxes
            font.pixelSize: Theme.fontSizeSm
            font.weight: Theme.fontWeightMedium
            color: Theme.textPrimary
        }
    }

    HoverFlyoutHandler {
        popup: popup
        mouseArea: qsMouse
        updatePos: () => root.updatePopupPos()
    }

    // left click opens settings, right click opens Bar Layout Studio, middle click reloads shell
    MouseArea {
        id: qsMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: (mouse) => {
            if (mouse.button === Qt.MiddleButton) {
                popup.open = false;
                switchProc.restartCurrent();
                return;
            }
            if (mouse.button === Qt.RightButton) {
                popup.open = false;
                if (Settings) Settings.showBarStudio = !Settings.showBarStudio;
                return;
            }
            root.updatePopupPos();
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
        function onRequestQuickSettingsToggle() {
            if (root.isTargetMonitorActive()) {
                root.updatePopupPos();
                popup.open = !popup.open;
            }
        }
        function onRequestQuickSettingsOpen() {
            if (root.isTargetMonitorActive()) {
                root.updatePopupPos();
                popup.open = true;
            }
        }
        function onRequestQuickSettingsClose() {
            popup.open = false;
        }
        function onRequestKeybindsToggle() {
            if (root.isTargetMonitorActive()) {
                root.updatePopupPos();
                if (!popup.open) {
                    root.activeTab = "keybinds";
                    popup.open = true;
                } else if (root.activeTab === "keybinds") {
                    popup.open = false;
                } else {
                    root.activeTab = "keybinds";
                }
            }
        }
        function onRequestKeybindsOpen() {
            if (root.isTargetMonitorActive()) {
                root.updatePopupPos();
                root.activeTab = "keybinds";
                popup.open = true;
            }
        }
        function onRequestKeybindsClose() {
            if (root.activeTab === "keybinds") {
                popup.open = false;
            }
        }
    }

    function runJumpAction(id) {
        if (id === "barStudio") {
            if (!Settings) return;
            popup.open = false;
            Settings.barStudioTab = "style";
            Settings.showBarStudio = true;
        } else if (id === "wallpaperTheme") {
            popup.open = false;
            Settings?.requestWallpaperTab("theme");
        } else if (id === "launcherStudio") {
            popup.open = false;
            Settings?.requestLauncherStudioOpen();
        } else if (id === "audio") {
            popup.open = false;
            Settings?.requestVolumeOpen();
        } else if (id === "toasts") {
            popup.open = false;
            NotificationService?.open();
        } else if (id === "idle") {
            popup.open = false;
            Settings?.requestIdleOpen();
        } else if (id === "clipboard") {
            popup.open = false;
            Settings?.requestClipboardOpen();
        } else if (id === "network") {
            popup.open = false;
            Settings?.requestNetworkOpen();
        } else if (id === "lockNow") {
            popup.open = false;
            Quickshell.execDetached(["qs", "ipc", "call", "lock", "lock"]);
        } else if (id === "syncSddm") {
            Quickshell.execDetached(["qs", "ipc", "call", "lock", "syncSddm"]);
        } else if (id === "welcome") {
            popup.open = false;
            Settings.requestWelcomeOpen();
        }
    }

    PopupPanel {
        id: popup
        screen: root.barScreen
        wantsFocus: true
        keyboardFocusMode: WlrKeyboardFocus.OnDemand
        cardWidth: Math.max(Theme.popupWidth, 504)
        cardHeight: Theme.popupHeight
        onOpenChanged: {
            if (open && root.activeTab === "style") {
                root.ensureFontsLoaded();
            }
        }

        content: ColumnLayout {
            anchors.fill: parent
            spacing: Theme.popupSpacing

            // top hero header
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 38
                    Layout.preferredHeight: 38
                    radius: root.isSharp ? 0 : Math.round(height / 2)
                    color: Theme.primary_overlay

                    Text {
                        anchors.centerIn: parent
                        text: Theme.iconSettings
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeSm : Theme.fontSizeLg
                        color: Theme.primary
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: "settings"
                        font.family: Theme.fontDisplay
                        font.variableAxes: Theme.displayAxes
                        font.pixelSize: Theme.fontSizeMd
                        font.weight: Theme.fontWeightBold
                        color: Theme.textPrimary
                    }

                    Text {
                        text: root.activeTabTitle + " · " + root.activeTabSubtitle
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.weight: Theme.fontWeightRegular
                        font.pixelSize: 10
                        color: Theme.textSecondary
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                // jump straight to Bar Layout Studio
                Rectangle {
                    height: 28
                    implicitWidth: studioLinkRow.implicitWidth + 16
                    radius: root.isSharp ? 0 : Math.round(height / 2)
                    color: studioLinkMouse.containsMouse ? Theme.primary : Theme.primary_overlay
                    scale: studioLinkMouse.pressed ? 0.94 : 1.0

                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                    Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }

                    Row {
                        id: studioLinkRow
                        anchors.centerIn: parent
                        spacing: 5

                        Text {
                            visible: !Theme.isTextIconSet
                            text: Theme.iconGrid
                            font.family: Theme.fontIcon
                            font.variableAxes: Theme.iconAxes
                            font.pixelSize: Theme.fontSizeXs
                            color: studioLinkMouse.containsMouse ? Theme.on_primary : Theme.primary
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: "bar studio"
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Theme.fontWeightBold
                            color: studioLinkMouse.containsMouse ? Theme.on_primary : Theme.primary
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: studioLinkMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            popup.open = false;
                            if (Settings) Settings.showBarStudio = true;
                        }
                    }
                }

                IconButton {
                    icon: Theme.iconRefresh
                    iconSize: Theme.fontSizeSm
                    tooltip: "reload shell"
                    onClicked: {
                        popup.open = false;
                        switchProc.restartCurrent();
                    }
                }

                IconButton {
                    icon: Theme.iconClose
                    iconSize: Theme.fontSizeSm
                    tooltip: "close"
                    onClicked: popup.open = false
                }
            }

            // connected expressive tab bar (bar/widget/lock/polkit/wallpaper/launcher own their controls)
            ConnectedButtonGroup {
                fillWidth: true
                buttonHeight: 34
                accentSelected: true
                model: [
                    { value: "style",    label: "style",    icon: Theme.isTextIconSet ? "" : Theme.iconSparkles },
                    { value: "behavior", label: "behavior", icon: Theme.isTextIconSet ? "" : Theme.iconFlame },
                    { value: "security", label: "security", icon: Theme.isTextIconSet ? "" : Theme.iconLock },
                    { value: "keybinds", label: "keybinds", icon: Theme.isTextIconSet ? "" : Theme.iconKeyboard },
                    { value: "advanced", label: "system",   icon: Theme.isTextIconSet ? "" : Theme.iconSliders }
                ]
                currentValue: root.activeTab
                onSelected: (val) => root.activeTab = String(val)
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                // 1. appearance tab (presets, popups, screen frame, motion, typography, font browser)
                Flickable {
                    id: flickStyle
                    anchors.fill: parent
                    visible: root.activeTab === "style"
                    clip: true
                    contentWidth: width
                    contentHeight: styleCol.implicitHeight + 28
                    boundsBehavior: Flickable.StopAtBounds

                    WheelHandler {
                        orientation: Qt.Vertical
                        target: parent
                    }

                    ColumnLayout {
                        id: styleCol
                        width: parent.width
                        spacing: Theme.popupSpacing

                        CategoryHeader {
                            title: "full shell presets"
                            subtitle: "save and apply bar, theme, fonts, and motion snapshots"
                            icon: Theme.iconPalette
                        }

                        SettingCard {
                            PresetStrip {
                                width: parent ? parent.width : implicitWidth
                                Layout.fillWidth: true
                                title: "full shell presets"
                                placeholder: "shell preset name..."
                                saveLabel: "save shell"
                                presets: (typeof PresetService !== "undefined" ? PresetService?.shellPresets : null) ?? []
                                activeId: (typeof PresetService !== "undefined" ? PresetService?.activeShellPresetName : "custom") ?? "custom"
                                onApplyRequested: (pid) => PresetService?.applyShellPresetById(pid)
                                onSaveRequested: (name) => PresetService?.saveShellPreset(name, "")
                                onDeleteRequested: (pid) => PresetService?.deleteShellPreset(pid)
                            }
                        }

                        CategoryHeader {
                            title: "popups & surfaces"
                            subtitle: "global popup geometry, opacity, borders, and adaptive alpha"
                            icon: Theme.iconSparkles
                        }

                        SettingCard {
                            SliderRow {
                                title: "popup corner radius"
                                from: 0
                                to: 28
                                stepSize: 2
                                suffix: "px"
                                value: Settings.popupRadius
                                onMoved: (val) => Settings.popupRadius = val
                            }

                            SliderRow {
                                title: "popup background opacity"
                                from: 0.5
                                to: 1.0
                                stepSize: 0.05
                                value: Settings.popupOpacity
                                formatter: (v) => Math.round(v * 100) + "%"
                                onMoved: (val) => Settings.popupOpacity = val
                            }

                            SliderRow {
                                title: "card background opacity"
                                from: 0.35
                                to: 1.0
                                stepSize: 0.05
                                value: Settings.cardOpacity
                                formatter: (v) => Math.round(v * 100) + "%"
                                onMoved: (val) => Settings.cardOpacity = val
                            }

                            SliderRow {
                                title: "surface & widget opacity"
                                from: 0.35
                                to: 1.0
                                stepSize: 0.05
                                value: Settings.surfaceOpacity
                                formatter: (v) => Math.round(v * 100) + "%"
                                onMoved: (val) => Settings.surfaceOpacity = val
                            }

                            SliderRow {
                                title: "glass frost intensity"
                                from: 0.2
                                to: 1.0
                                stepSize: 0.05
                                value: Settings.glassmorphismLevel
                                formatter: (v) => Math.round(v * 100) + "%"
                                onMoved: (val) => Settings.glassmorphismLevel = val
                            }

                            ChoiceRow {
                                title: "popup border width"
                                model: [
                                    { label: "none", value: 0 },
                                    { label: "1px", value: 1 },
                                    { label: "2px", value: 2 },
                                    { label: "3px", value: 3 }
                                ]
                                currentValue: Settings.popupBorderWidth
                                onSelected: (val) => Settings.popupBorderWidth = val
                            }

                            RowDivider {}

                            ToggleRow {
                                icon: Theme.iconSparkles
                                title: "glass specular highlight"
                                subtitle: "render subtle top rim reflection across frosted glass popups and toasts"
                                checked: Settings.popupGlassHighlight ?? true
                                onToggled: {
                                    Settings.popupGlassHighlight = !(Settings.popupGlassHighlight ?? true);
                                    root.saveSettings();
                                }
                            }

                            ToggleRow {
                                icon: Theme.iconWallpaper
                                title: "adaptive wallpaper transparency"
                                subtitle: "boost surface alpha automatically when wallpaper vibrancy is high"
                                checked: Settings.adaptiveTransparency ?? true
                                onToggled: {
                                    Settings.adaptiveTransparency = !(Settings.adaptiveTransparency ?? true);
                                    root.saveSettings();
                                }
                            }
                        }

                        CategoryHeader {
                            title: "dedicated studios"
                            subtitle: "settings that live with the feature they control"
                            icon: Theme.iconGrid
                        }

                        SettingCard {
                            Repeater {
                                model: [
                                    { id: "barStudio", icon: Theme.iconGrid, title: "bar studio", subtitle: "bar layout, material, concave screen corners, widgets & motion lab", actionLabel: "open studio", accent: true, divider: false },
                                    { id: "wallpaperTheme", icon: Theme.iconWallpaper, title: "wallpaper & matugen theme", subtitle: "color scheme, light/dark mode, awww transitions & mpvpaper", actionLabel: "theme tab", accent: false, divider: true },
                                    { id: "launcherStudio", icon: Theme.iconSearch, title: "app launcher studio", subtitle: "grid/list layout, inline calculator, > shell commands & categories", actionLabel: "launcher", accent: false, divider: true }
                                ]

                                delegate: Column {
                                    id: dsItem
                                    required property var modelData
                                    width: parent ? parent.width : undefined
                                    spacing: 8

                                    RowDivider { visible: dsItem.modelData.divider }

                                    RowLayout {
                                        width: parent.width
                                        spacing: 10

                                        Rectangle {
                                            Layout.preferredWidth: 32
                                            Layout.preferredHeight: 32
                                            radius: root.isSharp ? 0 : Math.min(Math.round(height / 2), Theme.radiusMd)
                                            color: dsItem.modelData.accent ? Theme.primary_overlay : root.tonalCard(2)

                                            Text {
                                                anchors.centerIn: parent
                                                text: dsItem.modelData.icon
                                                font.family: Theme.fontIcon
                                                font.variableAxes: Theme.iconAxes
                                                font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
                                                color: dsItem.modelData.accent ? Theme.primary : Theme.textSecondary
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1

                                            Text {
                                                text: dsItem.modelData.title
                                                font.family: Theme.fontFamily
                                                font.variableAxes: Theme.sansAxes
                                                font.pixelSize: Theme.fontSizeSm
                                                font.weight: Theme.fontWeightDemiBold
                                                color: Theme.textPrimary
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }

                                            Text {
                                                text: dsItem.modelData.subtitle
                                                textFormat: Text.PlainText
                                                font.family: Theme.fontMono
                                                font.variableAxes: Theme.monoAxes
                                                font.pixelSize: Theme.fontSizeXs
                                                color: Theme.textSecondary
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }
                                        }

                                        Rectangle {
                                            height: 28
                                            implicitWidth: dsBtnTxt.implicitWidth + 16
                                            radius: root.isSharp ? 0 : Math.round(height / 2)
                                            color: dsMouse.containsMouse ? Theme.primary : (dsItem.modelData.accent ? Theme.primary_overlay : root.tonalCard(2))
                                            border.width: (dsMouse.containsMouse || Theme.isOutlined) ? 1 : 0
                                            border.color: dsMouse.containsMouse ? Theme.primary : Theme.widgetBorder
                                            scale: dsMouse.pressed ? 0.95 : 1.0

                                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                                            Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }

                                            Text {
                                                id: dsBtnTxt
                                                anchors.centerIn: parent
                                                text: dsItem.modelData.actionLabel
                                                font.family: Theme.fontFamily
                                                font.variableAxes: Theme.sansAxes
                                                font.pixelSize: Theme.fontSizeXs
                                                font.weight: Theme.fontWeightBold
                                                color: dsMouse.containsMouse ? Theme.on_primary : (dsItem.modelData.accent ? Theme.primary : Theme.textPrimary)
                                            }

                                            MouseArea {
                                                id: dsMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.runJumpAction(dsItem.modelData.id)
                                            }
                                        }
                                    }

                                    ConnectedButtonGroup {
                                        visible: dsItem.modelData.id === "barStudio"
                                        width: parent.width
                                        fillWidth: true
                                        buttonHeight: 28
                                        model: [
                                            { value: "layout",  label: "layout" },
                                            { value: "style",   label: "style & corners" },
                                            { value: "widgets", label: "widgets" },
                                            { value: "motion",  label: "motion lab" }
                                        ]
                                        currentValue: ""
                                        onSelected: (val) => {
                                            if (!Settings) return;
                                            popup.open = false;
                                            Settings.barStudioTab = String(val);
                                            Settings.showBarStudio = true;
                                        }
                                    }
                                }
                            }
                        }

                        CategoryHeader {
                            title: "typography & icon system"
                            subtitle: "font families, scale, weight, and icon pack"
                            icon: Theme.iconNote
                        }

                        SettingCard {
                            ChoiceGrid {
                                columns: 2
                                buttonHeight: 32
                                title: "icon pack"
                                model: [
                                    { label: "material", value: "material" },
                                    { label: "windows segoe", value: "windows" },
                                    { label: "(ﾉ◕ヮ◕)ﾉ kaomoji", value: "kaomoji" },
                                    { label: "plain text", value: "text" }
                                ]
                                currentValue: root.usingMaterialIcons ? "material" : Settings.iconSet
                                onSelected: (value) => {
                                    Settings.iconSet = value;
                                    if (value === "material" &&
                                        Settings.fontMaterial !== "Material Symbols Rounded" &&
                                        Settings.fontMaterial !== "Material Symbols Outlined" &&
                                        Settings.fontMaterial !== "Material Symbols Sharp") {
                                        Settings.fontMaterial = "Material Symbols Rounded";
                                    }
                                    Settings.vibeStyle = (value === "kaomoji" || value === "text") ? value : "icon";
                                }
                            }

                            RowDivider { visible: root.usingMaterialIcons }

                            ChoiceRow {
                                visible: root.usingMaterialIcons
                                title: "material variant"
                                model: [
                                    { label: "rounded", value: "Material Symbols Rounded" },
                                    { label: "outlined", value: "Material Symbols Outlined" },
                                    { label: "sharp", value: "Material Symbols Sharp" }
                                ]
                                currentValue: Settings.fontMaterial || "Material Symbols Rounded"
                                onSelected: (value) => {
                                    Settings.iconSet = "material";
                                    Settings.fontMaterial = value;
                                }
                            }

                            ToggleRow {
                                visible: root.usingMaterialIcons
                                icon: Theme.iconPalette
                                title: "solid material fill"
                                subtitle: "fill material symbols solid so sharp and rounded shapes pop"
                                checked: Settings.materialFilled
                                onToggled: {
                                    Settings.materialFilled = !Settings.materialFilled;
                                    root.saveSettings();
                                }
                            }

                            RowDivider {}

                            SliderRow {
                                title: "interface font scaling"
                                from: 0.8
                                to: 1.4
                                stepSize: 0.05
                                value: Settings.fontScale
                                formatter: (v) => Math.round(v * 100) + "%"
                                onMoved: (val) => Settings.fontScale = val
                            }

                            RowDivider {}

                            RowLayout {
                                width: parent.width
                                spacing: 6

                                Text {
                                    text: "variable font axes"
                                    font.family: Theme.fontFamily
                                    font.variableAxes: Theme.sansAxes
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Theme.fontWeightDemiBold
                                    color: Theme.textSecondary
                                    Layout.fillWidth: true
                                }

                                Rectangle {
                                    height: 22
                                    implicitWidth: resetAxesTxt.implicitWidth + 14
                                    radius: root.isSharp ? 0 : Math.round(height / 2)
                                    color: resetAxesMouse.containsMouse ? Theme.primary_overlay : root.tonalCard(2)
                                    border.width: (resetAxesMouse.containsMouse || Theme.isOutlined) ? 1 : 0
                                    border.color: resetAxesMouse.containsMouse ? Theme.primary : Theme.widgetBorder

                                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                    Text {
                                        id: resetAxesTxt
                                        anchors.centerIn: parent
                                        text: "reset axes"
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightMedium
                                        color: resetAxesMouse.containsMouse ? Theme.primary : Theme.textSecondary
                                    }

                                    MouseArea {
                                        id: resetAxesMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Settings.resetFontAxes()
                                    }
                                }
                            }

                            // live specimen card showing sans, display, and mono variable rendering
                            Rectangle {
                                width: parent.width
                                implicitHeight: specimenCol.implicitHeight + 16
                                radius: root.isSharp ? 0 : Theme.radiusMd
                                color: root.tonalCard(0)
                                border.width: Theme.isOutlined ? 1 : 0
                                border.color: Theme.widgetBorder

                                ColumnLayout {
                                    id: specimenCol
                                    anchors.fill: parent
                                    anchors.margins: 7
                                    spacing: 3

                                    Text {
                                        Layout.fillWidth: true
                                        text: Settings.fontFamily + (Settings.fontDisplay !== "" ? (" + " + Settings.fontDisplay) : "") + "  [" + root.axisLabelSummary(root._mergedSansSpec) + "]"
                                        font.family: Theme.fontMono
                                        font.variableAxes: Theme.monoAxes
                                        font.weight: Theme.monoWeightRegular
                                        font.pixelSize: Theme.fontSizeXs
                                        color: Theme.primary
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: "display heading · " + Theme.fontDisplay.toLowerCase()
                                        font.family: Theme.fontDisplay
                                        font.variableAxes: Theme.displayAxes
                                        font.pixelSize: Theme.fontSizeLg
                                        font.weight: Theme.fontWeightBold
                                        color: Theme.textPrimary
                                        elide: Text.ElideRight
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        Text {
                                            Layout.fillWidth: true
                                            text: "body text · wght " + Settings.fontWeightValue
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.pixelSize: Theme.fontSizeSm
                                            font.weight: Theme.fontWeightRegular
                                            color: Theme.textSecondary
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            text: "01:23 mono " + Settings.fontMonoWeight
                                            font.family: Theme.fontMono
                                            font.variableAxes: Theme.monoAxes
                                            font.pixelSize: Theme.fontSizeXs
                                            font.weight: Theme.monoWeightMedium
                                            color: Theme.textSecondary
                                        }
                                    }
                                }
                            }

                            ChoiceRow {
                                title: "weight preset"
                                model: [
                                    { label: "light", value: "light" },
                                    { label: "regular", value: "regular" },
                                    { label: "medium", value: "medium" },
                                    { label: "demibold", value: "demibold" },
                                    { label: "bold", value: "bold" }
                                ]
                                currentValue: Settings.fontWeight
                                onSelected: (val) => Settings.fontWeight = val
                            }

                            SliderRow {
                                title: "base weight (wght)"
                                from: Theme._sansWghtMin
                                to: Theme._sansWghtMax
                                stepSize: 10
                                value: Settings.fontWeightValue
                                formatter: (v) => Math.round(v) + ""
                                onMoved: (val) => Settings.fontWeightValue = Math.round(val)
                            }

                            SliderRow {
                                visible: root.hasWdthAxis
                                title: "width stretch (wdth)"
                                from: root._mergedSansSpec.wdth ? root._mergedSansSpec.wdth.min : 75
                                to: root._mergedSansSpec.wdth ? root._mergedSansSpec.wdth.max : 150
                                stepSize: 2.5
                                value: Settings.fontWidth
                                formatter: (v) => Math.round(v) + "%"
                                onMoved: (val) => Settings.fontWidth = val
                            }

                            SliderRow {
                                visible: root.hasRondAxis
                                title: "corner roundness (ROND)"
                                from: root._mergedSansSpec.ROND ? root._mergedSansSpec.ROND.min : 0
                                to: root._mergedSansSpec.ROND ? root._mergedSansSpec.ROND.max : 100
                                stepSize: 5
                                value: Settings.fontRoundness
                                formatter: (v) => Math.round(v) + "%"
                                onMoved: (val) => Settings.fontRoundness = val
                            }

                            SliderRow {
                                visible: root.hasSlantAxis
                                title: "slant angle (slnt)"
                                from: root._mergedSansSpec.slnt ? root._mergedSansSpec.slnt.min : -10
                                to: root._mergedSansSpec.slnt ? root._mergedSansSpec.slnt.max : 0
                                stepSize: 0.5
                                value: Settings.fontSlant
                                formatter: (v) => (Math.round(v * 10) / 10) + "°"
                                onMoved: (val) => Settings.fontSlant = val
                            }

                            ToggleRow {
                                visible: root.hasOpszAxis
                                icon: Theme.iconEye
                                title: "auto optical size (opsz)"
                                subtitle: "adjust optical contrast automatically for small ui vs headings"
                                checked: Settings.fontOpticalAuto
                                onToggled: {
                                    Settings.fontOpticalAuto = !Settings.fontOpticalAuto;
                                    root.saveSettings();
                                }
                            }

                            SliderRow {
                                visible: root.hasOpszAxis && !Settings.fontOpticalAuto
                                title: "manual optical size (opsz)"
                                from: root._mergedSansSpec.opsz ? root._mergedSansSpec.opsz.min : 5
                                to: root._mergedSansSpec.opsz ? Math.min(72, root._mergedSansSpec.opsz.max) : 36
                                stepSize: 0.5
                                value: Settings.fontOpticalSize
                                formatter: (v) => (Math.round(v * 10) / 10) + "pt"
                                onMoved: (val) => Settings.fontOpticalSize = val
                            }

                            RowDivider { visible: root.hasMonoWghtAxis || root.hasMonoWdthAxis }

                            SliderRow {
                                visible: root.hasMonoWghtAxis
                                title: "mono weight (wght)"
                                from: Theme._monoWghtMin
                                to: Theme._monoWghtMax
                                stepSize: 25
                                value: Settings.fontMonoWeight
                                formatter: (v) => Math.round(v) + ""
                                onMoved: (val) => Settings.fontMonoWeight = Math.round(val)
                            }

                            SliderRow {
                                visible: root.hasMonoWdthAxis
                                title: "mono width (wdth)"
                                from: (Theme.monoVarAxes && Theme.monoVarAxes.wdth) ? Theme.monoVarAxes.wdth.min : 62.5
                                to: (Theme.monoVarAxes && Theme.monoVarAxes.wdth) ? Theme.monoVarAxes.wdth.max : 100
                                stepSize: 2.5
                                value: Settings.fontMonoWidth
                                formatter: (v) => Math.round(v) + "%"
                                onMoved: (val) => Settings.fontMonoWidth = val
                            }
                        }

                        CollapsibleSection {
                            Layout.fillWidth: true
                            title: "system font browser"
                            subtitle: "swap interface, display, or monospace families"
                            icon: Theme.iconSearch
                            badge: root.fontTarget === "sans" ? Settings.fontFamily : (root.fontTarget === "display" ? (Settings.fontDisplay || "same as sans") : Settings.fontMono)

                            ConnectedButtonGroup {
                                width: parent.width
                                fillWidth: true
                                buttonHeight: 32
                                accentSelected: true
                                model: [
                                    { label: "sans: " + Settings.fontFamily, value: "sans" },
                                    { label: "display: " + (Settings.fontDisplay || "auto"), value: "display" },
                                    { label: "mono: " + Settings.fontMono, value: "mono" }
                                ]
                                currentValue: root.fontTarget
                                onSelected: (val) => root.fontTarget = String(val)
                            }

                            RowLayout {
                                width: parent.width
                                spacing: 6

                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 34
                                    color: root.tonalCard(0)
                                    radius: root.isSharp ? 0 : Math.round(height / 2)
                                    border.width: (fontSearchInput.activeFocus || Theme.isOutlined) ? 1 : 0
                                    border.color: fontSearchInput.activeFocus ? Theme.primary : Theme.widgetBorder

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 8
                                        spacing: 8

                                        Text {
                                            visible: !Theme.isTextIconSet
                                            text: Theme.iconSearch
                                            font.family: Theme.fontIcon
                                            font.variableAxes: Theme.iconAxes
                                            font.pixelSize: Theme.fontSizeSm
                                            color: fontSearchInput.activeFocus ? Theme.primary : Theme.textSecondary
                                        }

                                        Item {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true

                                            Text {
                                                anchors.fill: parent
                                                verticalAlignment: Text.AlignVCenter
                                                visible: fontSearchInput.text === "" && !fontSearchInput.activeFocus
                                                text: "filter " + root.allFonts.length + " installed fonts..."
                                                font.family: Theme.fontFamily
                                                font.variableAxes: Theme.sansAxes
                                                font.weight: Theme.fontWeightRegular
                                                font.pixelSize: Theme.fontSizeXs
                                                color: Theme.textSecondary
                                            }

                                            TextInput {
                                                id: fontSearchInput
                                                anchors.fill: parent
                                                verticalAlignment: TextInput.AlignVCenter
                                                font.family: Theme.fontFamily
                                                font.variableAxes: Theme.sansAxes
                                                font.weight: Theme.fontWeightRegular
                                                font.pixelSize: Theme.fontSizeXs
                                                color: Theme.textPrimary
                                                onTextChanged: root.fontSearchQuery = text
                                            }
                                        }

                                        IconButton {
                                            visible: fontSearchInput.text !== ""
                                            icon: Theme.iconClose
                                            iconSize: Theme.fontSizeXs
                                            tooltip: "clear search"
                                            onClicked: {
                                                fontSearchInput.text = "";
                                                root.fontSearchQuery = "";
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    height: 34
                                    implicitWidth: vfFilterTxt.implicitWidth + 16
                                    radius: root.isSharp ? 0 : (root.variableFontsOnly ? Math.min(Math.round(height / 2), 9) : Math.round(height / 2))
                                    color: root.variableFontsOnly ? Theme.primary_overlay : root.tonalCard(2)
                                    border.width: (root.variableFontsOnly || Theme.isOutlined) ? 1 : 0
                                    border.color: root.variableFontsOnly ? Theme.alpha(Theme.primary, 0.7) : Theme.widgetBorder

                                    Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                    Text {
                                        id: vfFilterTxt
                                        anchors.centerIn: parent
                                        text: "variable only"
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: root.variableFontsOnly ? Theme.fontWeightBold : Theme.fontWeightMedium
                                        color: root.variableFontsOnly ? Theme.primary : Theme.textSecondary
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.variableFontsOnly = !root.variableFontsOnly
                                    }
                                }

                                Rectangle {
                                    visible: root.fontTarget === "display" && Settings.fontDisplay !== ""
                                    height: 34
                                    implicitWidth: clrDispTxt.implicitWidth + 16
                                    radius: root.isSharp ? 0 : Math.round(height / 2)
                                    color: clrDispMouse.containsMouse ? Theme.error_overlay : root.tonalCard(2)

                                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                    Text {
                                        id: clrDispTxt
                                        anchors.centerIn: parent
                                        text: "auto"
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightBold
                                        color: clrDispMouse.containsMouse ? Theme.error : Theme.textSecondary
                                    }

                                    MouseArea {
                                        id: clrDispMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            Settings.fontDisplay = "";
                                            root.saveSettings();
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                id: fontListBox
                                width: parent.width
                                height: 184
                                readonly property real outerR: root.isSharp ? 0 : Theme.radiusMd
                                color: root.tonalCard(0)
                                radius: outerR
                                border.width: Theme.isOutlined ? 1 : 0
                                border.color: Theme.widgetBorder
                                clip: true

                                WheelHandler {
                                    target: fontListView
                                    onWheel: (event) => {
                                        fontListView.flick(0, event.angleDelta.y * 6);
                                        event.accepted = true;
                                    }
                                }

                                ListView {
                                    id: fontListView
                                    anchors.fill: parent
                                    anchors.margins: 4
                                    model: root.filteredFonts
                                    boundsBehavior: Flickable.StopAtBounds

                                    delegate: Rectangle {
                                        required property string modelData
                                        width: fontListView.width
                                        height: 32
                                        radius: root.isSharp ? 0 : Theme.innerRadius(fontListBox.outerR, 4)
                                        readonly property var fMeta: root.fontMetaMap[modelData.toLowerCase()] ?? null
                                        readonly property bool isVarFont: Boolean(fMeta && fMeta.isVar)
                                        readonly property bool isCurrent: (root.fontTarget === "sans" && Settings.fontFamily === modelData)
                                            || (root.fontTarget === "display" && Settings.fontDisplay === modelData)
                                            || (root.fontTarget === "mono" && Settings.fontMono === modelData)
                                        color: isCurrent ? Theme.primary_overlay : (fItemMouse.containsMouse ? root.tonalCard(2) : "transparent")

                                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.margins: 8
                                            spacing: 6

                                            Text {
                                                text: modelData.toLowerCase()
                                                font.family: modelData
                                                font.pixelSize: Theme.fontSizeSm
                                                font.weight: isCurrent ? Theme.fontWeightBold : Theme.fontWeightRegular
                                                color: isCurrent ? Theme.primary : Theme.textPrimary
                                                Layout.fillWidth: true
                                                elide: Text.ElideRight
                                            }

                                            Rectangle {
                                                visible: isVarFont
                                                height: 16
                                                implicitWidth: vfBadgeTxt.implicitWidth + 10
                                                radius: root.isSharp ? 0 : Math.round(height / 2)
                                                color: Theme.alpha(Theme.primary, 0.16)

                                                Text {
                                                    id: vfBadgeTxt
                                                    anchors.centerIn: parent
                                                    text: "vf · " + (fMeta?.tags ?? "")
                                                    font.family: Theme.fontMono
                                                    font.pixelSize: Theme.fontSizeXs
                                                    font.weight: Theme.monoWeightBold
                                                    color: Theme.primary
                                                }
                                            }

                                            Text {
                                                visible: isCurrent && !Theme.isTextIconSet
                                                text: Theme.iconCheck
                                                font.family: Theme.fontIcon
                                                font.variableAxes: Theme.iconAxes
                                                font.pixelSize: Theme.fontSizeXs
                                                color: Theme.primary
                                            }

                                            Text {
                                                text: isCurrent ? "active" : "123"
                                                font.family: modelData
                                                font.pixelSize: Theme.fontSizeXs
                                                color: isCurrent ? Theme.primary : Theme.textSecondary
                                            }
                                        }

                                        MouseArea {
                                            id: fItemMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (root.fontTarget === "sans") Settings.fontFamily = modelData;
                                                else if (root.fontTarget === "display") Settings.fontDisplay = modelData;
                                                else Settings.fontMono = modelData;
                                                root.saveSettings();
                                            }
                                        }
                                    }
                                }

                                TabScrollTrack { target: fontListView }
                            }
                        }
                    }
                }
                TabScrollTrack { target: flickStyle }

                // 2. behavior tab (global flyouts, flavor, and jump links to owning widgets)
                Flickable {
                    id: flickBehavior
                    anchors.fill: parent
                    visible: root.activeTab === "behavior"
                    clip: true
                    contentWidth: width
                    contentHeight: behaviorCol.implicitHeight + 28
                    boundsBehavior: Flickable.StopAtBounds

                    WheelHandler {
                        orientation: Qt.Vertical
                        target: parent
                    }

                    ColumnLayout {
                        id: behaviorCol
                        width: parent.width
                        spacing: Theme.popupSpacing

                        CategoryHeader {
                            title: "flyout hover"
                            subtitle: "hover behavior for bar pill popups"
                            icon: Theme.iconEye
                        }

                        SettingCard {
                            ToggleRow {
                                icon: Theme.iconEye
                                title: "hover to open flyouts"
                                subtitle: "hover over bar pills to preview popups automatically"
                                checked: Settings.hoverToOpen
                                onToggled: {
                                    Settings.hoverToOpen = !Settings.hoverToOpen;
                                    root.saveSettings();
                                }
                            }

                            ToggleRow {
                                icon: Theme.iconEyeOff
                                title: "hover auto-close"
                                subtitle: "dismiss unpinned flyouts when cursor leaves"
                                checked: Settings.hoverAutoClose
                                onToggled: {
                                    Settings.hoverAutoClose = !Settings.hoverAutoClose;
                                    root.saveSettings();
                                }
                            }

                            SliderRow {
                                visible: Settings.hoverToOpen
                                title: "hover activation delay"
                                from: 80
                                to: 600
                                stepSize: 10
                                suffix: "ms"
                                value: Settings.hoverDelay
                                onMoved: (val) => Settings.hoverDelay = val
                            }
                        }

                        CategoryHeader {
                            title: "shell flavor"
                            subtitle: "global status lines and prompt personality"
                            icon: Theme.iconSparkles
                        }

                        SettingCard {
                            ChoiceRow {
                                title: "shell flavor text"
                                model: [
                                    { label: "actions", value: "actions" },
                                    { label: "quotes", value: "quotes" },
                                    { label: "hyprland", value: "hyprland" },
                                    { label: "delirium", value: "delirium" },
                                    { label: "off", value: "off" }
                                ]
                                currentValue: Settings.flavorMode ?? "actions"
                                onSelected: (value) => {
                                    Settings.flavorMode = value;
                                    root.saveSettings();
                                }
                            }
                        }

                        CategoryHeader {
                            title: "widget preferences"
                            subtitle: "jump directly to the popup that owns each setting"
                            icon: Theme.iconSliders
                        }

                        SettingCard {
                            ToggleRow {
                                icon: Theme.iconBellOff
                                title: "do not disturb"
                                subtitle: "suppress on-screen notification popups"
                                checked: Settings.dnd
                                onToggled: {
                                    Settings.dnd = !Settings.dnd;
                                    root.saveSettings();
                                }
                            }

                            Repeater {
                                model: [
                                    {
                                        id: "launcherStudio",
                                        icon: Theme.iconSearch,
                                        title: "app launcher utilities",
                                        subtitle: "calc: " + (Settings.launcherCalcEnabled ? "on" : "off") + " · > cmd: " + (Settings.launcherCommandEnabled ? "on" : "off"),
                                        actionLabel: "launcher"
                                    },
                                    {
                                        id: "audio",
                                        icon: Theme.iconVolHigh,
                                        title: "audio limits & scroll step",
                                        subtitle: "step " + Math.round(Settings.volumeStep) + "% · max " + Math.round(Settings.volumeMax) + "%",
                                        actionLabel: "audio"
                                    },
                                    {
                                        id: "toasts",
                                        icon: Theme.iconBell,
                                        title: "notification toasts",
                                        subtitle: (Settings.notificationTimeout === 0 ? "sticky" : Math.round(Settings.notificationTimeout / 1000) + "s") + " · " + (Settings.notificationEdge || "right") + " · " + (Settings.notificationCornerStyle || "concave"),
                                        actionLabel: "toasts"
                                    },
                                    {
                                        id: "idle",
                                        icon: Theme.iconCoffee,
                                        title: "idle & power schedule",
                                        subtitle: "dim " + (Settings.idleDimEnabled ? root.fmtIdleSecs(Settings.idleDimSeconds) : "off") + " · lock " + (Settings.idleLockEnabled ? root.fmtIdleSecs(Settings.idleLockSeconds) : "off") + " · sleep " + (Settings.idleSuspendEnabled ? root.fmtIdleSecs(Settings.idleSuspendSeconds) : "off"),
                                        actionLabel: "idle"
                                    },
                                    {
                                        id: "clipboard",
                                        icon: Theme.iconClipboard,
                                        title: "clipboard retention",
                                        subtitle: Settings.clipAutoExpireSeconds === 0 ? "ttl: keep forever" : ("ttl: expire after " + root.fmtIdleSecs(Settings.clipAutoExpireSeconds)),
                                        actionLabel: "clipboard"
                                    },
                                    {
                                        id: "network",
                                        icon: Theme.iconWifi,
                                        title: "saved networks & aliases",
                                        subtitle: Object.keys(Settings.networkAliases || {}).length + " custom alias(es)",
                                        actionLabel: "network"
                                    }
                                ]

                                delegate: Column {
                                    id: wpItem
                                    required property var modelData
                                    width: parent ? parent.width : undefined
                                    spacing: 8

                                    RowDivider {}

                                    RowLayout {
                                        width: parent.width
                                        spacing: 10

                                        Rectangle {
                                            Layout.preferredWidth: 32
                                            Layout.preferredHeight: 32
                                            radius: root.isSharp ? 0 : Math.min(Math.round(height / 2), Theme.radiusMd)
                                            color: root.tonalCard(2)

                                            Text {
                                                anchors.centerIn: parent
                                                text: wpItem.modelData.icon
                                                font.family: Theme.fontIcon
                                                font.variableAxes: Theme.iconAxes
                                                font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
                                                color: Theme.textSecondary
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1

                                            Text {
                                                text: wpItem.modelData.title
                                                font.family: Theme.fontFamily
                                                font.variableAxes: Theme.sansAxes
                                                font.pixelSize: Theme.fontSizeSm
                                                font.weight: Theme.fontWeightDemiBold
                                                color: Theme.textPrimary
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }

                                            Text {
                                                text: wpItem.modelData.subtitle
                                                textFormat: Text.PlainText
                                                font.family: Theme.fontMono
                                                font.variableAxes: Theme.monoAxes
                                                font.pixelSize: Theme.fontSizeXs
                                                color: Theme.textSecondary
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }
                                        }

                                        Rectangle {
                                            height: 28
                                            implicitWidth: wpBtnTxt.implicitWidth + 16
                                            radius: root.isSharp ? 0 : Math.round(height / 2)
                                            color: wpMouse.containsMouse ? Theme.primary : root.tonalCard(2)
                                            border.width: (wpMouse.containsMouse || Theme.isOutlined) ? 1 : 0
                                            border.color: wpMouse.containsMouse ? Theme.primary : Theme.widgetBorder
                                            scale: wpMouse.pressed ? 0.95 : 1.0

                                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                                            Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }

                                            Text {
                                                id: wpBtnTxt
                                                anchors.centerIn: parent
                                                text: wpItem.modelData.actionLabel
                                                font.family: Theme.fontFamily
                                                font.variableAxes: Theme.sansAxes
                                                font.pixelSize: Theme.fontSizeXs
                                                font.weight: Theme.fontWeightBold
                                                color: wpMouse.containsMouse ? Theme.on_primary : Theme.textPrimary
                                            }

                                            MouseArea {
                                                id: wpMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.runJumpAction(wpItem.modelData.id)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                TabScrollTrack { target: flickBehavior }

                // 3. security & auth tab (lockscreen presets, PAM/lock behavior, SDDM greeter, embedded PolkitStudioPanel)
                Flickable {
                    id: flickSecurity
                    anchors.fill: parent
                    visible: root.activeTab === "security"
                    clip: true
                    contentWidth: width
                    contentHeight: securityCol.implicitHeight + 28
                    boundsBehavior: Flickable.StopAtBounds

                    WheelHandler {
                        orientation: Qt.Vertical
                        target: parent
                    }

                    ColumnLayout {
                        id: securityCol
                        width: parent.width
                        spacing: Theme.popupSpacing

                        CategoryHeader {
                            title: "lockscreen presets"
                            subtitle: "saved lockscreen visual snapshots"
                            icon: Theme.iconPalette
                        }

                        SettingCard {
                            PresetStrip {
                                width: parent ? parent.width : implicitWidth
                                Layout.fillWidth: true
                                title: "lockscreen presets"
                                placeholder: "lock preset name..."
                                saveLabel: "save lock"
                                presets: (typeof PresetService !== "undefined" ? PresetService?.lockPresets : null) ?? []
                                activeId: (typeof PresetService !== "undefined" ? PresetService?.activeLockPresetName : "custom") ?? "custom"
                                onApplyRequested: (pid) => PresetService?.applyLockPresetById(pid)
                                onSaveRequested: (name) => PresetService?.saveLockPreset(name, "")
                                onDeleteRequested: (pid) => PresetService?.deleteLockPreset(pid)
                            }
                        }

                        CategoryHeader {
                            title: "lockscreen & pam"
                            subtitle: "session authentication rules and power dock controls"
                            icon: Theme.iconLock
                        }

                        SettingCard {
                            ChoiceRow {
                                title: "pam auth service"
                                model: [
                                    { label: "swaylock", value: "swaylock" },
                                    { label: "login", value: "login" }
                                ]
                                currentValue: (Settings.lockPamService === "login") ? "login" : "swaylock"
                                onSelected: (val) => {
                                    Settings.lockPamService = String(val) === "login" ? "login" : "swaylock";
                                    root.saveSettings();
                                }
                            }

                            RowDivider {}

                            ToggleRow {
                                icon: Theme.iconKeyboard
                                title: "auto-submit at target length"
                                subtitle: "submit password automatically once target character count is reached"
                                checked: Settings.lockAutoSubmitLength
                                onToggled: {
                                    Settings.lockAutoSubmitLength = !Settings.lockAutoSubmitLength;
                                    root.saveSettings();
                                }
                            }

                            SliderRow {
                                visible: Settings.lockAutoSubmitLength
                                title: "auto-submit password length"
                                from: 4
                                to: 32
                                stepSize: 1
                                value: Settings.lockAutoSubmitTargetLen
                                formatter: (v) => Math.round(v) + " chars"
                                onMoved: (val) => Settings.lockAutoSubmitTargetLen = Math.round(val)
                            }

                            RowDivider {}

                            ToggleRow {
                                icon: Theme.iconPower
                                title: "show bottom power dock"
                                subtitle: "display lockscreen session and power action buttons"
                                checked: Settings.lockShowPowerDock
                                onToggled: {
                                    Settings.lockShowPowerDock = !Settings.lockShowPowerDock;
                                    root.saveSettings();
                                }
                            }

                            ToggleRow {
                                icon: Theme.iconShield
                                title: "2-step confirm on power actions"
                                subtitle: "require a second click before suspend, reboot, or shutdown"
                                checked: Settings.lockConfirmPowerActions
                                onToggled: {
                                    Settings.lockConfirmPowerActions = !Settings.lockConfirmPowerActions;
                                    root.saveSettings();
                                }
                            }

                            ToggleRow {
                                icon: Theme.iconLogout
                                title: "include logout on lockscreen"
                                subtitle: "show logout action inside the lockscreen power dock"
                                checked: Settings.lockAllowLogoutOnLock
                                onToggled: {
                                    Settings.lockAllowLogoutOnLock = !Settings.lockAllowLogoutOnLock;
                                    root.saveSettings();
                                }
                            }

                            RowDivider {}

                            ToggleRow {
                                icon: Theme.iconWallpaper
                                title: "sync lock wallpaper with desktop"
                                subtitle: "mirror current desktop wallpaper onto the lockscreen"
                                checked: Settings.lockWallpaperSync
                                onToggled: {
                                    Settings.lockWallpaperSync = !Settings.lockWallpaperSync;
                                    root.saveSettings();
                                }
                            }

                            ColumnLayout {
                                visible: !Settings.lockWallpaperSync
                                width: parent ? parent.width : undefined
                                Layout.fillWidth: true
                                spacing: 4

                                Text {
                                    text: "custom lock wallpaper path"
                                    font.family: Theme.fontFamily
                                    font.variableAxes: Theme.sansAxes
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Theme.fontWeightMedium
                                    color: Theme.textSecondary
                                    Layout.fillWidth: true
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 34
                                    radius: root.isSharp ? 0 : Theme.radiusSm
                                    color: root.tonalCard(0)
                                    border.width: (lockWpInput.activeFocus || Theme.isOutlined) ? 1 : 0
                                    border.color: lockWpInput.activeFocus ? Theme.primary : Theme.widgetBorder

                                    Text {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        verticalAlignment: Text.AlignVCenter
                                        text: "/path/to/wallpaper.png"
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        color: Theme.textSecondary
                                        opacity: 0.55
                                        visible: lockWpInput.text.length === 0
                                        elide: Text.ElideRight
                                    }

                                    TextInput {
                                        id: lockWpInput
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        verticalAlignment: TextInput.AlignVCenter
                                        font.family: Theme.fontMono
                                        font.variableAxes: Theme.monoAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        color: Theme.textPrimary
                                        selectByMouse: true
                                        clip: true
                                        Component.onCompleted: text = Settings.lockCustomWallpaper || ""
                                        onTextEdited: {
                                            Settings.lockCustomWallpaper = text;
                                            root.saveSettings();
                                        }
                                        Connections {
                                            target: Settings
                                            function onLockCustomWallpaperChanged() {
                                                if (!lockWpInput.activeFocus && lockWpInput.text !== (Settings.lockCustomWallpaper || "")) {
                                                    lockWpInput.text = Settings.lockCustomWallpaper || "";
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            RowDivider {}

                            RowLayout {
                                width: parent ? parent.width : undefined
                                Layout.fillWidth: true
                                spacing: 10

                                Rectangle {
                                    Layout.preferredWidth: 32
                                    Layout.preferredHeight: 32
                                    radius: root.isSharp ? 0 : Math.min(Math.round(height / 2), Theme.radiusMd)
                                    color: Theme.primary_overlay

                                    Text {
                                        anchors.centerIn: parent
                                        text: Theme.iconLock
                                        font.family: Theme.fontIcon
                                        font.variableAxes: Theme.iconAxes
                                        font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
                                        color: Theme.primary
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Text {
                                        text: "test lockscreen"
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeSm
                                        font.weight: Theme.fontWeightDemiBold
                                        color: Theme.textPrimary
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    Text {
                                        text: "lock the current session right now"
                                        font.family: Theme.fontMono
                                        font.variableAxes: Theme.monoAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        color: Theme.textSecondary
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }

                                Rectangle {
                                    height: 28
                                    implicitWidth: lockNowTxt.implicitWidth + 16
                                    radius: root.isSharp ? 0 : Math.round(height / 2)
                                    color: lockNowMouse.containsMouse ? Theme.primary : Theme.primary_overlay
                                    border.width: (lockNowMouse.containsMouse || Theme.isOutlined) ? 1 : 0
                                    border.color: lockNowMouse.containsMouse ? Theme.primary : Theme.widgetBorder

                                    Text {
                                        id: lockNowTxt
                                        anchors.centerIn: parent
                                        text: "lock now"
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightBold
                                        color: lockNowMouse.containsMouse ? Theme.on_primary : Theme.primary
                                    }

                                    MouseArea {
                                        id: lockNowMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.runJumpAction("lockNow")
                                    }
                                }
                            }
                        }

                        CategoryHeader {
                            title: "sddm login greeter"
                            subtitle: "sync greeter labels and date badge to delirium-sddm"
                            icon: Theme.iconSparkles
                        }

                        SettingCard {
                            Repeater {
                                model: [
                                    { key: "sddmIdentityLabel", label: "greeter user pill label", placeholder: "leave blank to use username" },
                                    { key: "sddmGreetingOverride", label: "greeter greeting / subtitle override", placeholder: "leave blank for default greeting" }
                                ]

                                delegate: ColumnLayout {
                                    id: sddmField
                                    required property var modelData
                                    width: parent ? parent.width : undefined
                                    Layout.fillWidth: true
                                    spacing: 4

                                    Text {
                                        text: sddmField.modelData.label
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightMedium
                                        color: Theme.textSecondary
                                        Layout.fillWidth: true
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 34
                                        radius: root.isSharp ? 0 : Theme.radiusSm
                                        color: root.tonalCard(0)
                                        border.width: (sddmInput.activeFocus || Theme.isOutlined) ? 1 : 0
                                        border.color: sddmInput.activeFocus ? Theme.primary : Theme.widgetBorder

                                        Text {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            verticalAlignment: Text.AlignVCenter
                                            text: sddmField.modelData.placeholder
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.pixelSize: Theme.fontSizeXs
                                            color: Theme.textSecondary
                                            opacity: 0.55
                                            visible: sddmInput.text.length === 0
                                            elide: Text.ElideRight
                                        }

                                        TextInput {
                                            id: sddmInput
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            verticalAlignment: TextInput.AlignVCenter
                                            font.family: Theme.fontMono
                                            font.variableAxes: Theme.monoAxes
                                            font.pixelSize: Theme.fontSizeXs
                                            color: Theme.textPrimary
                                            selectByMouse: true
                                            clip: true
                                            Component.onCompleted: text = Settings[sddmField.modelData.key] || ""
                                            onTextEdited: {
                                                Settings[sddmField.modelData.key] = text;
                                                root.saveSettings();
                                            }
                                            Connections {
                                                target: Settings
                                                function onSddmIdentityLabelChanged() {
                                                    if (sddmField.modelData.key === "sddmIdentityLabel" && !sddmInput.activeFocus && sddmInput.text !== (Settings.sddmIdentityLabel || "")) {
                                                        sddmInput.text = Settings.sddmIdentityLabel || "";
                                                    }
                                                }
                                                function onSddmGreetingOverrideChanged() {
                                                    if (sddmField.modelData.key === "sddmGreetingOverride" && !sddmInput.activeFocus && sddmInput.text !== (Settings.sddmGreetingOverride || "")) {
                                                        sddmInput.text = Settings.sddmGreetingOverride || "";
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            ToggleRow {
                                icon: Theme.iconCalendar
                                title: "show corner date badge"
                                subtitle: "show corner date when clock date is hidden"
                                checked: Settings.sddmShowDateBadge
                                onToggled: {
                                    Settings.sddmShowDateBadge = !Settings.sddmShowDateBadge;
                                    root.saveSettings();
                                }
                            }

                            RowDivider {}

                            RowLayout {
                                width: parent ? parent.width : undefined
                                Layout.fillWidth: true
                                spacing: 10

                                Rectangle {
                                    Layout.preferredWidth: 32
                                    Layout.preferredHeight: 32
                                    radius: root.isSharp ? 0 : Math.min(Math.round(height / 2), Theme.radiusMd)
                                    color: Theme.primary_overlay

                                    Text {
                                        anchors.centerIn: parent
                                        text: Theme.iconRefresh
                                        font.family: Theme.fontIcon
                                        font.variableAxes: Theme.iconAxes
                                        font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
                                        color: Theme.primary
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Text {
                                        text: "sync sddm theme now"
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeSm
                                        font.weight: Theme.fontWeightDemiBold
                                        color: Theme.textPrimary
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    Text {
                                        text: "flush lockscreen state and regenerate greeter theme.json"
                                        font.family: Theme.fontMono
                                        font.variableAxes: Theme.monoAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        color: Theme.textSecondary
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }

                                Rectangle {
                                    height: 28
                                    implicitWidth: syncSddmTxt.implicitWidth + 16
                                    radius: root.isSharp ? 0 : Math.round(height / 2)
                                    color: syncSddmMouse.containsMouse ? Theme.primary : Theme.primary_overlay
                                    border.width: (syncSddmMouse.containsMouse || Theme.isOutlined) ? 1 : 0
                                    border.color: syncSddmMouse.containsMouse ? Theme.primary : Theme.widgetBorder

                                    Text {
                                        id: syncSddmTxt
                                        anchors.centerIn: parent
                                        text: "sync sddm"
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightBold
                                        color: syncSddmMouse.containsMouse ? Theme.on_primary : Theme.primary
                                    }

                                    MouseArea {
                                        id: syncSddmMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.runJumpAction("syncSddm")
                                    }
                                }
                            }
                        }

                        CategoryHeader {
                            title: "polkit authentication"
                            subtitle: "live studio panel shared with the native polkit dialog"
                            icon: Theme.iconShield
                        }

                        PolkitStudioPanel {
                            Layout.fillWidth: true
                            open: true
                            embedded: true
                        }
                    }
                }
                TabScrollTrack { target: flickSecurity }

                // 3. keybinds tab (lazy-loaded when keybinds tab is active)
                Item {
                    id: tabKeybinds
                    anchors.fill: parent
                    visible: root.activeTab === "keybinds"

                    Loader {
                        anchors.fill: parent
                        anchors.margins: 4
                        active: popup.open && root.activeTab === "keybinds"
                        asynchronous: false
                        source: "KeybindsPreview.qml"
                    }
                }

                // 4. system & recovery tab
                Flickable {
                    id: flickAdvanced
                    anchors.fill: parent
                    visible: root.activeTab === "advanced"
                    clip: true
                    contentWidth: width
                    contentHeight: advancedCol.implicitHeight + 28
                    boundsBehavior: Flickable.StopAtBounds

                    WheelHandler {
                        orientation: Qt.Vertical
                        target: parent
                    }

                    ColumnLayout {
                        id: advancedCol
                        width: parent.width
                        spacing: Theme.popupSpacing

                        CategoryHeader {
                            title: "shell profiles & process"
                            icon: Theme.iconTerminal
                        }

                        SettingCard {
                            Repeater {
                                model: [
                                    {
                                        id: "quickshell",
                                        name: "quickshell (native)",
                                        desc: "primary custom quickshell setup",
                                        path: "~/.config/quickshell",
                                        icon: Theme.iconSliders
                                    },
                                    {
                                        id: "brain_shell",
                                        name: "brain shell",
                                        desc: "material you shell with dynamic matugen theming",
                                        path: "~/.config/Brain_Shell",
                                        icon: Theme.iconSparkles
                                    }
                                ]

                                delegate: Column {
                                    required property var modelData
                                    required property int index
                                    width: parent.width

                                    RowDivider { visible: index > 0 }

                                    Rectangle {
                                        width: parent.width
                                        implicitHeight: 58
                                        radius: root.isSharp ? 0 : Theme.radiusMd
                                        color: root.activeShell === modelData.id
                                            ? Theme.primary_overlay
                                            : (shMouse.containsMouse ? root.tonalCard(2) : "transparent")

                                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.margins: 8
                                            spacing: 12

                                            Rectangle {
                                                Layout.preferredWidth: 38
                                                Layout.preferredHeight: 38
                                                radius: root.isSharp ? 0 : (root.activeShell === modelData.id ? Math.round(height / 2) : 10)
                                                color: root.activeShell === modelData.id ? Theme.primary : root.tonalCard(2)

                                                Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: modelData.icon
                                                    font.family: Theme.fontIcon
                                                    font.variableAxes: Theme.iconAxes
                                                    font.pixelSize: Theme.fontSizeSm
                                                    color: root.activeShell === modelData.id ? Theme.on_primary : Theme.textSecondary
                                                }
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 1

                                                Text {
                                                    text: modelData.name
                                                    font.family: Theme.fontFamily
                                                    font.variableAxes: Theme.sansAxes
                                                    font.pixelSize: Theme.fontSizeSm
                                                    font.weight: Theme.fontWeightBold
                                                    color: Theme.textPrimary
                                                }

                                                Text {
                                                    text: modelData.desc + "  ·  " + modelData.path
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
                                                Layout.preferredWidth: 66
                                                Layout.preferredHeight: 26
                                                radius: root.isSharp ? 0 : Math.round(height / 2)
                                                color: root.activeShell === modelData.id ? Theme.primary : root.tonalCard(2)

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: root.activeShell === modelData.id ? "active" : "switch"
                                                    font.family: Theme.fontFamily
                                                    font.variableAxes: Theme.sansAxes
                                                    font.pixelSize: Theme.fontSizeXs
                                                    font.weight: Theme.fontWeightBold
                                                    color: root.activeShell === modelData.id ? Theme.on_primary : Theme.textPrimary
                                                }
                                            }
                                        }

                                        MouseArea {
                                            id: shMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (root.activeShell !== modelData.id) {
                                                    root.activeShell = modelData.id;
                                                    switchProc.switchShell(modelData.id);
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            RowDivider {}

                            Rectangle {
                                width: parent.width
                                height: 38
                                radius: root.isSharp ? 0 : (rstMouse.containsMouse ? Math.min(Math.round(height / 2), 12) : Math.round(height / 2))
                                color: rstMouse.containsMouse ? Theme.primary_overlay : root.tonalCard(2)
                                border.width: (rstMouse.containsMouse || Theme.isOutlined) ? 1 : 0
                                border.color: rstMouse.containsMouse ? Theme.primary : Theme.widgetBorder

                                Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                RowLayout {
                                    anchors.centerIn: parent
                                    spacing: 8

                                    Text {
                                        visible: !Theme.isTextIconSet
                                        text: Theme.iconRefresh
                                        font.family: Theme.fontIcon
                                        font.variableAxes: Theme.iconAxes
                                        font.pixelSize: Theme.fontSizeSm
                                        color: Theme.primary
                                    }

                                    Text {
                                        text: switchProc.running ? "restarting shell..." : "restart active shell process"
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightBold
                                        color: rstMouse.containsMouse ? Theme.primary : Theme.textPrimary
                                    }
                                }

                                MouseArea {
                                    id: rstMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    enabled: !switchProc.running
                                    onClicked: switchProc.restartCurrent()
                                }
                            }
                        }

                        CategoryHeader {
                            title: "onboarding & recovery"
                            icon: Theme.iconSparkles
                        }

                        SettingCard {
                            RowLayout {
                                width: parent ? parent.width : undefined
                                Layout.fillWidth: true
                                spacing: 10

                                Rectangle {
                                    Layout.preferredWidth: 32
                                    Layout.preferredHeight: 32
                                    radius: root.isSharp ? 0 : Math.min(Math.round(height / 2), Theme.radiusMd)
                                    color: root.tonalCard(2)

                                    Text {
                                        anchors.centerIn: parent
                                        text: Theme.iconSparkles
                                        font.family: Theme.fontIcon
                                        font.variableAxes: Theme.iconAxes
                                        font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
                                        color: Theme.textSecondary
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Text {
                                        text: "reopen welcome guide"
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeSm
                                        font.weight: Theme.fontWeightDemiBold
                                        color: Theme.textPrimary
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    Text {
                                        text: "launch the onboarding & vibe calibration wizard"
                                        font.family: Theme.fontMono
                                        font.variableAxes: Theme.monoAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        color: Theme.textSecondary
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }

                                Rectangle {
                                    height: 28
                                    implicitWidth: welBtnTxt.implicitWidth + 16
                                    radius: root.isSharp ? 0 : Math.round(height / 2)
                                    color: welMouse.containsMouse ? Theme.primary : root.tonalCard(2)
                                    border.width: (welMouse.containsMouse || Theme.isOutlined) ? 1 : 0
                                    border.color: welMouse.containsMouse ? Theme.primary : Theme.widgetBorder

                                    Text {
                                        id: welBtnTxt
                                        anchors.centerIn: parent
                                        text: "open"
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightBold
                                        color: welMouse.containsMouse ? Theme.on_primary : Theme.textPrimary
                                    }

                                    MouseArea {
                                        id: welMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.runJumpAction("welcome")
                                    }
                                }
                            }

                            RowDivider {}

                            Rectangle {
                                width: parent.width
                                height: 50
                                radius: root.isSharp ? 0 : Theme.radiusMd
                                color: nukeMouse.containsMouse
                                    ? Theme.error_overlay
                                    : Theme.blend(root.tonalCard(2), Theme.error, 0.10)
                                border.width: (nukeMouse.containsMouse || Theme.isOutlined) ? 1 : 0
                                border.color: nukeMouse.containsMouse ? Theme.error : Theme.alpha(Theme.error, 0.45)

                                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 10
                                    spacing: 12

                                    Text {
                                        visible: !Theme.isTextIconSet
                                        text: Theme.iconFlame
                                        font.family: Theme.fontIcon
                                        font.variableAxes: Theme.iconAxes
                                        font.pixelSize: Theme.fontSizeMd
                                        color: Theme.error
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1

                                        Text {
                                            text: "reset all custom settings"
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.pixelSize: Theme.fontSizeSm
                                            font.weight: Theme.fontWeightBold
                                            color: Theme.error
                                        }

                                        Text {
                                            text: "wipe all tweaks and restore stock defaults"
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.weight: Theme.fontWeightRegular
                                            font.pixelSize: Theme.fontSizeXs
                                            color: Theme.textSecondary
                                        }
                                    }

                                    Rectangle {
                                        Layout.preferredWidth: 58
                                        Layout.preferredHeight: 26
                                        radius: root.isSharp ? 0 : Math.round(height / 2)
                                        color: Theme.error

                                        Text {
                                            text: "nuke"
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.pixelSize: Theme.fontSizeXs
                                            font.weight: Theme.fontWeightBold
                                            color: Theme.on_error
                                            anchors.centerIn: parent
                                        }
                                    }
                                }

                                MouseArea {
                                    id: nukeMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.showResetConfirm = true
                                }
                            }
                        }
                    }
                }
                TabScrollTrack { target: flickAdvanced }
            }

            // footer
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: Theme.iconCheck
                    font.family: Theme.fontIcon
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: Theme.fontSizeXs
                    color: Theme.primary
                }

                Text {
                    text: "changes apply immediately"
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.weight: Theme.fontWeightRegular
                    font.pixelSize: Theme.fontSizeXs
                    color: Theme.textSecondary
                    Layout.fillWidth: true
                }

                Rectangle {
                    height: 20
                    implicitWidth: escKeyTxt.implicitWidth + 12
                    radius: root.isSharp ? 0 : Math.min(Math.round(height / 2), 6)
                    color: root.tonalCard(0)
                    border.width: Theme.isOutlined ? 1 : 0
                    border.color: Theme.widgetBorder

                    Text {
                        id: escKeyTxt
                        anchors.centerIn: parent
                        text: "esc"
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Theme.monoWeightBold
                        color: Theme.textSecondary
                    }
                }

                Text {
                    text: "close"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeXs
                    color: Theme.textSecondary
                    opacity: 0.8
                }
            }
        }

        // reset confirmation modal
        Rectangle {
            id: resetConfirmModal
            anchors.fill: parent
            color: Theme.alpha(Theme.background, 0.94)
            visible: root.showResetConfirm
            z: 999
            radius: Theme.effectiveCornerStyle === "sharp" ? 0 : Theme.popupRadius
            focus: visible

            Keys.onEscapePressed: root.showResetConfirm = false

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
            }

            ColumnLayout {
                anchors.centerIn: parent
                width: Math.min(parent.width - 48, 380)
                spacing: 16

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 56
                    Layout.preferredHeight: 56
                    radius: root.isSharp ? 0 : Math.round(height / 2)
                    color: Theme.error_overlay

                    Text {
                        anchors.centerIn: parent
                        text: Theme.iconFlame
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.fontSizeXl
                        color: Theme.error
                    }
                }

                Text {
                    text: "reset all custom settings?"
                    font.family: Theme.fontDisplay
                    font.variableAxes: Theme.displayAxes
                    font.pixelSize: Theme.fontSizeLg
                    font.weight: Theme.fontWeightBold
                    color: Theme.textPrimary
                    Layout.alignment: Qt.AlignHCenter
                }

                Text {
                    text: "are you sure? this will wipe every tweak and revert everything back to stock defaults."
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.weight: Theme.fontWeightRegular
                    font.pixelSize: Theme.fontSizeSm
                    color: Theme.textSecondary
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                    Layout.fillWidth: true
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.connectedGap

                    Rectangle {
                        Layout.fillWidth: true
                        height: 40
                        readonly property real outerR: root.isSharp ? 0 : Math.round(height / 2)
                        readonly property real innerR: root.isSharp ? 0 : Math.min(outerR, Theme.connectedInnerRadius)
                        topLeftRadius: outerR
                        bottomLeftRadius: outerR
                        topRightRadius: cancelMouse.containsMouse ? outerR : innerR
                        bottomRightRadius: cancelMouse.containsMouse ? outerR : innerR
                        color: cancelMouse.containsMouse ? root.tonalCard(3) : root.tonalCard(2)
                        border.width: Theme.isOutlined ? 1 : 0
                        border.color: Theme.widgetBorder

                        Behavior on topRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on bottomRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        Text {
                            text: "nevermind"
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.pixelSize: Theme.fontSizeSm
                            font.weight: Theme.fontWeightBold
                            color: Theme.textPrimary
                            anchors.centerIn: parent
                        }

                        MouseArea {
                            id: cancelMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.showResetConfirm = false
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 40
                        readonly property real outerR: root.isSharp ? 0 : Math.round(height / 2)
                        readonly property real innerR: root.isSharp ? 0 : Math.min(outerR, Theme.connectedInnerRadius)
                        topLeftRadius: confirmMouse.containsMouse ? outerR : innerR
                        bottomLeftRadius: confirmMouse.containsMouse ? outerR : innerR
                        topRightRadius: outerR
                        bottomRightRadius: outerR
                        color: confirmMouse.containsMouse
                            ? Theme.stateHover(Theme.error, Theme.on_error)
                            : Theme.error

                        Behavior on topLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        Text {
                            text: "reset everything"
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.pixelSize: Theme.fontSizeSm
                            font.weight: Theme.fontWeightBold
                            color: Theme.on_error
                            anchors.centerIn: parent
                        }

                        MouseArea {
                            id: confirmMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Settings.resetToDefaults();
                                root.showResetConfirm = false;
                            }
                        }
                    }
                }
            }
        }
    }
}