import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland
import ".."
import "../controls"
import "../services"
import "../theme/confFormat.mjs" as ConfFmt
import "launcherHelpers.mjs" as LHelpers

PopupPanel {
    id: root

    wantsFocus: true
    keyboardFocusMode: WlrKeyboardFocus.Exclusive

    cardWidth: launcherWide ? 560 : 480
    cardHeight: 580

    property string query: ""
    property string activeCategory: "all"
    property bool gridViewMode: false
    property bool showCategoryManager: false
    property bool showLauncherStudio: false
    property bool _openWithStudio: false
    property string activeManagingCatId: ""
    property var categoryAssignApp: null

    // user-customizable launcher preferences (persisted in stateDir/launcher_state.conf)
    property string sortMode: "smart"          // "smart" (frecency) | "recent" | "alpha"
    property string textCase: "lower"          // "lower" | "normal" | "upper"
    property string subtitleMode: "desc"       // "desc" | "exec" | "hide"
    property string rowDensity: "cozy"         // "compact" | "cozy" | "roomy"
    property int gridColumns: 4                // 3 | 4 | 5
    property bool autoDesktopCats: true        // auto-populate dev/games/media/web from .desktop categories
    property bool showUsageBadges: true
    property bool launcherWide: false

    readonly property bool isSharp: Theme.widgetRadius <= 0
    readonly property bool hasPrefixMode: root.isCommand || root.calcResult !== null || root.isWindowMode || root.isActionMode || root.isWebSearch || root.isPathQuery
    readonly property color modeAccent: root.isCommand ? Theme.tertiary : Theme.primary
    readonly property int searchCapR: root.isSharp ? 0 : (searchInput.text.length > 0 ? Math.min(23, Theme.radiusLg) : 23)
    readonly property int toggleOuterR: root.isSharp ? 0 : Math.min(15, Theme.innerRadius(root.searchCapR, 8) > 0 ? Theme.innerRadius(root.searchCapR, 8) : 15)
    readonly property int toggleInnerR: root.isSharp ? 0 : Theme.connectedInnerRadius

    readonly property string homeDir: Quickshell.env("HOME") || ""
    readonly property string configDir: Quickshell.env("XDG_CONFIG_HOME") || (homeDir + "/.config")
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (homeDir + "/.local/state")) + "/quickshell"
    readonly property string pinnedStatePath: configDir + "/quickshell/pinned_apps"
    readonly property string launcherStatePath: stateDir + "/launcher_state.conf"
    readonly property string userShell: Quickshell.env("SHELL") || "zsh"
    readonly property string userTerminal: Quickshell.env("TERMINAL") || ""

    property var pinnedApps: []
    property var usageMap: ({}) // { [appKey]: { count: int, lastUsed: int } }
    property bool stateLoaded: false

    function fmtText(s: string): string {
        return LHelpers.fmtText(s, root.textCase);
    }

    FileView {
        id: pinnedFile
        path: root.pinnedStatePath
        blockLoading: false
        watchChanges: false
        printErrors: false
        onLoaded: {
            let raw = text();
            if (!raw || raw.trim() === "") return;
            root.pinnedApps = raw.trim().split("\n").map(s => s.trim().toLowerCase()).filter(Boolean);
        }
    }

    FileView {
        id: launcherStateFile
        path: root.launcherStatePath
        blockLoading: false
        watchChanges: false
        printErrors: false
        onLoaded: {
            if (!root.stateLoaded) root.loadLauncherState();
        }
        onLoadFailed: {
            root.stateLoaded = true;
        }
    }

    function loadLauncherState() {
        try {
            let patch = LHelpers.parseLauncherStateConf(launcherStateFile.text(), ConfFmt.parseFlatConf, ConfFmt.unescapeField);
            if (patch) {
                if (patch.gridViewMode !== undefined) root.gridViewMode = patch.gridViewMode;
                if (patch.sortMode !== undefined) root.sortMode = patch.sortMode;
                if (patch.textCase !== undefined) root.textCase = patch.textCase;
                if (patch.subtitleMode !== undefined) root.subtitleMode = patch.subtitleMode;
                if (patch.rowDensity !== undefined) root.rowDensity = patch.rowDensity;
                if (patch.gridColumns !== undefined) root.gridColumns = patch.gridColumns;
                if (patch.autoDesktopCats !== undefined) root.autoDesktopCats = patch.autoDesktopCats;
                if (patch.showUsageBadges !== undefined) root.showUsageBadges = patch.showUsageBadges;
                if (patch.launcherWide !== undefined) root.launcherWide = patch.launcherWide;
                if (patch.usageMap !== undefined) root.usageMap = patch.usageMap;
            }
        } catch (e) {}
        root.stateLoaded = true;
    }

    function saveLauncherState() {
        launcherStateFile.setText(LHelpers.serializeLauncherStateConf({
            gridViewMode: root.gridViewMode,
            sortMode: root.sortMode,
            textCase: root.textCase,
            subtitleMode: root.subtitleMode,
            rowDensity: root.rowDensity,
            gridColumns: root.gridColumns,
            autoDesktopCats: root.autoDesktopCats,
            showUsageBadges: root.showUsageBadges,
            launcherWide: root.launcherWide,
            usageMap: root.usageMap
        }, ConfFmt.escapeField));
    }

    function recordAppLaunch(app) {
        let k = LHelpers.appKey(app);
        if (!k) return;
        let next = Object.assign({}, root.usageMap);
        let prev = next[k] || { count: 0, lastUsed: 0 };
        next[k] = {
            count: (prev.count || 0) + 1,
            lastUsed: Date.now()
        };
        root.usageMap = next;
        root.saveLauncherState();
    }

    function getAppUsageCount(app): int {
        let k = LHelpers.appKey(app);
        return k && root.usageMap[k] ? (root.usageMap[k].count || 0) : 0;
    }

    function isAppPinned(app): bool {
        return LHelpers.isAppPinned(app, root.pinnedApps);
    }

    function togglePinApp(app) {
        if (!app) return;
        let key = LHelpers.appKey(app);
        if (!key) return;
        let next = root.pinnedApps.slice();
        let idx = next.indexOf(key);
        if (idx >= 0) {
            next.splice(idx, 1);
            if (root.activeCategory === "pinned" && next.length === 0) {
                root.activeCategory = "all";
            }
        } else {
            next.push(key);
        }
        root.pinnedApps = next;
        pinnedFile.setText(next.join("\n") + (next.length > 0 ? "\n" : ""));
    }

    /*
    executes an app respecting runInTerminal, optional terminal override (Shift+Enter),
    or discrete GPU override (DRI_PRIME=1)
    */
    function executeApp(app, forceTerminal: bool, useDgpu: bool) {
        if (!app) return;
        recordAppLaunch(app);

        let needsTerm = forceTerminal || Boolean(app.runInTerminal);
        let cmdList = app.command && app.command.length > 0 ? app.command : [];
        let rawExec = LHelpers.stripExecFieldCodes(app.execString || "");

        if (needsTerm) {
            let argv = cmdList.length > 0 ? cmdList.slice() : LHelpers.splitExecArgs(rawExec);
            if (argv.length > 0) {
                let shScript = "pref=\"$1\"; shift; for t in \"$pref\" kitty foot ghostty alacritty wezterm xterm; do " +
                    "[ -n \"$t\" ] && command -v \"$t\" >/dev/null 2>&1 && exec \"$t\" -e \"$@\"; done";
                Quickshell.execDetached(["sh", "-c", shScript, "--", root.userTerminal].concat(argv));
            }
        } else if (useDgpu && (rawExec !== "" || cmdList.length > 0)) {
            let argv = cmdList.length > 0 ? cmdList.slice() : LHelpers.splitExecArgs(rawExec);
            if (argv.length > 0) {
                Quickshell.execDetached([
                    "env", "DRI_PRIME=1", "__NV_PRIME_RENDER_OFFLOAD=1", "__GLX_VENDOR_LIBRARY_NAME=nvidia", "--"
                ].concat(argv));
            }
        } else if (app.execute) {
            app.execute();
        }
        root.open = false;
    }

    // prefix modes: > or $ for shell, @ for windows, : for system actions, ? for web search, ~/ or / for paths
    readonly property string cleanQuery: query.trim()
    readonly property bool isWindowMode: cleanQuery.startsWith("@") || activeCategory === "windows"
    readonly property bool isActionMode: cleanQuery.startsWith(":") && !cleanQuery.startsWith("::")
    readonly property bool isWebSearch: cleanQuery.startsWith("?") && cleanQuery.length > 1
    readonly property bool isCommand: (cleanQuery.startsWith(">") || cleanQuery.startsWith("$")) && (Settings?.launcherCommandEnabled ?? true)
    readonly property bool isPathQuery: (Settings?.launcherCommandEnabled ?? true) && !isCommand && !isWindowMode && !isActionMode && !isWebSearch && (cleanQuery === "~" || cleanQuery.startsWith("~/") || cleanQuery.startsWith("/"))
    readonly property string cleanCommand: isCommand ? cleanQuery.slice(1).trim() : ""
    readonly property string cleanWebQuery: isWebSearch ? cleanQuery.slice(1).trim() : ""
    readonly property string expandedPath: {
        if (!isPathQuery) return "";
        if (cleanQuery === "~") return homeDir;
        if (cleanQuery.startsWith("~/")) return homeDir + cleanQuery.slice(1);
        return cleanQuery;
    }
    readonly property var calcResult: (Settings?.launcherCalcEnabled ?? true) && !isCommand && !isWindowMode && !isActionMode && !isWebSearch && !isPathQuery
        ? LHelpers.evaluateMath(cleanQuery)
        : null

    function openPathInTerminal(targetPath: string) {
        if (!targetPath) return;
        let term = (root.userTerminal || "").trim();
        let script = "p=\"$1\"; pref=\"$2\"; d=\"$p\"; [ ! -d \"$d\" ] && d=\"$(dirname \"$d\")\"; [ ! -d \"$d\" ] && d=\"$HOME\"; cd \"$d\" || exit 1; " +
            "for t in \"$pref\" kitty foot ghostty alacritty wezterm xterm; do " +
            "[ -n \"$t\" ] && command -v \"$t\" >/dev/null 2>&1 && exec \"$t\"; done";
        Quickshell.execDetached([root.userShell, "-c", script, "--", targetPath, term]);
        root.open = false;
    }

    // built-in quick system & rice actions when typing ":"
    readonly property var quickActions: [
        { id: "lock",   name: "Lock Screen",        desc: "Engage Wayland session lock",      icon: Theme.iconLock,     cmd: ["qs", "ipc", "call", "lock", "lock"] },
        { id: "reload", name: "Reload Hyprland",    desc: "Reload compositor configuration",  icon: Theme.iconRefresh,  cmd: ["hyprctl", "reload"] },
        { id: "sleep",  name: "Suspend System",     desc: "Put machine to sleep",             icon: Theme.iconSuspend,  cmd: ["systemctl", "suspend"] },
        { id: "reboot", name: "Reboot System",      desc: "Restart computer",                 icon: Theme.iconReboot,   cmd: ["systemctl", "reboot"] },
        { id: "power",  name: "Power Off",          desc: "Shut down computer",               icon: Theme.iconPower,    cmd: ["systemctl", "poweroff"] },
        { id: "logout", name: "Log Out Session",    desc: "Exit Hyprland compositor",         icon: Theme.iconLogout,   cmd: [root.userShell, "-c", "hyprshutdown 2>/dev/null || uwsm stop 2>/dev/null || hyprctl dispatch 'hl.dsp.exit()'"] }
    ]

    readonly property var filteredQuickActions: root.isActionMode
        ? LHelpers.filterQuickActions(root.quickActions, root.cleanQuery)
        : []

    readonly property var filteredWindows: root.isWindowMode
        ? LHelpers.filterWindows(Hyprland?.toplevels?.values ?? [], root.cleanQuery)
        : []

    function focusHyprlandWindow(winObj) {
        if (!winObj) return;
        let addr = LHelpers.sanitizeHexAddress(winObj.address);
        if (addr !== "") {
            Hyprland.dispatch(`hl.dsp.focus({ window = "${addr}" })`);
        }
        root.open = false;
    }

    readonly property var availableIcons: [
        { key: "terminal", icon: Theme?.iconTerminal ?? ">_", label: "dev" },
        { key: "globe",    icon: Theme?.iconGlobe ?? "web",   label: "web" },
        { key: "music",    icon: Theme?.iconMusic ?? "♪",     label: "media" },
        { key: "flame",    icon: Theme?.iconFlame ?? "*",     label: "games" },
        { key: "folder",   icon: Theme?.iconFolder ?? "dir",  label: "files" },
        { key: "settings", icon: Theme?.iconSettings ?? "cfg",label: "sys" },
        { key: "heart",    icon: Theme?.iconHeart ?? "♥",     label: "fav" },
        { key: "sparkles", icon: Theme?.iconSparkles ?? "+",  label: "cool" },
        { key: "palette",  icon: Theme?.iconPalette ?? "art", label: "art" },
        { key: "sliders",  icon: Theme?.iconSliders ?? "opt", label: "tools" }
    ]

    function resolveCategoryIcon(iconKey) {
        if (!iconKey) return Theme?.iconFolder ?? "dir";
        for (let i = 0; i < root.availableIcons.length; i++) {
            if (root.availableIcons[i].key === iconKey) return root.availableIcons[i].icon;
        }
        return iconKey;
    }

    // maps FreeDesktop standard categories to clean tabs when autoDesktopCats is enabled
    readonly property var autoCatDefs: [
        { id: "auto:dev",   label: "dev",   icon: Theme.iconTerminal, match: ["Development", "IDE", "TextEditor"] },
        { id: "auto:web",   label: "web",   icon: Theme.iconGlobe,    match: ["Network", "WebBrowser", "Email", "InstantMessaging", "Chat"] },
        { id: "auto:games", label: "games", icon: Theme.iconFlame,    match: ["Game"] },
        { id: "auto:media", label: "media", icon: Theme.iconMusic,    match: ["AudioVideo", "Audio", "Video", "Music", "Player"] },
        { id: "auto:gfx",   label: "gfx",   icon: Theme.iconPalette,  match: ["Graphics", "2DGraphics", "3DGraphics", "Photography"] },
        { id: "auto:sys",   label: "sys",   icon: Theme.iconSettings, match: ["System", "Settings", "Monitor", "PackageManager", "Utility"] }
    ]

    readonly property var categoryList: {
        let list = [{ id: "all", label: fmtText("all"), icon: Theme?.iconGrid ?? "⊞" }];
        if (root.pinnedApps.length > 0) {
            list.push({ id: "pinned", label: fmtText("pinned"), icon: Theme?.iconHeart ?? "♥" });
        }
        if ((Hyprland?.toplevels?.values?.length ?? 0) > 0) {
            list.push({ id: "windows", label: fmtText("win"), icon: Theme?.iconWorkspaces ?? "◫" });
        }
        let custom = Settings?.launcherCustomCategories ?? [];
        if (Array.isArray(custom)) {
            for (let i = 0; i < custom.length; i++) {
                let c = custom[i];
                if (c && c.id && c.name) {
                    list.push({
                        id: c.id,
                        label: fmtText(c.name),
                        icon: resolveCategoryIcon(c.icon),
                        color: ConfFmt.normalizeTagColor(c.color),
                        appIds: c.appIds || []
                    });
                }
            }
        }
        if (root.autoDesktopCats) {
            for (let j = 0; j < autoCatDefs.length; j++) {
                let ac = autoCatDefs[j];
                list.push({
                    id: ac.id,
                    label: fmtText(ac.label),
                    icon: ac.icon,
                    autoMatch: ac.match
                });
            }
        }
        return list;
    }

    function resolveIconSource(app) {
        if (!app) return "";
        let ic = String(app.icon || "").trim();
        if (ic !== "") {
            if (ic.startsWith("/")) return "file://" + ic;
            if (Quickshell?.hasThemeIcon && Quickshell.hasThemeIcon(ic)) {
                return Quickshell.iconPath(ic);
            }
            if (Quickshell?.iconPath) {
                let p = Quickshell.iconPath(ic, true);
                if (p) return p;
            }
        }
        if (Quickshell?.hasThemeIcon && Quickshell.hasThemeIcon("application-x-executable")) {
            return Quickshell.iconPath("application-x-executable");
        }
        return "";
    }

    readonly property var filteredApps: {
        if (root.isWindowMode || root.isActionMode) return [];
        return LHelpers.filterAndSortApps(DesktopEntries?.applications?.values ?? [], {
            query: root.query,
            category: root.activeCategory,
            pinnedApps: root.pinnedApps,
            usageMap: root.usageMap,
            customCategories: Settings?.launcherCustomCategories ?? [],
            autoCatDefs: root.autoCatDefs,
            sortMode: root.sortMode,
            nowMs: Date.now()
        });
    }

    readonly property int rowHeightPx: {
        if (rowDensity === "compact") return 44;
        if (rowDensity === "roomy") return 62;
        return 54;
    }

    function resetSelection() {
        appList.currentIndex = 0;
        appGrid.currentIndex = 0;
        winList.currentIndex = 0;
        actionList.currentIndex = 0;
        appList.positionViewAtBeginning();
        appGrid.positionViewAtBeginning();
    }

    function launchCurrentSelection(forceTerminal: bool) {
        if (root.isActionMode) {
            let act = root.filteredQuickActions[actionList.currentIndex];
            if (act && act.cmd) {
                Quickshell.execDetached(act.cmd);
                root.open = false;
            }
            return;
        }
        if (root.isWindowMode) {
            let w = root.filteredWindows[winList.currentIndex];
            if (w) root.focusHyprlandWindow(w);
            return;
        }
        let idx = root.gridViewMode ? appGrid.currentIndex : appList.currentIndex;
        let targetApp = (idx >= 0 && idx < root.filteredApps.length) ? root.filteredApps[idx] : null;
        if (targetApp) {
            root.executeApp(targetApp, forceTerminal, false);
        }
    }

    onOpenChanged: {
        if (open) {
            query = "";
            if (activeCategory === "windows") activeCategory = "all";
            showCategoryManager = false;
            showLauncherStudio = root._openWithStudio;
            root._openWithStudio = false;
            activeManagingCatId = "";
            categoryAssignApp = null;
            searchInput.text = "";
            Qt.callLater(() => {
                searchInput.forceActiveFocus();
                root.resetSelection();
            });
        } else {
            query = "";
            showCategoryManager = false;
            showLauncherStudio = root._openWithStudio;
            root._openWithStudio = false;
            activeManagingCatId = "";
            categoryAssignApp = null;
            searchInput.text = "";
        }
    }

    content: Item {
        anchors.fill: parent

        ColumnLayout {
            anchors.fill: parent
            spacing: Theme.popupSpacing
            Keys.forwardTo: [searchInput]

            // hero search capsule with mode badge and connected trailing toggle cluster
            Rectangle {
                id: searchCapsule
                visible: !root.showCategoryManager
                Layout.fillWidth: true
                Layout.preferredHeight: 46
                color: searchInput.activeFocus
                    ? (Theme.isGlass ? Theme.pillHover : Theme.tonalSurface(3))
                    : (Theme.isGlass ? Theme.pillBg : Theme.tonalSurface(2))
                radius: root.searchCapR
                border.color: root.isCommand
                    ? Theme.tertiary
                    : (root.hasPrefixMode
                        ? Theme.primary
                        : (searchInput.activeFocus ? Theme.alpha(Theme.primary, 0.6) : (Theme.isOutlined ? Theme.pillBorder : "transparent")))
                border.width: (root.hasPrefixMode || searchInput.activeFocus) ? 2 : (Theme.isOutlined ? 1 : 0)

                Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 8
                    spacing: 10

                    Rectangle {
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        radius: root.isSharp ? 0 : Math.min(15, Math.max(Theme.radiusSm, Theme.innerRadius(root.searchCapR, 8)))
                        color: root.hasPrefixMode
                            ? (root.isCommand ? Theme.tertiary_overlay : Theme.primary_overlay)
                            : "transparent"

                        Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        Text {
                            anchors.centerIn: parent
                            text: root.isCommand
                                ? Theme.iconTerminal
                                : (root.calcResult !== null
                                    ? "="
                                    : (root.isWindowMode
                                        ? Theme.iconWorkspaces
                                        : (root.isActionMode
                                            ? Theme.iconFlame
                                            : (root.isPathQuery
                                                ? Theme.iconFolder
                                                : (root.isWebSearch ? Theme.iconGlobe : Theme.iconSearch)))))
                            font.family: root.calcResult !== null ? Theme.fontMono : Theme.fontIcon
                            font.variableAxes: root.calcResult !== null ? Theme.monoAxes : Theme.iconAxes
                            font.pixelSize: Theme.fontSizeMd
                            font.weight: Theme.fontWeightBold
                            color: root.isCommand
                                ? Theme.tertiary
                                : (searchInput.activeFocus || root.hasPrefixMode ? Theme.primary : Theme.textSecondary)

                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                        }
                    }

                    TextInput {
                        id: searchInput
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        verticalAlignment: TextInput.AlignVCenter
                        font.family: root.isCommand ? Theme.fontMono : Theme.fontFamily
                        font.variableAxes: root.isCommand ? Theme.monoAxes : Theme.sansAxes
                        font.weight: root.isCommand ? Theme.monoWeightRegular : Theme.fontWeightRegular
                        font.pixelSize: Theme.fontSizeSm
                        color: Theme.textPrimary
                        selectionColor: Theme.primary_container
                        selectedTextColor: Theme.on_primary_container
                        selectByMouse: true
                        focus: true
                        clip: true

                        Text {
                            text: root.fmtText("search apps, math, @windows, :actions, or >zsh...")
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.weight: Theme.fontWeightRegular
                            font.pixelSize: Theme.fontSizeSm
                            color: Theme.on_surface_disabled
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !searchInput.text && !searchInput.inputMethodComposing
                        }

                        onTextChanged: {
                            root.query = text;
                            root.resetSelection();
                        }

                        Keys.onPressed: (event) => {
                            if (event.key === Qt.Key_Escape) {
                                if (root.categoryAssignApp !== null) {
                                    root.categoryAssignApp = null;
                                    event.accepted = true;
                                    return;
                                }
                                if (root.showLauncherStudio) {
                                    root.showLauncherStudio = false;
                                    event.accepted = true;
                                    return;
                                }
                                if (root.showCategoryManager) {
                                    if (root.activeManagingCatId !== "") {
                                        root.activeManagingCatId = "";
                                    } else {
                                        root.showCategoryManager = false;
                                    }
                                    event.accepted = true;
                                    return;
                                }
                                if (searchInput.text.length > 0) {
                                    searchInput.text = "";
                                    event.accepted = true;
                                    return;
                                }
                                root.open = false;
                                event.accepted = true;
                                return;
                            }

                            // alt+enter opens the app's desktop actions & context menu
                            if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && (event.modifiers & Qt.AltModifier)) {
                                let idx = root.gridViewMode ? appGrid.currentIndex : appList.currentIndex;
                                let targetApp = (idx >= 0 && idx < root.filteredApps.length) ? root.filteredApps[idx] : null;
                                if (targetApp) {
                                    root.categoryAssignApp = targetApp;
                                    event.accepted = true;
                                    return;
                                }
                            }

                            // ctrl+p pins/unpins the currently selected app
                            if (event.key === Qt.Key_P && (event.modifiers & Qt.ControlModifier)) {
                                let idx = root.gridViewMode ? appGrid.currentIndex : appList.currentIndex;
                                let targetApp = (idx >= 0 && idx < root.filteredApps.length) ? root.filteredApps[idx] : null;
                                if (targetApp) {
                                    root.togglePinApp(targetApp);
                                    event.accepted = true;
                                    return;
                                }
                            }

                            if (root.isActionMode) {
                                if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) {
                                    if (actionList.count > 0) actionList.incrementCurrentIndex();
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) {
                                    if (actionList.count > 0) actionList.decrementCurrentIndex();
                                    event.accepted = true;
                                }
                            } else if (root.isWindowMode) {
                                if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) {
                                    if (winList.count > 0) winList.incrementCurrentIndex();
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) {
                                    if (winList.count > 0) winList.decrementCurrentIndex();
                                    event.accepted = true;
                                }
                            } else if (root.gridViewMode) {
                                if (event.key === Qt.Key_Right || (event.key === Qt.Key_Tab && !(event.modifiers & Qt.ShiftModifier))) {
                                    if (appGrid.count > 0) appGrid.moveCurrentIndexRight();
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) {
                                    if (appGrid.count > 0) appGrid.moveCurrentIndexLeft();
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Down) {
                                    if (appGrid.count > 0) appGrid.moveCurrentIndexDown();
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Up) {
                                    if (appGrid.count > 0) appGrid.moveCurrentIndexUp();
                                    event.accepted = true;
                                }
                            } else {
                                if (event.key === Qt.Key_Down || (event.key === Qt.Key_Tab && !(event.modifiers & Qt.ShiftModifier))) {
                                    if (appList.count > 0) {
                                        appList.incrementCurrentIndex();
                                        appList.positionViewAtIndex(appList.currentIndex, ListView.Contain);
                                    }
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) {
                                    if (appList.count > 0) {
                                        appList.decrementCurrentIndex();
                                        appList.positionViewAtIndex(appList.currentIndex, ListView.Contain);
                                    }
                                    event.accepted = true;
                                }
                            }

                            if (!event.accepted && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
                                let shiftHeld = Boolean(event.modifiers & Qt.ShiftModifier);
                                let ctrlHeld = Boolean(event.modifiers & Qt.ControlModifier);

                                if (root.isWebSearch || (ctrlHeld && root.cleanQuery.length > 0)) {
                                    let qStr = root.isWebSearch ? root.cleanWebQuery : root.cleanQuery;
                                    Quickshell.execDetached(["xdg-open", "https://duckduckgo.com/?q=" + encodeURIComponent(qStr)]);
                                    root.open = false;
                                    event.accepted = true;
                                    return;
                                }
                                if (root.isCommand && root.cleanCommand.length > 0) {
                                    Quickshell.execDetached([root.userShell, "-c", root.cleanCommand]);
                                    root.open = false;
                                    event.accepted = true;
                                    return;
                                }
                                if (root.calcResult !== null) {
                                    Quickshell.execDetached(["wl-copy", "--", root.calcResult]);
                                    if (!shiftHeld) root.open = false;
                                    event.accepted = true;
                                    return;
                                }
                                if (root.isActionMode || root.isWindowMode) {
                                    root.launchCurrentSelection(shiftHeld);
                                    event.accepted = true;
                                    return;
                                }
                                if (root.isPathQuery && root.expandedPath.length > 0) {
                                    if (shiftHeld) root.openPathInTerminal(root.expandedPath);
                                    else {
                                        Quickshell.execDetached(["xdg-open", "--", root.expandedPath]);
                                        root.open = false;
                                    }
                                    event.accepted = true;
                                    return;
                                }
                                root.launchCurrentSelection(shiftHeld);
                                event.accepted = true;
                            }
                        }
                    }

                    IconButton {
                        icon: Theme.iconClose
                        iconSize: Theme.fontSizeXs
                        tooltip: "clear search"
                        visible: searchInput.text.length > 0
                        onClicked: {
                            searchInput.text = "";
                            searchInput.forceActiveFocus();
                        }
                    }

                    // connected trailing cluster: view switcher + studio toggle
                    RowLayout {
                        spacing: Theme.connectedGap

                        Rectangle {
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 30
                            topLeftRadius: root.toggleOuterR
                            bottomLeftRadius: root.toggleOuterR
                            topRightRadius: root.gridViewMode ? root.toggleOuterR : root.toggleInnerR
                            bottomRightRadius: root.gridViewMode ? root.toggleOuterR : root.toggleInnerR
                            color: root.gridViewMode
                                ? Theme.primary_overlay
                                : (viewModeMouse.containsMouse
                                    ? (Theme.isGlass ? Theme.widgetHover : Theme.tonalSurface(4))
                                    : (Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(1)))
                            border.color: root.gridViewMode
                                ? Theme.alpha(Theme.primary, 0.55)
                                : (viewModeMouse.containsMouse ? Theme.alpha(Theme.primary, 0.3) : (Theme.isOutlined ? Theme.widgetBorder : "transparent"))
                            border.width: (root.gridViewMode || viewModeMouse.containsMouse || Theme.isOutlined) ? 1 : 0

                            Behavior on topRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                            Behavior on bottomRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                            Column {
                                anchors.centerIn: parent
                                visible: root.gridViewMode && !Theme.isTextIconSet
                                spacing: 2.5

                                Repeater {
                                    model: 3
                                    Rectangle {
                                        width: 12
                                        height: 1.5
                                        radius: root.isSharp ? 0 : 1
                                        color: root.gridViewMode || viewModeMouse.containsMouse ? Theme.primary : Theme.textSecondary
                                    }
                                }
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: !root.gridViewMode || Theme.isTextIconSet
                                text: root.gridViewMode ? "list" : Theme.iconGrid
                                font.family: Theme.isTextIconSet ? Theme.fontMono : Theme.fontIcon
                                font.variableAxes: Theme.isTextIconSet ? Theme.monoAxes : Theme.iconAxes
                                font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
                                color: root.gridViewMode || viewModeMouse.containsMouse ? Theme.primary : Theme.textSecondary
                            }

                            MouseArea {
                                id: viewModeMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    let curIdx = root.gridViewMode ? appGrid.currentIndex : appList.currentIndex;
                                    root.gridViewMode = !root.gridViewMode;
                                    root.saveLauncherState();
                                    appList.currentIndex = Math.max(0, curIdx);
                                    appGrid.currentIndex = Math.max(0, curIdx);
                                    searchInput.forceActiveFocus();
                                }
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 30
                            topLeftRadius: root.showLauncherStudio ? root.toggleOuterR : root.toggleInnerR
                            bottomLeftRadius: root.showLauncherStudio ? root.toggleOuterR : root.toggleInnerR
                            topRightRadius: root.toggleOuterR
                            bottomRightRadius: root.toggleOuterR
                            color: root.showLauncherStudio
                                ? Theme.primary_overlay
                                : (studioBtnMouse.containsMouse
                                    ? (Theme.isGlass ? Theme.widgetHover : Theme.tonalSurface(4))
                                    : (Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(1)))
                            border.color: root.showLauncherStudio
                                ? Theme.alpha(Theme.primary, 0.55)
                                : (studioBtnMouse.containsMouse ? Theme.alpha(Theme.primary, 0.3) : (Theme.isOutlined ? Theme.widgetBorder : "transparent"))
                            border.width: (root.showLauncherStudio || studioBtnMouse.containsMouse || Theme.isOutlined) ? 1 : 0

                            Behavior on topLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                            Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                            Text {
                                anchors.centerIn: parent
                                text: Theme.iconSliders
                                font.family: Theme.fontIcon
                                font.variableAxes: Theme.iconAxes
                                font.pixelSize: Theme.fontSizeSm
                                color: root.showLauncherStudio || studioBtnMouse.containsMouse ? Theme.primary : Theme.textSecondary
                                rotation: root.showLauncherStudio ? 90 : 0
                                Behavior on rotation { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                            }

                            MouseArea {
                                id: studioBtnMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.showLauncherStudio = !root.showLauncherStudio;
                                    searchInput.forceActiveFocus();
                                }
                            }
                        }
                    }
                }
            }

            AppLauncherStudioPanel {
                visible: root.showLauncherStudio && !root.showCategoryManager
                sortMode: root.sortMode
                textCase: root.textCase
                subtitleMode: root.subtitleMode
                gridColumns: root.gridColumns
                autoDesktopCats: root.autoDesktopCats
                launcherWide: root.launcherWide
                calcEnabled: Settings?.launcherCalcEnabled ?? true
                commandEnabled: Settings?.launcherCommandEnabled ?? true
                onSortModeSelected: (mode) => {
                    root.sortMode = mode;
                    root.saveLauncherState();
                    searchInput.forceActiveFocus();
                }
                onTextCaseSelected: (mode) => {
                    root.textCase = mode;
                    root.saveLauncherState();
                    searchInput.forceActiveFocus();
                }
                onSubtitleModeSelected: (mode) => {
                    root.subtitleMode = mode;
                    root.saveLauncherState();
                    searchInput.forceActiveFocus();
                }
                onGridColumnsSelected: (cols) => {
                    root.gridColumns = cols;
                    root.saveLauncherState();
                    searchInput.forceActiveFocus();
                }
                onAutoDesktopCatsToggled: {
                    root.autoDesktopCats = !root.autoDesktopCats;
                    if (!root.autoDesktopCats && root.activeCategory.startsWith("auto:")) {
                        root.activeCategory = "all";
                    }
                    root.saveLauncherState();
                    searchInput.forceActiveFocus();
                }
                onLauncherWideToggled: {
                    root.launcherWide = !root.launcherWide;
                    root.saveLauncherState();
                    searchInput.forceActiveFocus();
                }
                onCalcEnabledToggled: {
                    if (Settings) {
                        Settings.launcherCalcEnabled = !(Settings.launcherCalcEnabled ?? true);
                        if (Settings.save) Settings.save();
                    }
                    searchInput.forceActiveFocus();
                }
                onCommandEnabledToggled: {
                    if (Settings) {
                        Settings.launcherCommandEnabled = !(Settings.launcherCommandEnabled ?? true);
                        if (Settings.save) Settings.save();
                    }
                    searchInput.forceActiveFocus();
                }
                onResetStatsRequested: {
                    root.usageMap = ({});
                    root.saveLauncherState();
                    searchInput.forceActiveFocus();
                }
            }

            // connected/morphing category filter strip with edge fade clipping
            RowLayout {
                visible: !root.showCategoryManager
                Layout.fillWidth: true
                spacing: 6

                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    clip: true

                    Flickable {
                        id: catFlick
                        anchors.fill: parent
                        contentWidth: categoryRow.implicitWidth
                        contentHeight: 30
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        WheelHandler {
                            orientation: Qt.Vertical
                            onWheel: (event) => {
                                const delta = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
                                const maxX = Math.max(0, catFlick.contentWidth - catFlick.width);
                                catFlick.contentX = Math.max(0, Math.min(maxX, catFlick.contentX - delta * 0.7));
                                event.accepted = true;
                            }
                        }

                        Row {
                            id: categoryRow
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Theme.connectedGap

                            Repeater {
                                model: root.categoryList
                                delegate: Rectangle {
                                    required property var modelData
                                    required property int index
                                    readonly property bool isFirst: index === 0
                                    readonly property bool isLast: index === root.categoryList.length - 1
                                    readonly property bool isSelected: root.activeCategory === modelData.id
                                    readonly property bool hasCustomColor: Boolean(modelData.color && modelData.color !== "")
                                    readonly property color chipAccent: hasCustomColor ? modelData.color : Theme.primary
                                    readonly property real capOuter: root.isSharp ? 0 : 14
                                    readonly property real capInner: root.isSharp ? 0 : Theme.connectedInnerRadius
                                    readonly property real leftCap: (isSelected || isFirst) ? capOuter : capInner
                                    readonly property real rightCap: (isSelected || isLast) ? capOuter : capInner

                                    height: 28
                                    width: Math.max(44, chipLayout.implicitWidth + 20)
                                    topLeftRadius: leftCap
                                    bottomLeftRadius: leftCap
                                    topRightRadius: rightCap
                                    bottomRightRadius: rightCap
                                    color: isSelected
                                        ? (hasCustomColor ? Theme.alpha(chipAccent, 0.22) : Theme.primary_overlay)
                                        : (catChipMouse.containsMouse
                                            ? (Theme.isGlass ? Theme.pillHover : Theme.tonalSurface(3))
                                            : (Theme.isGlass ? Theme.pillBg : Theme.tonalSurface(2)))
                                    border.color: isSelected
                                        ? Theme.alpha(chipAccent, 0.72)
                                        : (catChipMouse.containsMouse
                                            ? Theme.alpha(chipAccent, 0.4)
                                            : (hasCustomColor ? Theme.alpha(chipAccent, 0.35) : (Theme.isOutlined ? Theme.pillBorder : "transparent")))
                                    border.width: (isSelected || catChipMouse.containsMouse || hasCustomColor || Theme.isOutlined) ? 1 : 0

                                    Behavior on topLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                    Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                    Behavior on topRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                    Behavior on bottomRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                                    Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                    RowLayout {
                                        id: chipLayout
                                        anchors.centerIn: parent
                                        spacing: 5
                                        Rectangle {
                                            visible: hasCustomColor
                                            Layout.preferredWidth: 6
                                            Layout.preferredHeight: 6
                                            radius: root.isSharp ? 0 : 3
                                            color: chipAccent
                                        }
                                        Text {
                                            text: modelData.icon
                                            font.family: Theme.fontIcon
                                            font.variableAxes: Theme.iconAxes
                                            font.pixelSize: Theme.fontSizeXs
                                            color: isSelected || hasCustomColor ? chipAccent : Theme.textSecondary
                                        }
                                        Text {
                                            text: modelData.label
                                            textFormat: Text.PlainText
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.pixelSize: Theme.fontSizeXs
                                            font.weight: isSelected ? Theme.fontWeightBold : Theme.fontWeightMedium
                                            color: isSelected ? chipAccent : Theme.textSecondary
                                        }
                                    }

                                    MouseArea {
                                        id: catChipMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.activeCategory = modelData.id;
                                            root.resetSelection();
                                            searchInput.forceActiveFocus();
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // soft scroll-edge fade masks so overflowing chips never appear harshly severed
                    Rectangle {
                        visible: !Theme.isGlass && catFlick.contentX > 2
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: 24
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: Theme.alpha(Theme.popupBg, 0.98) }
                            GradientStop { position: 1.0; color: "transparent" }
                        }
                    }

                    Rectangle {
                        visible: !Theme.isGlass && catFlick.contentWidth > catFlick.width + 2 && catFlick.contentX < (catFlick.contentWidth - catFlick.width - 2)
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: 28
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "transparent" }
                            GradientStop { position: 1.0; color: Theme.alpha(Theme.popupBg, 0.98) }
                        }
                    }
                }

                // custom category manager button
                Rectangle {
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 28
                    radius: root.isSharp ? 0 : 14
                    color: manageHover.containsMouse
                        ? (Theme.isGlass ? Theme.widgetHover : Theme.tonalSurface(3))
                        : (Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(2))
                    border.color: manageHover.containsMouse ? Theme.alpha(Theme.primary, 0.45) : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                    border.width: (manageHover.containsMouse || Theme.isOutlined) ? 1 : 0

                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                    Text {
                        anchors.centerIn: parent
                        text: "+"
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeSm
                        font.weight: Theme.monoWeightBold
                        color: manageHover.containsMouse ? Theme.primary : Theme.textSecondary
                    }

                    MouseArea {
                        id: manageHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.showCategoryManager = true;
                            root.activeManagingCatId = "";
                        }
                    }
                }
            }

            Rectangle {
                visible: !root.showCategoryManager
                Layout.fillWidth: true
                Layout.preferredHeight: Theme.popupDividerHeight
                color: Theme.alpha(Theme.outline_variant, 0.20)
            }

            AppLauncherQueryCards {
                id: queryCards
                visible: !root.showCategoryManager && queryCards.hasAnyCard
                textCase: root.textCase
                calcResult: root.calcResult
                isPathQuery: root.isPathQuery
                expandedPath: root.expandedPath
                isWebSearch: root.isWebSearch
                isCommand: root.isCommand
                cleanQuery: root.cleanQuery
                cleanCommand: root.cleanCommand
                cleanWebQuery: root.cleanWebQuery
                userShell: root.userShell
                onCopyCalcRequested: {
                    Quickshell.execDetached(["wl-copy", "--", root.calcResult]);
                    root.open = false;
                }
                onOpenPathRequested: (p) => {
                    Quickshell.execDetached(["xdg-open", "--", p]);
                    root.open = false;
                }
                onCopyPathRequested: (p) => Quickshell.execDetached(["wl-copy", "--", p])
                onOpenPathInTerminalRequested: (p) => root.openPathInTerminal(p)
                onRunWebSearchRequested: (q) => {
                    Quickshell.execDetached(["xdg-open", "https://duckduckgo.com/?q=" + encodeURIComponent(q)]);
                    root.open = false;
                }
                onRunCommandRequested: (cmd) => {
                    if (root.isCommand && cmd.length > 0) {
                        Quickshell.execDetached([root.userShell, "-c", cmd]);
                        root.open = false;
                    }
                }
            }

            // main viewport: Apps (List / Bento Grid), Windows (@), or Quick Actions (:)
            Item {
                visible: !root.showCategoryManager
                Layout.fillWidth: true
                Layout.fillHeight: true

                // mode A: ":" quick system actions list
                ListView {
                    id: actionList
                    anchors.fill: parent
                    clip: true
                    spacing: 5
                    visible: root.isActionMode
                    model: root.filteredQuickActions

                    delegate: Rectangle {
                        id: actDel
                        required property var modelData
                        required property int index
                        readonly property bool isSelected: actionList.currentIndex === index
                        readonly property int actR: root.isSharp ? 0 : (isSelected ? Theme.radiusLg : Theme.radiusMd)
                        width: actionList.width
                        height: 52
                        radius: actR
                        color: isSelected
                            ? Theme.blend(Theme.tonalSurface(2), Theme.primary, 0.16)
                            : (Theme.isGlass ? Theme.cardBg : Theme.tonalSurface(1))
                        border.color: isSelected ? Theme.alpha(Theme.primary, 0.6) : (Theme.isOutlined ? Theme.cardBorder : "transparent")
                        border.width: (isSelected || Theme.isOutlined) ? 1 : 0

                        Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 12

                            Rectangle {
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 32
                                radius: root.isSharp ? 0 : Math.min(16, Math.max(Theme.radiusSm, Theme.innerRadius(actDel.actR, 10)))
                                color: Theme.primary_overlay

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.icon
                                    font.family: Theme.fontIcon
                                    font.variableAxes: Theme.iconAxes
                                    font.pixelSize: Theme.fontSizeMd
                                    color: Theme.primary
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    text: root.fmtText(modelData.name)
                                    font.family: Theme.fontDisplay
                                    font.variableAxes: Theme.displayAxes
                                    font.pixelSize: Theme.fontSizeSm
                                    font.weight: Theme.fontWeightBold
                                    color: Theme.textPrimary
                                }
                                Text {
                                    text: root.fmtText(modelData.desc)
                                    font.family: Theme.fontFamily
                                    font.variableAxes: Theme.sansAxes
                                    font.weight: Theme.fontWeightRegular
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.textSecondary
                                }
                            }

                            Text {
                                text: ":" + modelData.id
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.weight: Theme.monoWeightRegular
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.primary
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: actionList.currentIndex = index
                            onClicked: {
                                Quickshell.execDetached(modelData.cmd);
                                root.open = false;
                            }
                        }
                    }
                }

                // mode B: "@" active hyprland window switcher
                ListView {
                    id: winList
                    anchors.fill: parent
                    clip: true
                    spacing: 5
                    visible: root.isWindowMode && !root.isActionMode
                    model: root.filteredWindows

                    delegate: Rectangle {
                        id: winDel
                        required property var modelData
                        required property int index
                        readonly property bool isSelected: winList.currentIndex === index
                        readonly property string winClass: modelData.lastIpcObject?.class || modelData.lastIpcObject?.initialClass || "app"
                        readonly property string wsName: modelData.workspace?.name || String(modelData.lastIpcObject?.workspace?.id ?? "")

                        readonly property int winR: root.isSharp ? 0 : (isSelected ? Theme.radiusLg : Theme.radiusMd)
                        width: winList.width
                        height: 52
                        radius: winR
                        color: isSelected
                            ? Theme.blend(Theme.tonalSurface(2), Theme.primary, 0.16)
                            : (winMouse.containsMouse ? (Theme.isGlass ? Theme.widgetHover : Theme.tonalSurface(2)) : "transparent")
                        border.color: isSelected
                            ? Theme.alpha(Theme.primary, 0.55)
                            : (winMouse.containsMouse ? Theme.alpha(Theme.primary, 0.25) : (Theme.isOutlined ? Theme.cardBorder : "transparent"))
                        border.width: (isSelected || winMouse.containsMouse || Theme.isOutlined) ? 1 : 0

                        Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 12

                            Rectangle {
                                id: winIconBox
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 32
                                radius: root.isSharp ? 0 : Math.min(16, Math.max(Theme.radiusSm, Theme.innerRadius(winDel.winR, 10)))
                                color: isSelected ? Theme.primary_overlay : (Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(2))
                                readonly property string iconSrc: Theme.resolveAppIcon(winDel.winClass)

                                Loader {
                                    anchors.centerIn: parent
                                    active: winIconBox.iconSrc !== ""
                                    sourceComponent: IconImage {
                                        width: 22; height: 22
                                        source: winIconBox.iconSrc
                                    }
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                Text {
                                    text: root.fmtText(winDel.modelData.title || winDel.winClass)
                                    textFormat: Text.PlainText
                                    font.family: Theme.fontDisplay
                                    font.variableAxes: Theme.displayAxes
                                    font.pixelSize: Theme.fontSizeSm
                                    font.weight: winDel.isSelected ? Theme.fontWeightBold : Theme.fontWeightDemiBold
                                    color: winDel.isSelected ? Theme.primary : Theme.textPrimary
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                Text {
                                    text: root.fmtText(winDel.winClass)
                                    textFormat: Text.PlainText
                                    font.family: Theme.fontMono
                                    font.variableAxes: Theme.monoAxes
                                    font.weight: Theme.monoWeightRegular
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.textSecondary
                                }
                            }

                            Rectangle {
                                visible: winDel.wsName !== ""
                                height: 20
                                implicitWidth: wsTxt.implicitWidth + 12
                                radius: root.isSharp ? 0 : 10
                                color: Theme.primary_overlay

                                Text {
                                    id: wsTxt
                                    anchors.centerIn: parent
                                    text: root.fmtText("ws " + winDel.wsName)
                                    textFormat: Text.PlainText
                                    font.family: Theme.fontMono
                                    font.variableAxes: Theme.monoAxes
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Theme.monoWeightBold
                                    color: Theme.primary
                                }
                            }
                        }

                        MouseArea {
                            id: winMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: winList.currentIndex = index
                            onClicked: root.focusHyprlandWindow(modelData)
                        }
                    }
                }

                // mode C1: Expressive List View
                ListView {
                    id: appList
                    anchors.fill: parent
                    anchors.rightMargin: 6
                    clip: true
                    spacing: 5
                    boundsBehavior: Flickable.StopAtBounds
                    keyNavigationWraps: true
                    visible: !root.isWindowMode && !root.isActionMode && !root.gridViewMode && appList.count > 0

                    model: ScriptModel {
                        objectProp: "id"
                        values: root.filteredApps
                    }

                    delegate: AppLauncherListRow {
                        width: appList.width
                        isSelected: appList.currentIndex === index
                        isPinned: root.isAppPinned(modelData)
                        useCount: root.getAppUsageCount(modelData)
                        rowHeightPx: root.rowHeightPx
                        rowDensity: root.rowDensity
                        subtitleMode: root.subtitleMode
                        textCase: root.textCase
                        iconSource: root.resolveIconSource(modelData)
                        appCategories: LHelpers.getAppCategories(modelData, Settings?.launcherCustomCategories ?? [], root.textCase, (k) => root.resolveCategoryIcon(k), ConfFmt.normalizeTagColor)
                        onHoveredIndex: (idx) => appList.currentIndex = idx
                        onLaunchRequested: (idx, app, forceTerm) => {
                            appList.currentIndex = idx;
                            root.executeApp(app, forceTerm, false);
                        }
                        onActionsRequested: (app) => root.categoryAssignApp = app
                        onPinToggleRequested: (app) => root.togglePinApp(app)
                        onRefocusSearchRequested: searchInput.forceActiveFocus()
                    }
                }

                // mode C2: Bento Icon Grid View (user-configurable 3, 4, or 5 columns)
                GridView {
                    id: appGrid
                    anchors.fill: parent
                    anchors.rightMargin: 6
                    clip: true
                    cellWidth: Math.floor(width / Math.max(3, root.gridColumns))
                    cellHeight: 96
                    boundsBehavior: Flickable.StopAtBounds
                    keyNavigationWraps: true
                    visible: !root.isWindowMode && !root.isActionMode && root.gridViewMode && appGrid.count > 0

                    model: ScriptModel {
                        objectProp: "id"
                        values: root.filteredApps
                    }

                    delegate: AppLauncherGridCell {
                        width: appGrid.cellWidth
                        height: appGrid.cellHeight
                        isSelected: appGrid.currentIndex === index
                        isPinned: root.isAppPinned(modelData)
                        textCase: root.textCase
                        iconSource: root.resolveIconSource(modelData)
                        onHoveredIndex: (idx) => appGrid.currentIndex = idx
                        onLaunchRequested: (idx, app, forceTerm) => {
                            appGrid.currentIndex = idx;
                            root.executeApp(app, forceTerm, false);
                        }
                        onActionsRequested: (app) => root.categoryAssignApp = app
                        onPinToggleRequested: (app) => root.togglePinApp(app)
                    }
                }

                // sleek scrollbar indicator
                Rectangle {
                    readonly property Flickable activeFlick: root.isActionMode
                        ? actionList
                        : (root.isWindowMode ? winList : (root.gridViewMode ? appGrid : appList))
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.topMargin: 4
                    anchors.bottomMargin: 4
                    width: 3
                    radius: root.isSharp ? 0 : 2
                    color: "transparent"
                    visible: activeFlick.visible && activeFlick.visibleArea.heightRatio < 1.0

                    Rectangle {
                        width: parent.width
                        readonly property real trackH: parent.height
                        readonly property real thumbH: Math.max(24, Math.min(trackH, parent.activeFlick.visibleArea.heightRatio * trackH))
                        height: thumbH
                        y: Math.max(0, Math.min(trackH - thumbH, parent.activeFlick.visibleArea.yPosition * trackH))
                        radius: root.isSharp ? 0 : 2
                        color: Theme.primary
                        opacity: 0.7
                    }
                }

                // empty state card
                Rectangle {
                    anchors.fill: parent
                    visible: !root.isActionMode && !root.isWindowMode && root.filteredApps.length === 0 && root.calcResult === null && !queryCards.cmdCardVisible
                    radius: root.isSharp ? 0 : Theme.radiusLg
                    color: Theme.isGlass ? Theme.cardBg : Theme.tonalSurface(1)
                    border.color: Theme.isOutlined ? Theme.cardBorder : "transparent"
                    border.width: Theme.isOutlined ? 1 : 0

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 8

                        Text {
                            text: Theme.iconSet === "kaomoji" ? Theme.kaoShrug : Theme.iconSearch
                            font.family: Theme.fontIcon
                            font.variableAxes: Theme.iconAxes
                            font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeLg : Theme.fontSizeTitle
                            color: Theme.textSecondary
                            Layout.alignment: Qt.AlignHCenter
                        }

                        Text {
                            text: root.fmtText(root.activeCategory !== "all" ? "no apps in this category" : "no matching applications")
                            font.family: Theme.fontDisplay
                            font.variableAxes: Theme.displayAxes
                            font.pixelSize: Theme.fontSizeSm
                            font.weight: Theme.fontWeightBold
                            color: Theme.textPrimary
                            Layout.alignment: Qt.AlignHCenter
                        }

                        Text {
                            text: root.fmtText("tip: prefix > for zsh, @ for windows, : for actions, ? for web")
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.weight: Theme.fontWeightRegular
                            font.pixelSize: Theme.fontSizeXs
                            color: Theme.textSecondary
                            Layout.alignment: Qt.AlignHCenter
                        }
                    }
                }
            }

            // sleek bottom keybind hint bar
            Rectangle {
                visible: !root.showCategoryManager
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                radius: root.isSharp ? 0 : 14
                color: Theme.isGlass ? Theme.pillBg : Theme.tonalSurface(1)
                border.color: Theme.isOutlined ? Theme.pillBorder : "transparent"
                border.width: Theme.isOutlined ? 1 : 0

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 4
                    anchors.rightMargin: 10
                    spacing: 8

                    Rectangle {
                        height: 20
                        implicitWidth: countTxt.implicitWidth + 14
                        radius: root.isSharp ? 0 : 10
                        color: Theme.primary_overlay

                        Text {
                            id: countTxt
                            anchors.centerIn: parent
                            text: root.fmtText(
                                root.isWindowMode
                                    ? (root.filteredWindows.length + " windows")
                                    : (root.isActionMode
                                        ? (root.filteredQuickActions.length + " actions")
                                        : (root.filteredApps.length + " apps"))
                            )
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Theme.monoWeightBold
                            color: Theme.primary
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Row {
                        spacing: 8

                        Repeater {
                            model: [
                                { k: "↵", l: "open" },
                                { k: "⇧↵", l: "tty" },
                                { k: "alt+↵", l: "actions" },
                                { k: "^p", l: "pin" }
                            ]
                            delegate: Row {
                                required property var modelData
                                spacing: 4
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    height: 17
                                    implicitWidth: keyCapTxt.implicitWidth + 8
                                    radius: root.isSharp ? 0 : 5
                                    color: Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(3)
                                    Text {
                                        id: keyCapTxt
                                        anchors.centerIn: parent
                                        text: root.fmtText(modelData.k)
                                        font.family: Theme.fontMono
                                        font.variableAxes: Theme.monoAxes
                                        font.pixelSize: Math.max(8, Theme.fontSizeXs - 1)
                                        font.weight: Theme.monoWeightBold
                                        color: Theme.textPrimary
                                    }
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.fmtText(modelData.l)
                                    font.family: Theme.fontMono
                                    font.variableAxes: Theme.monoAxes
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.textSecondary
                                }
                            }
                        }
                    }
                }
            }

            AppLauncherCategoryManager {
                visible: root.showCategoryManager
                textCase: root.textCase
                activeManagingCatId: root.activeManagingCatId
                availableIcons: root.availableIcons
                onManagingCatChanged: (catId) => root.activeManagingCatId = catId
                onBackRequested: {
                    if (root.activeManagingCatId !== "") {
                        root.activeManagingCatId = "";
                    } else {
                        root.showCategoryManager = false;
                    }
                }
                onDoneRequested: {
                    root.activeManagingCatId = "";
                    root.showCategoryManager = false;
                    searchInput.forceActiveFocus();
                }
            }
        }

        AppLauncherActionSheet {
            targetApp: root.categoryAssignApp
            iconSource: root.categoryAssignApp ? root.resolveIconSource(root.categoryAssignApp) : ""
            isPinned: root.isAppPinned(root.categoryAssignApp)
            textCase: root.textCase
            availableIcons: root.availableIcons
            onCloseRequested: {
                root.categoryAssignApp = null;
                searchInput.forceActiveFocus();
            }
            onLaunchRequested: (app, forceTerm, useDgpu) => {
                root.categoryAssignApp = null;
                root.executeApp(app, forceTerm, useDgpu);
            }
            onCopyCmdRequested: (cmdStr) => {
                Quickshell.execDetached(["wl-copy", "--", cmdStr]);
                root.categoryAssignApp = null;
            }
            onPinToggleRequested: (app) => root.togglePinApp(app)
            onDesktopActionExecuted: {
                root.categoryAssignApp = null;
                root.open = false;
            }
        }
    }
}
