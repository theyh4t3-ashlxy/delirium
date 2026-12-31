import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import ".."
import "../controls"
import "../corners"
import "../theme/confFormat.mjs" as ConfFmt
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Services.Pam

Scope {
    id: lockRoot
    readonly property var _selfScope: lockRoot

    property bool locked: false
    property bool unlocking: false
    property bool authFailed: false
    property bool isChecking: false
    property bool pamRespondedThisTurn: false
    property bool pamHasModuleMessage: false
    property bool pamErroredThisTurn: false
    property bool pamSettledThisTurn: false
    property int pamAttemptId: 0
    property int _activePamAttemptId: -1
    property string pamFeedback: ""
    property bool pamFeedbackIsError: false
    property int failedAttempts: 0
    property int faillockDenyLimit: 3

    property var activeSurface: null
    property var _lockSurfaces: []

    property date lockedAtTime: new Date()
    property string pendingPassword: ""
    property string sharedPassword: ""
    property int manualPlayerIndex: -1
    property bool zenMode: false
    property double _zenEnteredMs: 0
    onZenModeChanged: if (zenMode) _zenEnteredMs = Date.now()

    property bool capsLockActive: false
    property string kbLayoutShort: ""

    readonly property string homeDir: Quickshell.env("HOME") || ""
    readonly property string configDir: Quickshell.env("XDG_CONFIG_HOME") || (homeDir + "/.config")
    readonly property string lockStateDir: configDir + "/quickshell/lockscreen"
    readonly property string lockStatePath: lockStateDir + "/state"

    readonly property string runtimeDir: {
        let xdg = (Quickshell.env("XDG_RUNTIME_DIR") || "").trim().replace(/\/+$/, "");
        if (xdg !== "" && xdg !== "/tmp") return xdg;
        return homeDir !== "" ? (homeDir + "/.local/state/quickshell/runtime") : "";
    }
    readonly property string currentUser: (Quickshell.env("USER") || Quickshell.env("LOGNAME") || "").trim()
    readonly property string safeUserTag: currentUser.replace(/[^a-zA-Z0-9._-]/g, "_")
    readonly property string lockTokenPath: (runtimeDir !== "" && safeUserTag !== "") ? (runtimeDir + "/qs_session_locked_" + safeUserTag + ".token") : ""
    readonly property string remoteArtCachePath: (runtimeDir !== "" && safeUserTag !== "") ? (runtimeDir + "/qs_lock_art_" + safeUserTag + ".img") : ""
    readonly property string sddmSyncScript: decodeURIComponent(Qt.resolvedUrl("../scripts/sddm_sync.py").toString().replace(/^file:\/\//, ""))
    readonly property var allowedPamServices: ["swaylock", "login"]
    readonly property var allowedMatugenSchemes: [
        "scheme-content",
        "scheme-expressive",
        "scheme-fidelity",
        "scheme-fruit-salad",
        "scheme-monochrome",
        "scheme-neutral",
        "scheme-rainbow",
        "scheme-tonal-spot",
        "scheme-vibrant"
    ]
    readonly property var securitySensitiveKeys: [
        "pamService",
        "allowLogoutOnLock",
        "showPowerDock",
        "confirmPowerActions",
        "autoSubmitLength",
        "autoSubmitTargetLen",
        "customWallpaper",
        "wallpaperSync",
        "sddmIdentityLabel",
        "sddmShowDateBadge",
        "sddmGreetingOverride",
        "studioLocked"
    ]

    function isAllowedPamService(raw: string): bool {
        return raw === "swaylock" || raw === "login";
    }

    function isSafeLocalFileUrl(rawUrl: string): bool {
        let s = String(rawUrl || "").trim();
        if (!s.startsWith("file:///")) return false;
        let pathPart = s.slice(7);
        if (pathPart.indexOf("\x00") !== -1 || pathPart.indexOf("\\") !== -1 || /[\r\n]/.test(pathPart)) return false;
        if (/(^|\/)\.\.(\/|$)/.test(pathPart) || /%2e%2e/i.test(pathPart)) return false;
        return true;
    }

    function isSafeRemoteArtUrl(rawUrl: string): bool {
        return (typeof Theme !== "undefined" && Theme?.isSafeRemoteArtUrl) ? Theme.isSafeRemoteArtUrl(rawUrl) : false;
    }

    PersistentProperties {
        id: sessionPersist
        reloadableId: "qsLockScreenSessionState"
        property bool wasLocked: false
        property double lockedAtEpochMs: 0
        property int failedCount: 0
    }

    property bool stateLoaded: false
    property bool _hydratingSettings: false
    property bool studioLocked: false
    property string studioTab: "layout"        // "layout" | "clock" | "vibe" | "widgets" | "idle"

    // user-controlled layout & geometry
    property string layoutPosition: "center"   // "center" | "top" | "bottom" | "left" | "right" | "custom"
    property string stackOrder: "clock,media,password"
    property bool freeDragMode: false
    property real customNormX: 0.5
    property real customNormY: 0.5
    property int stageWidth: 448               // 340 .. 620
    property int stageBlockGap: 20             // 4 .. 48
    property string stageAlign: "center"       // "left" | "center" | "right"
    property string shapePreset: "theme"       // "theme" | "pill" | "squircle" | "sharp" | "custom"
    property int customCornerRadius: 18        // 0 .. 44 when shapePreset === "custom"
    property int cardBorderWidth: 1            // 0 .. 3
    property real cardOpacityBoost: 0.0        // -0.45 .. +0.45

    // user-controlled clock & typography
    property bool syncClockGlobal: false
    property bool showClock: true
    property bool showDate: true
    property bool sandboxClock24h: false
    property bool showSeconds: true
    property string clockStyle: "inline"       // "inline" | "stacked" | "split" | "typo" | "digital" | "editorial" | "minimal"
    property string secondsStyle: "badge"      // "badge" | "supersub" | "tower" | "inline"
    property string dateFormat: "dddd, MMMM d" // customizable date format string
    property bool dateAboveClock: false
    property real clockScale: 1.0
    property real dateScale: 1.0               // 0.70 .. 1.60
    property real quoteScale: 1.0              // 0.80 .. 1.60
    property real clockLetterSpacing: 0.0      // -4 .. +12 px
    property string textCase: "lower"          // "lower" | "normal" | "upper"
    property string pwMaskChar: "•"            // any single char / symbol or "none"
    property bool autoSubmitLength: false
    property int autoSubmitTargetLen: 8

    // user-controlled vibe & quotes
    property string quoteMode: "smart"         // "smart" | "hyprland" | "delirium" | "quotes" | "actions" | "custom" | "off"
    onQuoteModeChanged: refreshQuotes()
    property string customQuoteText: "welcome back"
    property string wrongPasswordText: "incorrect password, try again"
    property string unlockedText: "welcome back..."
    property string checkingText: "authenticating..."
    property string passwordPlaceholder: "enter password to unlock..."
    property bool showAttemptBadge: false
    property string backdropMode: "auto"       // "auto" | "dark" | "light"
    property string pamService: ""
    property real scrimDim: 0.58
    property real vignetteStrength: 0.35
    property real focusZoom: 1.05
    property real backdropTexOpacity: 0.09     // 0.02 .. 0.40
    property int backdropTexSpacing: 28        // 12 .. 72
    property real orbOpacity: 0.85             // 0.0 .. 1.0
    property real orbScale: 1.0                // 0.50 .. 1.80

    // user-controlled widgets & dock (nothing forced, everything optional)
    property bool showMediaCard: true
    property bool showMediaVisualizer: true
    property bool showUserPill: true
    property bool showStatusBar: true
    property bool showSystemVol: true
    property bool showPowerDock: true
    property bool confirmPowerActions: true
    property bool allowLogoutOnLock: true
    property bool showScreenCorners: true
    property bool ambientOrbs: true
    property bool albumArtBackdrop: false
    property bool autoZenIdle: false
    property int autoZenSeconds: 30            // 5 .. 300
    property bool wallpaperSync: true
    property string localWallpaperOverride: ""

    // visual redesign, transitions, typography & independent lockscreen / custom palette
    property string lockTransition: "blur-dissolve"     // "blur-dissolve" | "slide-up" | "zoom-snap" | "curtain-fade" | "editorial-stagger" | "hyprland"
    property string lockAnimSpeed: "smooth"             // "snappy" | "hyprland" | "smooth" | "cinematic"
    property string clockFont: "display"                // "display" | "sans" | "mono" | "serif" | "custom"
    property string customClockFontFamily: ""
    property string clockWeight: "bold"                 // "light" | "bold" | "black"
    property int clockWeightValue: 0                    // 0 = follow clockWeight preset, else 100..900
    property string backdropTexture: "none"             // "none" | "dots" | "grid"
    property bool syncPaletteWithDesktop: true
    property string lockMatugenScheme: "scheme-tonal-spot"
    property bool isExtractingPalette: false
    property string lockPalPrimary: ""
    property string lockPalOnPrimary: ""
    property string lockPalSecondary: ""
    property string lockPalTertiary: ""
    property string lockPalSurface: ""
    property string lockPalContainer: ""
    property string lockPalText: ""
    property string lockPalSubtext: ""
    property string lockPalError: ""
    property string lockPalSource: ""
    property string lockScrimColor: ""
    property string clockColorOverride: ""
    property string dateColorOverride: ""
    property string quoteColorOverride: ""

    // SDDM overrides synced via sddm_sync.py
    property string sddmIdentityLabel: ""
    property bool sddmShowDateBadge: false
    property string sddmGreetingOverride: ""

    readonly property string spectrumScriptPath: decodeURIComponent(Qt.resolvedUrl("../scripts/spectrum.py").toString().replace(/^file:\/\//, ""))
    property var spectrumBands: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]

    readonly property real lockAnimFactor: lockAnimSpeed === "snappy" ? 0.65 : (lockAnimSpeed === "hyprland" ? 0.81 : (lockAnimSpeed === "cinematic" ? 1.45 : 1.0))
    readonly property int unlockDurationMs: Math.round(240 * lockAnimFactor)

    function isValidHex(raw: string): bool {
        return /^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test((raw || "").trim());
    }

    function safeColor(raw: string, fallbackCol: color): color {
        let s = (raw || "").trim();
        return isValidHex(s) ? Qt.color(s) : fallbackCol;
    }

    function colorToHex(c: color): string {
        let r = Math.max(0, Math.min(255, Math.round(c.r * 255))).toString(16).padStart(2, "0");
        let g = Math.max(0, Math.min(255, Math.round(c.g * 255))).toString(16).padStart(2, "0");
        let b = Math.max(0, Math.min(255, Math.round(c.b * 255))).toString(16).padStart(2, "0");
        return "#" + r + g + b;
    }

    function copyThemeToCustomPalette() {
        let baseLight = relLum(Theme.surface) > 0.5;
        let prim = (!isLight && baseLight && relLum(Theme.inverse_primary) > 0.25)
            ? Theme.inverse_primary
            : (isLight && !baseLight ? darkenForLight(Theme.primary, 0.14) : Theme.primary);
        let tert = (isLight && !baseLight) ? darkenForLight(Theme.tertiary, 0.16) : Theme.tertiary;
        let onP = isLight && !baseLight
            ? "#ffffff"
            : ((!isLight && baseLight) ? Theme.on_primary_container : Theme.on_primary);
        let surf = isLight && !baseLight
            ? Theme.blend(Qt.rgba(0.97, 0.96, 0.99, 1.0), prim, 0.05)
            : Theme.surface;
        let cont = isLight && !baseLight
            ? Theme.blend(Qt.rgba(0.95, 0.94, 0.98, 1.0), prim, 0.07)
            : Theme.surface_container;
        let fg = isLight && !baseLight
            ? Theme.blend(Qt.rgba(0.11, 0.10, 0.14, 1.0), prim, 0.08)
            : ((!isLight && baseLight) ? Theme.inverse_on_surface : Theme.textPrimary);
        let sub = isLight && !baseLight
            ? Theme.blend(Qt.rgba(0.30, 0.28, 0.34, 1.0), prim, 0.08)
            : ((!isLight && baseLight) ? Theme.blend(Theme.inverse_on_surface, surf, 0.28) : Theme.textSecondary);
        let err = (!isLight || baseLight)
            ? ((!isLight && baseLight) ? "#ffb4ab" : Theme.error)
            : "#a61e17";

        lockPalPrimary = colorToHex(prim);
        lockPalOnPrimary = colorToHex(onP);
        lockPalTertiary = colorToHex(tert);
        lockPalSurface = colorToHex(surf);
        lockPalContainer = colorToHex(cont);
        lockPalText = colorToHex(fg);
        lockPalSubtext = colorToHex(sub);
        lockPalError = colorToHex(err);
        syncPaletteWithDesktop = false;
        saveSandbox();
    }

    function moveStackBlock(name: string, dir: int) {
        let list = (lockRoot.stackOrder || "clock,media,password").split(",").filter(Boolean);
        let idx = list.indexOf(name);
        if (idx < 0) return;
        let next = idx + dir;
        if (next < 0 || next >= list.length) return;
        let tmp = list[idx];
        list[idx] = list[next];
        list[next] = tmp;
        lockRoot.stackOrder = list.join(",");
        lockRoot.saveSandbox();
    }

    readonly property string resolvedClockFontFamily: {
        if (clockFont === "custom" && customClockFontFamily.trim() !== "") return customClockFontFamily.trim();
        if (clockFont === "mono") return Theme.fontMono;
        if (clockFont === "sans") return Theme.fontFamily;
        if (clockFont === "serif") return "Georgia";
        return Theme.fontDisplay;
    }

    function resolvedClockAxes(px: real): var {
        if (clockFont === "custom") return ({});
        if (clockFont === "mono") return Theme.monoAxesFor(px);
        if (clockFont === "serif") return ({});
        return Theme.textAxesFor(px, clockFont !== "sans");
    }

    readonly property int resolvedClockWeight: {
        if (clockWeightValue >= 100 && clockWeightValue <= 900) return clockWeightValue;
        if (clockWeight === "light") return Theme.fontWeightLight;
        if (clockWeight === "black") return Math.min(900, Theme.fontWeightBold + 150);
        return Theme.fontWeightBold;
    }

    readonly property bool useCustomLockPalette: !syncPaletteWithDesktop && isValidHex(lockPalPrimary)

    property string hyprSplash: ""
    property string rolledQuote: ""
    property real wavePhase: 0.0

    // respects the user's text casing preference instead of forcing .toLowerCase() everywhere
    function fmtText(s: string): string {
        if (!s) return "";
        if (lockRoot.textCase === "lower") return s.toLowerCase();
        if (lockRoot.textCase === "upper") return s.toUpperCase();
        return s;
    }

    // shape preset or full custom corner radius overrides
    readonly property int uiRadiusSm: {
        if (shapePreset === "custom") return Math.max(0, Math.round(customCornerRadius * 0.45));
        if (shapePreset === "sharp") return 0;
        if (shapePreset === "pill") return 9999;
        if (shapePreset === "squircle") return 10;
        return Theme.radiusSm;
    }
    readonly property int uiRadiusMd: {
        if (shapePreset === "custom") return Math.max(0, Math.round(customCornerRadius * 0.65));
        if (shapePreset === "sharp") return 2;
        if (shapePreset === "pill") return 9999;
        if (shapePreset === "squircle") return 14;
        return Theme.radiusMd;
    }
    readonly property int uiRadiusLg: {
        if (shapePreset === "custom") return Math.max(0, customCornerRadius);
        if (shapePreset === "sharp") return 2;
        if (shapePreset === "pill") return 32;
        if (shapePreset === "squircle") return 22;
        return Theme.radiusLg;
    }
    readonly property int uiRadiusXl: {
        if (shapePreset === "custom") return Math.max(0, Math.round(customCornerRadius * 1.25));
        if (shapePreset === "sharp") return 4;
        if (shapePreset === "pill") return 42;
        if (shapePreset === "squircle") return 28;
        return Theme.radiusXl;
    }
    readonly property int uiRadiusPill: {
        if (shapePreset === "custom") return customCornerRadius <= 3 ? customCornerRadius : (customCornerRadius >= 22 ? 9999 : customCornerRadius);
        return shapePreset === "sharp" ? 2 : Theme.radiusPill;
    }

    /*
    full light & dark mode palette engine:
    works whether matugen generated light tokens OR dark tokens
    */
    function relLum(c: color): real {
        return (0.2126 * c.r) + (0.7152 * c.g) + (0.0722 * c.b);
    }

    function darkenForLight(c: color, targetLum: real): color {
        let cur = relLum(c);
        if (cur <= targetLum) return c;
        let scale = Math.max(0.28, Math.min(0.88, Math.sqrt(targetLum / Math.max(0.01, cur))));
        return Qt.rgba(c.r * scale, c.g * scale, c.b * scale, 1.0);
    }

    readonly property real surfaceLuminance: {
        let sCol = useCustomLockPalette && isValidHex(lockPalSurface) ? Qt.color(lockPalSurface) : Theme.surface;
        return relLum(sCol);
    }
    readonly property bool matugenIsLight: surfaceLuminance > 0.5
    readonly property bool globalCfgLight: (typeof Settings !== "undefined" && Settings)
        ? Boolean(Settings.matugenMode === "light")
        : false
    readonly property bool isLight: backdropMode === "light" || (backdropMode === "auto" && (matugenIsLight || globalCfgLight))

    readonly property color uiAccent: {
        let raw = useCustomLockPalette && isValidHex(lockPalPrimary) ? Qt.color(lockPalPrimary) : Theme.primary;
        if (!isLight) {
            if (matugenIsLight && !useCustomLockPalette && relLum(Theme.inverse_primary) > 0.25) {
                return Theme.inverse_primary;
            }
            return raw;
        }
        if (matugenIsLight || useCustomLockPalette) return useCustomLockPalette && relLum(raw) > 0.35 ? darkenForLight(raw, 0.16) : raw;
        if (!useCustomLockPalette && relLum(Theme.inverse_primary) <= 0.22) {
            return Theme.inverse_primary;
        }
        return darkenForLight(raw, 0.14);
    }
    readonly property color uiTertiary: {
        let raw = useCustomLockPalette && isValidHex(lockPalTertiary) ? Qt.color(lockPalTertiary) : Theme.tertiary;
        if (isLight && !matugenIsLight && !useCustomLockPalette) return darkenForLight(raw, 0.16);
        return raw;
    }
    readonly property color uiOnAccent: {
        if (!isLight || matugenIsLight) {
            if (!isLight && matugenIsLight && !useCustomLockPalette) return Theme.on_primary_container;
            if (useCustomLockPalette && isValidHex(lockPalOnPrimary)) return Qt.color(lockPalOnPrimary);
            return useCustomLockPalette ? (relLum(uiAccent) > 0.45 ? "#131317" : "#ffffff") : Theme.on_primary;
        }
        return "#ffffff";
    }
    readonly property color uiAccentOverlay: Theme.alpha(uiAccent, isLight ? 0.16 : 0.18)
    readonly property color uiError: {
        if (useCustomLockPalette && isValidHex(lockPalError)) return Qt.color(lockPalError);
        return (!isLight || matugenIsLight)
            ? ((!isLight && matugenIsLight) ? "#ffb4ab" : Theme.error)
            : "#a61e17";
    }
    readonly property color uiOnError: (!isLight || matugenIsLight)
        ? ((!isLight && matugenIsLight) ? "#690005" : Theme.on_error)
        : "#ffffff"
    readonly property color uiErrorOverlay: Theme.alpha(uiError, isLight ? 0.14 : 0.22)
    readonly property color uiWarn: (!isLight || matugenIsLight)
        ? ((!isLight && matugenIsLight) ? "#f9e2af" : Theme.warn)
        : "#7d4900"
    readonly property color uiWarnOverlay: Theme.alpha(uiWarn, isLight ? 0.14 : 0.18)

    readonly property color uiSurfaceBase: {
        let sCol = useCustomLockPalette && isValidHex(lockPalSurface) ? Qt.color(lockPalSurface) : Theme.surface;
        if (!isLight) return sCol;
        if (matugenIsLight || (useCustomLockPalette && relLum(sCol) > 0.5)) return sCol;
        return Theme.blend(Qt.rgba(0.97, 0.96, 0.99, 1.0), uiAccent, 0.05);
    }
    readonly property color uiTextPrimary: {
        let fg = useCustomLockPalette && isValidHex(lockPalText) ? Qt.color(lockPalText) : Theme.textPrimary;
        if (!isLight) return (matugenIsLight && !useCustomLockPalette) ? Theme.inverse_on_surface : fg;
        return (matugenIsLight || useCustomLockPalette) ? fg : Theme.blend(Qt.rgba(0.11, 0.10, 0.14, 1.0), uiAccent, 0.08);
    }
    readonly property color uiTextSecondary: {
        let sub = useCustomLockPalette && isValidHex(lockPalSubtext) ? Qt.color(lockPalSubtext) : Theme.textSecondary;
        if (!isLight) return (matugenIsLight && !useCustomLockPalette) ? Theme.alpha(Theme.inverse_on_surface, 0.72) : sub;
        return (matugenIsLight || useCustomLockPalette) ? sub : Theme.alpha(uiTextPrimary, 0.68);
    }
    readonly property color uiTextDisabled: Theme.alpha(uiTextPrimary, 0.40)

    readonly property color uiClockColor: safeColor(clockColorOverride, uiTextPrimary)
    readonly property color uiDateColor: safeColor(dateColorOverride, uiAccent)
    readonly property color uiQuoteColor: safeColor(quoteColorOverride, uiTextSecondary)
    readonly property color uiScrimColor: safeColor(lockScrimColor, isLight ? uiSurfaceBase : Theme.scrim)

    function applyAlphaBoost(c: color, boost: real): color {
        let targetA = Math.max(0.08, Math.min(1.0, c.a + boost));
        return Qt.rgba(c.r, c.g, c.b, targetA);
    }

    readonly property color uiPillBg: {
        let containerC = useCustomLockPalette && isValidHex(lockPalContainer) ? Qt.color(lockPalContainer) : Theme.pillBg;
        let base = !isLight
            ? (useCustomLockPalette ? Theme.alpha(containerC, Theme.isGlass ? 0.68 : 0.88) : Theme.pillBg)
            : Theme.alpha(matugenIsLight ? (useCustomLockPalette ? containerC : Theme.surface_container_lowest) : Theme.blend(Qt.rgba(0.98, 0.97, 1.0, 1.0), uiAccent, 0.05), Theme.isGlass ? 0.82 : 0.92);
        return applyAlphaBoost(base, cardOpacityBoost);
    }
    readonly property color uiPillHover: {
        let containerC = useCustomLockPalette && isValidHex(lockPalContainer) ? Qt.color(lockPalContainer) : Theme.pillHover;
        let base = !isLight
            ? (useCustomLockPalette ? Theme.blend(containerC, uiAccent, 0.12) : Theme.pillHover)
            : Theme.alpha(matugenIsLight ? (useCustomLockPalette ? containerC : Theme.surface_container_high) : Theme.blend(Qt.rgba(0.93, 0.91, 0.96, 1.0), uiAccent, 0.10), 0.94);
        return applyAlphaBoost(base, cardOpacityBoost);
    }
    readonly property color uiPillBorder: !isLight ? (useCustomLockPalette ? Theme.alpha(uiAccent, 0.28) : Theme.pillBorder) : Theme.alpha(uiAccent, 0.24)

    readonly property color uiCardBg: {
        let containerC = useCustomLockPalette && isValidHex(lockPalSurface) ? Qt.color(lockPalSurface) : Theme.cardBg;
        let base = !isLight
            ? (useCustomLockPalette ? Theme.alpha(containerC, Theme.isGlass ? 0.72 : 0.90) : Theme.cardBg)
            : Theme.alpha(matugenIsLight ? (useCustomLockPalette ? containerC : Theme.surface_container_low) : Theme.blend(Qt.rgba(0.97, 0.96, 0.99, 1.0), uiAccent, 0.06), Theme.isGlass ? 0.85 : 0.94);
        return applyAlphaBoost(base, cardOpacityBoost);
    }
    readonly property color uiCardBorder: !isLight ? (useCustomLockPalette ? Theme.alpha(uiAccent, 0.26) : Theme.cardBorder) : Theme.alpha(uiAccent, 0.22)

    readonly property color uiPopupBg: {
        if (!isLight) return useCustomLockPalette && isValidHex(lockPalSurface) ? Theme.alpha(Qt.color(lockPalSurface), 0.94) : Theme.popupBg;
        let base = matugenIsLight ? Theme.surface_container_lowest : Theme.blend(Qt.rgba(0.98, 0.97, 1.0, 1.0), uiAccent, 0.04);
        return Theme.alpha(base, 0.95);
    }
    readonly property color uiPopupBorder: !isLight ? (useCustomLockPalette ? Theme.alpha(uiAccent, 0.32) : Theme.popupBorderColor) : Theme.alpha(uiAccent, 0.26)

    readonly property color uiWidgetBg: {
        if (!isLight) return useCustomLockPalette && isValidHex(lockPalContainer) ? Theme.alpha(Qt.color(lockPalContainer), 0.82) : Theme.widgetBg;
        let base = matugenIsLight ? Theme.surface_container : Theme.blend(Qt.rgba(0.93, 0.92, 0.96, 1.0), uiAccent, 0.07);
        return Theme.alpha(base, 0.88);
    }
    readonly property color uiWidgetHover: {
        if (!isLight) return useCustomLockPalette && isValidHex(lockPalContainer) ? Theme.blend(Qt.color(lockPalContainer), uiAccent, 0.16) : Theme.widgetHover;
        let base = matugenIsLight ? Theme.surface_container_high : Theme.blend(Qt.rgba(0.89, 0.87, 0.93, 1.0), uiAccent, 0.12);
        return Theme.alpha(base, 0.94);
    }
    readonly property color uiWidgetActive: !isLight ? Theme.alpha(uiAccent, 0.22) : Theme.alpha(uiAccent, 0.20)
    readonly property color uiWidgetBorder: !isLight ? Theme.alpha(uiAccent, 0.20) : Theme.alpha(uiAccent, 0.20)

    SystemClock {
        id: sysClock
        precision: lockRoot.locked ? SystemClock.Seconds : SystemClock.Minutes
    }

    readonly property date currentTime: sysClock.date
    readonly property bool effectiveClock24h: sandboxClock24h
    readonly property bool effectiveShowSeconds: showSeconds

    readonly property var playerList: Mpris?.players?.values ?? []
    readonly property var activePlayer: {
        if (!playerList || playerList.length === 0) return null;
        if (lockRoot.manualPlayerIndex >= 0 && lockRoot.manualPlayerIndex < playerList.length) {
            let manual = playerList[lockRoot.manualPlayerIndex];
            if (manual && manual.isPlaying) return manual;
            let otherPlaying = playerList.find(p => p.isPlaying);
            if (!otherPlaying) return manual;
        }
        return playerList.find(p => p.isPlaying)
            ?? playerList.find(p => p.trackTitle)
            ?? playerList[0]
            ?? null;
    }
    readonly property int currentPlayerIdx: {
        if (!activePlayer || !playerList) return 0;
        let idx = playerList.indexOf(activePlayer);
        return idx >= 0 ? idx : 0;
    }
    readonly property bool playerIsPlaying: activePlayer?.isPlaying ?? false
    readonly property bool anyPlayerPlaying: {
        for (let i = 0; i < playerList.length; i++) {
            if (playerList[i]?.isPlaying) return true;
        }
        return false;
    }

    readonly property string coverArtUrl: fixCoverUrl(activePlayer?.trackArtUrl)
    property string lastFetchedRemoteArtUrl: ""
    property string localQuantizerArtUrl: ""
    readonly property string safeArtImageUrl: {
        if (lockRoot.localQuantizerArtUrl !== "" && lockRoot.isSafeLocalFileUrl(lockRoot.localQuantizerArtUrl)) {
            return lockRoot.localQuantizerArtUrl;
        }
        return "";
    }

    property string pendingCurlUrl: ""
    property Process artFetchProc: Process {
        command: [
            "sh", "-c",
            "[ -n \"$1\" ] && [ ! -L \"$1\" ] && exec curl -fsSL --proto =https --max-redirs 0 --max-filesize 5242880 --max-time 4 -o \"$1\" -- \"$2\"",
            "--", lockRoot.remoteArtCachePath, lockRoot.pendingCurlUrl
        ]
        onExited: (code) => {
            if (code === 0 && lockRoot.remoteArtCachePath !== "" && lockRoot.coverArtUrl === lockRoot.pendingCurlUrl) {
                lockRoot.lastFetchedRemoteArtUrl = lockRoot.pendingCurlUrl;
                lockRoot.localQuantizerArtUrl = "";
                lockRoot.localQuantizerArtUrl = "file://" + lockRoot.remoteArtCachePath;
            }
        }
    }

    function syncQuantizerArt() {
        if (!lockRoot.locked) {
            localQuantizerArtUrl = "";
            return;
        }
        if (!coverArtUrl || coverArtUrl === "") {
            localQuantizerArtUrl = "";
            return;
        }
        if (coverArtUrl.startsWith("file://")) {
            localQuantizerArtUrl = isSafeLocalFileUrl(coverArtUrl) ? coverArtUrl : "";
            return;
        }
        if (remoteArtCachePath !== "" && coverArtUrl.startsWith("https://") && isSafeRemoteArtUrl(coverArtUrl)) {
            if (coverArtUrl === lastFetchedRemoteArtUrl) {
                localQuantizerArtUrl = "file://" + remoteArtCachePath;
            } else {
                localQuantizerArtUrl = "";
                pendingCurlUrl = coverArtUrl;
                if (artFetchProc.running) artFetchProc.running = false;
                artFetchProc.running = true;
            }
        } else {
            localQuantizerArtUrl = "";
        }
    }

    onCoverArtUrlChanged: syncQuantizerArt()

    Loader {
        id: artQuantizerLoader
        active: lockRoot.localQuantizerArtUrl !== ""
        sourceComponent: ColorQuantizer {
            depth: 2
            rescaleSize: 64
            source: lockRoot.localQuantizerArtUrl
        }
    }

    readonly property color artAccent: {
        if (Theme.isMonochrome) return lockRoot.uiAccent;
        let qColors = artQuantizerLoader.item?.colors;
        if (lockRoot.localQuantizerArtUrl !== "" && qColors && qColors.length > 0) {
            for (let i = 0; i < qColors.length; i++) {
                let c = qColors[i];
                if (!c) continue;
                let mx = Math.max(c.r, c.g, c.b);
                let mn = Math.min(c.r, c.g, c.b);
                let sat = mx === 0 ? 0 : (mx - mn) / mx;
                if (sat < 0.18) continue;

                if (lockRoot.isLight) {
                    if (mx > 0.15) {
                        let darkened = Qt.rgba(c.r * 0.60, c.g * 0.60, c.b * 0.60, 1.0);
                        return Theme.blend(darkened, lockRoot.uiAccent, 0.45);
                    }
                } else {
                    if (mx > 0.25 && (mx - mn) > 0.15) {
                        return Theme.blend(c, lockRoot.uiAccent, 0.42);
                    }
                }
            }
        }
        return lockRoot.uiAccent;
    }

    readonly property string lockedDurationText: {
        let diffSec = Math.max(0, Math.floor((currentTime.getTime() - lockedAtTime.getTime()) / 1000));
        if (diffSec < 60) return fmtText("just locked");
        return fmtText("locked " + Theme.formatUptime(diffSec));
    }

    readonly property var defaultSink: (typeof Pipewire !== "undefined") ? Pipewire?.defaultAudioSink : null
    PwObjectTracker {
        objects: (lockRoot.locked && lockRoot.defaultSink) ? [lockRoot.defaultSink] : []
    }

    PwNodePeakMonitor {
        id: lockPeakMonitor
        node: lockRoot.defaultSink
        enabled: lockRoot.locked && !lockRoot.zenMode && (
            (lockRoot.showMediaCard && lockRoot.showMediaVisualizer) || lockRoot.ambientOrbs
        ) && lockRoot.anyPlayerPlaying
    }

    property FileView lockStateFile: FileView {
        path: lockRoot.lockStatePath
        blockLoading: false
        watchChanges: false
        printErrors: false
        onLoaded: {
            if (!lockRoot.stateLoaded) lockRoot.loadState();
        }
        onLoadFailed: {
            lockRoot.stateLoaded = true;
        }
    }

    Timer {
        id: saveDebounceTimer
        interval: 140
        repeat: false
        onTriggered: lockRoot.flushStateToDisk()
    }

    function parseBool(val: string, fallback: bool): bool {
        let v = val.trim().toLowerCase();
        if (v === "1" || v === "true" || v === "yes") return true;
        if (v === "0" || v === "false" || v === "no") return false;
        return fallback;
    }

    function parseClamped(val: string, minVal: real, maxVal: real, fallback: real): real {
        let n = parseFloat(val);
        if (isNaN(n)) return fallback;
        return Math.max(minVal, Math.min(maxVal, n));
    }

    function parseMatugenField(raw: string, tokenName: string, modeKey: string): string {
        let idx = raw.indexOf('"' + tokenName + '"');
        if (idx < 0) return "";
        let slice = raw.slice(idx, idx + 420);
        let mRe = new RegExp('"' + modeKey + '"\\s*:\\s*\\{\\s*"color"\\s*:\\s*"(#[0-9a-fA-F]{6})"');
        let m = slice.match(mRe);
        if (m && m[1]) return m[1].toLowerCase();
        let defM = slice.match(/"default"\s*:\s*\{\s*"color"\s*:\s*"(#[0-9a-fA-F]{6})"/);
        return (defM && defM[1]) ? defM[1].toLowerCase() : "";
    }

    function extractLockPalette(imagePath: string) {
        let wp = (imagePath || "").trim();
        if (!wp || /\.(mp4|webm|mkv|mov)$/i.test(wp)) {
            wp = (typeof WallpaperService !== "undefined" ? WallpaperService?.currWallStatic : "") || (lockRoot.homeDir + "/.curr_wall_static.jpg");
        }
        if (!wp || /^https?:/i.test(wp) || wp.indexOf("\x00") !== -1) return;
        let mode = lockRoot.isLight ? "light" : "dark";
        let scheme = allowedMatugenSchemes.includes(lockRoot.lockMatugenScheme) ? lockRoot.lockMatugenScheme : "scheme-tonal-spot";
        lockRoot.isExtractingPalette = true;
        if (lockMatugenProc.running) lockMatugenProc.running = false;
        lockMatugenProc.command = ["matugen", "image", "--source-color-index", "0", "--dry-run", "-j", "hex", "-m", mode, "-t", scheme, "--", wp];
        lockMatugenProc.running = true;
    }

    Process {
        id: lockMatugenProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                lockRoot.isExtractingPalette = false;
                let raw = text || "";
                if (raw.trim() === "") return;
                let modeKey = lockRoot.isLight ? "light" : "dark";
                let p = lockRoot.parseMatugenField(raw, "primary", modeKey);
                if (p === "") return;
                lockRoot.lockPalPrimary = p;
                lockRoot.lockPalOnPrimary = lockRoot.parseMatugenField(raw, "on_primary", modeKey) || "#111111";
                lockRoot.lockPalSecondary = lockRoot.parseMatugenField(raw, "secondary", modeKey) || p;
                lockRoot.lockPalTertiary = lockRoot.parseMatugenField(raw, "tertiary", modeKey) || p;
                lockRoot.lockPalSurface = lockRoot.parseMatugenField(raw, "surface", modeKey) || "#171217";
                lockRoot.lockPalContainer = lockRoot.parseMatugenField(raw, "surface_container_high", modeKey) || "#262026";
                lockRoot.lockPalText = lockRoot.parseMatugenField(raw, "on_surface", modeKey) || "#ece0eb";
                lockRoot.lockPalSubtext = lockRoot.parseMatugenField(raw, "on_surface_variant", modeKey) || "#cfc3ce";
                lockRoot.lockPalSource = lockRoot.parseMatugenField(raw, "source_color", modeKey) || p;
                lockRoot.saveSandbox();
            }
        }
        onExited: (exitCode) => {
            if (exitCode !== 0) lockRoot.isExtractingPalette = false;
        }
    }

    Process {
        id: lockSpectrumProc
        command: ["python3", lockRoot.spectrumScriptPath]
        running: lockRoot.locked && !lockRoot.unlocking && lockRoot.anyPlayerPlaying && !lockRoot.zenMode && (
            (lockRoot.showMediaCard && lockRoot.showMediaVisualizer) || lockRoot.ambientOrbs
        )
        stdout: SplitParser {
            onRead: (line) => {
                let parts = line.trim().split(",");
                if (parts.length === 24) {
                    let next = [];
                    for (let i = 0; i < 24; i++) {
                        let v = parseInt(parts[i], 10);
                        next.push(isNaN(v) ? 0 : Math.max(0, Math.min(1, v / 99.0)));
                    }
                    lockRoot.spectrumBands = next;
                }
            }
        }
        onRunningChanged: {
            if (!running) {
                lockRoot.spectrumBands = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
            }
        }
    }

    function applyStateMap(parsed) {
        if (!parsed) return;
        for (const k in parsed) {
            if (lockRoot.locked && lockRoot.securitySensitiveKeys.includes(k)) continue;
            let v = ConfFmt.unescapeField(parsed[k]);
            switch (k) {
                case "studioLocked": lockRoot.studioLocked = parseBool(v, lockRoot.studioLocked); break;
                case "syncClockGlobal": lockRoot.syncClockGlobal = parseBool(v, lockRoot.syncClockGlobal); break;
                case "showClock": lockRoot.showClock = parseBool(v, lockRoot.showClock); break;
                case "showDate": lockRoot.showDate = parseBool(v, lockRoot.showDate); break;
                case "clock24h": lockRoot.sandboxClock24h = parseBool(v, lockRoot.sandboxClock24h); break;
                case "showSeconds": lockRoot.showSeconds = parseBool(v, lockRoot.showSeconds); break;
                case "clockStyle":
                    if (["inline", "stacked", "split", "typo", "digital", "editorial", "minimal"].includes(v)) lockRoot.clockStyle = v;
                    break;
                case "secondsStyle":
                    if (["badge", "supersub", "tower", "inline"].includes(v)) lockRoot.secondsStyle = v;
                    break;
                case "clockFont":
                    if (["display", "sans", "mono", "serif", "custom"].includes(v)) lockRoot.clockFont = v;
                    break;
                case "customClockFontFamily": lockRoot.customClockFontFamily = v; break;
                case "clockWeight":
                    if (["light", "bold", "black"].includes(v)) lockRoot.clockWeight = v;
                    break;
                case "clockWeightValue": lockRoot.clockWeightValue = Math.round(parseClamped(v, 0, 900, 0)); break;
                case "clockLetterSpacing": lockRoot.clockLetterSpacing = parseClamped(v, -4.0, 12.0, 0.0); break;
                case "dateScale": lockRoot.dateScale = parseClamped(v, 0.70, 1.60, 1.0); break;
                case "quoteScale": lockRoot.quoteScale = parseClamped(v, 0.80, 1.60, 1.0); break;
                case "dateFormat": if (v !== "") lockRoot.dateFormat = v; break;
                case "textCase":
                    if (["lower", "normal", "upper"].includes(v)) lockRoot.textCase = v;
                    break;
                case "pwMaskChar": if (v !== "") lockRoot.pwMaskChar = v; break;
                case "autoSubmitLength": lockRoot.autoSubmitLength = parseBool(v, lockRoot.autoSubmitLength); break;
                case "autoSubmitTargetLen": lockRoot.autoSubmitTargetLen = Math.round(parseClamped(v, 4, 32, 8)); break;
                case "stageWidth": lockRoot.stageWidth = Math.round(parseClamped(v, 340, 620, 448)); break;
                case "stageBlockGap": lockRoot.stageBlockGap = Math.round(parseClamped(v, 4, 48, 20)); break;
                case "stageAlign":
                    if (["left", "center", "right"].includes(v)) lockRoot.stageAlign = v;
                    break;
                case "shapePreset":
                    if (["theme", "pill", "squircle", "sharp", "custom"].includes(v)) lockRoot.shapePreset = v;
                    break;
                case "customCornerRadius": lockRoot.customCornerRadius = Math.round(parseClamped(v, 0, 44, 18)); break;
                case "cardBorderWidth": lockRoot.cardBorderWidth = Math.round(parseClamped(v, 0, 3, 1)); break;
                case "cardOpacityBoost": lockRoot.cardOpacityBoost = parseClamped(v, -0.45, 0.45, 0.0); break;
                case "layoutPosition":
                    if (["center", "top", "bottom", "left", "right", "custom"].includes(v)) lockRoot.layoutPosition = v;
                    break;
                case "stackOrder":
                    if (v.includes("clock") && v.includes("media") && v.includes("password")) lockRoot.stackOrder = v;
                    break;
                case "dateAboveClock": lockRoot.dateAboveClock = parseBool(v, lockRoot.dateAboveClock); break;
                case "customNormX": lockRoot.customNormX = parseClamped(v, 0.0, 1.0, 0.5); break;
                case "customNormY": lockRoot.customNormY = parseClamped(v, 0.0, 1.0, 0.5); break;
                case "clockScale": lockRoot.clockScale = parseClamped(v, 0.65, 1.65, 1.0); break;
                case "quoteMode":
                    if (["smart", "hyprland", "delirium", "quotes", "actions", "custom", "off"].includes(v)) lockRoot.quoteMode = v;
                    break;
                case "customQuoteText": lockRoot.customQuoteText = v; break;
                case "wrongPasswordText": lockRoot.wrongPasswordText = v; break;
                case "unlockedText": lockRoot.unlockedText = v; break;
                case "checkingText": lockRoot.checkingText = v; break;
                case "passwordPlaceholder": lockRoot.passwordPlaceholder = v; break;
                case "showAttemptBadge": lockRoot.showAttemptBadge = parseBool(v, lockRoot.showAttemptBadge); break;
                case "backdropMode":
                    if (["auto", "dark", "light"].includes(v)) lockRoot.backdropMode = v;
                    break;
                case "backdropTexture":
                    if (["none", "dots", "grid"].includes(v)) lockRoot.backdropTexture = v;
                    break;
                case "lockTransition":
                    if (["blur-dissolve", "slide-up", "zoom-snap", "curtain-fade", "editorial-stagger", "hyprland"].includes(v)) lockRoot.lockTransition = v;
                    break;
                case "lockAnimSpeed":
                    if (["snappy", "hyprland", "smooth", "cinematic"].includes(v)) lockRoot.lockAnimSpeed = v;
                    break;
                case "pamService":
                    if (lockRoot.isAllowedPamService(v)) lockRoot.pamService = v;
                    break;
                case "scrimDim": lockRoot.scrimDim = parseClamped(v, 0.05, 0.98, 0.58); break;
                case "vignetteStrength": lockRoot.vignetteStrength = parseClamped(v, 0.0, 0.95, 0.35); break;
                case "focusZoom": lockRoot.focusZoom = parseClamped(v, 1.0, 1.25, 1.05); break;
                case "backdropTexOpacity": lockRoot.backdropTexOpacity = parseClamped(v, 0.02, 0.40, 0.09); break;
                case "backdropTexSpacing": lockRoot.backdropTexSpacing = Math.round(parseClamped(v, 12, 72, 28)); break;
                case "orbOpacity": lockRoot.orbOpacity = parseClamped(v, 0.0, 1.0, 0.85); break;
                case "orbScale": lockRoot.orbScale = parseClamped(v, 0.50, 1.80, 1.0); break;
                case "showMedia": lockRoot.showMediaCard = parseBool(v, lockRoot.showMediaCard); break;
                case "showMediaVisualizer": lockRoot.showMediaVisualizer = parseBool(v, lockRoot.showMediaVisualizer); break;
                case "showUser": lockRoot.showUserPill = parseBool(v, lockRoot.showUserPill); break;
                case "showStatusBar": lockRoot.showStatusBar = parseBool(v, lockRoot.showStatusBar); break;
                case "showSystemVol": lockRoot.showSystemVol = parseBool(v, lockRoot.showSystemVol); break;
                case "showPowerDock": lockRoot.showPowerDock = parseBool(v, lockRoot.showPowerDock); break;
                case "confirmPowerActions": lockRoot.confirmPowerActions = parseBool(v, lockRoot.confirmPowerActions); break;
                case "allowLogoutOnLock": lockRoot.allowLogoutOnLock = parseBool(v, lockRoot.allowLogoutOnLock); break;
                case "showScreenCorners": lockRoot.showScreenCorners = parseBool(v, lockRoot.showScreenCorners); break;
                case "ambientOrbs": lockRoot.ambientOrbs = parseBool(v, lockRoot.ambientOrbs); break;
                case "albumArtBackdrop": lockRoot.albumArtBackdrop = parseBool(v, lockRoot.albumArtBackdrop); break;
                case "autoZenIdle": lockRoot.autoZenIdle = parseBool(v, lockRoot.autoZenIdle); break;
                case "autoZenSeconds": lockRoot.autoZenSeconds = Math.round(parseClamped(v, 5, 300, 30)); break;
                case "wallpaperSync": lockRoot.wallpaperSync = parseBool(v, lockRoot.wallpaperSync); break;
                case "customWallpaper": lockRoot.localWallpaperOverride = v; break;
                case "syncPaletteWithDesktop": lockRoot.syncPaletteWithDesktop = parseBool(v, lockRoot.syncPaletteWithDesktop); break;
                case "lockMatugenScheme":
                    if (lockRoot.allowedMatugenSchemes.includes(v)) lockRoot.lockMatugenScheme = v;
                    break;
                case "lockPalPrimary": lockRoot.lockPalPrimary = v; break;
                case "lockPalOnPrimary": lockRoot.lockPalOnPrimary = v; break;
                case "lockPalSecondary": lockRoot.lockPalSecondary = v; break;
                case "lockPalTertiary": lockRoot.lockPalTertiary = v; break;
                case "lockPalSurface": lockRoot.lockPalSurface = v; break;
                case "lockPalContainer": lockRoot.lockPalContainer = v; break;
                case "lockPalText": lockRoot.lockPalText = v; break;
                case "lockPalSubtext": lockRoot.lockPalSubtext = v; break;
                case "lockPalError": lockRoot.lockPalError = v; break;
                case "lockPalSource": lockRoot.lockPalSource = v; break;
                case "lockScrimColor": lockRoot.lockScrimColor = v; break;
                case "clockColorOverride": lockRoot.clockColorOverride = v; break;
                case "dateColorOverride": lockRoot.dateColorOverride = v; break;
                case "quoteColorOverride": lockRoot.quoteColorOverride = v; break;
                case "sddmIdentityLabel": lockRoot.sddmIdentityLabel = v; break;
                case "sddmShowDateBadge": lockRoot.sddmShowDateBadge = parseBool(v, lockRoot.sddmShowDateBadge); break;
                case "sddmGreetingOverride": lockRoot.sddmGreetingOverride = v; break;
            }
        }
    }

    function hydrateSettingsIfUnlocked() {
        if (lockRoot.locked || typeof Settings === "undefined" || !Settings) return;
        lockRoot._hydratingSettings = true;
        if ("lockAutoSubmitLength" in Settings) Settings.lockAutoSubmitLength = lockRoot.autoSubmitLength;
        if ("lockAutoSubmitTargetLen" in Settings) Settings.lockAutoSubmitTargetLen = lockRoot.autoSubmitTargetLen;
        if ("lockPamService" in Settings) Settings.lockPamService = lockRoot.safePamService;
        if ("lockShowPowerDock" in Settings) Settings.lockShowPowerDock = lockRoot.showPowerDock;
        if ("lockConfirmPowerActions" in Settings) Settings.lockConfirmPowerActions = lockRoot.confirmPowerActions;
        if ("lockAllowLogoutOnLock" in Settings) Settings.lockAllowLogoutOnLock = lockRoot.allowLogoutOnLock;
        if ("lockWallpaperSync" in Settings) Settings.lockWallpaperSync = lockRoot.wallpaperSync;
        if ("lockCustomWallpaper" in Settings) Settings.lockCustomWallpaper = lockRoot.localWallpaperOverride;
        if ("sddmIdentityLabel" in Settings) Settings.sddmIdentityLabel = lockRoot.sddmIdentityLabel;
        if ("sddmGreetingOverride" in Settings) Settings.sddmGreetingOverride = lockRoot.sddmGreetingOverride;
        if ("sddmShowDateBadge" in Settings) Settings.sddmShowDateBadge = lockRoot.sddmShowDateBadge;
        lockRoot._hydratingSettings = false;
    }

    function applyUnlockedSecuritySetting(key: string, value: var) {
        if (lockRoot.locked || lockRoot._hydratingSettings || !lockRoot.stateLoaded) return;
        switch (key) {
            case "lockAutoSubmitLength": {
                let next = Boolean(value);
                if (lockRoot.autoSubmitLength === next) return;
                lockRoot.autoSubmitLength = next;
                break;
            }
            case "lockAutoSubmitTargetLen": {
                let next = Math.max(4, Math.min(32, Math.round(Number(value) || 8)));
                if (lockRoot.autoSubmitTargetLen === next) return;
                lockRoot.autoSubmitTargetLen = next;
                break;
            }
            case "lockPamService": {
                let svc = String(value || "").trim();
                if (!lockRoot.isAllowedPamService(svc)) {
                    lockRoot.hydrateSettingsIfUnlocked();
                    return;
                }
                if (lockRoot.pamService === svc) return;
                lockRoot.pamService = svc;
                break;
            }
            case "lockShowPowerDock": {
                let next = Boolean(value);
                if (lockRoot.showPowerDock === next) return;
                lockRoot.showPowerDock = next;
                break;
            }
            case "lockConfirmPowerActions": {
                let next = Boolean(value);
                if (lockRoot.confirmPowerActions === next) return;
                lockRoot.confirmPowerActions = next;
                break;
            }
            case "lockAllowLogoutOnLock": {
                let next = Boolean(value);
                if (lockRoot.allowLogoutOnLock === next) return;
                lockRoot.allowLogoutOnLock = next;
                break;
            }
            case "lockWallpaperSync": {
                let next = Boolean(value);
                if (lockRoot.wallpaperSync === next) return;
                lockRoot.wallpaperSync = next;
                if (next) lockRoot.localWallpaperOverride = "";
                break;
            }
            case "lockCustomWallpaper": {
                let next = String(value || "").trim();
                if (lockRoot.localWallpaperOverride === next) return;
                lockRoot.localWallpaperOverride = next;
                break;
            }
            case "sddmIdentityLabel": {
                let next = String(value || "");
                if (lockRoot.sddmIdentityLabel === next) return;
                lockRoot.sddmIdentityLabel = next;
                break;
            }
            case "sddmGreetingOverride": {
                let next = String(value || "");
                if (lockRoot.sddmGreetingOverride === next) return;
                lockRoot.sddmGreetingOverride = next;
                break;
            }
            case "sddmShowDateBadge": {
                let next = Boolean(value);
                if (lockRoot.sddmShowDateBadge === next) return;
                lockRoot.sddmShowDateBadge = next;
                break;
            }
            default:
                return;
        }
        lockRoot.flushStateToDisk();
    }

    Connections {
        target: (typeof Settings !== "undefined" && Settings) ? Settings : null
        ignoreUnknownSignals: true
        function onLockAutoSubmitLengthChanged() { lockRoot.applyUnlockedSecuritySetting("lockAutoSubmitLength", Settings.lockAutoSubmitLength); }
        function onLockAutoSubmitTargetLenChanged() { lockRoot.applyUnlockedSecuritySetting("lockAutoSubmitTargetLen", Settings.lockAutoSubmitTargetLen); }
        function onLockPamServiceChanged() { lockRoot.applyUnlockedSecuritySetting("lockPamService", Settings.lockPamService); }
        function onLockShowPowerDockChanged() { lockRoot.applyUnlockedSecuritySetting("lockShowPowerDock", Settings.lockShowPowerDock); }
        function onLockConfirmPowerActionsChanged() { lockRoot.applyUnlockedSecuritySetting("lockConfirmPowerActions", Settings.lockConfirmPowerActions); }
        function onLockAllowLogoutOnLockChanged() { lockRoot.applyUnlockedSecuritySetting("lockAllowLogoutOnLock", Settings.lockAllowLogoutOnLock); }
        function onLockWallpaperSyncChanged() { lockRoot.applyUnlockedSecuritySetting("lockWallpaperSync", Settings.lockWallpaperSync); }
        function onLockCustomWallpaperChanged() { lockRoot.applyUnlockedSecuritySetting("lockCustomWallpaper", Settings.lockCustomWallpaper); }
        function onSddmIdentityLabelChanged() { lockRoot.applyUnlockedSecuritySetting("sddmIdentityLabel", Settings.sddmIdentityLabel); }
        function onSddmGreetingOverrideChanged() { lockRoot.applyUnlockedSecuritySetting("sddmGreetingOverride", Settings.sddmGreetingOverride); }
        function onSddmShowDateBadgeChanged() { lockRoot.applyUnlockedSecuritySetting("sddmShowDateBadge", Settings.sddmShowDateBadge); }
    }

    function loadState() {
        let raw = lockStateFile.text();
        if (!raw || raw.trim() === "") {
            lockRoot.stateLoaded = true;
            lockRoot.hydrateSettingsIfUnlocked();
            return;
        }

        lockRoot.applyStateMap(ConfFmt.parseFlatConf(raw));

        if (lockRoot.syncClockGlobal && typeof Settings !== "undefined" && Settings) {
            if (Settings.clockMilitary !== undefined) lockRoot.sandboxClock24h = Boolean(Settings.clockMilitary);
            if (Settings.clockShowSeconds !== undefined) lockRoot.showSeconds = Boolean(Settings.clockShowSeconds);
        }

        lockRoot.stateLoaded = true;
        lockRoot.hydrateSettingsIfUnlocked();
    }

    function applyCustomLockMap(parsed, presetName) {
        if (!parsed) return;
        if (parsed.builtin) {
            lockRoot.applyPreset(String(parsed.builtin));
            return;
        }
        if (lockRoot.studioLocked) return;
        if (lockRoot.locked) {
            let filtered = {};
            for (const k in parsed) {
                if (!lockRoot.securitySensitiveKeys.includes(k)) filtered[k] = parsed[k];
            }
            lockRoot.applyStateMap(filtered);
        } else {
            lockRoot.applyStateMap(parsed);
        }
        lockRoot.refreshQuotes();
        lockRoot._internalSaveSandbox(false);
    }

    function applyPreset(presetName: string) {
        if (lockRoot.studioLocked) return;
        if (presetName === "expressive") {
            lockRoot.clockStyle = "stacked";
            lockRoot.clockFont = "display";
            lockRoot.clockWeight = "bold";
            lockRoot.secondsStyle = "badge";
            lockRoot.showSeconds = true;
            lockRoot.layoutPosition = "center";
            lockRoot.stackOrder = "clock,media,password";
            lockRoot.shapePreset = "squircle";
            lockRoot.lockTransition = "blur-dissolve";
            lockRoot.backdropTexture = "none";
            lockRoot.clockScale = 1.08;
            lockRoot.scrimDim = 0.54;
            lockRoot.vignetteStrength = 0.40;
            lockRoot.ambientOrbs = true;
            lockRoot.dateAboveClock = true;
        } else if (presetName === "cards") {
            lockRoot.clockStyle = "split";
            lockRoot.clockFont = "display";
            lockRoot.clockWeight = "bold";
            lockRoot.secondsStyle = "badge";
            lockRoot.showSeconds = true;
            lockRoot.layoutPosition = "center";
            lockRoot.stackOrder = "clock,password,media";
            lockRoot.shapePreset = "squircle";
            lockRoot.lockTransition = "zoom-snap";
            lockRoot.backdropTexture = "dots";
            lockRoot.clockScale = 1.0;
            lockRoot.scrimDim = 0.62;
            lockRoot.vignetteStrength = 0.45;
            lockRoot.ambientOrbs = true;
            lockRoot.dateAboveClock = false;
        } else if (presetName === "editorial") {
            lockRoot.clockStyle = "editorial";
            lockRoot.clockFont = "serif";
            lockRoot.clockWeight = "bold";
            lockRoot.showSeconds = true;
            lockRoot.secondsStyle = "tower";
            lockRoot.layoutPosition = "left";
            lockRoot.stackOrder = "clock,media,password";
            lockRoot.shapePreset = "pill";
            lockRoot.lockTransition = "editorial-stagger";
            lockRoot.backdropTexture = "none";
            lockRoot.clockScale = 1.05;
            lockRoot.scrimDim = 0.48;
            lockRoot.vignetteStrength = 0.45;
            lockRoot.dateAboveClock = true;
        } else if (presetName === "cyber") {
            lockRoot.clockStyle = "digital";
            lockRoot.clockFont = "mono";
            lockRoot.clockWeight = "bold";
            lockRoot.showSeconds = true;
            lockRoot.secondsStyle = "inline";
            lockRoot.layoutPosition = "center";
            lockRoot.stackOrder = "clock,password,media";
            lockRoot.shapePreset = "sharp";
            lockRoot.lockTransition = "curtain-fade";
            lockRoot.backdropTexture = "grid";
            lockRoot.clockScale = 1.0;
            lockRoot.scrimDim = 0.65;
            lockRoot.vignetteStrength = 0.50;
            lockRoot.ambientOrbs = true;
        } else if (presetName === "minimal") {
            lockRoot.clockStyle = "minimal";
            lockRoot.clockFont = "sans";
            lockRoot.clockWeight = "light";
            lockRoot.showSeconds = false;
            lockRoot.layoutPosition = "top";
            lockRoot.stackOrder = "clock,password,media";
            lockRoot.shapePreset = "theme";
            lockRoot.lockTransition = "slide-up";
            lockRoot.backdropTexture = "none";
            lockRoot.clockScale = 0.95;
            lockRoot.scrimDim = 0.42;
            lockRoot.vignetteStrength = 0.20;
            lockRoot.ambientOrbs = false;
            lockRoot.dateAboveClock = false;
        }
        lockRoot._internalSaveSandbox(false);
        if (typeof PresetService !== "undefined" && PresetService) {
            PresetService._applyingLockPreset = true;
            PresetService.activeLockPresetName = presetName;
            PresetService._applyingLockPreset = false;
        }
    }

    function resetDefaults() {
        if (lockRoot.studioLocked) return;
        lockRoot.showClock = true;
        lockRoot.showDate = true;
        lockRoot.clockStyle = "inline";
        lockRoot.clockFont = "display";
        lockRoot.customClockFontFamily = "";
        lockRoot.clockWeight = "bold";
        lockRoot.clockWeightValue = 0;
        lockRoot.clockLetterSpacing = 0.0;
        lockRoot.dateScale = 1.0;
        lockRoot.quoteScale = 1.0;
        lockRoot.secondsStyle = "badge";
        lockRoot.dateFormat = "dddd, MMMM d";
        lockRoot.textCase = "lower";
        lockRoot.pwMaskChar = "•";
        if (!lockRoot.locked) {
            lockRoot.autoSubmitLength = false;
            lockRoot.autoSubmitTargetLen = 8;
        }
        lockRoot.stageWidth = 448;
        lockRoot.stageBlockGap = 20;
        lockRoot.stageAlign = "center";
        lockRoot.shapePreset = "theme";
        lockRoot.customCornerRadius = 18;
        lockRoot.cardBorderWidth = 1;
        lockRoot.cardOpacityBoost = 0.0;
        lockRoot.layoutPosition = "center";
        lockRoot.stackOrder = "clock,media,password";
        lockRoot.dateAboveClock = false;
        lockRoot.freeDragMode = false;
        lockRoot.customNormX = 0.5;
        lockRoot.customNormY = 0.5;
        lockRoot.clockScale = 1.0;
        lockRoot.backdropMode = "auto";
        lockRoot.backdropTexture = "none";
        lockRoot.backdropTexOpacity = 0.09;
        lockRoot.backdropTexSpacing = 28;
        lockRoot.orbOpacity = 0.85;
        lockRoot.orbScale = 1.0;
        lockRoot.lockTransition = "blur-dissolve";
        lockRoot.lockAnimSpeed = "smooth";
        lockRoot.scrimDim = 0.58;
        lockRoot.vignetteStrength = 0.35;
        lockRoot.focusZoom = 1.05;
        lockRoot.quoteMode = "smart";
        lockRoot.customQuoteText = "welcome back";
        lockRoot.wrongPasswordText = "incorrect password, try again";
        lockRoot.unlockedText = "welcome back...";
        lockRoot.checkingText = "authenticating...";
        lockRoot.passwordPlaceholder = "enter password to unlock...";
        lockRoot.showAttemptBadge = false;
        lockRoot.showMediaCard = true;
        lockRoot.showMediaVisualizer = true;
        lockRoot.showUserPill = true;
        lockRoot.showStatusBar = true;
        lockRoot.showSystemVol = true;
        if (!lockRoot.locked) {
            lockRoot.showPowerDock = true;
            lockRoot.confirmPowerActions = true;
            lockRoot.allowLogoutOnLock = true;
            lockRoot.pamService = lockRoot.defaultPamService;
        }
        lockRoot.showScreenCorners = true;
        lockRoot.ambientOrbs = true;
        lockRoot.albumArtBackdrop = false;
        lockRoot.autoZenIdle = false;
        lockRoot.autoZenSeconds = 30;
        if (!lockRoot.locked) {
            lockRoot.wallpaperSync = true;
            lockRoot.localWallpaperOverride = "";
        }
        lockRoot.syncPaletteWithDesktop = true;
        lockRoot.lockMatugenScheme = "scheme-tonal-spot";
        lockRoot.lockPalError = "";
        lockRoot.lockScrimColor = "";
        lockRoot.clockColorOverride = "";
        lockRoot.dateColorOverride = "";
        lockRoot.quoteColorOverride = "";
        if (!lockRoot.locked) {
            lockRoot.sddmIdentityLabel = "";
            lockRoot.sddmShowDateBadge = false;
            lockRoot.sddmGreetingOverride = "";
        }
        lockRoot.saveSandbox();
        lockRoot.hydrateSettingsIfUnlocked();
    }

    function surpriseMe() {
        if (lockRoot.studioLocked) return;
        const cStyles = ["inline", "stacked", "split", "typo", "digital", "editorial", "minimal"];
        const cFonts = ["display", "sans", "mono", "serif"];
        const cWeights = ["light", "bold", "black"];
        const sStyles = ["badge", "supersub", "tower", "inline"];
        const positions = ["center", "top", "bottom", "left", "right"];
        const shapes = ["theme", "pill", "squircle", "sharp"];
        const transitions = ["blur-dissolve", "slide-up", "zoom-snap", "curtain-fade", "editorial-stagger", "hyprland"];
        const textures = ["none", "none", "dots", "grid"];
        const orders = [
            "clock,media,password",
            "clock,password,media",
            "media,clock,password"
        ];
        const qModes = ["smart", "hyprland", "delirium", "quotes", "actions"];

        lockRoot.clockStyle = cStyles[Math.floor(Math.random() * cStyles.length)];
        lockRoot.clockFont = cFonts[Math.floor(Math.random() * cFonts.length)];
        lockRoot.clockWeight = cWeights[Math.floor(Math.random() * cWeights.length)];
        lockRoot.secondsStyle = sStyles[Math.floor(Math.random() * sStyles.length)];
        lockRoot.shapePreset = shapes[Math.floor(Math.random() * shapes.length)];
        lockRoot.lockTransition = transitions[Math.floor(Math.random() * transitions.length)];
        lockRoot.backdropTexture = textures[Math.floor(Math.random() * textures.length)];
        lockRoot.showSeconds = true;
        lockRoot.layoutPosition = positions[Math.floor(Math.random() * positions.length)];
        lockRoot.stackOrder = orders[Math.floor(Math.random() * orders.length)];
        lockRoot.dateAboveClock = Math.random() > 0.5;
        lockRoot.sandboxClock24h = Math.random() > 0.45;
        lockRoot.clockScale = Math.round((0.86 + Math.random() * 0.40) * 100) / 100;
        lockRoot.scrimDim = Math.round((0.38 + Math.random() * 0.36) * 100) / 100;
        lockRoot.vignetteStrength = Math.round((0.15 + Math.random() * 0.45) * 100) / 100;
        lockRoot.focusZoom = Math.round((1.03 + Math.random() * 0.09) * 100) / 100;
        lockRoot.ambientOrbs = Math.random() > 0.25;
        lockRoot.quoteMode = qModes[Math.floor(Math.random() * qModes.length)];
        lockRoot.refreshQuotes();
        lockRoot.saveSandbox();
    }

    function syncToGlobalSettings() {
        if (lockRoot.syncClockGlobal && typeof Settings !== "undefined" && Settings) {
            let fmt = lockRoot.sandboxClock24h
                ? (lockRoot.showSeconds ? "HH:mm:ss" : "HH:mm")
                : (lockRoot.showSeconds ? "h:mm:ss ap" : "h:mm ap");
            Settings.clockFormat = fmt;
            Settings.clockMilitary = lockRoot.sandboxClock24h;
            Settings.clockShowSeconds = lockRoot.showSeconds;
            if (Settings.save) Settings.save();
        }
    }

    function _internalSaveSandbox(markCustom: bool) {
        if (markCustom && typeof PresetService !== "undefined" && PresetService?.markLockCustom) {
            PresetService.markLockCustom();
        }
        syncToGlobalSettings();
        saveDebounceTimer.restart();
    }

    function saveSandbox() {
        _internalSaveSandbox(true);
    }

    function serializeStateLines() {
        return [
            "# Quickshell native lockscreen studio configuration",
            "studioLocked=" + (lockRoot.studioLocked ? "1" : "0"),
            "syncClockGlobal=" + (lockRoot.syncClockGlobal ? "1" : "0"),
            "showClock=" + (lockRoot.showClock ? "1" : "0"),
            "showDate=" + (lockRoot.showDate ? "1" : "0"),
            "clock24h=" + (lockRoot.sandboxClock24h ? "1" : "0"),
            "showSeconds=" + (lockRoot.showSeconds ? "1" : "0"),
            "clockStyle=" + ConfFmt.escapeField(lockRoot.clockStyle),
            "clockFont=" + ConfFmt.escapeField(lockRoot.clockFont),
            "customClockFontFamily=" + ConfFmt.escapeField(lockRoot.customClockFontFamily),
            "clockWeight=" + ConfFmt.escapeField(lockRoot.clockWeight),
            "clockWeightValue=" + lockRoot.clockWeightValue,
            "clockLetterSpacing=" + Number(lockRoot.clockLetterSpacing).toFixed(1),
            "dateScale=" + Number(lockRoot.dateScale).toFixed(2),
            "quoteScale=" + Number(lockRoot.quoteScale).toFixed(2),
            "secondsStyle=" + ConfFmt.escapeField(lockRoot.secondsStyle),
            "dateFormat=" + ConfFmt.escapeField(lockRoot.dateFormat),
            "textCase=" + ConfFmt.escapeField(lockRoot.textCase),
            "pwMaskChar=" + ConfFmt.escapeField(lockRoot.pwMaskChar),
            "autoSubmitLength=" + (lockRoot.autoSubmitLength ? "1" : "0"),
            "autoSubmitTargetLen=" + lockRoot.autoSubmitTargetLen,
            "stageWidth=" + lockRoot.stageWidth,
            "stageBlockGap=" + lockRoot.stageBlockGap,
            "stageAlign=" + ConfFmt.escapeField(lockRoot.stageAlign),
            "shapePreset=" + ConfFmt.escapeField(lockRoot.shapePreset),
            "customCornerRadius=" + lockRoot.customCornerRadius,
            "cardBorderWidth=" + lockRoot.cardBorderWidth,
            "cardOpacityBoost=" + Number(lockRoot.cardOpacityBoost).toFixed(2),
            "layoutPosition=" + ConfFmt.escapeField(lockRoot.layoutPosition),
            "stackOrder=" + ConfFmt.escapeField(lockRoot.stackOrder),
            "dateAboveClock=" + (lockRoot.dateAboveClock ? "1" : "0"),
            "customNormX=" + Number(lockRoot.customNormX).toFixed(4),
            "customNormY=" + Number(lockRoot.customNormY).toFixed(4),
            "clockScale=" + Number(lockRoot.clockScale).toFixed(2),
            "quoteMode=" + ConfFmt.escapeField(lockRoot.quoteMode),
            "customQuoteText=" + ConfFmt.escapeField(lockRoot.customQuoteText),
            "wrongPasswordText=" + ConfFmt.escapeField(lockRoot.wrongPasswordText),
            "unlockedText=" + ConfFmt.escapeField(lockRoot.unlockedText),
            "checkingText=" + ConfFmt.escapeField(lockRoot.checkingText),
            "passwordPlaceholder=" + ConfFmt.escapeField(lockRoot.passwordPlaceholder),
            "showAttemptBadge=" + (lockRoot.showAttemptBadge ? "1" : "0"),
            "backdropMode=" + ConfFmt.escapeField(lockRoot.backdropMode),
            "backdropTexture=" + ConfFmt.escapeField(lockRoot.backdropTexture),
            "lockTransition=" + ConfFmt.escapeField(lockRoot.lockTransition),
            "lockAnimSpeed=" + ConfFmt.escapeField(lockRoot.lockAnimSpeed),
            "pamService=" + ConfFmt.escapeField(lockRoot.isAllowedPamService(lockRoot.pamService) ? lockRoot.pamService : lockRoot.defaultPamService),
            "scrimDim=" + Number(lockRoot.scrimDim).toFixed(2),
            "vignetteStrength=" + Number(lockRoot.vignetteStrength).toFixed(2),
            "focusZoom=" + Number(lockRoot.focusZoom).toFixed(3),
            "backdropTexOpacity=" + Number(lockRoot.backdropTexOpacity).toFixed(2),
            "backdropTexSpacing=" + lockRoot.backdropTexSpacing,
            "orbOpacity=" + Number(lockRoot.orbOpacity).toFixed(2),
            "orbScale=" + Number(lockRoot.orbScale).toFixed(2),
            "showMedia=" + (lockRoot.showMediaCard ? "1" : "0"),
            "showMediaVisualizer=" + (lockRoot.showMediaVisualizer ? "1" : "0"),
            "showUser=" + (lockRoot.showUserPill ? "1" : "0"),
            "showStatusBar=" + (lockRoot.showStatusBar ? "1" : "0"),
            "showSystemVol=" + (lockRoot.showSystemVol ? "1" : "0"),
            "showPowerDock=" + (lockRoot.showPowerDock ? "1" : "0"),
            "confirmPowerActions=" + (lockRoot.confirmPowerActions ? "1" : "0"),
            "allowLogoutOnLock=" + (lockRoot.allowLogoutOnLock ? "1" : "0"),
            "showScreenCorners=" + (lockRoot.showScreenCorners ? "1" : "0"),
            "ambientOrbs=" + (lockRoot.ambientOrbs ? "1" : "0"),
            "albumArtBackdrop=" + (lockRoot.albumArtBackdrop ? "1" : "0"),
            "autoZenIdle=" + (lockRoot.autoZenIdle ? "1" : "0"),
            "autoZenSeconds=" + lockRoot.autoZenSeconds,
            "wallpaperSync=" + (lockRoot.wallpaperSync ? "1" : "0"),
            "customWallpaper=" + ConfFmt.escapeField(lockRoot.localWallpaperOverride),
            "syncPaletteWithDesktop=" + (lockRoot.syncPaletteWithDesktop ? "1" : "0"),
            "lockMatugenScheme=" + ConfFmt.escapeField(lockRoot.lockMatugenScheme),
            "lockPalPrimary=" + ConfFmt.escapeField(lockRoot.lockPalPrimary),
            "lockPalOnPrimary=" + ConfFmt.escapeField(lockRoot.lockPalOnPrimary),
            "lockPalSecondary=" + ConfFmt.escapeField(lockRoot.lockPalSecondary),
            "lockPalTertiary=" + ConfFmt.escapeField(lockRoot.lockPalTertiary),
            "lockPalSurface=" + ConfFmt.escapeField(lockRoot.lockPalSurface),
            "lockPalContainer=" + ConfFmt.escapeField(lockRoot.lockPalContainer),
            "lockPalText=" + ConfFmt.escapeField(lockRoot.lockPalText),
            "lockPalSubtext=" + ConfFmt.escapeField(lockRoot.lockPalSubtext),
            "lockPalError=" + ConfFmt.escapeField(lockRoot.lockPalError),
            "lockPalSource=" + ConfFmt.escapeField(lockRoot.lockPalSource),
            "lockScrimColor=" + ConfFmt.escapeField(lockRoot.lockScrimColor),
            "clockColorOverride=" + ConfFmt.escapeField(lockRoot.clockColorOverride),
            "dateColorOverride=" + ConfFmt.escapeField(lockRoot.dateColorOverride),
            "quoteColorOverride=" + ConfFmt.escapeField(lockRoot.quoteColorOverride),
            "sddmIdentityLabel=" + ConfFmt.escapeField(lockRoot.sddmIdentityLabel),
            "sddmShowDateBadge=" + (lockRoot.sddmShowDateBadge ? "1" : "0"),
            "sddmGreetingOverride=" + ConfFmt.escapeField(lockRoot.sddmGreetingOverride)
        ];
    }

    function flushStateToDisk() {
        lockStateFile.setText(serializeStateLines().join("\n") + "\n");
        if (lockRoot.sddmSyncScript && !lockRoot.locked) {
            Quickshell.execDetached(["python3", lockRoot.sddmSyncScript]);
        }
    }

    property string _pendingTokenOp: ""
    property Process lockTokenProc: Process {
        running: false
        onExited: {
            let nextOp = lockRoot._pendingTokenOp;
            lockRoot._pendingTokenOp = "";
            if (nextOp !== "") lockRoot._runTokenOp(nextOp);
        }
    }

    function _runTokenOp(op: string) {
        if (lockRoot.runtimeDir === "" || lockRoot.lockTokenPath === "") return;
        if (op === "write") {
            lockTokenProc.command = [
                "sh", "-c",
                "d=\"$1\"; f=\"$2\"; [ -n \"$d\" ] && [ \"$d\" != \"/tmp\" ] && [ -n \"$f\" ] || exit 0; " +
                "mkdir -p -- \"$d\" && [ ! -L \"$d\" ] && chmod 700 -- \"$d\" || exit 1; " +
                "[ ! -L \"$f\" ] || exit 1; " +
                "tmp=$(mktemp \"$d/.qs_lock.XXXXXX\") && printf 'locked\\n' > \"$tmp\" && chmod 600 -- \"$tmp\" && mv -f -- \"$tmp\" \"$f\"",
                "--", lockRoot.runtimeDir, lockRoot.lockTokenPath
            ];
        } else {
            lockTokenProc.command = [
                "sh", "-c",
                "[ -n \"$1\" ] && [ ! -L \"$1\" ] && rm -f -- \"$1\" || true",
                "--", lockRoot.lockTokenPath
            ];
        }
        lockTokenProc.running = true;
    }

    function _enqueueTokenOp(op: string) {
        if (lockRoot.runtimeDir === "" || lockRoot.lockTokenPath === "") return;
        if (lockTokenProc.running) {
            _pendingTokenOp = op;
            return;
        }
        _runTokenOp(op);
    }

    function writeLockToken() {
        _enqueueTokenOp("write");
    }

    function clearLockToken() {
        _enqueueTokenOp("remove");
    }

    property FileView lockTokenFile: FileView {
        path: lockRoot.lockTokenPath
        blockLoading: true
        watchChanges: false
        printErrors: false
        onLoaded: {
            if (lockRoot.noNewPrivsActive) {
                lockRoot.clearLockToken();
                return;
            }
            if (lockRoot.currentUser === "") return;
            let t = (text() || "").trim();
            if (t === "locked" && !lockRoot.locked) {
                lockRoot.locked = true;
            }
        }
    }

    property Process mkdirProc: Process {
        command: [
            "sh", "-c",
            "if [ -n \"$1\" ]; then mkdir -p -- \"$1\"; fi; if [ -n \"$2\" ] && [ \"$2\" != \"/tmp\" ]; then mkdir -p -- \"$2\" && [ ! -L \"$2\" ] && chmod 700 -- \"$2\"; fi",
            "--", lockRoot.lockStateDir, lockRoot.runtimeDir
        ]
    }

    property Process splashProc: Process {
        command: ["hyprctl", "splash"]
        stdout: StdioCollector {
            onStreamFinished: {
                let raw = (text || "").trim();
                if (raw !== "" && !raw.toLowerCase().startsWith("error") && !raw.toLowerCase().startsWith("unknown")) {
                    lockRoot.hyprSplash = raw;
                } else if (lockRoot.hyprSplash === "") {
                    lockRoot.hyprSplash = "Hyprland: Lua-powered Wayland compositor";
                }
            }
        }
    }

    // checks caps lock, active xkb layout, AND whether pam_faillock has locked the user out
    property bool faillockTripped: false
    property Process kbPollProc: Process {
        command: [
            "sh", "-c",
            "caps=0; for f in /sys/class/leds/*capslock*/brightness; do [ -f \"$f\" ] && [ \"$(cat \"$f\" 2>/dev/null)\" = \"1\" ] && caps=1 && break; done; " +
            "lay=$(hyprctl devices -j 2>/dev/null | grep -o '\"active_keymap\": *\"[^\"]*\"' | head -n1 | cut -d'\"' -f4); " +
            "deny=3; " +
            "if [ -r /etc/security/faillock.conf ]; then d=$(awk -F= '/^[[:space:]]*deny[[:space:]]*=/{gsub(/[^0-9]/,\"\",$2); if ($2+0>0) print $2+0}' /etc/security/faillock.conf | tail -n1); [ -n \"$d\" ] && deny=\"$d\"; fi; " +
            "fl=0; if [ -n \"$1\" ]; then fl=$(faillock --user \"$1\" 2>/dev/null | awk 'NR>1 && $NF==\"V\"{c++} END{print c+0}'); fi; " +
            "printf '%s|%s|%s|%s\\n' \"$caps\" \"$lay\" \"$fl\" \"$deny\"",
            "--", lockRoot.currentUser
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                let raw = (text || "").trim();
                let parts = raw.split("|");
                if (parts.length >= 2) {
                    lockRoot.capsLockActive = parts[0].trim() === "1";
                    let fullLay = parts[1].trim();
                    if (fullLay !== "") {
                        let paren = fullLay.match(/\(([A-Za-z0-9_-]{2,5})\)/);
                        lockRoot.kbLayoutShort = paren ? paren[1] : fullLay.slice(0, 3);
                    }
                }
                if (parts.length >= 4) {
                    let denyParsed = parseInt(parts[3].trim(), 10);
                    lockRoot.faillockDenyLimit = (!isNaN(denyParsed) && denyParsed > 0) ? denyParsed : 3;
                }
                if (parts.length >= 3) {
                    let validFails = parseInt(parts[2].trim(), 10) || 0;
                    lockRoot.faillockTripped = validFails >= lockRoot.faillockDenyLimit;
                    if (lockRoot.authFailed && lockRoot.faillockTripped) {
                        lockRoot.pamFeedback = "account locked by pam_faillock (run 'faillock --reset' in tty)";
                        lockRoot.pamFeedbackIsError = true;
                    }
                }
            }
        }
    }

    function pollKeyboardState() {
        if (!kbPollProc.running) kbPollProc.running = true;
    }

    function scheduleKeyboardPoll() {
        kbPollDelayTimer.restart();
    }

    function switchKeyboardLayout() {
        Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", "next"]);
        kbPollDelayTimer.restart();
    }

    Timer {
        id: kbPollDelayTimer
        interval: 80
        repeat: false
        onTriggered: lockRoot.pollKeyboardState()
    }

    function pickSmartCategory(): string {
        let batPresent = UPower.displayDevice?.isPresent ?? false;
        let batPct = Math.round((UPower.displayDevice?.percentage ?? 1.0) * 100);
        let isCharging = UPower.displayDevice?.state === UPowerDeviceState.Charging;

        if (batPresent && !isCharging && batPct <= 20) return "battery_low";
        if (batPresent && isCharging && batPct < 95) return "battery_charging";
        if (lockRoot.anyPlayerPlaying) return "media_playing";
        if (typeof NetworkService !== "undefined" && NetworkService && !NetworkService.isConnected && !NetworkService.isWiredConnected) {
            return "network_off";
        }
        if (lockRoot.defaultSink?.audio?.muted) return "volume_muted";
        if ((lockRoot.defaultSink?.audio?.volume ?? 0) > 0.95) return "volume_high";
        return "system";
    }

    function refreshQuotes() {
        let mode = lockRoot.quoteMode;
        if (mode === "off" || mode === "custom") return;

        let cat = (mode === "smart" || mode === "quotes") ? pickSmartCategory() : "system";
        let srcMode = (mode === "smart") ? "actions" : mode;
        if (Theme.rollFlavor) {
            lockRoot.rolledQuote = Theme.rollFlavor(cat, srcMode, lockRoot.rolledQuote, "");
        } else {
            let pool = Theme.getFlavorPool ? Theme.getFlavorPool(srcMode, cat) : (Theme.flavorQuotes?.[cat] ?? Theme.flavorQuotes?.system);
            if (pool && pool.length > 0) {
                let idx = Math.floor(Math.random() * pool.length);
                lockRoot.rolledQuote = pool[idx] || "";
            } else if (Theme.getFlavor) {
                lockRoot.rolledQuote = Theme.getFlavor(cat, "", srcMode) || "";
            }
        }
    }

    readonly property string activeQuoteText: {
        if (lockRoot.quoteMode === "off") return "";
        if (lockRoot.quoteMode === "custom") return fmtText(lockRoot.customQuoteText);
        return fmtText(lockRoot.rolledQuote || (Theme.getFlavor ? Theme.getFlavor(pickSmartCategory(), lockRoot.hyprSplash, lockRoot.quoteMode === "smart" ? "actions" : lockRoot.quoteMode) : lockRoot.hyprSplash));
    }

    function numberToWords(n: int): string {
        const ones = [
            "Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine",
            "Ten", "Eleven", "Twelve", "Thirteen", "Fourteen", "Fifteen", "Sixteen",
            "Seventeen", "Eighteen", "Nineteen"
        ];
        const tens = ["", "", "Twenty", "Thirty", "Forty", "Fifty"];
        if (n < 0 || n >= 60) return String(n);
        if (n < 20) return fmtText(ones[n]);
        let t = Math.floor(n / 10);
        let r = n % 10;
        return fmtText(r === 0 ? tens[t] : (tens[t] + "-" + ones[r].toLowerCase()));
    }

    function fixCoverUrl(url): string {
        return Theme.fixCoverUrl(url);
    }

    function formatTime(seconds): string {
        return Theme.formatTime(seconds);
    }

    function formatBatteryEta(): string {
        let dev = UPower.displayDevice;
        if (!dev || !dev.isPresent) return "";
        let isChg = dev.state === UPowerDeviceState.Charging;
        let sec = isChg ? (dev.timeToFull ?? 0) : (dev.timeToEmpty ?? 0);
        if (!sec || sec <= 60 || isNaN(sec)) return "";
        return fmtText((isChg ? "full in " : "left ") + Theme.formatUptime(Math.round(sec)));
    }

    Component.onCompleted: {
        mkdirProc.running = true;
        refreshQuotes();
        syncQuantizerArt();
        if (typeof PresetService !== "undefined" && PresetService?.registerLockHandlers) {
            PresetService.registerLockHandlers(
                () => lockRoot.serializeStateLines(),
                (parsed, presetName) => lockRoot.applyCustomLockMap(parsed, presetName)
            );
        }
        if (!lockRoot.isAllowedPamService(lockRoot.pamService)) {
            lockRoot.pamService = lockRoot.defaultPamService;
        }
        if (lockRoot.stateLoaded) {
            lockRoot.hydrateSettingsIfUnlocked();
        }
        let t = lockRoot.lockTokenPath !== "" ? (lockTokenFile.text() || "").trim() : "";
        if (lockRoot.noNewPrivsActive) {
            lockRoot.locked = false;
            if (sessionPersist.wasLocked || t === "locked") {
                console.warn("[LockScreen] refusing auto-relock on startup under NoNewPrivs=1");
                sessionPersist.wasLocked = false;
                lockRoot.clearLockToken();
            }
        } else if (sessionPersist.wasLocked || t === "locked") {
            if (lockRoot.currentUser === "") {
                console.warn("[LockScreen] refusing auto-relock on startup with empty currentUser");
                sessionPersist.wasLocked = false;
                lockRoot.locked = false;
                lockRoot.clearLockToken();
            } else {
                if (sessionPersist.lockedAtEpochMs > 0) {
                    lockRoot.lockedAtTime = new Date(sessionPersist.lockedAtEpochMs);
                }
                lockRoot.failedAttempts = sessionPersist.failedCount;
                lockRoot.locked = true;
            }
        }
    }

    function pickRandomWallpaperInMemory(): string {
        if (typeof WallpaperService !== "undefined" && WallpaperService) {
            if (typeof WallpaperService.getRandomWallpaperPath === "function") {
                let wp = WallpaperService.getRandomWallpaperPath();
                if (wp && wp !== "") return wp;
            }
            if (WallpaperService.wallpaperList && WallpaperService.wallpaperList.length > 0) {
                let list = WallpaperService.wallpaperList;
                let item = list[Math.floor(Math.random() * list.length)];
                let p = item?.path ?? item?.url ?? "";
                if (p !== "") return p;
            }
            if (WallpaperService.currentWallpaperPath) return WallpaperService.currentWallpaperPath;
            if (WallpaperService.currWallStatic) return WallpaperService.currWallStatic;
        }
        return "";
    }

    signal triggerShake()
    signal clearAllInputs()

    onLockedChanged: {
        if (locked) {
            if (lockRoot.noNewPrivsActive || lockRoot.currentUser === "") {
                console.warn("[LockScreen] refusing lock (NoNewPrivs=1 or empty user)");
                locked = false;
                return;
            }
            syncQuantizerArt();
            if (!sessionPersist.wasLocked) {
                lockedAtTime = new Date();
                sessionPersist.lockedAtEpochMs = lockedAtTime.getTime();
                failedAttempts = 0;
                sessionPersist.failedCount = 0;
            }
            sessionPersist.wasLocked = true;
            authFailed = false;
            isChecking = false;
            pamRespondedThisTurn = false;
            pamHasModuleMessage = false;
            pamErroredThisTurn = false;
            pamSettledThisTurn = false;
            pamFeedback = "";
            pamFeedbackIsError = false;
            pendingPassword = "";
            sharedPassword = "";
            freeDragMode = false;
            zenMode = false;
            clearAllInputs();

            if (syncClockGlobal && typeof Settings !== "undefined" && Settings) {
                if (Settings.clockMilitary !== undefined) sandboxClock24h = Boolean(Settings.clockMilitary);
                if (Settings.clockShowSeconds !== undefined) showSeconds = Boolean(Settings.clockShowSeconds);
            }
            refreshQuotes();
            pollKeyboardState();
            writeLockToken();
        } else {
            _activePamAttemptId = -1;
            if (pam.active) pam.abort();
            pamSafetyTimeout.stop();
            unlockFinalizeTimer.stop();
            shakeTimer.stop();
            kbPollDelayTimer.stop();
            unlocking = false;
            isChecking = false;
            authFailed = false;
            pamRespondedThisTurn = false;
            pamHasModuleMessage = false;
            pamErroredThisTurn = false;
            pamSettledThisTurn = false;
            pamFeedback = "";
            pamFeedbackIsError = false;
            faillockTripped = false;
            activeSurface = null;
            sessionPersist.wasLocked = false;
            sessionPersist.lockedAtEpochMs = 0;
            sessionPersist.failedCount = 0;
            failedAttempts = 0;
            pendingPassword = "";
            sharedPassword = "";
            freeDragMode = false;
            zenMode = false;
            clearAllInputs();
            syncToGlobalSettings();
            hydrateSettingsIfUnlocked();
            clearLockToken();
        }
    }

    onIsLightChanged: {
        if (lockRoot.stateLoaded && !lockRoot.syncPaletteWithDesktop && !lockRoot.wallpaperSync && lockRoot.localWallpaperOverride !== "") {
            lockRoot.extractLockPalette(lockRoot.localWallpaperOverride);
        }
    }

    Timer {
        id: unlockFinalizeTimer
        interval: lockRoot.unlockDurationMs
        repeat: false
        onTriggered: {
            lockRoot.unlocking = false;
            lockRoot.locked = false;
        }
    }

    function beginUnlockTransition() {
        if (!lockRoot.locked || lockRoot.unlocking) return;
        lockRoot.unlocking = true;
        unlockFinalizeTimer.interval = Math.max(80, lockRoot.unlockDurationMs);
        unlockFinalizeTimer.restart();
    }

    Timer {
        interval: 75
        running: lockRoot.locked && !lockRoot.unlocking && lockRoot.anyPlayerPlaying && lockRoot.ambientOrbs && !lockRoot.zenMode
        repeat: true
        onTriggered: {
            lockRoot.wavePhase = (lockRoot.wavePhase + 0.28) % (Math.PI * 20);
        }
    }

    Timer {
        id: pamSafetyTimeout
        interval: 9000
        onTriggered: {
            if (lockRoot.isChecking && lockRoot._activePamAttemptId === lockRoot.pamAttemptId && lockRoot._activePamAttemptId >= 0) {
                lockRoot._activePamAttemptId = -1;
                if (pam.active) pam.abort();
                lockRoot.isChecking = false;
                lockRoot.pamRespondedThisTurn = false;
                lockRoot.pamSettledThisTurn = true;
                lockRoot.pendingPassword = "";
                lockRoot.authFailed = true;
                lockRoot.pamFeedback = "authentication timed out";
                lockRoot.pamFeedbackIsError = true;
                lockRoot.triggerShake();
                shakeTimer.restart();
            }
        }
    }

    IpcHandler {
        target: "lock"
        function lock(): bool {
            if (lockRoot.currentUser === "") {
                console.warn("[LockScreen] refusing to lock with empty USER/LOGNAME");
                Quickshell.execDetached([
                    "notify-send", "-u", "critical", "-a", "lockscreen",
                    "Refusing to lock screen",
                    "USER/LOGNAME is empty; refusing to lock because PAM cannot verify the session owner."
                ]);
                return false;
            }
            if (lockRoot.noNewPrivsActive) {
                console.warn("[LockScreen] refusing to lock under NoNewPrivs=1 (unix_chkpwd setuid blocked)");
                Quickshell.execDetached([
                    "notify-send", "-u", "critical", "-a", "lockscreen",
                    "Refusing to lock screen",
                    "Quickshell started under NoNewPrivs=1 (unix_chkpwd blocked). Restart with 'cli reload' from a normal terminal."
                ]);
                return false;
            }
            unlockFinalizeTimer.stop();
            lockRoot.unlocking = false;
            lockRoot.locked = true;
            return true;
        }
        function isLocked(): bool {
            return lockRoot.locked;
        }
        function syncSddm(): bool {
            if (lockRoot.locked) return false;
            lockRoot.flushStateToDisk();
            return true;
        }
    }

    FileView {
        id: selfStatusProbe
        path: "/proc/self/status"
        blockLoading: true
        watchChanges: false
        printErrors: false
    }

    FileView {
        id: nixPamLoginProbe
        path: "/etc/static/pam.d/login"
        blockLoading: true
        watchChanges: false
        printErrors: false
    }

    FileView {
        id: nixPamSwaylockProbe
        path: "/etc/static/pam.d/swaylock"
        blockLoading: true
        watchChanges: false
        printErrors: false
    }

    readonly property bool hasStaticSwaylockPam: (nixPamSwaylockProbe.text() || "") !== ""
    readonly property string defaultPamService: hasStaticSwaylockPam ? "swaylock" : "login"
    readonly property string safePamService: isAllowedPamService(lockRoot.pamService) ? lockRoot.pamService : defaultPamService

    FileView {
        id: nixPamSelectedProbe
        path: "/etc/static/pam.d/" + (lockRoot.safePamService === "swaylock" ? "swaylock" : "login")
        blockLoading: true
        watchChanges: false
        printErrors: false
    }

    readonly property bool noNewPrivsActive: /\bNoNewPrivs:\s*1\b/.test(selfStatusProbe.text() || "")
    readonly property bool useStaticPamDir: (nixPamLoginProbe.text() || "") !== ""
    readonly property string resolvedPamConfigDir: useStaticPamDir ? "/etc/static/pam.d" : "/etc/pam.d"
    readonly property string resolvedPamService: {
        let svc = lockRoot.safePamService;
        if (useStaticPamDir && (nixPamSelectedProbe.text() || "") === "") {
            return "login";
        }
        return svc;
    }

    /*
    rock-solid PAM handler:
    never calls pam.abort() inside handleResponse() when both onResponseRequiredChanged
    and onPamMessage fire on the same prompt!
    */
    PamContext {
        id: pam
        config: lockRoot.resolvedPamService
        configDirectory: lockRoot.resolvedPamConfigDir
        user: lockRoot.currentUser

        function handleResponse(): void {
            if (!lockRoot.isChecking || lockRoot._activePamAttemptId !== lockRoot.pamAttemptId || lockRoot._activePamAttemptId < 0) return;
            if (responseRequired && !lockRoot.pamRespondedThisTurn) {
                lockRoot.pamRespondedThisTurn = true;
                pam.respond(lockRoot.pendingPassword);
            }
        }

        onPamMessage: {
            if (!lockRoot.isChecking || lockRoot._activePamAttemptId !== lockRoot.pamAttemptId || lockRoot._activePamAttemptId < 0) return;
            if (pam.message && pam.message.trim() !== "") {
                let msg = pam.message.trim();
                if (!msg.toLowerCase().startsWith("password")) {
                    lockRoot.pamHasModuleMessage = true;
                    lockRoot.pamFeedback = msg;
                    lockRoot.pamFeedbackIsError = pam.messageIsError;
                }
            }
            handleResponse();
        }

        onResponseRequiredChanged: {
            if (!lockRoot.isChecking || lockRoot._activePamAttemptId !== lockRoot.pamAttemptId || lockRoot._activePamAttemptId < 0) return;
            if (!responseRequired) {
                lockRoot.pamRespondedThisTurn = false;
            } else {
                handleResponse();
            }
        }

        onCompleted: (result) => {
            // ignore duplicate or stale callbacks so one wrong password never increments failedAttempts twice
            if (!lockRoot.isChecking || lockRoot.pamSettledThisTurn || lockRoot._activePamAttemptId !== lockRoot.pamAttemptId || lockRoot._activePamAttemptId < 0) return;
            lockRoot._activePamAttemptId = -1;
            lockRoot.pamSettledThisTurn = true;
            pamSafetyTimeout.stop();
            lockRoot.isChecking = false;
            lockRoot.pamRespondedThisTurn = false;
            lockRoot.pendingPassword = "";

            if (result === PamResult.Success) {
                lockRoot.pamErroredThisTurn = false;
                lockRoot.authFailed = false;
                lockRoot.pamFeedback = "unlocked";
                lockRoot.pamFeedbackIsError = false;
                lockRoot.beginUnlockTransition();
            } else {
                lockRoot.authFailed = true;
                if (!lockRoot.pamErroredThisTurn) {
                    lockRoot.failedAttempts += 1;
                    sessionPersist.failedCount = lockRoot.failedAttempts;
                    lockRoot.pollKeyboardState();

                    if (result === PamResult.MaxTries || lockRoot.faillockTripped) {
                        lockRoot.pamFeedback = "account locked by pam_faillock (run 'faillock --reset' in tty)";
                    } else if (!lockRoot.pamHasModuleMessage) {
                        let baseMsg = lockRoot.wrongPasswordText.trim() !== "" ? lockRoot.wrongPasswordText : "incorrect password, try again";
                        lockRoot.pamFeedback = baseMsg + (lockRoot.showAttemptBadge && lockRoot.failedAttempts > 0 ? (" (#" + lockRoot.failedAttempts + ")") : "");
                    }
                    lockRoot.triggerShake();
                    shakeTimer.restart();
                }
                lockRoot.pamErroredThisTurn = false;
                lockRoot.pamFeedbackIsError = true;
            }
        }

        onError: (err) => {
            console.warn("[LockScreen PAM Error]:", err, PamError.toString(err));
            if (!lockRoot.isChecking || lockRoot.pamSettledThisTurn || lockRoot._activePamAttemptId !== lockRoot.pamAttemptId || lockRoot._activePamAttemptId < 0) return;
            lockRoot._activePamAttemptId = -1;
            lockRoot.pamSettledThisTurn = true;
            pamSafetyTimeout.stop();
            lockRoot.isChecking = false;
            lockRoot.pamRespondedThisTurn = false;
            lockRoot.pamErroredThisTurn = true;
            lockRoot.pendingPassword = "";
            lockRoot.authFailed = true;
            lockRoot.failedAttempts += 1;
            sessionPersist.failedCount = lockRoot.failedAttempts;
            lockRoot.pamFeedback = "pam error (" + PamError.toString(err) + "), try again";
            lockRoot.pamFeedbackIsError = true;
            lockRoot.triggerShake();
            shakeTimer.restart();
        }
    }

    function tryUnlock(pw: string) {
        if (isChecking || unlocking || !locked) return;
        if (currentUser === "" || noNewPrivsActive) return;

        _activePamAttemptId = -1;
        if (pam.active) {
            pam.abort();
        }

        pamAttemptId += 1;
        _activePamAttemptId = pamAttemptId;
        isChecking = true;
        pamRespondedThisTurn = false;
        pamHasModuleMessage = false;
        pamErroredThisTurn = false;
        pamSettledThisTurn = false;
        authFailed = false;
        pamFeedback = (!pw || pw.length === 0) ? "checking pam / passkey..." : "authenticating...";
        pamFeedbackIsError = false;
        pendingPassword = pw ?? "";
        sharedPassword = "";
        clearAllInputs();
        pamSafetyTimeout.restart();

        if (!pam.start()) {
            _activePamAttemptId = -1;
            pamSafetyTimeout.stop();
            isChecking = false;
            pamRespondedThisTurn = false;
            pamErroredThisTurn = true;
            pamSettledThisTurn = true;
            pendingPassword = "";
            authFailed = true;
            pamFeedback = "failed to start pam session (" + resolvedPamService + ")";
            pamFeedbackIsError = true;
            triggerShake();
            shakeTimer.restart();
        }
    }

    function cancelAuth() {
        _activePamAttemptId = -1;
        if (pam.active) pam.abort();
        pamSafetyTimeout.stop();
        isChecking = false;
        pamRespondedThisTurn = false;
        pamHasModuleMessage = false;
        pamErroredThisTurn = false;
        pamSettledThisTurn = false;
        pendingPassword = "";
        pamFeedback = "cancelled";
    }

    function resetAuthState() {
        cancelAuth();
        sharedPassword = "";
        authFailed = false;
        clearAllInputs();
    }

    Timer {
        id: shakeTimer
        interval: 3200
        onTriggered: {
            lockRoot.authFailed = false;
            if (!lockRoot.isChecking) {
                lockRoot.pamFeedback = "";
            }
        }
    }

    WlSessionLock {
        id: sessionLock
        locked: lockRoot.locked

        surface: Component {
            WlSessionLockSurface {
                id: surface
                color: _selfScope.uiSurfaceBase

                property string pendingPowerAction: ""
                property bool optionsOpen: false
                property bool entered: false
                property bool volumeHudVisible: false
                property string volumeHudLabel: ""
                property real trackPosition: _selfScope.activePlayer?.position ?? 0
                property real stageBurstScale: 1.0
                property bool snappedX: false
                property bool snappedY: false

                Component.onCompleted: {
                    entered = true;
                    _selfScope._lockSurfaces.push(surface);
                    if (_selfScope.activeSurface === null) {
                        _selfScope.activeSurface = surface;
                        claimSurfaceFocus();
                    }
                }

                Connections {
                    target: _selfScope
                    function onUnlockingChanged() {
                        if (_selfScope.unlocking) surface.entered = false;
                        else if (_selfScope.locked) surface.entered = true;
                    }
                }

                Component.onDestruction: {
                    let idx = _selfScope._lockSurfaces.indexOf(surface);
                    if (idx !== -1) _selfScope._lockSurfaces.splice(idx, 1);
                    if (_selfScope.activeSurface === surface) {
                        _selfScope.activeSurface = null;
                        if (_selfScope.locked && _selfScope._lockSurfaces.length > 0 && _selfScope._lockSurfaces[0]?.claimSurfaceFocus) {
                            _selfScope._lockSurfaces[0].claimSurfaceFocus();
                        }
                    }
                }

                function claimSurfaceFocus() {
                    if (_selfScope.activeSurface !== surface) {
                        _selfScope.activeSurface = surface;
                    }
                    if (surfaceContent.hasStudioInputFocus) return;
                    if (surfaceContent.pwInput && !surfaceContent.pwInput.activeFocus) {
                        surfaceContent.pwInput.forceActiveFocus();
                    }
                }

                Timer {
                    id: autoZenTimer
                    interval: Math.max(5000, _selfScope.autoZenSeconds * 1000)
                    running: _selfScope.locked && _selfScope.autoZenIdle && !_selfScope.zenMode && !surface.optionsOpen && _selfScope.sharedPassword.length === 0
                    repeat: false
                    onTriggered: _selfScope.zenMode = true
                }

                function wakeFromZen() {
                    if (_selfScope.zenMode) _selfScope.zenMode = false;
                    if (_selfScope.autoZenIdle) autoZenTimer.restart();
                }

                Timer {
                    id: powerActionResetTimer
                    interval: 3500
                    onTriggered: surface.pendingPowerAction = ""
                }

                Timer {
                    id: volumeHudTimer
                    interval: 1500
                    onTriggered: surface.volumeHudVisible = false
                }

                function showVolumeToast(txt: string) {
                    surface.volumeHudLabel = _selfScope.fmtText(txt);
                    surface.volumeHudVisible = true;
                    volumeHudTimer.restart();
                }

                function adjustSystemVolume(delta: real) {
                    let audio = _selfScope.defaultSink?.audio;
                    if (!audio) return;
                    if (audio.muted && delta > 0) audio.muted = false;
                    let next = Math.max(0.0, Math.min(1.5, (audio.volume ?? 0.5) + delta));
                    audio.volume = next;
                    showVolumeToast("sys " + Math.round(next * 100) + "%");
                }

                function toggleSystemMute() {
                    let audio = _selfScope.defaultSink?.audio;
                    if (!audio) return;
                    audio.muted = !audio.muted;
                    showVolumeToast(audio.muted ? "sys muted" : ("sys " + Math.round((audio.volume ?? 0) * 100) + "%"));
                }

                function requestPowerAction(action: string, cmd: var) {
                    if (!_selfScope.confirmPowerActions || surface.pendingPowerAction === action) {
                        surface.pendingPowerAction = "";
                        powerActionResetTimer.stop();
                        surface.optionsOpen = false;
                        _selfScope.sharedPassword = "";
                        _selfScope.clearAllInputs();
                        Quickshell.execDetached(cmd);
                    } else {
                        surface.pendingPowerAction = action;
                        powerActionResetTimer.restart();
                    }
                }

                readonly property var playerList: _selfScope.playerList
                readonly property var activePlayer: _selfScope.activePlayer
                readonly property int currentPlayerIdx: _selfScope.currentPlayerIdx
                readonly property bool playerIsPlaying: _selfScope.playerIsPlaying
                readonly property string coverArtUrl: _selfScope.coverArtUrl
                readonly property string safeArtImageUrl: _selfScope.safeArtImageUrl
                readonly property color artAccent: _selfScope.artAccent

                readonly property real liveAudioPeak: {
                    if (!surface.playerIsPlaying) return 0.0;
                    let pList = lockPeakMonitor.peaks;
                    if (pList && pList.length >= 2) return Math.min(1.0, (pList[0] + pList[1]) * 0.5);
                    return Math.min(1.0, lockPeakMonitor.peak ?? 0.0);
                }

                Connections {
                    target: surface.activePlayer
                    function onPositionChanged() {
                        if (!(surfaceContent.mediaBlock?.isSeeking ?? false)) {
                            surface.trackPosition = surface.activePlayer?.position ?? 0;
                        }
                    }
                    function onTrackTitleChanged() {
                        surface.trackPosition = surface.activePlayer?.position ?? 0;
                        if (_selfScope.quoteMode === "smart") _selfScope.refreshQuotes();
                    }
                }

                Timer {
                    interval: 500
                    running: _selfScope.locked && surface.playerIsPlaying && _selfScope.showMediaCard && !_selfScope.zenMode && !(surfaceContent.mediaBlock?.isSeeking ?? false)
                    repeat: true
                    onTriggered: {
                        if (surface.activePlayer) {
                            surface.trackPosition = surface.activePlayer.position ?? 0;
                        }
                    }
                }

                LockSurfaceContent {
                    id: surfaceContent
                    anchors.fill: parent
                    lockRoot: _selfScope
                    lockSurface: surface
                    lock: sessionLock
                    peakMonitor: lockPeakMonitor
                }
            }
        }
    }
}
