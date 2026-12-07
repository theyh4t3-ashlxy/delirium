// Settings.qml
pragma Singleton
import QtQuick
import ".."
import "../theme/confFormat.mjs" as ConfFmt
import "../theme/styleEngine.mjs" as StyleEngine
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

QtObject {
    id: root

    property string barPosition: "top"
    property int barMargin: 0
    property bool barFloating: false
    property int barHeight: 34
    property string barStyle: "solid"
    property int scoopRadius: 16
    property real scoopTension: 0.55228475
    property int screenCornerRadius: 16
    property int screenBorderWidth: 0
    property bool screenFrameDocked: true
    property string screenCornerMode: "all"
    property string cornerStyle: "cubic"
    property string cornerColorMode: "bar"
    property bool scoopBorderEnabled: true
    property int scoopBorderWidth: 2
    property string scoopBorderColor: "auto"
    property int popupBorderWidth: 1
    property bool popupGlassHighlight: true
    property bool workspaceActiveTrail: true
    property int workspaceTrailDuration: 240
    property bool launcherCalcEnabled: true
    property bool launcherCommandEnabled: true
    property var launcherCustomCategories: []
    property var wallpaperCustomTags: []
    property bool mediaWaveVisualizer: true
    property bool hoverToOpen: false
    property int hoverDelay: 220
    property bool hoverAutoClose: true
    property bool barScrollWorkspaces: true
    property string workspaceMode: "slide"

    property bool idleDimEnabled: true
    property int idleDimSeconds: 150
    property bool idleLockEnabled: true
    property int idleLockSeconds: 300
    property bool idleDpmsEnabled: true
    property int idleDpmsSeconds: 330
    property bool idleSuspendEnabled: true
    property int idleSuspendSeconds: 600
    property bool idleBatteryAware: true
    property real idleBatteryScale: 0.5
    property int clipAutoExpireSeconds: 0

    property int bentoGap: 8
    property bool bentoHoverLift: true
    property bool barIslandMode: true
    property string barWidgetChrome: "grouped" // "grouped" | "ghost" | "underline" | "pills"
    property string barGrouping: "clusters"    // "clusters" | "zones" | "none"
    property string barDividers: "line"        // "line" | "dot" | "none"
    property bool adaptiveTransparency: true
    property bool showLayoutSwitcher: true

    signal requestLayoutSwitcherToggle()
    signal requestLayoutSwitcherOpen()
    signal requestLayoutSwitcherClose()

    signal requestLauncherToggle()
    signal requestLauncherOpen()
    signal requestLauncherClose()

    signal requestQuickSettingsToggle()
    signal requestQuickSettingsOpen()
    signal requestQuickSettingsClose()

    signal requestBatteryToggle()
    signal requestBatteryOpen()
    signal requestBatteryClose()

    signal requestVolumeToggle()
    signal requestVolumeOpen()
    signal requestVolumeClose()

    signal requestNetworkToggle()
    signal requestNetworkOpen()
    signal requestNetworkClose()

    signal requestBluetoothToggle()
    signal requestBluetoothOpen()
    signal requestBluetoothClose()

    signal requestMediaToggle()
    signal requestMediaOpen()
    signal requestMediaClose()

    signal requestPowerMenuToggle()
    signal requestPowerMenuOpen()
    signal requestPowerMenuClose()

    signal requestClockToggle()
    signal requestClockOpen()
    signal requestClockClose()

    signal requestClipboardToggle()
    signal requestClipboardOpen()
    signal requestClipboardClose()

    signal requestWallpaperToggle()
    signal requestWallpaperOpen()
    signal requestWallpaperClose()

    signal requestQuickNotesToggle()
    signal requestQuickNotesOpen()
    signal requestQuickNotesClose()

    signal requestWorkspacesToggle()
    signal requestWorkspacesOpen()
    signal requestWorkspacesClose()

    signal requestWindowTitleToggle()
    signal requestWindowTitleOpen()
    signal requestWindowTitleClose()

    signal requestIdleToggle()
    signal requestIdleOpen()
    signal requestIdleClose()

    signal requestKeybindsToggle()
    signal requestKeybindsOpen()
    signal requestKeybindsClose()

    signal requestWelcomeToggle()
    signal requestWelcomeOpen()
    signal requestWelcomeClose()

    signal requestCaptureToggle()
    signal requestCaptureOpen()
    signal requestCaptureClose()
    signal requestOsdShow(string osdType, string icon, int value, string label, string subtitle)
    signal requestNetworkTab(string tabName)

    property var barModulesLeft: ["launcher", "wallpaper", "workspaces", "layout", "windowTitle"]
    property var barModulesCenter: ["clock", "notifications"]
    property var barModulesRight: ["media", "screenCapture", "systemTray", "volume", "battery", "quickSettings", "powerMenu"]
    property bool showBarStudio: false
    property string barStudioTab: "layout"
    property bool showScreenCapture: true

    property string currentWallpaper: ""
    property string matugenMode: "dark"
    property string matugenScheme: "scheme-tonal-spot"
    property string awwwTransitionType: "wipe"
    property int awwwTransitionAngle: 30
    property int awwwTransitionStep: 90
    property real awwwTransitionDuration: 3
    property int awwwTransitionFps: 60
    property string awwwFilter: "Lanczos3"
    property string awwwResize: "crop"
    property string awwwCropGravity: "center"
    property string awwwFillColor: "auto"
    property string awwwTransitionPos: "center"
    property string awwwTransitionBezier: ".54,0,.34,.99"
    property string awwwTransitionWave: "20,20"
    property bool awwwInvertY: false
    property real mpvPanscan: 1.0
    property bool mpvAudio: false

    property string animSpeed: "snappy"
    property string flavorMode: "actions"   // "actions" | "quotes" | "hyprland" | "delirium" | "off"
    property string vibeStyle: "icon"
    property bool dnd: false
    property bool _suppressNextDndOsd: false
    property bool _syncingClockMode: false
    property bool trayCollapsed: false
    property string weatherLocation: ""
    property string weatherUnit: "F"
    property bool weatherEnabled: true
    property int pomodoroFocusMin: 25
    property int pomodoroBreakMin: 5
    property string hotspotSsid: "quickshell-ap"
    property string hotspotPassword: "nixoshotspot"

    property bool showWorkspaces: true
    property bool showWindowTitle: true
    property bool showClock: true
    property bool showBattery: true
    property bool showSystemTray: true
    property bool showVolume: true
    property bool showMedia: true
    property bool showNotifications: true
    property bool showLauncher: true
    property bool showPowerMenu: true
    property bool showNetwork: true
    property bool showBluetooth: true
    property bool showClipboard: true
    property bool showIdleInhibitor: true
    property bool showQuickSettings: true
    property bool showWallpaper: true
    property bool showQuickNotes: true
    property bool lockscreenWallpaperSync: true
    property string lockscreenWallpaper: ""
    property bool lockscreenShowMedia: true

    property string clockFormat: "HH:mm"
    property string dateFormat: "ddd, MMM d"
    property bool showBarDate: false
    property int workspaceCount: 10
    property string iconSet: "material"
    property string fontFamily: "Noto Sans"
    property string fontSans: fontFamily
    property string fontDisplay: ""
    property string fontMono: "JetBrainsMono Nerd Font"
    property string fontWindows: "Segoe Fluent Icons"
    property string fontMaterial: "Material Symbols Rounded"
    property bool materialFilled: false
    property real fontScale: 1.0
    property string fontWeight: "regular"
    property int fontWeightValue: 400
    property real fontWidth: 100.0
    property real fontRoundness: 0.0
    property real fontSlant: 0.0
    property bool fontOpticalAuto: true
    property real fontOpticalSize: 14.0
    property int fontMonoWeight: 400
    property real fontMonoWidth: 100.0
    property bool _syncingFontWeight: false
    property var networkAliases: ({})

    property string screenshotDir: "~/Pictures/Screenshots"
    property string screenshotDefaultAction: "both"
    property bool screenshotWindowSnapping: true
    property bool screenshotNotify: true
    property bool screenshotFreeze: true
    property real screenshotDimOpacity: 0.45
    property int screenshotBorderWidth: 2
    property int screenshotBorderRadius: 4
    property bool screenshotShowCrosshair: true
    property bool screenshotShowBadge: true
    property bool screenshotShowHandles: true
    property bool screenshotFlash: true
    property string screenshotFormat: "png"
    property int screenshotQuality: 92
    property bool screenshotIncludeCursor: false
    property int screenshotDelay: 0
    property bool screenshotShowLoupe: true
    property bool screenshotPostHud: true
    property bool screenshotDefaultAnnotate: false
    property bool screenshotPrettifyEnabled: false
    property int screenshotPrettifyPadding: 48
    property int screenshotPrettifyRadius: 14
    property bool screenshotPrettifyShadow: true
    property string screenshotPrettifyStyle: "matugen"
    property string screenshotFilenamePattern: "timestamp"

    property int barRadius: 0
    property real barOpacity: 1.0
    property int widgetRadius: 8
    property int popupRadius: 16
    property int widgetSpacing: 4
    property int widgetPaddingH: 8
    property real popupOpacity: 1.0

    property int volumeStep: 5
    property int volumeMax: 100

    property bool clockShowSeconds: false
    property bool clockMilitary: true
    property bool clock24h: clockMilitary

    property int notificationTimeout: 5000
    property string notificationCornerStyle: "concave"
    property string notificationEdge: "right"

    property string windowTitleMode: "auto"
    property int windowTitleMaxWidth: 760
    property bool windowTitleShowIcon: true

    property bool hyprlandLua: true

    property string polkitTitleText: ""
    property string polkitWrongPasswordText: ""
    property string polkitPromptPlaceholder: ""
    property string polkitButtonText: ""
    property bool polkitDefaultDetails: false
    property bool polkitShowCommand: true
    property bool polkitShowAttempts: true
    property bool polkitCompactMode: false

    property string paddingScale: "cozy"
    property int widgetPaddingV: 4
    property string animCurve: "cubic"
    property string animEasingType: "out"
    property int animDurationFast: 120
    property int animDurationNormal: 200
    property int animDurationSlow: 350
    property real glassmorphismLevel: 0.85
    property real cardOpacity: 0.95
    property real surfaceOpacity: 0.90
    property bool cornerFillets: true
    property real cornerSmoothing: 0.7
    property int globalRounding: popupRadius
    property bool hasCompletedWelcome: false
    property int welcomeWizardStep: 0
    property bool showShellTab: true
    property bool showWelcomeWizard: false

    property bool _initialized: false
    property bool _loading: false
    property bool _isSaving: false

    property Timer autoSaveTimer: Timer {
        interval: 80
        repeat: false
        onTriggered: {
            if (root._initialized && !root._loading) {
                root.save();
            }
        }
    }

    property Timer resetSavingTimer: Timer {
        interval: 300
        repeat: false
        onTriggered: {
            root._isSaving = false;
        }
    }

    function queueSave() {
        if (root._initialized && !root._loading) {
            if (typeof PresetService !== "undefined" && PresetService?.markShellCustom) {
                PresetService.markShellCustom();
            }
            autoSaveTimer.restart();
        }
    }

    onBarPositionChanged: queueSave()
    onBarMarginChanged: queueSave()
    onBarFloatingChanged: queueSave()
    onBarHeightChanged: queueSave()
    onBarStyleChanged: queueSave()
    onScoopRadiusChanged: queueSave()
    onScoopTensionChanged: queueSave()
    onScreenCornerRadiusChanged: queueSave()
    onScreenBorderWidthChanged: queueSave()
    onScreenFrameDockedChanged: queueSave()
    onScreenCornerModeChanged: queueSave()
    onCornerStyleChanged: queueSave()
    onCornerColorModeChanged: queueSave()
    onMatugenModeChanged: queueSave()
    onMatugenSchemeChanged: queueSave()
    onAwwwTransitionTypeChanged: queueSave()
    onAwwwTransitionAngleChanged: queueSave()
    onAwwwTransitionStepChanged: queueSave()
    onAwwwTransitionDurationChanged: queueSave()
    onAwwwTransitionFpsChanged: queueSave()
    onAwwwFilterChanged: queueSave()
    onAwwwResizeChanged: queueSave()
    onAwwwCropGravityChanged: queueSave()
    onAwwwFillColorChanged: queueSave()
    onAwwwTransitionPosChanged: queueSave()
    onAwwwTransitionBezierChanged: queueSave()
    onAwwwTransitionWaveChanged: queueSave()
    onAwwwInvertYChanged: queueSave()
    onAnimSpeedChanged: queueSave()
    onCurrentWallpaperChanged: queueSave()
    onShowWorkspacesChanged: queueSave()
    onShowLayoutSwitcherChanged: queueSave()
    onShowWindowTitleChanged: queueSave()
    onShowClockChanged: queueSave()
    onShowBatteryChanged: queueSave()
    onShowSystemTrayChanged: queueSave()
    onShowVolumeChanged: queueSave()
    onShowMediaChanged: queueSave()
    onShowNotificationsChanged: queueSave()
    onShowLauncherChanged: queueSave()
    onShowPowerMenuChanged: queueSave()
    onShowNetworkChanged: queueSave()
    onShowBluetoothChanged: queueSave()
    onShowClipboardChanged: queueSave()
    onShowIdleInhibitorChanged: queueSave()
    onShowQuickSettingsChanged: queueSave()
    onShowWallpaperChanged: queueSave()
    onShowQuickNotesChanged: queueSave()
    onShowScreenCaptureChanged: queueSave()
    onShowBarStudioChanged: queueSave()
    onLockscreenWallpaperSyncChanged: queueSave()
    onLockscreenWallpaperChanged: queueSave()
    onLockscreenShowMediaChanged: queueSave()
    onBarModulesLeftChanged: queueSave()
    onBarModulesCenterChanged: queueSave()
    onBarModulesRightChanged: queueSave()
    onClockFormatChanged: {
        if (!root._loading) {
            let is12 = /ap/i.test(clockFormat);
            if (clockMilitary === is12) {
                clockMilitary = !is12;
            }
            let sec = /:ss/i.test(clockFormat);
            if (clockShowSeconds !== sec) {
                clockShowSeconds = sec;
            }
        }
        queueSave();
    }
    onDateFormatChanged: queueSave()
    onShowBarDateChanged: queueSave()
    onWorkspaceCountChanged: queueSave()
    onIconSetChanged: queueSave()
    function weightNameToValue(name) {
        switch (String(name || "regular").toLowerCase().trim()) {
        case "light": return 300;
        case "medium": return 500;
        case "demibold":
        case "semibold": return 600;
        case "bold": return 700;
        default: return 400;
        }
    }

    function weightValueToName(val) {
        const w = Number(val) || 400;
        if (w <= 340) return "light";
        if (w <= 440) return "regular";
        if (w <= 540) return "medium";
        if (w <= 640) return "demibold";
        return "bold";
    }

    onFontFamilyChanged: queueSave()
    onFontDisplayChanged: queueSave()
    onFontMonoChanged: queueSave()
    onFontWindowsChanged: queueSave()
    onFontMaterialChanged: queueSave()
    onMaterialFilledChanged: queueSave()
    onFontScaleChanged: queueSave()
    onFontWeightChanged: {
        if (!root._loading && !root._syncingFontWeight) {
            root._syncingFontWeight = true;
            const mapped = weightNameToValue(fontWeight);
            if (fontWeightValue !== mapped) fontWeightValue = mapped;
            root._syncingFontWeight = false;
        }
        queueSave();
    }
    onFontWeightValueChanged: {
        if (!root._loading && !root._syncingFontWeight) {
            root._syncingFontWeight = true;
            const nm = weightValueToName(fontWeightValue);
            if (fontWeight !== nm) fontWeight = nm;
            root._syncingFontWeight = false;
        }
        queueSave();
    }
    onFontWidthChanged: queueSave()
    onFontRoundnessChanged: queueSave()
    onFontSlantChanged: queueSave()
    onFontOpticalAutoChanged: queueSave()
    onFontOpticalSizeChanged: queueSave()
    onFontMonoWeightChanged: queueSave()
    onFontMonoWidthChanged: queueSave()
    onMpvPanscanChanged: queueSave()
    onMpvAudioChanged: queueSave()
    onDndChanged: {
        queueSave();
        const suppress = root._suppressNextDndOsd;
        root._suppressNextDndOsd = false;
        if (!suppress && !root._loading && root._initialized) {
            requestOsdShow(
                "dnd",
                dnd ? Theme.iconBellOff : Theme.iconBell,
                dnd ? 100 : 0,
                dnd ? "muted" : "active",
                dnd ? "do not disturb enabled" : "notifications enabled"
            );
        }
    }
    onTrayCollapsedChanged: queueSave()
    onWeatherLocationChanged: queueSave()
    onWeatherUnitChanged: queueSave()
    onWeatherEnabledChanged: queueSave()
    onPomodoroFocusMinChanged: queueSave()
    onPomodoroBreakMinChanged: queueSave()
    onHotspotSsidChanged: queueSave()
    onHotspotPasswordChanged: queueSave()
    onFlavorModeChanged: queueSave()
    onVibeStyleChanged: queueSave()
    onNetworkAliasesChanged: queueSave()
    onBarRadiusChanged: queueSave()
    onBarOpacityChanged: queueSave()
    onWidgetRadiusChanged: queueSave()
    onPopupRadiusChanged: queueSave()
    onWidgetSpacingChanged: queueSave()
    onWidgetPaddingHChanged: queueSave()
    onPopupOpacityChanged: queueSave()
    onVolumeStepChanged: queueSave()
    onVolumeMaxChanged: {
        if (!root._loading) {
            const clamped = Math.max(100, Math.min(200, Math.round(volumeMax)));
            if (clamped !== volumeMax) {
                volumeMax = clamped;
                return;
            }
        }
        queueSave();
    }
    onClockShowSecondsChanged: {
        if (!root._loading) {
            let is12 = !clockMilitary || (clockFormat && /ap/i.test(clockFormat));
            let desired = is12 ? (clockShowSeconds ? "h:mm:ss ap" : "h:mm ap") : (clockShowSeconds ? "HH:mm:ss" : "HH:mm");
            if (clockFormat !== desired) {
                clockFormat = desired;
            }
        }
        queueSave();
    }
    onClockMilitaryChanged: {
        if (!root._loading && !root._syncingClockMode) {
            root._syncingClockMode = true;
            if (clock24h !== clockMilitary) clock24h = clockMilitary;
            let is12 = !clockMilitary;
            let sec = clockShowSeconds || (clockFormat && /:ss/i.test(clockFormat));
            let desired = is12 ? (sec ? "h:mm:ss ap" : "h:mm ap") : (sec ? "HH:mm:ss" : "HH:mm");
            if (clockFormat !== desired) {
                clockFormat = desired;
            }
            root._syncingClockMode = false;
        }
        queueSave();
    }
    onClock24hChanged: {
        if (!root._loading && !root._syncingClockMode) {
            root._syncingClockMode = true;
            if (clockMilitary !== clock24h) clockMilitary = clock24h;
            let is12 = !clock24h;
            let sec = clockShowSeconds || (clockFormat && /:ss/i.test(clockFormat));
            let desired = is12 ? (sec ? "h:mm:ss ap" : "h:mm ap") : (sec ? "HH:mm:ss" : "HH:mm");
            if (clockFormat !== desired) {
                clockFormat = desired;
            }
            root._syncingClockMode = false;
        }
        queueSave();
    }
    onNotificationTimeoutChanged: queueSave()
    onNotificationCornerStyleChanged: queueSave()
    onNotificationEdgeChanged: queueSave()
    onScoopBorderEnabledChanged: queueSave()
    onScoopBorderWidthChanged: queueSave()
    onScoopBorderColorChanged: queueSave()
    onPopupBorderWidthChanged: queueSave()
    onPopupGlassHighlightChanged: queueSave()
    onWorkspaceActiveTrailChanged: queueSave()
    onWorkspaceTrailDurationChanged: queueSave()
    onLauncherCalcEnabledChanged: queueSave()
    onLauncherCommandEnabledChanged: queueSave()
    onLauncherCustomCategoriesChanged: queueSave()
    onWallpaperCustomTagsChanged: queueSave()
    onMediaWaveVisualizerChanged: queueSave()
    onHoverToOpenChanged: queueSave()
    onHoverDelayChanged: queueSave()
    onHoverAutoCloseChanged: queueSave()
    onBarScrollWorkspacesChanged: queueSave()
    onWorkspaceModeChanged: queueSave()
    onWindowTitleModeChanged: queueSave()
    onWindowTitleMaxWidthChanged: queueSave()
    onWindowTitleShowIconChanged: queueSave()
    onHyprlandLuaChanged: queueSave()
    onScreenshotDirChanged: queueSave()
    onScreenshotDefaultActionChanged: queueSave()
    onScreenshotWindowSnappingChanged: queueSave()
    onScreenshotNotifyChanged: queueSave()
    onScreenshotFreezeChanged: queueSave()
    onScreenshotDimOpacityChanged: queueSave()
    onScreenshotBorderWidthChanged: queueSave()
    onScreenshotBorderRadiusChanged: queueSave()
    onScreenshotShowCrosshairChanged: queueSave()
    onScreenshotShowBadgeChanged: queueSave()
    onScreenshotShowHandlesChanged: queueSave()
    onScreenshotFlashChanged: queueSave()
    onScreenshotFormatChanged: queueSave()
    onScreenshotQualityChanged: queueSave()
    onScreenshotIncludeCursorChanged: queueSave()
    onScreenshotDelayChanged: queueSave()
    onScreenshotShowLoupeChanged: queueSave()
    onScreenshotPostHudChanged: queueSave()
    onScreenshotDefaultAnnotateChanged: queueSave()
    onScreenshotPrettifyEnabledChanged: queueSave()
    onScreenshotPrettifyPaddingChanged: queueSave()
    onScreenshotPrettifyRadiusChanged: queueSave()
    onScreenshotPrettifyShadowChanged: queueSave()
    onScreenshotPrettifyStyleChanged: queueSave()
    onScreenshotFilenamePatternChanged: queueSave()
    onPaddingScaleChanged: queueSave()
    onPolkitTitleTextChanged: queueSave()
    onPolkitWrongPasswordTextChanged: queueSave()
    onPolkitPromptPlaceholderChanged: queueSave()
    onPolkitButtonTextChanged: queueSave()
    onPolkitDefaultDetailsChanged: queueSave()
    onPolkitShowCommandChanged: queueSave()
    onPolkitShowAttemptsChanged: queueSave()
    onPolkitCompactModeChanged: queueSave()
    onWidgetPaddingVChanged: queueSave()
    onAnimCurveChanged: queueSave()
    onAnimEasingTypeChanged: queueSave()
    onAnimDurationFastChanged: queueSave()
    onAnimDurationNormalChanged: queueSave()
    onAnimDurationSlowChanged: queueSave()
    onGlassmorphismLevelChanged: queueSave()
    onCardOpacityChanged: queueSave()
    onSurfaceOpacityChanged: queueSave()
    onCornerFilletsChanged: queueSave()
    onCornerSmoothingChanged: queueSave()
    onIdleDimEnabledChanged: queueSave()
    onIdleDimSecondsChanged: queueSave()
    onIdleLockEnabledChanged: queueSave()
    onIdleLockSecondsChanged: queueSave()
    onIdleDpmsEnabledChanged: queueSave()
    onIdleDpmsSecondsChanged: queueSave()
    onIdleSuspendEnabledChanged: queueSave()
    onIdleSuspendSecondsChanged: queueSave()
    onIdleBatteryAwareChanged: queueSave()
    onIdleBatteryScaleChanged: queueSave()
    onClipAutoExpireSecondsChanged: queueSave()
    onBentoGapChanged: queueSave()
    onBentoHoverLiftChanged: queueSave()
    onBarIslandModeChanged: queueSave()
    onBarWidgetChromeChanged: queueSave()
    onBarGroupingChanged: queueSave()
    onBarDividersChanged: queueSave()
    onGlobalRoundingChanged: {
        if (!root._loading) {
            if (popupRadius !== globalRounding) popupRadius = globalRounding;
            let targetWidget = Math.max(1, Math.round(globalRounding * 0.5));
            if (widgetRadius !== targetWidget) widgetRadius = targetWidget;
        }
        queueSave();
    }
    onHasCompletedWelcomeChanged: queueSave()
    onShowShellTabChanged: queueSave()
    onAdaptiveTransparencyChanged: queueSave()

    onRequestWelcomeToggle: showWelcomeWizard = !showWelcomeWizard
    onRequestWelcomeOpen: showWelcomeWizard = true
    onRequestWelcomeClose: showWelcomeWizard = false

    readonly property var _schema: [
        { key: "barPosition", type: "string", def: "top" },
        { key: "barMargin", type: "int", def: 0 },
        { key: "barFloating", type: "bool", def: false },
        { key: "barHeight", type: "int", def: 34 },
        { key: "barStyle", type: "string", def: "solid" },
        { key: "scoopRadius", type: "int", def: 16 },
        { key: "scoopTension", type: "float", def: 0.55228475 },
        { key: "screenCornerRadius", type: "int", def: 16 },
        { key: "screenBorderWidth", type: "int", def: 0 },
        { key: "screenFrameDocked", type: "bool", def: true },
        { key: "screenCornerMode", type: "string", def: "all" },
        { key: "cornerStyle", type: "string", def: "cubic" },
        { key: "cornerColorMode", type: "string", def: "bar" },
        { key: "currentWallpaper", type: "string", def: "" },
        { key: "matugenMode", type: "string", def: "dark" },
        { key: "matugenScheme", type: "string", def: "scheme-tonal-spot" },
        { key: "awwwTransitionType", type: "string", def: "wipe" },
        { key: "awwwTransitionAngle", type: "int", def: 30 },
        { key: "awwwTransitionStep", type: "int", def: 90 },
        { key: "awwwTransitionDuration", type: "float", def: 3 },
        { key: "awwwTransitionFps", type: "int", def: 60 },
        { key: "awwwFilter", type: "string", def: "Lanczos3" },
        { key: "awwwResize", type: "string", def: "crop" },
        { key: "awwwCropGravity", type: "string", def: "center" },
        { key: "awwwFillColor", type: "string", def: "auto" },
        { key: "awwwTransitionPos", type: "string", def: "center" },
        { key: "awwwTransitionBezier", type: "string", def: ".54,0,.34,.99" },
        { key: "awwwTransitionWave", type: "string", def: "20,20" },
        { key: "awwwInvertY", type: "bool", def: false },
        { key: "mpvPanscan", type: "float", def: 1.0 },
        { key: "mpvAudio", type: "bool", def: false },
        { key: "dnd", type: "bool", def: false },
        { key: "trayCollapsed", type: "bool", def: false },
        { key: "weatherLocation", type: "string", def: "" },
        { key: "weatherUnit", type: "string", def: "F" },
        { key: "weatherEnabled", type: "bool", def: true },
        { key: "pomodoroFocusMin", type: "int", def: 25 },
        { key: "pomodoroBreakMin", type: "int", def: 5 },
        { key: "hotspotSsid", type: "string", def: "quickshell-ap" },
        { key: "hotspotPassword", type: "string", def: "nixoshotspot" },
        { key: "vibeStyle", type: "string", def: "icon" },
        { key: "animSpeed", type: "string", def: "snappy" },
        { key: "flavorMode", type: "string", def: "actions" },
        { key: "showWorkspaces", type: "bool", def: true },
        { key: "showLayoutSwitcher", type: "bool", def: true },
        { key: "showWindowTitle", type: "bool", def: true },
        { key: "showClock", type: "bool", def: true },
        { key: "showBattery", type: "bool", def: true },
        { key: "showSystemTray", type: "bool", def: true },
        { key: "showVolume", type: "bool", def: true },
        { key: "showMedia", type: "bool", def: true },
        { key: "showNotifications", type: "bool", def: true },
        { key: "showLauncher", type: "bool", def: true },
        { key: "showPowerMenu", type: "bool", def: true },
        { key: "showNetwork", type: "bool", def: true },
        { key: "showBluetooth", type: "bool", def: true },
        { key: "showClipboard", type: "bool", def: true },
        { key: "showIdleInhibitor", type: "bool", def: true },
        { key: "showQuickSettings", type: "bool", def: true },
        { key: "showWallpaper", type: "bool", def: true },
        { key: "showQuickNotes", type: "bool", def: true },
        { key: "showScreenCapture", type: "bool", def: true },
        { key: "showBarStudio", type: "bool", def: false },
        { key: "lockscreenWallpaperSync", type: "bool", def: true },
        { key: "lockscreenWallpaper", type: "string", def: "" },
        { key: "lockscreenShowMedia", type: "bool", def: true },
        { key: "barModulesLeft", type: "list", def: ["launcher", "wallpaper", "workspaces", "layout", "windowTitle"] },
        { key: "barModulesCenter", type: "list", def: ["clock", "notifications"] },
        { key: "barModulesRight", type: "list", def: ["media", "screenCapture", "systemTray", "volume", "battery", "quickSettings", "powerMenu"] },
        { key: "iconSet", type: "string", def: "material" },
        { key: "clockFormat", type: "string", def: "HH:mm" },
        { key: "dateFormat", type: "string", def: "ddd, MMM d" },
        { key: "showBarDate", type: "bool", def: false },
        { key: "workspaceCount", type: "int", def: 10 },
        { key: "fontFamily", type: "string", def: "Noto Sans" },
        { key: "fontDisplay", type: "string", def: "" },
        { key: "fontMono", type: "string", def: "JetBrainsMono Nerd Font" },
        { key: "fontWindows", type: "string", def: "Segoe Fluent Icons" },
        { key: "fontMaterial", type: "string", def: "Material Symbols Rounded" },
        { key: "materialFilled", type: "bool", def: false },
        { key: "fontScale", type: "float", def: 1.0 },
        { key: "fontWeight", type: "string", def: "regular" },
        { key: "fontWeightValue", type: "int", def: 400 },
        { key: "fontWidth", type: "float", def: 100.0 },
        { key: "fontRoundness", type: "float", def: 0.0 },
        { key: "fontSlant", type: "float", def: 0.0 },
        { key: "fontOpticalAuto", type: "bool", def: true },
        { key: "fontOpticalSize", type: "float", def: 14.0 },
        { key: "fontMonoWeight", type: "int", def: 400 },
        { key: "fontMonoWidth", type: "float", def: 100.0 },
        { key: "networkAliases", type: "map", def: ({}) },
        { key: "screenshotDir", type: "string", def: "~/Pictures/Screenshots" },
        { key: "screenshotDefaultAction", type: "string", def: "both" },
        { key: "screenshotWindowSnapping", type: "bool", def: true },
        { key: "screenshotNotify", type: "bool", def: true },
        { key: "screenshotFreeze", type: "bool", def: true },
        { key: "screenshotDimOpacity", type: "float", def: 0.45 },
        { key: "screenshotBorderWidth", type: "int", def: 2 },
        { key: "screenshotBorderRadius", type: "int", def: 4 },
        { key: "screenshotShowCrosshair", type: "bool", def: true },
        { key: "screenshotShowBadge", type: "bool", def: true },
        { key: "screenshotShowHandles", type: "bool", def: true },
        { key: "screenshotFlash", type: "bool", def: true },
        { key: "screenshotFormat", type: "string", def: "png" },
        { key: "screenshotQuality", type: "int", def: 92 },
        { key: "screenshotIncludeCursor", type: "bool", def: false },
        { key: "screenshotDelay", type: "int", def: 0 },
        { key: "screenshotShowLoupe", type: "bool", def: true },
        { key: "screenshotPostHud", type: "bool", def: true },
        { key: "screenshotDefaultAnnotate", type: "bool", def: false },
        { key: "screenshotPrettifyEnabled", type: "bool", def: false },
        { key: "screenshotPrettifyPadding", type: "int", def: 48 },
        { key: "screenshotPrettifyRadius", type: "int", def: 14 },
        { key: "screenshotPrettifyShadow", type: "bool", def: true },
        { key: "screenshotPrettifyStyle", type: "string", def: "matugen" },
        { key: "screenshotFilenamePattern", type: "string", def: "timestamp" },
        { key: "barRadius", type: "int", def: 0 },
        { key: "barOpacity", type: "float", def: 1.0 },
        { key: "widgetRadius", type: "int", def: 8 },
        { key: "popupRadius", type: "int", def: 16 },
        { key: "widgetSpacing", type: "int", def: 4 },
        { key: "widgetPaddingH", type: "int", def: 8 },
        { key: "popupOpacity", type: "float", def: 1.0 },
        { key: "volumeStep", type: "int", def: 5 },
        { key: "volumeMax", type: "int", def: 100 },
        { key: "clockShowSeconds", type: "bool", def: false },
        { key: "clockMilitary", type: "bool", def: true },
        { key: "notificationTimeout", type: "int", def: 5000 },
        { key: "notificationCornerStyle", type: "string", def: "concave" },
        { key: "notificationEdge", type: "string", def: "right" },
        { key: "scoopBorderEnabled", type: "bool", def: true },
        { key: "scoopBorderWidth", type: "int", def: 2 },
        { key: "scoopBorderColor", type: "string", def: "auto" },
        { key: "popupBorderWidth", type: "int", def: 1 },
        { key: "popupGlassHighlight", type: "bool", def: true },
        { key: "workspaceActiveTrail", type: "bool", def: true },
        { key: "workspaceTrailDuration", type: "int", def: 240 },
        { key: "launcherCalcEnabled", type: "bool", def: true },
        { key: "launcherCommandEnabled", type: "bool", def: true },
        { key: "mediaWaveVisualizer", type: "bool", def: true },
        { key: "hoverToOpen", type: "bool", def: false },
        { key: "hoverDelay", type: "int", def: 220 },
        { key: "hoverAutoClose", type: "bool", def: true },
        { key: "barScrollWorkspaces", type: "bool", def: true },
        { key: "workspaceMode", type: "string", def: "slide" },
        { key: "windowTitleMode", type: "string", def: "auto" },
        { key: "windowTitleMaxWidth", type: "int", def: 760 },
        { key: "windowTitleShowIcon", type: "bool", def: true },
        { key: "hyprlandLua", type: "bool", def: true },
        { key: "paddingScale", type: "string", def: "cozy" },
        { key: "widgetPaddingV", type: "int", def: 4 },
        { key: "animCurve", type: "string", def: "cubic" },
        { key: "polkitTitleText", type: "string", def: "" },
        { key: "polkitWrongPasswordText", type: "string", def: "" },
        { key: "polkitPromptPlaceholder", type: "string", def: "" },
        { key: "polkitButtonText", type: "string", def: "" },
        { key: "polkitDefaultDetails", type: "bool", def: false },
        { key: "polkitShowCommand", type: "bool", def: true },
        { key: "polkitShowAttempts", type: "bool", def: true },
        { key: "polkitCompactMode", type: "bool", def: false },
        { key: "animEasingType", type: "string", def: "out" },
        { key: "animDurationFast", type: "int", def: 120 },
        { key: "animDurationNormal", type: "int", def: 200 },
        { key: "animDurationSlow", type: "int", def: 350 },
        { key: "glassmorphismLevel", type: "float", def: 0.85 },
        { key: "cardOpacity", type: "float", def: 0.95 },
        { key: "surfaceOpacity", type: "float", def: 0.90 },
        { key: "cornerFillets", type: "bool", def: true },
        { key: "cornerSmoothing", type: "float", def: 0.7 },
        { key: "idleDimEnabled", type: "bool", def: true },
        { key: "idleDimSeconds", type: "int", def: 150 },
        { key: "idleLockEnabled", type: "bool", def: true },
        { key: "idleLockSeconds", type: "int", def: 300 },
        { key: "idleDpmsEnabled", type: "bool", def: true },
        { key: "idleDpmsSeconds", type: "int", def: 330 },
        { key: "idleSuspendEnabled", type: "bool", def: true },
        { key: "idleSuspendSeconds", type: "int", def: 600 },
        { key: "idleBatteryAware", type: "bool", def: true },
        { key: "idleBatteryScale", type: "float", def: 0.5 },
        { key: "clipAutoExpireSeconds", type: "int", def: 0 },
        { key: "bentoGap", type: "int", def: 8 },
        { key: "bentoHoverLift", type: "bool", def: true },
        { key: "barIslandMode", type: "bool", def: true },
        { key: "barWidgetChrome", type: "string", def: "grouped" },
        { key: "barGrouping", type: "string", def: "clusters" },
        { key: "barDividers", type: "string", def: "line" },
        { key: "launcherCustomCategories", type: "categories", def: [] },
        { key: "wallpaperCustomTags", type: "wptags", def: [] },
        { key: "adaptiveTransparency", type: "bool", def: true }
    ]

    function normalizeZoneList(arr, isCenter) {
        let out = [];
        let hadNotch = false;
        for (let i = 0; i < arr.length; i++) {
            let m = String(arr[i] || "").trim();
            if (!m) continue;
            if (m === "dynamicNotch" || m === "notch") { hadNotch = true; continue; }
            if (out.indexOf(m) === -1) out.push(m);
        }
        if (isCenter && hadNotch && out.indexOf("clock") === -1) {
            out.unshift("clock");
        }
        return out;
    }

    function loadObject(data) {
        if (!data) return;
        for (let i = 0; i < _schema.length; i++) {
            let item = _schema[i];
            let v = data[item.key];
            if (v === undefined) continue;

            if (item.key === "barStyle") {
                v = StyleEngine.normalizeBarStyle(v);
            }
            if (item.key === "cornerColorMode") {
                v = StyleEngine.normalizeCornerColorMode(v);
            }
            if (item.key === "awwwTransitionType") {
                let valid = ["wipe", "wave", "grow", "fade", "center", "outer", "simple", "left", "right", "top", "bottom", "random", "none"];
                if (valid.indexOf(v) === -1) v = "wipe";
            }
            if (item.key === "barPosition") {
                if (v === "up") v = "top";
                else if (v === "down") v = "bottom";
            }

            if (item.type === "string") {
                if (root[item.key] !== v) root[item.key] = v;
            } else if (item.type === "int") {
                let n = parseInt(v);
                if (!isNaN(n) && root[item.key] !== n) root[item.key] = n;
            } else if (item.type === "float") {
                let f = parseFloat(v);
                if (!isNaN(f) && root[item.key] !== f) root[item.key] = f;
            } else if (item.type === "bool") {
                let b = (v === true || v === "true");
                if (root[item.key] !== b) root[item.key] = b;
            } else if (item.type === "list") {
                let arr = ConfFmt.parseList(v);
                if (item.key === "barModulesLeft" || item.key === "barModulesCenter" || item.key === "barModulesRight") {
                    arr = root.normalizeZoneList(arr, item.key === "barModulesCenter");
                }
                if (ConfFmt.serializeList(root[item.key]) !== ConfFmt.serializeList(arr)) {
                    root[item.key] = arr;
                }
            } else if (item.type === "map") {
                let obj = ConfFmt.parseKvMap(v);
                if (ConfFmt.serializeKvMap(root[item.key]) !== ConfFmt.serializeKvMap(obj)) {
                    root[item.key] = obj;
                }
            } else if (item.type === "categories") {
                let cats = ConfFmt.parseCategories(v);
                if (ConfFmt.serializeCategories(root[item.key]) !== ConfFmt.serializeCategories(cats)) {
                    root[item.key] = cats;
                }
            } else if (item.type === "wptags") {
                let tags = ConfFmt.parseWallpaperTags(v);
                if (ConfFmt.serializeWallpaperTags(root[item.key]) !== ConfFmt.serializeWallpaperTags(tags)) {
                    root[item.key] = tags;
                }
            }
        }
    }

    function getNetworkAlias(ssid) {
        if (!ssid) return "";
        if (root.networkAliases && root.networkAliases[ssid]) {
            return root.networkAliases[ssid];
        }
        return ssid;
    }

    function setNetworkAlias(ssid, alias) {
        if (!ssid) return;
        let next = Object.assign({}, root.networkAliases);
        let trimmed = alias ? alias.trim() : "";
        if (!trimmed || trimmed === ssid) {
            delete next[ssid];
        } else {
            next[ssid] = trimmed;
        }
        root.networkAliases = next;
    }

    function addLauncherCategory(name, icon, color) {
        if (!name || name.trim() === "") return null;
        let trimmedName = name.trim();
        let catId = "cat_" + Date.now();
        let list = Array.isArray(root.launcherCustomCategories) ? root.launcherCustomCategories.slice() : [];
        let newCat = {
            id: catId,
            name: trimmedName,
            icon: icon || "folder",
            color: ConfFmt.normalizeTagColor(color),
            appIds: []
        };
        list.push(newCat);
        root.launcherCustomCategories = list;
        queueSave();
        return newCat;
    }

    function updateLauncherCategory(id, name, icon, color) {
        if (!id) return false;
        let list = Array.isArray(root.launcherCustomCategories) ? root.launcherCustomCategories.slice() : [];
        let idx = list.findIndex(c => c && c.id === id);
        if (idx === -1) return false;
        let cat = Object.assign({}, list[idx]);
        if (name !== undefined && String(name).trim() !== "") cat.name = String(name).trim();
        if (icon !== undefined && String(icon).trim() !== "") cat.icon = String(icon).trim();
        if (color !== undefined) cat.color = ConfFmt.normalizeTagColor(color);
        list[idx] = cat;
        root.launcherCustomCategories = list;
        queueSave();
        return true;
    }

    function removeLauncherCategory(id) {
        if (!id) return;
        let list = Array.isArray(root.launcherCustomCategories) ? root.launcherCustomCategories.slice() : [];
        let next = list.filter(c => c && c.id !== id);
        root.launcherCustomCategories = next;
        queueSave();
    }

    function toggleAppInLauncherCategory(catId, appId) {
        if (!catId || !appId) return;
        let list = Array.isArray(root.launcherCustomCategories) ? root.launcherCustomCategories.slice() : [];
        let idx = list.findIndex(c => c && c.id === catId);
        if (idx === -1) return;
        let cat = Object.assign({}, list[idx]);
        let appIds = Array.isArray(cat.appIds) ? cat.appIds.slice() : [];
        let appIdx = appIds.indexOf(appId);
        if (appIdx !== -1) {
            appIds.splice(appIdx, 1);
        } else {
            appIds.push(appId);
        }
        cat.appIds = appIds;
        list[idx] = cat;
        root.launcherCustomCategories = list;
        queueSave();
    }

    function addWallpaperTag(name, color, icon) {
        if (!name || String(name).trim() === "") return null;
        let trimmed = String(name).trim();
        let list = Array.isArray(root.wallpaperCustomTags) ? root.wallpaperCustomTags.slice() : [];
        let newTag = {
            id: "wtag_" + Date.now(),
            name: trimmed,
            icon: icon || "tag",
            color: ConfFmt.normalizeTagColor(color),
            wallpapers: []
        };
        list.push(newTag);
        root.wallpaperCustomTags = list;
        queueSave();
        return newTag;
    }

    function updateWallpaperTag(id, name, color) {
        if (!id) return false;
        let list = Array.isArray(root.wallpaperCustomTags) ? root.wallpaperCustomTags.slice() : [];
        let idx = list.findIndex(t => t && t.id === id);
        if (idx === -1) return false;
        let tag = Object.assign({}, list[idx]);
        if (name !== undefined && String(name).trim() !== "") tag.name = String(name).trim();
        if (color !== undefined) tag.color = ConfFmt.normalizeTagColor(color);
        list[idx] = tag;
        root.wallpaperCustomTags = list;
        queueSave();
        return true;
    }

    function removeWallpaperTag(id) {
        if (!id) return;
        let list = Array.isArray(root.wallpaperCustomTags) ? root.wallpaperCustomTags.slice() : [];
        root.wallpaperCustomTags = list.filter(t => t && t.id !== id);
        queueSave();
    }

    function toggleWallpaperInTag(tagId, wpKey) {
        if (!tagId || !wpKey) return;
        let list = Array.isArray(root.wallpaperCustomTags) ? root.wallpaperCustomTags.slice() : [];
        let idx = list.findIndex(t => t && t.id === tagId);
        if (idx === -1) return;
        let tag = Object.assign({}, list[idx]);
        let wps = Array.isArray(tag.wallpapers) ? tag.wallpapers.slice() : [];
        let keyStr = String(wpKey);
        let foundIdx = wps.findIndex(x => String(x) === keyStr);
        if (foundIdx !== -1) {
            wps.splice(foundIdx, 1);
        } else {
            wps.push(keyStr);
        }
        tag.wallpapers = wps;
        list[idx] = tag;
        root.wallpaperCustomTags = list;
        queueSave();
    }

    readonly property var _presetSkipKeys: ({
        currentWallpaper: true,
        lockscreenWallpaper: true,
        launcherCustomCategories: true,
        wallpaperCustomTags: true,
        networkAliases: true,
        hotspotSsid: true,
        hotspotPassword: true,
        weatherLocation: true,
        dnd: true,
        trayCollapsed: true,
        hyprlandLua: true,
        showBarStudio: true
    })

    property var _extraConfLines: ({})

    function _escapeConfStr(s) {
        return String(s ?? "").replace(/\\/g, "\\\\").replace(/\r/g, "\\r").replace(/\n/g, "\\n").replace(/"/g, '\\"');
    }

    function _unescapeConfStr(s) {
        let str = String(s ?? "");
        let out = "";
        for (let i = 0; i < str.length; i++) {
            if (str[i] === "\\" && i + 1 < str.length) {
                let n = str[++i];
                if (n === "n") out += "\n";
                else if (n === "r") out += "\r";
                else out += n;
            } else {
                out += str[i];
            }
        }
        return out;
    }

    function parseConfText(str) {
        let lines = String(str || "").split("\n");
        let data = {};
        for (let i = 0; i < lines.length; i++) {
            let line = lines[i].trim();
            if (line === "" || line.startsWith("#")) continue;
            let eqIdx = line.indexOf("=");
            if (eqIdx !== -1) {
                let key = line.substring(0, eqIdx).trim();
                let val = line.substring(eqIdx + 1).trim();
                if (val.length >= 2 && ((val.startsWith('"') && val.endsWith('"')) || (val.startsWith("'") && val.endsWith("'")))) {
                    val = _unescapeConfStr(val.substring(1, val.length - 1));
                }
                data[key] = val;
            }
        }
        return data;
    }

    function _postLoadNormalize(data) {
        if (!["actions", "quotes", "hyprland", "delirium", "off"].includes(root.flavorMode)) {
            root.flavorMode = "actions";
        }
        if (root.iconSet === "nerd" || root.iconSet === "awesome") {
            root.iconSet = "material";
        }
        if (root.vibeStyle === "nerd") {
            root.vibeStyle = "icon";
        }
        if (data.clockFormat !== undefined) {
            let is12 = /ap/i.test(root.clockFormat);
            root.clockMilitary = !is12;
            root.clockShowSeconds = /:ss/i.test(root.clockFormat);
        } else if (data.clockMilitary !== undefined) {
            let is12 = !root.clockMilitary;
            let sec = root.clockShowSeconds;
            root.clockFormat = is12 ? (sec ? "h:mm:ss ap" : "h:mm ap") : (sec ? "HH:mm:ss" : "HH:mm");
        }
        if (data.fontWeightValue === undefined && data.fontWeight !== undefined) {
            root.fontWeightValue = weightNameToValue(root.fontWeight);
        } else if (data.fontWeightValue !== undefined && data.fontWeight === undefined) {
            root.fontWeight = weightValueToName(root.fontWeightValue);
        }
    }

    function loadConf(str) {
        let data = parseConfText(str);
        let schemaSet = {};
        for (let i = 0; i < _schema.length; i++) schemaSet[_schema[i].key] = true;
        let extras = {};
        for (const k in data) {
            if (!schemaSet[k] && k !== "hasCompletedWelcome") extras[k] = data[k];
        }
        root._extraConfLines = extras;
        root._loading = true;
        loadObject(data);
        _postLoadNormalize(data);
        if (data.hasCompletedWelcome !== undefined) {
            root.hasCompletedWelcome = (data.hasCompletedWelcome === true || data.hasCompletedWelcome === "true");
        }
        root._loading = false;
        root._initialized = true;
    }

    function applyPresetConf(rawStr) {
        let data = typeof rawStr === "string" ? parseConfText(rawStr) : rawStr;
        if (!data) return false;
        root._loading = true;
        loadObject(data);
        _postLoadNormalize(data);
        root._loading = false;
        root.save();
        return true;
    }

    readonly property string stateDir: {
        let xdgState = Quickshell.env("XDG_STATE_HOME");
        if (xdgState && xdgState.trim() !== "") return xdgState.trim() + "/quickshell";
        let home = Quickshell.env("HOME") ?? "";
        return home ? (home + "/.local/state/quickshell") : "/tmp/quickshell-state";
    }
    readonly property string confPath: stateDir + "/settings.conf"
    readonly property string fallbackConfPath: decodeURIComponent(Qt.resolvedUrl("../settings.conf").toString().replace(/^file:\/\//, ""))
    readonly property string welcomeCompletedMarkerPath: stateDir + "/welcome_completed"
    readonly property string writeScript: decodeURIComponent(Qt.resolvedUrl("../scripts/write-file.zsh").toString().replace(/^file:\/\//, ""))

    property FileView fallbackConfFile: FileView {
        path: root.fallbackConfPath
        blockLoading: true
        watchChanges: false
        printErrors: false
    }

    property FileView welcomeCompletedFile: FileView {
        path: root.welcomeCompletedMarkerPath
        blockLoading: true
        watchChanges: false
        printErrors: false
        onLoaded: {
            let mark = text().trim();
            if (mark === "true" || mark === "1") {
                root.hasCompletedWelcome = true;
            }
        }
    }

    function markWelcomeCompleted() {
        if (!root.hasCompletedWelcome) {
            root.hasCompletedWelcome = true;
        }
        Quickshell.execDetached([root.writeScript, root.welcomeCompletedMarkerPath, "true"]);
        queueSave();
    }

    property FileView confFile: FileView {
        path: root.confPath
        blockLoading: true
        watchChanges: true
        printErrors: false
        onLoaded: root.loadFromFile()
        onLoadFailed: (error) => {
            let str = fallbackConfFile.text();
            if (str && str.trim() !== "") {
                root.loadConf(str);
            }
            root._initialized = true;
            root.save();
        }
        onSaved: resetSavingTimer.restart()
        onSaveFailed: (error) => {
            // fallback to writeScript if stateDir wasn't created yet when FileView tried to write
            Quickshell.execDetached([root.writeScript, root.confPath, root.toConf()]);
            resetSavingTimer.restart();
        }
        onFileChanged: {
            if (!root._isSaving) {
                confFile.reload();
            }
        }
    }

    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", root.stateDir]);
        let str = confFile.text();
        let hadExistingState = (str && str.trim() !== "");
        if (hadExistingState) {
            root.loadConf(str);
        } else {
            let fallbackStr = fallbackConfFile.text();
            if (fallbackStr && fallbackStr.trim() !== "") {
                root.loadConf(fallbackStr);
            }
            root._initialized = true;
            root.save();
        }

        let mark = welcomeCompletedFile.text().trim();
        if (mark === "true" || mark === "1") {
            root.hasCompletedWelcome = true;
        } else if (hadExistingState && root.currentWallpaper && root.currentWallpaper !== "") {
            root.markWelcomeCompleted();
        }
    }

    function loadFromFile() {
        let str = confFile.text();
        if (str && str.trim() !== "") {
            root.loadConf(str);
        }
    }

    function _serializeSchemaLines(skipKeys) {
        let lines = [];
        for (let i = 0; i < _schema.length; i++) {
            let item = _schema[i];
            if (skipKeys && skipKeys[item.key]) continue;
            let val = root[item.key] !== undefined ? root[item.key] : item.def;
            if (item.type === "string") {
                lines.push(item.key + '="' + _escapeConfStr(val) + '"');
            } else if (item.type === "list") {
                lines.push(item.key + "=" + ConfFmt.serializeList(val ?? item.def));
            } else if (item.type === "map") {
                lines.push(item.key + "=" + ConfFmt.serializeKvMap(val ?? item.def));
            } else if (item.type === "categories") {
                lines.push(item.key + "=" + ConfFmt.serializeCategories(val ?? item.def));
            } else if (item.type === "wptags") {
                lines.push(item.key + "=" + ConfFmt.serializeWallpaperTags(val ?? item.def));
            } else {
                lines.push(item.key + "=" + val);
            }
        }
        return lines;
    }

    function exportPresetLines() {
        return _serializeSchemaLines(root._presetSkipKeys);
    }

    function toConf() {
        let lines = _serializeSchemaLines(null);
        for (const k in root._extraConfLines) {
            lines.push(k + '="' + _escapeConfStr(root._extraConfLines[k]) + '"');
        }
        lines.push("hasCompletedWelcome=" + (root.hasCompletedWelcome ? "true" : "false"));
        return lines.join("\n");
    }

    function save() {
        root._isSaving = true;
        let confStr = toConf();
        confFile.setText(confStr);
        resetSavingTimer.restart();
    }

    function resetToDefaults() {
        root._loading = true;
        for (let i = 0; i < _schema.length; i++) {
            let item = _schema[i];
            root[item.key] = (item.type === "list" || item.type === "categories" || item.type === "wptags")
                ? item.def.slice()
                : (item.type === "map" ? Object.assign({}, item.def) : item.def);
        }
        root.showScreenCapture = true;
        root.showWelcomeWizard = false;
        if (typeof ScreenRecService !== "undefined" && ScreenRecService) {
            ScreenRecService.activeAudio = "both";
            ScreenRecService.activeTarget = "screen";
            ScreenRecService.framerate = 60;
        }
        root._loading = false;
        root.save();
    }

    function moveModule(zone, fromIdx, toIdx) {
        let list = (zone === "left") ? barModulesLeft.slice() : (zone === "center") ? barModulesCenter.slice() : barModulesRight.slice();
        if (fromIdx < 0 || fromIdx >= list.length || toIdx < 0 || toIdx >= list.length) return;
        let item = list.splice(fromIdx, 1)[0];
        list.splice(toIdx, 0, item);
        if (zone === "left") barModulesLeft = list;
        else if (zone === "center") barModulesCenter = list;
        else barModulesRight = list;
    }

    function transferModule(fromZone, toZone, fromIdx) {
        if (fromZone === toZone) return;
        let fromList = (fromZone === "left") ? barModulesLeft.slice() : (fromZone === "center") ? barModulesCenter.slice() : barModulesRight.slice();
        let toList = (toZone === "left") ? barModulesLeft.slice() : (toZone === "center") ? barModulesCenter.slice() : barModulesRight.slice();
        if (fromIdx < 0 || fromIdx >= fromList.length) return;
        let item = fromList.splice(fromIdx, 1)[0];
        toList.push(item);

        if (fromZone === "left") barModulesLeft = fromList;
        else if (fromZone === "center") barModulesCenter = fromList;
        else barModulesRight = fromList;

        if (toZone === "left") barModulesLeft = toList;
        else if (toZone === "center") barModulesCenter = toList;
        else barModulesRight = toList;
    }

    function resetFontAxes() {
        root._syncingFontWeight = true;
        fontWeight = "regular";
        fontWeightValue = 400;
        root._syncingFontWeight = false;
        fontWidth = 100.0;
        fontRoundness = 0.0;
        fontSlant = 0.0;
        fontOpticalAuto = true;
        fontOpticalSize = 14.0;
        fontMonoWeight = 400;
        fontMonoWidth = 100.0;
        save();
    }

    function resetBarLayout() {
        barModulesLeft = ["launcher", "wallpaper", "workspaces", "layout", "windowTitle"];
        barModulesCenter = ["clock", "notifications"];
        barModulesRight = ["media", "screenCapture", "systemTray", "volume", "battery", "quickSettings", "powerMenu"];
        barPosition = "top";
        barFloating = false;
        barMargin = 0;
        barHeight = 34;
        barRadius = 0;
        barOpacity = 1.0;
        barStyle = "solid";
        barGrouping = "clusters";
        barWidgetChrome = "grouped";
        barDividers = "line";
        barIslandMode = true;
        bentoGap = 8;
        bentoHoverLift = true;
        widgetRadius = 8;
        widgetSpacing = 4;
        widgetPaddingH = 8;
        widgetPaddingV = 4;
        paddingScale = "cozy";
        scoopRadius = 16;
        scoopBorderEnabled = false;
    }

    function dispatchCloseWindow() {
        Hyprland?.dispatch?.(hyprlandLua ? "hl.dsp.window.close()" : "closewindow");
    }

    function dispatchToggleFloat() {
        Hyprland?.dispatch?.(hyprlandLua ? "hl.dsp.window.float({ action = 'toggle' })" : "togglefloating");
    }

    function dispatchToggleFullscreen() {
        Hyprland?.dispatch?.(hyprlandLua ? "hl.dsp.window.fullscreen({ action = 'toggle' })" : "fullscreen 0");
    }

    function dispatchPinWindow() {
        Hyprland?.dispatch?.(hyprlandLua ? "hl.dsp.window.pin()" : "pin");
    }

    function dispatchWorkspace(target) {
        let clean = String(target).replace(/[^a-zA-Z0-9_.:-]/g, "");
        if (!clean) return;
        if (hyprlandLua) {
            let arg = typeof target === "number" ? target : `"${clean}"`;
            Hyprland?.dispatch?.(`hl.dsp.focus({ workspace = ${arg} })`);
        } else {
            Hyprland?.dispatch?.(`workspace ${clean}`);
        }
    }

    function dispatchToggleSpecial(name) {
        let clean = String(name).replace(/[^a-zA-Z0-9_.:-]/g, "");
        if (!clean) return;
        if (hyprlandLua) {
            Hyprland?.dispatch?.(`hl.dsp.workspace.toggle_special("${clean}")`);
        } else {
            Hyprland?.dispatch?.(`togglespecialworkspace ${clean}`);
        }
    }

    function dispatchDpms(action) {
        let clean = (action === "disable" || action === "enable") ? action : "toggle";
        if (hyprlandLua) {
            Hyprland?.dispatch?.(`hl.dsp.dpms({ action = '${clean}' })`);
        } else {
            let cmd = clean === "disable" ? "dpms off" : (clean === "enable" ? "dpms on" : "dpms toggle");
            Hyprland?.dispatch?.(cmd);
        }
    }

    property Timer welcomeFirstRunTimer: Timer {
        id: welcomeFirstRunTimer
        interval: 750
        running: true
        repeat: false
        onTriggered: {
            if (!root.hasCompletedWelcome) {
                root.showWelcomeWizard = true;
            }
        }
    }
}
