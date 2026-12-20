// PresetService.qml
pragma Singleton
import QtQuick
import ".."
import "../theme/confFormat.mjs" as ConfFmt
import "../theme/styleEngine.mjs" as StyleEngine
import Quickshell
import Quickshell.Io

QtObject {
    id: root

    readonly property string catalogPath: decodeURIComponent(Qt.resolvedUrl("../presets/catalog.conf").toString().replace(/^file:\/\//, ""))
    readonly property string presetsDir: decodeURIComponent(Qt.resolvedUrl("../presets").toString().replace(/^file:\/\//, ""))
    readonly property string writeScript: decodeURIComponent(Qt.resolvedUrl("../scripts/write-file.zsh").toString().replace(/^file:\/\//, ""))
    readonly property string presetsScript: decodeURIComponent(Qt.resolvedUrl("../scripts/presets.py").toString().replace(/^file:\/\//, ""))
    readonly property string stateQuickshellDir: {
        let xdgState = Quickshell.env("XDG_STATE_HOME");
        let base = (xdgState && xdgState.trim() !== "") ? xdgState.trim() : (Quickshell.env("HOME") + "/.local/state");
        return base + "/quickshell";
    }
    readonly property string userPresetsDir: stateQuickshellDir + "/presets"
    readonly property string shellPresetsDir: stateQuickshellDir + "/shell_presets"
    readonly property string lockPresetsDir: stateQuickshellDir + "/lock_presets"

    readonly property var _builtinIds: ["solid", "glass", "frosted", "translucent", "tinted", "outlined", "oled", "monochrome", "islands"]
    readonly property var _builtinLockPresets: [
        { id: "expressive", name: "expressive", desc: "stacked display clock, squircle cards, ambient orbs", isBuiltin: true },
        { id: "cards",      name: "cards",      desc: "split clock card, dot backdrop, zoom-snap transition", isBuiltin: true },
        { id: "editorial",  name: "editorial",  desc: "serif left-aligned editorial stack with pill shapes", isBuiltin: true },
        { id: "cyber",      name: "cyber",      desc: "digital mono grid backdrop with sharp brutalist cuts", isBuiltin: true },
        { id: "minimal",    name: "minimal",    desc: "clean sans top dock without orbs or visual noise", isBuiltin: true }
    ]
    readonly property var _builtinShellPresets: [
        {
            id: "delirium_glass",
            name: "delirium glass",
            desc: "floating glass clusters, snappy animations, expressive lockscreen",
            summary: "glass · snappy · expressive",
            isBuiltin: true,
            lockPreset: "expressive",
            raw: 'barPosition="top"\nbarFloating=true\nbarMargin=8\nbarHeight=34\nbarOpacity=1\nbarStyle="glass"\nbarGrouping="clusters"\nbarWidgetChrome="grouped"\nbarDividers="dot"\nbarIslandMode=true\nscreenBorderWidth=0\nscreenCornerRadius=16\ncornerStyle="cubic"\nscoopRadius=16\nscoopBorderEnabled=true\nscoopBorderWidth=1\nscoopBorderColor="auto"\nwidgetRadius=10\npopupRadius=18\npopupOpacity=0.92\npopupBorderWidth=1\ncardOpacity=0.88\nsurfaceOpacity=0.92\nadaptiveTransparency=true\nanimSpeed="snappy"\nanimCurve="cubic"\nflavorMode="delirium"\nvibeStyle="icon"\n'
        },
        {
            id: "terminal_sharp",
            name: "terminal sharp",
            desc: "outlined high-contrast dock, crisp mono edges, cyber lockscreen",
            summary: "outlined · hyper · cyber",
            isBuiltin: true,
            lockPreset: "cyber",
            raw: 'barPosition="top"\nbarFloating=false\nbarMargin=0\nbarHeight=32\nbarOpacity=1\nbarStyle="outlined"\nbarGrouping="clusters"\nbarWidgetChrome="underline"\nbarDividers="line"\nbarIslandMode=false\nscreenBorderWidth=2\nscreenCornerRadius=0\ncornerStyle="sharp"\nscoopRadius=0\nscoopBorderEnabled=true\nscoopBorderWidth=2\nscoopBorderColor="accent"\nwidgetRadius=4\npopupRadius=8\npopupOpacity=0.98\npopupBorderWidth=1\ncardOpacity=0.96\nsurfaceOpacity=1\nadaptiveTransparency=false\nanimSpeed="hyper"\nanimCurve="snappy"\nflavorMode="actions"\nvibeStyle="kaomoji"\n'
        },
        {
            id: "daylight_editorial",
            name: "daylight editorial",
            desc: "frosted chill surfaces, light mode, serif editorial lockscreen",
            summary: "frosted · chill · editorial",
            isBuiltin: true,
            lockPreset: "editorial",
            raw: 'barPosition="top"\nbarFloating=false\nbarMargin=0\nbarHeight=36\nbarOpacity=1\nbarStyle="frosted"\nbarGrouping="zones"\nbarWidgetChrome="pills"\nbarDividers="none"\nbarIslandMode=false\nscreenBorderWidth=0\nscreenCornerRadius=18\ncornerStyle="continuous-bezier"\nscoopRadius=18\nscoopBorderEnabled=false\nscoopBorderWidth=1\nscoopBorderColor="auto"\nwidgetRadius=12\npopupRadius=20\npopupOpacity=0.96\npopupBorderWidth=1\ncardOpacity=0.92\nsurfaceOpacity=0.95\nadaptiveTransparency=true\nmatugenMode="light"\nanimSpeed="chill"\nanimCurve="smooth"\nflavorMode="quotes"\n'
        }
    ]

    property var catalog: ({})
    property var blockMap: ({})
    property var availablePresets: [
        { id: "solid",       name: "solid",       desc: "docked opaque clusters with continuous bar scoops",        barStyle: "solid",       barFloating: false, barGrouping: "clusters", barWidgetChrome: "grouped",   isBuiltin: true },
        { id: "glass",       name: "glass",       desc: "floating smoked glass clusters with dot dividers",         barStyle: "glass",       barFloating: true,  barGrouping: "clusters", barWidgetChrome: "grouped",   isBuiltin: true },
        { id: "frosted",     name: "frosted",     desc: "docked higher-density frosted zone pills",                 barStyle: "frosted",     barFloating: false, barGrouping: "zones",    barWidgetChrome: "pills",     isBuiltin: true },
        { id: "translucent", name: "translucent", desc: "slim floating translucent strip with borderless widgets",  barStyle: "translucent", barFloating: true,  barGrouping: "none",     barWidgetChrome: "ghost",     isBuiltin: true },
        { id: "tinted",      name: "tinted",      desc: "floating accent-washed zones with full-pill buttons",      barStyle: "tinted",      barFloating: true,  barGrouping: "zones",    barWidgetChrome: "pills",     isBuiltin: true },
        { id: "outlined",    name: "outlined",    desc: "crisp docked high-contrast frame with underline indicators",barStyle: "outlined",    barFloating: false, barGrouping: "clusters", barWidgetChrome: "underline", isBuiltin: true },
        { id: "oled",        name: "oled",        desc: "deep matugen-tinted low-luminance dock with ghost controls", barStyle: "oled",        barFloating: false, barGrouping: "none",     barWidgetChrome: "ghost",     isBuiltin: true },
        { id: "monochrome",  name: "monochrome",  desc: "flat tonal dock with subtle underline indicators",         barStyle: "monochrome",  barFloating: false, barGrouping: "clusters", barWidgetChrome: "underline", isBuiltin: true },
        { id: "islands",     name: "islands",     desc: "detached zone capsules with wide floating spacing",        barStyle: "islands",     barFloating: true,  barGrouping: "zones",    barWidgetChrome: "grouped",   isBuiltin: true }
    ]
    property var presetDataMap: ({})
    property string activePresetName: "custom"
    property bool _applyingPreset: false

    property var shellPresets: _builtinShellPresets.map(p => ({ id: p.id, name: p.name, desc: p.desc, summary: p.summary, isBuiltin: true }))
    property var shellPresetDataMap: ({})
    property string activeShellPresetName: "custom"
    property bool _applyingShellPreset: false

    property var lockPresets: _builtinLockPresets.slice()
    property var lockPresetDataMap: ({})
    property string activeLockPresetName: "custom"
    property bool _applyingLockPreset: false
    property var _lockCaptureFn: null
    property var _lockApplyFn: null

    function registerLockHandlers(captureFn, applyFn) {
        root._lockCaptureFn = captureFn;
        root._lockApplyFn = applyFn;
    }

    function markLockCustom() {
        if (!root._applyingLockPreset && root.activeLockPresetName !== "custom") {
            root.activeLockPresetName = "custom";
        }
    }

    function markShellCustom() {
        if (!root._applyingShellPreset && !root._applyingPreset && root.activeShellPresetName !== "custom") {
            root.activeShellPresetName = "custom";
        }
    }

    function _slugifyName(rawName, builtinIds) {
        let display = String(rawName || "").trim();
        if (!display) return null;
        let slug = display.toLowerCase().replace(/[^a-z0-9_-]+/g, "_").replace(/^[._-]+|[._-]+$/g, "");
        if (!slug) slug = "preset_" + Math.floor(Date.now() / 1000);
        if (builtinIds && builtinIds.indexOf(slug) !== -1) {
            slug = slug + "_custom";
        }
        return {
            slug: slug,
            safeName: display.replace(/["\n\r]/g, "")
        };
    }

    function markCustomIfManual() {
        if (!root._applyingPreset && root.activePresetName !== "custom") {
            root.activePresetName = "custom";
        }
    }

    // Dynamic Theme category accent colors
    function getCategoryColor(category) {
        if (typeof Theme !== "undefined" && Theme) {
            switch (category) {
                case "navigation": return Theme.primary;
                case "status":     return Theme.secondary;
                case "island":     return Theme.tertiary;
                case "system":     return Theme.primary;
                case "controls":   return Theme.secondary;
                case "sensors":    return Theme.tertiary;
                case "audio":      return Theme.primary;
                case "tools":      return Theme.secondary;
                default:           return Theme.primary;
            }
        }
        return "#a8d292";
    }

    function resolveBlockIcon(iconOrKey, blockId) {
        if (typeof Theme === "undefined" || !Theme) return "\uE9B0";
        const table = {
            workspaces: Theme.iconWorkspaces,
            layout: Theme.iconGrid,
            grid: Theme.iconGrid,
            windowTitle: Theme.iconSparkles,
            sparkles: Theme.iconSparkles,
            clock: Theme.iconClock,
            quickSettings: Theme.iconSettings,
            settings: Theme.iconSettings,
            battery: Theme.iconBatFull,
            batFull: Theme.iconBatFull,
            network: Theme.iconWifi,
            wifi: Theme.iconWifi,
            bluetooth: Theme.iconBluetooth,
            volume: Theme.iconVolHigh,
            volHigh: Theme.iconVolHigh,
            media: Theme.iconMusic,
            music: Theme.iconMusic,
            clipboard: Theme.iconClipboard,
            quickNotes: Theme.iconEdit,
            edit: Theme.iconEdit,
            idleInhibitor: Theme.iconCoffee,
            coffee: Theme.iconCoffee,
            notifications: Theme.iconBell,
            bell: Theme.iconBell,
            systemTray: Theme.iconTray,
            tray: Theme.iconTray,
            powerMenu: Theme.iconPower,
            power: Theme.iconPower,
            launcher: Theme.iconDistro,
            distro: Theme.iconDistro,
            wallpaper: Theme.iconWallpaper,
            screenCapture: Theme.iconCamera,
            camera: Theme.iconCamera
        };
        return table[iconOrKey] ?? table[blockId] ?? iconOrKey ?? Theme.iconGrid;
    }

    function getBlockInfo(blockId) {
        if (!blockId) return null;
        let b = root.blockMap[blockId];
        if (b) {
            return {
                id: b.id,
                type: b.type,
                category: b.category,
                name: b.name,
                icon: resolveBlockIcon(b.icon, b.id),
                desc: b.desc,
                color: b.color
            };
        }
        return {
            id: blockId,
            type: "widget",
            category: "tools",
            name: blockId,
            icon: resolveBlockIcon("", blockId),
            desc: "custom widget",
            color: root.getCategoryColor("tools")
        };
    }

    property FileView catalogFile: FileView {
        path: root.catalogPath
        blockLoading: true
        watchChanges: true
        printErrors: false
        onLoaded: root.loadCatalog()
    }

    function parseConf(str) {
        if (!str || str.trim() === "") return {};
        let lines = str.split("\n");
        let data = {};
        for (let i = 0; i < lines.length; i++) {
            let line = lines[i].trim();
            if (line === "" || line.startsWith("#")) continue;
            let eqIdx = line.indexOf("=");
            if (eqIdx !== -1) {
                let key = line.substring(0, eqIdx).trim();
                let val = line.substring(eqIdx + 1).trim();
                if ((val.startsWith('"') && val.endsWith('"')) || (val.startsWith("'") && val.endsWith("'"))) {
                    val = val.substring(1, val.length - 1);
                }
                if (val === "true") {
                    val = true;
                } else if (val === "false") {
                    val = false;
                } else if (/^-?\d+(\.\d+)?$/.test(val)) {
                    val = Number(val);
                } else if (key === "barModulesLeft" || key === "barModulesCenter" || key === "barModulesRight") {
                    val = ConfFmt.parseList(val);
                }
                data[key] = val;
            }
        }
        return data;
    }

    function loadCatalog() {
        try {
            let str = catalogFile.text();
            if (!str || str.trim() === "") return;

            let lines = str.split("\n");
            let map = {};
            for (let i = 0; i < lines.length; i++) {
                let line = lines[i].trim();
                if (line === "" || line.startsWith("#")) continue;
                let eqIdx = line.indexOf("=");
                if (eqIdx !== -1) {
                    let fullKey = line.substring(0, eqIdx).trim();
                    let val = line.substring(eqIdx + 1).trim();
                    if ((val.startsWith('"') && val.endsWith('"')) || (val.startsWith("'") && val.endsWith("'"))) {
                        val = val.substring(1, val.length - 1);
                    }
                    let dotIdx = fullKey.indexOf(".");
                    if (dotIdx !== -1) {
                        let id = fullKey.substring(0, dotIdx);
                        let prop = fullKey.substring(dotIdx + 1);
                        if (!map[id]) {
                            map[id] = { id: id, type: "widget", category: "tools", name: id, icon: "\uE9B0", desc: "" };
                        }
                        map[id][prop] = val;
                    }
                }
            }
            for (let id in map) {
                map[id].color = root.getCategoryColor(map[id].category || "tools");
            }
            root.blockMap = map;
        } catch (e) {
            console.warn("PresetService: failed to parse catalog: " + e);
        }
    }

    property Process listProc: Process {
        command: ["python3", root.presetsScript, "list", root.presetsDir, root.userPresetsDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const rawOut = text || "";
                const recs = ConfFmt.parseRecords(rawOut, "preset");
                if (!recs || recs.length === 0) return;

                let list = [];
                let dataMap = {};
                for (let i = 0; i < recs.length; i++) {
                    const r = recs[i];
                    if (!r || !r.id) continue;
                    const parsed = root.parseConf(r.raw || "");
                    dataMap[r.id] = parsed;
                    list.push({
                        id: r.id,
                        name: r.name || r.id,
                        desc: r.desc || "",
                        barStyle: StyleEngine.normalizeBarStyle(r.barStyle || parsed.barStyle || "solid"),
                        barFloating: r.barFloating === "true" || parsed.barFloating === true,
                        barGrouping: r.barGrouping || parsed.barGrouping || "clusters",
                        barWidgetChrome: r.barWidgetChrome || parsed.barWidgetChrome || "grouped",
                        cornerStyle: r.cornerStyle || parsed.cornerStyle || "continuous-bezier",
                        isBuiltin: r.isBuiltin === "true"
                    });
                }
                root.presetDataMap = dataMap;
                root.availablePresets = list;
            }
        }
    }

    property Process deleteProc: Process {
        onExited: root.refreshPresets()
    }

    property Process shellListProc: Process {
        command: ["python3", root.presetsScript, "list-dir", root.shellPresetsDir, "shellpreset", "saved shell preset"]
        stdout: StdioCollector {
            onStreamFinished: {
                const recs = ConfFmt.parseRecords(text || "", "shellpreset");
                let list = root._builtinShellPresets.map(p => ({ id: p.id, name: p.name, desc: p.desc, summary: p.summary, isBuiltin: true }));
                let dataMap = {};
                for (let i = 0; i < root._builtinShellPresets.length; i++) {
                    const b = root._builtinShellPresets[i];
                    dataMap[b.id] = b;
                }
                if (recs && recs.length > 0) {
                    for (let i = 0; i < recs.length; i++) {
                        const r = recs[i];
                        if (!r || !r.id) continue;
                        dataMap[r.id] = { id: r.id, name: r.name || r.id, desc: r.desc || "saved shell preset", summary: r.summary || "", raw: r.raw || "", isBuiltin: false };
                        list.push({ id: r.id, name: r.name || r.id, desc: r.desc || "saved shell preset", summary: r.summary || "", isBuiltin: false });
                    }
                }
                root.shellPresetDataMap = dataMap;
                root.shellPresets = list;
            }
        }
    }

    property Process lockListProc: Process {
        command: ["python3", root.presetsScript, "list-dir", root.lockPresetsDir, "lockpreset", "saved lockscreen preset"]
        stdout: StdioCollector {
            onStreamFinished: {
                const recs = ConfFmt.parseRecords(text || "", "lockpreset");
                let list = root._builtinLockPresets.slice();
                let dataMap = {};
                if (recs && recs.length > 0) {
                    for (let i = 0; i < recs.length; i++) {
                        const r = recs[i];
                        if (!r || !r.id) continue;
                        dataMap[r.id] = r.raw || "";
                        list.push({ id: r.id, name: r.name || r.id, desc: r.desc || "saved lockscreen preset", isBuiltin: false });
                    }
                }
                root.lockPresetDataMap = dataMap;
                root.lockPresets = list;
            }
        }
    }

    property Process lockDeleteProc: Process {
        onExited: root.refreshLockPresets()
    }

    property Process shellDeleteProc: Process {
        onExited: root.refreshShellPresets()
    }

    function resolvePresetId(presetId) {
        return String(presetId || "").trim().toLowerCase();
    }

    function getPresetData(presetId) {
        let id = resolvePresetId(presetId);
        if (root.presetDataMap && root.presetDataMap[id]) {
            return root.presetDataMap[id];
        }
        return null;
    }

    function refreshPresets() {
        if (listProc.running) listProc.running = false;
        listProc.running = true;
    }

    function refreshShellPresets() {
        if (shellListProc.running) shellListProc.running = false;
        shellListProc.running = true;
    }

    function refreshLockPresets() {
        if (lockListProc.running) lockListProc.running = false;
        lockListProc.running = true;
    }

    function applyPresetById(presetId) {
        let id = resolvePresetId(presetId);
        let data = getPresetData(id);
        if (data) {
            applyPreset(data, id);
            return true;
        }
        return false;
    }

    function applyPreset(presetData, presetName) {
        if (!presetData || typeof Settings === "undefined" || !Settings) return false;

        root._applyingPreset = true;
        try {
            if (presetData.barPosition !== undefined) Settings.barPosition = presetData.barPosition;
            if (presetData.barFloating !== undefined) Settings.barFloating = Boolean(presetData.barFloating);
            if (presetData.barMargin !== undefined) Settings.barMargin = Number(presetData.barMargin);
            if (presetData.barHeight !== undefined) Settings.barHeight = Number(presetData.barHeight);
            if (presetData.barRadius !== undefined) Settings.barRadius = Number(presetData.barRadius);
            if (presetData.barOpacity !== undefined) Settings.barOpacity = Number(presetData.barOpacity);
            if (presetData.barStyle !== undefined) Settings.barStyle = StyleEngine.normalizeBarStyle(presetData.barStyle);
            if (presetData.barGrouping !== undefined) Settings.barGrouping = presetData.barGrouping;
            if (presetData.barWidgetChrome !== undefined) Settings.barWidgetChrome = presetData.barWidgetChrome;
            if (presetData.barDividers !== undefined) Settings.barDividers = presetData.barDividers;
            if (presetData.barIslandMode !== undefined) Settings.barIslandMode = Boolean(presetData.barIslandMode);
            if (presetData.bentoGap !== undefined) Settings.bentoGap = Number(presetData.bentoGap);
            if (presetData.bentoHoverLift !== undefined) Settings.bentoHoverLift = Boolean(presetData.bentoHoverLift);
            if (presetData.barModulesLeft !== undefined) Settings.barModulesLeft = Settings.normalizeZoneList(ConfFmt.parseList(presetData.barModulesLeft), false);
            if (presetData.barModulesCenter !== undefined) Settings.barModulesCenter = Settings.normalizeZoneList(ConfFmt.parseList(presetData.barModulesCenter), true);
            if (presetData.barModulesRight !== undefined) Settings.barModulesRight = Settings.normalizeZoneList(ConfFmt.parseList(presetData.barModulesRight), false);
            if (presetData.cornerStyle !== undefined) Settings.cornerStyle = presetData.cornerStyle;
            if (presetData.scoopRadius !== undefined) Settings.scoopRadius = Number(presetData.scoopRadius);
            if (presetData.scoopTension !== undefined) Settings.scoopTension = Number(presetData.scoopTension);
            if (presetData.cornerSmoothing !== undefined) Settings.cornerSmoothing = Number(presetData.cornerSmoothing);
            if (presetData.cornerFillets !== undefined) Settings.cornerFillets = Boolean(presetData.cornerFillets);
            if (presetData.scoopBorderEnabled !== undefined) Settings.scoopBorderEnabled = Boolean(presetData.scoopBorderEnabled);
            if (presetData.scoopBorderWidth !== undefined) Settings.scoopBorderWidth = Number(presetData.scoopBorderWidth);
            if (presetData.scoopBorderColor !== undefined) Settings.scoopBorderColor = presetData.scoopBorderColor;
            if (presetData.screenCornerRadius !== undefined) Settings.screenCornerRadius = Number(presetData.screenCornerRadius);
            if (presetData.screenBorderWidth !== undefined) Settings.screenBorderWidth = Number(presetData.screenBorderWidth);
            if (presetData.widgetRadius !== undefined) Settings.widgetRadius = Number(presetData.widgetRadius);
            if (presetData.widgetSpacing !== undefined) Settings.widgetSpacing = Number(presetData.widgetSpacing);
            if (presetData.widgetPaddingH !== undefined) Settings.widgetPaddingH = Number(presetData.widgetPaddingH);
            if (presetData.widgetPaddingV !== undefined) Settings.widgetPaddingV = Number(presetData.widgetPaddingV);
            if (presetData.paddingScale !== undefined) Settings.paddingScale = presetData.paddingScale;

            if (presetName) root.activePresetName = presetName;
            if (Settings.save) Settings.save();
        } finally {
            root._applyingPreset = false;
        }
        return true;
    }

    function exportCurrentAsPreset(rawName, customDesc) {
        let display = String(rawName || "").trim();
        if (!display) return false;

        let slug = display.toLowerCase().replace(/[^a-z0-9_-]+/g, "_").replace(/^[._-]+|[._-]+$/g, "");
        if (!slug) slug = "preset_" + Math.floor(Date.now() / 1000);
        if (root._builtinIds.indexOf(slug) !== -1) {
            slug = slug + "_custom";
        }

        let safeName = display.replace(/["\n\r]/g, "");
        let mat = StyleEngine.normalizeBarStyle(Settings?.barStyle ?? "solid");
        let grp = Settings?.barGrouping ?? "clusters";
        let floating = Boolean(Settings?.barFloating ?? false);
        let autoDesc = (customDesc && String(customDesc).trim() !== "")
            ? String(customDesc).trim().replace(/["\n\r]/g, "")
            : (mat + " · " + (floating ? "floating" : "docked") + " · " + grp);

        let lines = [
            'name="' + safeName + '"',
            'desc="' + autoDesc + '"',
            'barPosition="' + (Settings?.barPosition ?? "top") + '"',
            'barFloating=' + floating,
            'barMargin=' + (Settings?.barMargin ?? 0),
            'barHeight=' + (Settings?.barHeight ?? 34),
            'barRadius=' + (Settings?.barRadius ?? 0),
            'barOpacity=' + (Settings?.barOpacity ?? 1.0),
            'barStyle="' + mat + '"',
            'barGrouping="' + grp + '"',
            'barWidgetChrome="' + (Settings?.barWidgetChrome ?? "grouped") + '"',
            'barDividers="' + (Settings?.barDividers ?? "line") + '"',
            'barIslandMode=' + (Settings?.barIslandMode ?? true),
            'bentoGap=' + (Settings?.bentoGap ?? 8),
            'bentoHoverLift=' + (Settings?.bentoHoverLift ?? true),
            "barModulesLeft=" + ConfFmt.serializeList(Settings?.barModulesLeft ?? []),
            "barModulesCenter=" + ConfFmt.serializeList(Settings?.barModulesCenter ?? []),
            "barModulesRight=" + ConfFmt.serializeList(Settings?.barModulesRight ?? []),
            'cornerStyle="' + (Settings?.cornerStyle ?? "continuous-bezier") + '"',
            'scoopRadius=' + (Settings?.scoopRadius ?? 16),
            'scoopTension=' + (Settings?.scoopTension ?? 0.55228475),
            'cornerSmoothing=' + (Settings?.cornerSmoothing ?? 0.7),
            'cornerFillets=' + (Settings?.cornerFillets ?? true),
            'scoopBorderEnabled=' + (Settings?.scoopBorderEnabled ?? false),
            'scoopBorderWidth=' + (Settings?.scoopBorderWidth ?? 2),
            'scoopBorderColor="' + (Settings?.scoopBorderColor ?? "auto") + '"',
            'screenCornerRadius=' + (Settings?.screenCornerRadius ?? 16),
            'screenBorderWidth=' + (Settings?.screenBorderWidth ?? 0),
            'widgetRadius=' + (Settings?.widgetRadius ?? 8),
            'widgetSpacing=' + (Settings?.widgetSpacing ?? 4),
            'widgetPaddingH=' + (Settings?.widgetPaddingH ?? 8),
            'widgetPaddingV=' + (Settings?.widgetPaddingV ?? 4),
            'paddingScale="' + (Settings?.paddingScale ?? "cozy") + '"'
        ];
        let confStr = lines.join("\n") + "\n";
        let targetFile = root.userPresetsDir + "/" + slug + ".conf";

        let nextMap = Object.assign({}, root.presetDataMap);
        nextMap[slug] = parseConf(confStr);
        root.presetDataMap = nextMap;

        let nextList = (root.availablePresets || []).filter(p => p.id !== slug);
        nextList.push({
            id: slug,
            name: safeName,
            desc: autoDesc,
            barStyle: mat,
            barFloating: floating,
            barGrouping: grp,
            barWidgetChrome: Settings?.barWidgetChrome ?? "grouped",
            cornerStyle: Settings?.cornerStyle ?? "continuous-bezier",
            isBuiltin: false
        });
        root.availablePresets = nextList;
        root.activePresetName = slug;

        Quickshell.execDetached([
            root.writeScript,
            targetFile,
            confStr
        ]);
        refreshDelayTimer.restart();
        return true;
    }

    function saveLockPreset(rawName, customDesc) {
        if (typeof root._lockCaptureFn !== "function") return false;
        let meta = _slugifyName(rawName, ["expressive", "cards", "editorial", "cyber", "minimal"]);
        if (!meta) return false;

        let captured = root._lockCaptureFn() || [];
        let lockMap = ConfFmt.parseFlatConf(captured.join("\n"));
        let styleTxt = ConfFmt.unescapeField(lockMap.clockStyle || "inline");
        let posTxt = ConfFmt.unescapeField(lockMap.layoutPosition || "center");
        let desc = (customDesc && String(customDesc).trim() !== "")
            ? String(customDesc).trim().replace(/["\n\r]/g, "")
            : (styleTxt + " · " + posTxt);

        let lines = [
            'name="' + meta.safeName + '"',
            'desc="' + desc + '"'
        ].concat(captured.filter(l => l && !l.startsWith("#")));
        let confStr = lines.join("\n") + "\n";

        let nextMap = Object.assign({}, root.lockPresetDataMap);
        nextMap[meta.slug] = confStr;
        root.lockPresetDataMap = nextMap;

        let nextList = (root.lockPresets || []).filter(p => p.id !== meta.slug);
        nextList.push({ id: meta.slug, name: meta.safeName, desc: desc, isBuiltin: false });
        root.lockPresets = nextList;
        root.activeLockPresetName = meta.slug;

        Quickshell.execDetached([root.writeScript, root.lockPresetsDir + "/" + meta.slug + ".conf", confStr]);
        refreshLockDelayTimer.restart();
        return true;
    }

    function applyLockPresetById(presetId) {
        let rawId = String(presetId || "").trim();
        let id = rawId.toLowerCase();
        if (!id || typeof root._lockApplyFn !== "function") return false;
        root._applyingLockPreset = true;
        try {
            let builtin = root._builtinLockPresets.find(p => p.id === id);
            if (builtin) {
                root._lockApplyFn({ builtin: id }, id);
                root.activeLockPresetName = id;
                return true;
            }
            let raw = root.lockPresetDataMap ? (root.lockPresetDataMap[rawId] ?? root.lockPresetDataMap[id]) : "";
            if (!raw) return false;
            let parsed = ConfFmt.parseFlatConf(raw);
            delete parsed.name;
            delete parsed.desc;
            root._lockApplyFn(parsed, id);
            root.activeLockPresetName = id;
            return true;
        } finally {
            root._applyingLockPreset = false;
        }
    }

    function deleteLockPreset(presetId) {
        let id = String(presetId || "").trim();
        if (!id || root._builtinLockPresets.some(p => p.id === id)) return false;
        let nextMap = Object.assign({}, root.lockPresetDataMap);
        delete nextMap[id];
        root.lockPresetDataMap = nextMap;
        root.lockPresets = (root.lockPresets || []).filter(p => p.id !== id);
        if (root.activeLockPresetName === id) root.activeLockPresetName = "custom";
        if (lockDeleteProc.running) lockDeleteProc.running = false;
        lockDeleteProc.command = ["python3", root.presetsScript, "delete", root.lockPresetsDir, id];
        lockDeleteProc.running = true;
        return true;
    }

    function saveShellPreset(rawName, customDesc) {
        if (typeof Settings === "undefined" || !Settings || !Settings.exportPresetLines) return false;
        let meta = _slugifyName(rawName, root._builtinShellPresets.map(p => p.id));
        if (!meta) return false;

        let barMat = StyleEngine.normalizeBarStyle(Settings.barStyle ?? "solid");
        let fontTxt = (Settings.fontFamily || "noto sans").toLowerCase();
        let summary = barMat + " · " + fontTxt + " · " + (Settings.flavorMode || "actions");
        let desc = (customDesc && String(customDesc).trim() !== "")
            ? String(customDesc).trim().replace(/["\n\r]/g, "")
            : summary;

        let lines = [
            'name="' + meta.safeName + '"',
            'desc="' + desc + '"',
            'summary="' + summary + '"'
        ].concat(Settings.exportPresetLines());

        if (typeof root._lockCaptureFn === "function") {
            let lockLines = root._lockCaptureFn() || [];
            for (let i = 0; i < lockLines.length; i++) {
                let l = lockLines[i];
                if (l && !l.startsWith("#")) lines.push("lock." + l);
            }
        }

        let confStr = lines.join("\n") + "\n";
        let nextMap = Object.assign({}, root.shellPresetDataMap);
        nextMap[meta.slug] = { id: meta.slug, name: meta.safeName, desc: desc, summary: summary, raw: confStr, isBuiltin: false };
        root.shellPresetDataMap = nextMap;

        let nextList = (root.shellPresets || []).filter(p => p.id !== meta.slug);
        nextList.push({ id: meta.slug, name: meta.safeName, desc: desc, summary: summary, isBuiltin: false });
        root.shellPresets = nextList;
        root.activeShellPresetName = meta.slug;

        Quickshell.execDetached([root.writeScript, root.shellPresetsDir + "/" + meta.slug + ".conf", confStr]);
        refreshShellDelayTimer.restart();
        return true;
    }

    function applyShellPresetById(presetId) {
        let rawId = String(presetId || "").trim();
        let id = rawId.toLowerCase();
        let rec = (root.shellPresetDataMap && (root.shellPresetDataMap[rawId] ?? root.shellPresetDataMap[id]))
            ? (root.shellPresetDataMap[rawId] ?? root.shellPresetDataMap[id])
            : root._builtinShellPresets.find(p => p.id === id);
        if (!rec || typeof Settings === "undefined" || !Settings) return false;

        root._applyingShellPreset = true;
        try {
            let lines = String(rec.raw || "").split("\n");
            let settingsLines = [];
            let lockLines = [];
            for (let i = 0; i < lines.length; i++) {
                let line = lines[i].trim();
                if (!line || line.startsWith("#")) continue;
                if (line.startsWith("lock.")) {
                    lockLines.push(line.slice(5));
                } else if (!line.startsWith("name=") && !line.startsWith("desc=") && !line.startsWith("summary=")) {
                    settingsLines.push(line);
                }
            }
            Settings.applyPresetConf(settingsLines.join("\n"));

            if (rec.lockPreset) {
                applyLockPresetById(rec.lockPreset);
            } else if (lockLines.length > 0 && typeof root._lockApplyFn === "function") {
                root._applyingLockPreset = true;
                try {
                    let parsedLock = ConfFmt.parseFlatConf(lockLines.join("\n"));
                    root._lockApplyFn(parsedLock, id);
                    root.activeLockPresetName = id;
                } finally {
                    root._applyingLockPreset = false;
                }
            }
            root.activeShellPresetName = id;
            return true;
        } finally {
            root._applyingShellPreset = false;
        }
    }

    function deleteShellPreset(presetId) {
        let id = String(presetId || "").trim();
        if (!id || root._builtinShellPresets.some(p => p.id === id)) return false;
        let nextMap = Object.assign({}, root.shellPresetDataMap);
        delete nextMap[id];
        root.shellPresetDataMap = nextMap;
        root.shellPresets = (root.shellPresets || []).filter(p => p.id !== id);
        if (root.activeShellPresetName === id) root.activeShellPresetName = "custom";
        if (shellDeleteProc.running) shellDeleteProc.running = false;
        shellDeleteProc.command = ["python3", root.presetsScript, "delete", root.shellPresetsDir, id];
        shellDeleteProc.running = true;
        return true;
    }

    function deleteUserPreset(presetId) {
        let id = String(presetId || "").trim();
        if (!id || root._builtinIds.indexOf(id) !== -1) return false;

        let nextMap = Object.assign({}, root.presetDataMap);
        delete nextMap[id];
        root.presetDataMap = nextMap;
        root.availablePresets = (root.availablePresets || []).filter(p => p.id !== id);
        if (root.activePresetName === id) {
            root.activePresetName = "custom";
        }

        if (deleteProc.running) deleteProc.running = false;
        deleteProc.command = ["python3", root.presetsScript, "delete", root.userPresetsDir, id];
        deleteProc.running = true;
        return true;
    }

    property Timer refreshDelayTimer: Timer {
        interval: 250
        repeat: false
        onTriggered: root.refreshPresets()
    }

    property Timer refreshShellDelayTimer: Timer {
        interval: 250
        repeat: false
        onTriggered: root.refreshShellPresets()
    }

    property Timer refreshLockDelayTimer: Timer {
        interval: 250
        repeat: false
        onTriggered: root.refreshLockPresets()
    }

    property Connections settingsTracker: Connections {
        target: typeof Settings !== "undefined" ? Settings : null
        function onBarPositionChanged() { root.markCustomIfManual(); }
        function onBarFloatingChanged() { root.markCustomIfManual(); }
        function onBarMarginChanged() { root.markCustomIfManual(); }
        function onBarHeightChanged() { root.markCustomIfManual(); }
        function onBarRadiusChanged() { root.markCustomIfManual(); }
        function onBarOpacityChanged() { root.markCustomIfManual(); }
        function onBarStyleChanged() { root.markCustomIfManual(); }
        function onBarGroupingChanged() { root.markCustomIfManual(); }
        function onBarWidgetChromeChanged() { root.markCustomIfManual(); }
        function onBarDividersChanged() { root.markCustomIfManual(); }
        function onBarIslandModeChanged() { root.markCustomIfManual(); }
        function onBentoGapChanged() { root.markCustomIfManual(); }
        function onBentoHoverLiftChanged() { root.markCustomIfManual(); }
        function onBarModulesLeftChanged() { root.markCustomIfManual(); }
        function onBarModulesCenterChanged() { root.markCustomIfManual(); }
        function onBarModulesRightChanged() { root.markCustomIfManual(); }
        function onScoopRadiusChanged() { root.markCustomIfManual(); }
        function onCornerStyleChanged() { root.markCustomIfManual(); }
        function onScoopBorderEnabledChanged() { root.markCustomIfManual(); }
        function onScoopBorderWidthChanged() { root.markCustomIfManual(); }
        function onWidgetRadiusChanged() { root.markCustomIfManual(); }
        function onWidgetSpacingChanged() { root.markCustomIfManual(); }
        function onWidgetPaddingHChanged() { root.markCustomIfManual(); }
        function onWidgetPaddingVChanged() { root.markCustomIfManual(); }
        function onPaddingScaleChanged() { root.markCustomIfManual(); }
    }

    Component.onCompleted: {
        loadCatalog();
        refreshPresets();
        refreshShellPresets();
        refreshLockPresets();
    }
}
