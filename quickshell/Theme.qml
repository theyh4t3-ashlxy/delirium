// Theme.qml — centralized theme singleton delegating heavy logic & tables to quickshell/theme/*.mjs
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

import "theme/styleEngine.mjs" as StyleEngine
import "theme/concaveCurves.mjs" as Curves
import "theme/motion.mjs" as Motion
import "theme/icons.mjs" as Icons
import "theme/quotes.mjs" as Quotes
import "theme/confFormat.mjs" as ConfFmt
import "theme/fonts.mjs" as Fonts

Singleton {
    id: root
    readonly property var cfg: (typeof Settings !== "undefined" ? Settings : null)

    property var paletteColors: ({})

    function parsePaletteCss(raw: string) {
        const next = StyleEngine.parsePaletteCss(raw);
        if (next) root.paletteColors = next;
    }

    function palColor(cssName: string, fallback: string): color {
        return root.paletteColors[cssName] ?? fallback;
    }

    Timer {
        id: paletteRetryTimer
        interval: 45
        repeat: false
        onTriggered: paletteWatcher.reload()
    }

    // watching palette.css like a hawk so we don't have to restart the whole shell
    property var paletteWatcher: FileView {
        path: (Quickshell.env("XDG_CONFIG_HOME") || ((Quickshell.env("HOME") || "") + "/.config")) + "/quickshell/palette.css"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onLoaded: {
            let raw = text();
            if (!raw || raw.trim() === "") {
                paletteRetryTimer.restart();
            } else {
                root.parsePaletteCss(raw);
            }
        }
        onFileChanged: reload()
    }

    Component.onCompleted: {
        parsePaletteCss(paletteWatcher.text());
        if (!hyprSplashProc.running) hyprSplashProc.running = true;
        fontInspectTimer.restart();
    }

    property string hyprSplash: "Read the wiki."

    property Process hyprSplashProc: Process {
        command: ["hyprctl", "splash"]
        stdout: StdioCollector {
            onStreamFinished: {
                let raw = (text || "").trim();
                if (raw !== "" && !raw.toLowerCase().startsWith("error") && !raw.toLowerCase().startsWith("unknown")) {
                    root.hyprSplash = raw;
                }
            }
        }
    }

    function refreshHyprSplash() {
        if (!hyprSplashProc.running) hyprSplashProc.running = true;
    }

    // ticking time bomb so the widgets know when to panic
    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    function isSafeRemoteArtUrl(url: string): bool {
        return StyleEngine.isSafeRemoteArtUrl(url);
    }

    readonly property string resolvedWpFileUrl: StyleEngine.resolveLocalFileUrl(cfg?.currentWallpaper, Quickshell.env("HOME"))

    // guarded inside a Loader so empty paths don't spam QFSFileEngine warnings
    Loader {
        id: wpQuantizerLoader
        active: root.resolvedWpFileUrl !== ""
        sourceComponent: ColorQuantizer {
            depth: 2
            rescaleSize: 64
            source: root.resolvedWpFileUrl
        }
    }

    readonly property real wallpaperVibrancy:  StyleEngine.computeVibrancy(wpQuantizerLoader.item?.colors)
    readonly property real adaptiveAlphaBoost: (cfg?.adaptiveTransparency ?? true) ? (wallpaperVibrancy * 0.08) : 0.0

    // matugen hex tokens (material 3 dark lavender fallback before first matugen run)
    readonly property color primary:                   palColor("primary", "#d0bcff")
    readonly property color accent:                    primary
    readonly property color on_primary:                palColor("on-primary", "#381e72")
    readonly property color primary_container:         palColor("primary-container", "#4f378b")
    readonly property color on_primary_container:      palColor("on-primary-container", "#eaddff")

    readonly property color secondary:                 palColor("secondary", "#ccc2dc")
    readonly property color on_secondary:              palColor("on-secondary", "#332d41")
    readonly property color secondary_container:       palColor("secondary-container", "#4a4458")
    readonly property color on_secondary_container:    palColor("on-secondary-container", "#e8def8")

    readonly property color tertiary:                  palColor("tertiary", "#efb8c8")
    readonly property color on_tertiary:               palColor("on-tertiary", "#492532")
    readonly property color tertiary_container:        palColor("tertiary-container", "#633b48")
    readonly property color on_tertiary_container:     palColor("on-tertiary-container", "#ffd8e4")

    readonly property color error:                     palColor("error", "#ffb4ab")
    readonly property color on_error:                  palColor("on-error", "#690005")
    readonly property color error_container:           palColor("error-container", "#93000a")
    readonly property color on_error_container:        palColor("on-error-container", "#ffdad6")

    readonly property color background:                palColor("background", "#141218")
    readonly property color on_background:             palColor("on-background", "#e6e0e9")

    readonly property color surface:                   palColor("surface", "#141218")
    readonly property color on_surface:                palColor("on-surface", "#e6e0e9")
    readonly property color surface_variant:           palColor("surface-variant", "#49454f")
    readonly property color on_surface_variant:        palColor("on-surface-variant", "#cac4d0")
    readonly property color textPrimary:               on_surface
    readonly property color textSecondary:             on_surface_variant

    readonly property color surface_container_lowest:  palColor("surface-container-lowest", "#0f0d13")
    readonly property color surface_container_low:     palColor("surface-container-low", "#1d1b20")
    readonly property color surface_container:         palColor("surface-container", "#211f26")
    readonly property color surface_container_high:    palColor("surface-container-high", "#2b2930")
    readonly property color surface_container_highest: palColor("surface-container-highest", "#36343b")

    readonly property color surface_dim:               palColor("surface-dim", "#141218")
    readonly property color surface_bright:            palColor("surface-bright", "#3b383e")

    readonly property color outline:                   palColor("outline", "#938f99")
    readonly property color outline_variant:           palColor("outline-variant", "#49454f")

    readonly property color shadow:                    palColor("shadow", "#000000")
    readonly property color scrim:                     palColor("scrim", "#000000")

    readonly property color inverse_surface:           palColor("inverse-surface", "#e6e0e9")
    readonly property color inverse_on_surface:        palColor("inverse-on-surface", "#322f35")
    readonly property color inverse_primary:           palColor("inverse-primary", "#6750a4")
    readonly property color source_color:              palColor("source-color", "#d0bcff")

    // automatic light mode detection via surface luminance or Settings.matugenMode
    readonly property real surfaceLuminance: (0.2126 * surface.r) + (0.7152 * surface.g) + (0.0722 * surface.b)
    readonly property bool isLightMode: Boolean(cfg?.matugenMode === "light" || surfaceLuminance > 0.5)

    // --- color & state helpers (delegated to theme/styleEngine.mjs) ---
    function alpha(c: color, a: real): color {
        return StyleEngine.alpha(c, a, (r, g, b, al) => Qt.rgba(r, g, b, al));
    }

    function blend(c1: color, c2: color, t: real): color {
        return StyleEngine.blend(c1, c2, t, (r, g, b, al) => Qt.rgba(r, g, b, al));
    }

    function stateHover(baseColor: color, contentColor: color): color {
        return StyleEngine.stateColor(baseColor, contentColor, 0.08, on_surface, (r, g, b, al) => Qt.rgba(r, g, b, al));
    }
    function stateFocus(baseColor: color, contentColor: color): color {
        return StyleEngine.stateColor(baseColor, contentColor, 0.10, on_surface, (r, g, b, al) => Qt.rgba(r, g, b, al));
    }
    function statePress(baseColor: color, contentColor: color): color {
        return StyleEngine.stateColor(baseColor, contentColor, 0.12, on_surface, (r, g, b, al) => Qt.rgba(r, g, b, al));
    }
    function stateDrag(baseColor: color, contentColor: color): color {
        return StyleEngine.stateColor(baseColor, contentColor, 0.16, on_surface, (r, g, b, al) => Qt.rgba(r, g, b, al));
    }

    function getBatteryColor(pct: int, isCharging: bool): color {
        return StyleEngine.getBatteryColor(pct, isCharging, {
            primary: primary,
            error: error,
            warn: warn,
            on_surface: on_surface
        });
    }

    readonly property color primary_overlay:        alpha(primary, 0.18)
    readonly property color tertiary_overlay:       alpha(tertiary, 0.18)
    readonly property color error_overlay:          alpha(error, 0.22)
    readonly property color warn:                   tertiary
    readonly property color warn_container:         tertiary_container
    readonly property color on_warn_container:      on_tertiary_container
    readonly property color warn_overlay:           tertiary_overlay

    readonly property color on_surface_disabled:    alpha(on_surface, 0.38)

    // --- formatters & shared utilities (delegated to theme/quotes.mjs & theme/icons.mjs) ---
    function formatBytes(bytes: real): string {
        return Quotes.formatBytes(bytes);
    }

    function formatUptime(sec: int): string {
        return Quotes.formatUptime(sec);
    }

    function formatTime(seconds: real, padMinutes: var): string {
        return Quotes.formatTime(seconds, Boolean(padMinutes));
    }

    function fixCoverUrl(url: var): string {
        return Quotes.fixCoverUrl(url);
    }

    function resolveAppIcon(winClass: string): string {
        return Icons.resolveAppIcon(
            winClass,
            typeof DesktopEntries !== "undefined" ? DesktopEntries?.applications?.values : null,
            {
                iconPath: (n) => Quickshell.iconPath(n),
                hasThemeIcon: (n) => Quickshell?.hasThemeIcon ? Quickshell.hasThemeIcon(n) : false
            }
        );
    }

    // --- typography & variable font axes (delegated to theme/fonts.mjs) ---
    readonly property string fontSans:              cfg?.fontFamily ?? "Noto Sans"
    readonly property string fontMono:              cfg?.fontMono ?? "JetBrainsMono Nerd Font"
    readonly property string fontDisplay:           (cfg?.fontDisplay && cfg.fontDisplay.trim() !== "") ? cfg.fontDisplay.trim() : fontSans
    readonly property string fontVibe:              fontSans
    readonly property string fontFamily:            fontSans
    readonly property string fontsScriptPath:       decodeURIComponent(Qt.resolvedUrl("scripts/fonts.py").toString().replace(/^file:\/\//, ""))

    property var _inspectedAxesByFamily: ({})

    property Timer fontInspectTimer: Timer {
        interval: 40
        repeat: false
        onTriggered: {
            if (fontInspectProc.running) fontInspectProc.running = false;
            fontInspectProc.command = ["python3", root.fontsScriptPath, "inspect", root.fontSans, root.fontDisplay, root.fontMono];
            fontInspectProc.running = true;
        }
    }

    property Process fontInspectProc: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                const recs = ConfFmt.parseRecords(text || "", "inspect");
                root._inspectedAxesByFamily = Fonts.mergeInspectedAxes(root._inspectedAxesByFamily, recs);
            }
        }
    }

    onFontSansChanged: fontInspectTimer.restart()
    onFontDisplayChanged: fontInspectTimer.restart()
    onFontMonoChanged: fontInspectTimer.restart()

    readonly property var    sansVarAxes:           Fonts.axesSpecForFamily(fontSans, _inspectedAxesByFamily)
    readonly property var    displayVarAxes:        Fonts.axesSpecForFamily(fontDisplay, _inspectedAxesByFamily)
    readonly property var    monoVarAxes:           Fonts.axesSpecForFamily(fontMono, _inspectedAxesByFamily)
    readonly property var    _sansBounds:           Fonts.weightBounds(sansVarAxes)
    readonly property var    _monoBounds:           Fonts.weightBounds(monoVarAxes)
    readonly property int    _sansWghtMin:          _sansBounds.min
    readonly property int    _sansWghtMax:          _sansBounds.max
    readonly property int    _monoWghtMin:          _monoBounds.min
    readonly property int    _monoWghtMax:          _monoBounds.max
    readonly property int    _sansWeightDelta:      (cfg?.fontWeightValue ?? 400) - 400
    readonly property int    fontWeightLight:       Fonts.clampWeight(300 + _sansWeightDelta, _sansBounds)
    readonly property int    fontWeightRegular:     Fonts.clampWeight(400 + _sansWeightDelta, _sansBounds)
    readonly property int    fontWeightMedium:      Fonts.clampWeight(500 + _sansWeightDelta, _sansBounds)
    readonly property int    fontWeightDemiBold:    Fonts.clampWeight(600 + _sansWeightDelta, _sansBounds)
    readonly property int    fontWeightBold:        Fonts.clampWeight(700 + _sansWeightDelta, _sansBounds)
    readonly property int    _monoWeightDelta:      (cfg?.fontMonoWeight ?? 400) - 400
    readonly property int    monoWeightRegular:     Fonts.clampWeight(400 + _monoWeightDelta, _monoBounds)
    readonly property int    monoWeightMedium:      Fonts.clampWeight(500 + _monoWeightDelta, _monoBounds)
    readonly property int    monoWeightBold:        Fonts.clampWeight(700 + _monoWeightDelta, _monoBounds)

    readonly property var    _axisOpts: ({
        opticalAuto: cfg?.fontOpticalAuto ?? true,
        opticalSize: cfg?.fontOpticalSize,
        width:       cfg?.fontWidth ?? 100.0,
        monoWidth:   cfg?.fontMonoWidth ?? 100.0,
        roundness:   cfg?.fontRoundness ?? 0.0,
        slant:       cfg?.fontSlant ?? 0.0
    })

    function textAxesFor(pxSize, isDisplay): var {
        return Fonts.buildAxes(isDisplay ? displayVarAxes : sansVarAxes, pxSize, Boolean(isDisplay), false, _axisOpts);
    }

    function monoAxesFor(pxSize): var {
        return Fonts.buildAxes(monoVarAxes, pxSize, false, true, _axisOpts);
    }

    readonly property var    sansAxes:              textAxesFor(fontSizeSm, false)
    readonly property var    titleAxes:             textAxesFor(fontSizeLg, true)
    readonly property var    displayAxes:           textAxesFor(fontSizeTitle, true)
    readonly property var    monoAxes:              monoAxesFor(fontSizeSm)

    readonly property real   fontScale:             cfg?.fontScale ?? 1.0
    readonly property int    fontSizeXs:            Math.round(9 * fontScale)
    readonly property int    fontSizeSm:            Math.round(11 * fontScale)
    readonly property int    fontSizeMd:            Math.round(13 * fontScale)
    readonly property int    fontSizeLg:            Math.round(15 * fontScale)
    readonly property int    fontSizeXl:            Math.round(18 * fontScale)
    readonly property int    fontSizeTitle:         Math.round(22 * fontScale)

    function getFontWeight(weight: string): int {
        return Fonts.getFontWeight(weight, Font);
    }

    readonly property int    widgetRadius:          cfg?.widgetRadius ?? 8
    readonly property int    popupRadius:           cfg?.popupRadius ?? 16
    readonly property int    barWidgetRadius:       widgetRadius >= 999 ? radiusPill : Math.max(0, widgetRadius)
    readonly property int    radiusXs:              4
    readonly property int    radiusSm:              Math.max(3, Math.round(widgetRadius * 0.75))
    readonly property int    radiusMd:              Math.max(4, widgetRadius)
    readonly property int    radiusLg:              Math.max(8, popupRadius)
    readonly property int    radiusXl:              Math.max(14, Math.round(popupRadius * 1.75))
    readonly property int    radiusLgIncreased:     Math.max(18, Math.round(popupRadius * 1.25))
    readonly property int    radiusPill:            9999
    readonly property int    connectedGap:          2
    readonly property int    connectedInnerRadius:  widgetRadius <= 0 ? 0 : Math.max(2, Math.min(8, Math.round(widgetRadius * 0.5)))
    readonly property int    connectedOuterRadius:  widgetRadius <= 0 ? 0 : radiusPill

    function innerRadius(outer: real, pad: real): int {
        return Math.max(0, Math.round(outer - pad));
    }

    function tonalSurface(level: int): color {
        if (level <= 0) return surface_container_lowest;
        if (isMonochrome || isOled) {
            if (level === 1) return surface_container_low;
            if (level === 2) return surface_container;
            if (level === 3) return surface_container_high;
            return surface_container_highest;
        }
        let t = Math.min(0.16, 0.03 + level * 0.028);
        return blend(surface, primary, isLightMode ? (t * 0.75) : t);
    }

    readonly property int    barHeight:             cfg?.barHeight ?? 34
    readonly property int    barRadius:             cfg?.barRadius ?? 0
    readonly property int    widgetSpacing:         cfg?.widgetSpacing ?? 4
    readonly property int    widgetPaddingH:        cfg?.widgetPaddingH ?? 8
    readonly property int    widgetPaddingV:        cfg?.widgetPaddingV ?? 4
    readonly property string paddingScale:          cfg?.paddingScale ?? "cozy"
    readonly property real   paddingScaleMult:      StyleEngine.getPaddingScaleMult(paddingScale)
    readonly property real   barOpacity:            cfg?.barOpacity ?? 1.0
    readonly property real   popupOpacity:          cfg?.popupOpacity ?? 1.0
    readonly property real   glassmorphismLevel:    Math.max(0.1, Math.min(1.0, cfg?.glassmorphismLevel ?? 0.85))
    readonly property real   cardOpacity:           cfg?.cardOpacity ?? 0.95
    readonly property real   surfaceOpacity:        Math.max(0.2, Math.min(1.0, cfg?.surfaceOpacity ?? 0.90))

    readonly property int    scoopRadiusX:          cfg?.scoopRadius ?? 16
    readonly property int    scoopRadiusY:          cfg?.scoopRadius ?? 16
    readonly property real   scoopTension:          cfg?.scoopTension ?? 0.5522847498307936
    readonly property string scoopStyle:            cfg?.cornerStyle ?? "cubic"
    readonly property string effectiveCornerStyle:  Curves.normalizeCornerStyle(scoopStyle)
    readonly property bool   cornerFillets:         cfg?.cornerFillets ?? true
    readonly property real   cornerSmoothing:       Math.max(0.0, Math.min(1.0, cfg?.cornerSmoothing ?? 0.7))
    readonly property int    screenCornerRadius:    cfg?.screenCornerRadius ?? 16
    readonly property int    effectiveScoopRadius:  (cornerFillets && effectiveCornerStyle !== "sharp") ? scoopRadius : 0
    readonly property int    effectiveScreenCornerRadius: (cornerFillets && effectiveCornerStyle !== "sharp") ? screenCornerRadius : 0
    readonly property int    screenBorderWidth:     cfg?.screenBorderWidth ?? 2
    readonly property bool   screenFrameDocked:     cfg?.screenFrameDocked ?? true
    readonly property string screenCornerMode:      cfg?.screenCornerMode ?? "all"
    readonly property string cornerColorMode:       cfg?.cornerColorMode ?? "bar"
    readonly property string barStyle:              StyleEngine.normalizeBarStyle(cfg?.barStyle ?? "solid")
    readonly property int    scoopRadius:           cfg?.scoopRadius ?? 16
    readonly property bool   isGlass:               barStyle === "glass" || barStyle === "frosted"
    readonly property bool   isOutlined:            barStyle === "outlined"
    readonly property bool   isTinted:              barStyle === "tinted"
    readonly property bool   isOled:                barStyle === "oled"
    readonly property bool   isIslands:             barStyle === "islands"
    readonly property bool   isMonochrome:          barStyle === "monochrome"
    readonly property bool   isTextIconSet:         iconSet === "kaomoji" || iconSet === "text"

    readonly property string barWidgetChrome:       cfg?.barWidgetChrome ?? "grouped"
    readonly property string barGrouping:           cfg?.barGrouping ?? "clusters"
    readonly property string barDividers:           cfg?.barDividers ?? "line"
    readonly property bool   isFloatingOrIsland:    Boolean(cfg?.barFloating ?? false) || isIslands
    readonly property bool   isBarGroupedSurface:   (barGrouping === "clusters" || barGrouping === "zones") || (isFloatingOrIsland && Boolean(cfg?.barIslandMode ?? true))
    readonly property bool   isBarUnderline:        barWidgetChrome === "underline"
    readonly property bool   isBarPills:            barWidgetChrome === "pills" || (barWidgetChrome === "grouped" && !isBarGroupedSurface && !isFloatingOrIsland)
    readonly property color  barPillBg:             isBarPills ? pillBg : "transparent"
    readonly property color  barPillHover:          (barWidgetChrome === "ghost" || isBarUnderline) ? alpha(on_surface, isLightMode ? 0.08 : 0.10) : pillHover
    readonly property color  barPillBorder:         isBarPills ? pillBorder : "transparent"
    readonly property color  barDividerColor:       alpha(outline_variant, isLightMode ? 0.48 : 0.34)
    readonly property color  barClusterBg:          isFloatingOrIsland ? cardBg : alpha(widgetBg, isLightMode ? 0.72 : 0.62)
    readonly property color  barClusterBorder:      isOutlined ? primary : (isGlass ? glassHighlight : cardBorder)

    readonly property var _styleCtx: ({
        isLightMode: root.isLightMode,
        cfg: root.cfg,
        adaptiveAlphaBoost: root.adaptiveAlphaBoost,
        glassmorphismLevel: root.glassmorphismLevel,
        surfaceOpacity: root.surfaceOpacity,
        primary: root.primary,
        primary_container: root.primary_container,
        on_surface: root.on_surface,
        outline: root.outline,
        outline_variant: root.outline_variant,
        surface_container: root.surface_container,
        surface_container_low: root.surface_container_low,
        surface_container_lowest: root.surface_container_lowest,
        surface_container_high: root.surface_container_high,
        surface_container_highest: root.surface_container_highest,
        rgba: (r, g, b, al) => Qt.rgba(r, g, b, al)
    })

    function getStyleColor(role: string, bs: string): color {
        return StyleEngine.getStyleColor(role, bs, root._styleCtx);
    }

    readonly property color barBg:            alpha(getStyleColor("barBg", barStyle), barOpacity)
    readonly property color barBorderColor:   getStyleColor("barBorderColor", barStyle)
    readonly property color cornerFill:       StyleEngine.getCornerFill(cfg?.cornerColorMode ?? "bar", primary, isLightMode, surface_container_high, barBg)
    readonly property color widgetBg:         getStyleColor("widgetBg", barStyle)
    readonly property color widgetHover:      getStyleColor("widgetHover", barStyle)
    readonly property color widgetActive:     getStyleColor("widgetActive", barStyle)
    readonly property color widgetBorder:     getStyleColor("widgetBorder", barStyle)
    readonly property color popupBg:          alpha(getStyleColor("popupBg", barStyle), popupOpacity)
    readonly property color popupBorderColor: getStyleColor("popupBorderColor", barStyle)
    readonly property color cardBg:           getStyleColor("cardBg", barStyle)
    readonly property color cardBorder:       getStyleColor("cardBorder", barStyle)
    readonly property color pillBg:           getStyleColor("pillBg", barStyle)
    readonly property color pillHover:        getStyleColor("pillHover", barStyle)
    readonly property color pillBorder:       getStyleColor("pillBorder", barStyle)

    readonly property color  glassHighlight:        isLightMode ? alpha(outline_variant, Math.min(0.85, 0.45 * (glassmorphismLevel / 0.85))) : Qt.rgba(1, 1, 1, Math.min(0.45, 0.16 * (glassmorphismLevel / 0.85)))
    readonly property color  glassBorder:           isLightMode ? alpha(outline_variant, Math.min(0.80, 0.40 * (glassmorphismLevel / 0.85))) : Qt.rgba(1, 1, 1, Math.min(0.40, 0.12 * (glassmorphismLevel / 0.85)))
    readonly property color  glassGlow:             alpha(primary, 0.25)
    readonly property int    popupBorderWidth:      cfg?.popupBorderWidth ?? 1
    readonly property bool   popupGlassHighlight:   cfg?.popupGlassHighlight ?? true
    readonly property bool   scoopBorderEnabled:    cfg?.scoopBorderEnabled ?? true
    readonly property int    scoopBorderWidth:      cfg?.scoopBorderWidth ?? (screenBorderWidth > 0 ? screenBorderWidth : 2)
    readonly property color  scoopBorderColor:      StyleEngine.getScoopBorderColor(
        cfg?.scoopBorderColor ?? "auto",
        cornerColorMode,
        barBorderColor,
        primary,
        outline,
        glassHighlight,
        isLightMode,
        (r, g, b, al) => Qt.rgba(r, g, b, al)
    )

    // --- popup & workspace dimensions ---
    readonly property int    popupWidth:             460
    readonly property int    popupHeight:            580
    readonly property int    popupMinWidth:          320
    readonly property int    popupMaxWidth:          620
    readonly property int    popupMinHeight:         180
    readonly property int    popupMaxHeight:         760
    readonly property int    popupWorkspaceMaxHeight: 460
    readonly property int    popupPadding:           16
    readonly property int    popupSpacing:           10
    readonly property int    popupDividerHeight:     1
    readonly property int    popupCardHeight:        44
    readonly property int    popupCardMinWidth:      190
    readonly property int    popupCardGap:           6
    readonly property int    popupCardPadding:       8
    readonly property int    popupCardIconSize:      26
    readonly property int    popupActionHeight:      32
    readonly property int    popupColumns:           2

    readonly property int    workspaceDotSize:       8
    readonly property int    workspaceIndicatorSize: 8
    readonly property int    workspaceSpacing:       widgetSpacing
    readonly property int    workspaceActiveSize:    20
    readonly property int    workspaceWidgetPadding: Math.max(widgetPaddingH, widgetPaddingV)

    // --- motion & easing (delegated to theme/motion.mjs) ---
    readonly property real   animSpeedMult:         Motion.getSpeedMult(cfg?.animSpeed)
    readonly property bool   isVertical:            cfg?.barPosition === "left" || cfg?.barPosition === "right"
    readonly property string animCurve:             cfg?.animCurve ?? "cubic"
    readonly property string animEasingType:        cfg?.animEasingType ?? "out"
    readonly property int    animDurationFast:      cfg?.animDurationFast ?? 120
    readonly property int    animDurationNormal:    cfg?.animDurationNormal ?? 200
    readonly property int    animDurationSlow:      cfg?.animDurationSlow ?? 350
    readonly property int    animFast:              Math.round(animDurationFast * animSpeedMult)
    readonly property int    animNormal:            Math.round(animDurationNormal * animSpeedMult)
    readonly property int    animSlow:              Math.round(animDurationSlow * animSpeedMult)
    readonly property int    expressiveFast:        Math.round(180 * animSpeedMult)
    readonly property int    expressiveDefault:     Math.round(320 * animSpeedMult)
    readonly property int    expressiveSlow:        Math.round(480 * animSpeedMult)
    readonly property int    workspaceTrailDuration:Math.round((cfg?.workspaceTrailDuration ?? 240) * animSpeedMult)
    readonly property bool   workspaceActiveTrail:  cfg?.workspaceActiveTrail ?? true
    readonly property var    motionExpressiveDefault: Motion.BEZIERS.expressiveDefault
    readonly property var    motionHyprlandIn:       Motion.BEZIERS.hyprland
    readonly property var    motionHyprlandOut:      Motion.BEZIERS.hyprlandExit
    readonly property var    motionFocusGlide:       Motion.BEZIERS.focusGlide
    readonly property int    spatialFastDuration:    Math.round(350 * animSpeedMult)
    readonly property int    spatialDefaultDuration: Math.round(500 * animSpeedMult)
    readonly property int    spatialSlowDuration:    Math.round(650 * animSpeedMult)
    readonly property int    effectsFastDuration:    Math.round(150 * animSpeedMult)
    readonly property int    effectsDefaultDuration: Math.round(200 * animSpeedMult)
    readonly property int    effectsSlowDuration:    Math.round(300 * animSpeedMult)
    readonly property var    motionSpatialFast:      Motion.BEZIERS.expressiveSpatialFast
    readonly property var    motionSpatialDefault:   Motion.BEZIERS.expressiveSpatialDefault
    readonly property var    motionSpatialSlow:      Motion.BEZIERS.expressiveSpatialSlow
    readonly property var    motionEffectsFast:      Motion.BEZIERS.expressiveEffectsFast
    readonly property var    motionEffectsDefault:   Motion.BEZIERS.expressiveEffectsDefault
    readonly property var    motionEffectsSlow:      Motion.BEZIERS.expressiveEffectsSlow
    readonly property var    springSpatialFast:      Motion.SPRINGS.fastSpatial
    readonly property var    springSpatialDefault:   Motion.SPRINGS.defaultSpatial
    readonly property var    springSpatialSlow:      Motion.SPRINGS.slowSpatial
    readonly property var    springGentleNoBounce:   Motion.SPRINGS.gentleNoBounce

    function getBezierPoints(curve: var): var {
        return Motion.getBezierPoints(curve);
    }

    readonly property var    animBezierPoints:      getBezierPoints(animCurve)

    function getEasing(curve: string, type: string): int {
        return Motion.getEasing(curve, type, Easing);
    }

    readonly property int    animEasing:            getEasing(animCurve, animEasingType)
    readonly property int    animExpressiveEasing:  animCurve === "back" ? getEasing("back", animEasingType) : Easing.OutBack
    readonly property int    animEasingEntrance:    Motion.getEntranceEasing(animCurve, cfg?.animSpeed, Easing)
    readonly property int    animEasingExit:        Motion.getExitEasing(animCurve, Easing)
    readonly property int    animColorEasing:       Easing.OutQuad

    // --- icon fonts & glyph lookups (delegated to theme/icons.mjs) ---
    readonly property string userFontDir: (Quickshell.env("XDG_DATA_HOME") || ((Quickshell.env("HOME") || "") + "/.local/share")) + "/fonts/"

    FontLoader { id: loaderMatRounded;  source: "file://" + root.userFontDir + "MaterialSymbolsRounded.ttf" }
    FontLoader { id: loaderMatOutlined; source: "file://" + root.userFontDir + "MaterialSymbolsOutlined.ttf" }
    FontLoader { id: loaderMatSharp;    source: "file://" + root.userFontDir + "MaterialSymbolsSharp.ttf" }
    FontLoader { id: loaderSegoe;       source: "file://" + root.userFontDir + "SegoeIcons.ttf" }

    readonly property string iconSet:               cfg?.iconSet ?? "material"
    readonly property bool   isMaterialIconSet:     !isTextIconSet && iconSet !== "windows"
    readonly property bool   materialFilled:        Boolean(cfg?.materialFilled ?? false)
    readonly property var    iconAxes:              isMaterialIconSet ? ({ "FILL": materialFilled ? 1 : 0 }) : ({})

    readonly property string fontMaterialRounded:  (loaderMatRounded.status === FontLoader.Ready && loaderMatRounded.name) ? loaderMatRounded.name : "Material Symbols Rounded"
    readonly property string fontMaterialOutlined: (loaderMatOutlined.status === FontLoader.Ready && loaderMatOutlined.name) ? loaderMatOutlined.name : "Material Symbols Outlined"
    readonly property string fontMaterialSharp:    (loaderMatSharp.status === FontLoader.Ready && loaderMatSharp.name) ? loaderMatSharp.name : "Material Symbols Sharp"
    readonly property string fontSegoe:            (loaderSegoe.status === FontLoader.Ready && loaderSegoe.name) ? loaderSegoe.name : (cfg?.fontWindows ?? "Segoe Fluent Icons")

    readonly property string fontIcon: {
        if (iconSet === "kaomoji" || iconSet === "text") return fontFamily;
        if (iconSet === "windows") return fontSegoe;
        if (iconSet === "material-outlined" || iconSet === "outlined") return fontMaterialOutlined;
        if (iconSet === "material-sharp" || iconSet === "sharp") return fontMaterialSharp;
        if (iconSet === "material-rounded" || iconSet === "rounded") return fontMaterialRounded;
        if (cfg?.fontMaterial === "Material Symbols Outlined") return fontMaterialOutlined;
        if (cfg?.fontMaterial === "Material Symbols Sharp") return fontMaterialSharp;
        return fontMaterialRounded;
    }

    function getIcon(mat: string, win: string, key: var, kao: var, txt: var): string {
        return Icons.getIcon(iconSet, mat, win, key, kao, txt);
    }

    function getBatteryIcon(pct: int, isCharging: bool, isSaver: bool, isVertical: bool): string {
        return Icons.getBatteryIcon(iconSet, pct, isCharging, isSaver, isVertical);
    }

    function getVolumeIcon(volRatio: real, isMuted: bool): string {
        return Icons.getVolumeIcon(iconSet, volRatio, isMuted, iconVolMute);
    }

    function getBrightnessIcon(pct: int): string {
        return Icons.getBrightnessIcon(iconSet, pct, iconMoon, iconBrightness);
    }

    function getWifiIcon(signalPct: int, isConnected: bool, isEthernet: bool): string {
        return Icons.getWifiIcon(iconSet, signalPct, isConnected, isEthernet, iconEthernet, iconWifiOff);
    }

    readonly property string iconDistro:            getIcon("\uEB3B", "\uE71D", "nixos")
    readonly property string iconArch:              getIcon("\uF720", "\uE71D", "arch")
    readonly property string iconWorkspaces:        getIcon("\uE1A0", "\uE7C4", "workspaces")
    readonly property string iconSearch:            getIcon("\uE8B6", "\uE721", "search")
    readonly property string iconClose:             getIcon("\uE5CD", "\uE711", "close")
    readonly property string iconCheck:             getIcon("\uE668", "\uE73E", "check")
    readonly property string iconSettings:          getIcon("\uE8B8", "\uE713", "settings")
    readonly property string iconSave:              getIcon("\uE161", "\uE74E", "save")
    readonly property string iconRefresh:           getIcon("\uE5D5", "\uE72C", "refresh")
    readonly property string iconTrash:             getIcon("\uE92E", "\uE74D", "trash")
    readonly property string iconClipboard:         getIcon("\uE14F", "\uF0E3", "clipboard")
    readonly property string iconTray:              getIcon("\uE156", "\uE971", "tray")
    readonly property string iconGrid:              getIcon("\uE9B0", "\uF0E2", "grid")
    readonly property string iconNote:              getIcon("\uE745", "\uE70F", "note")
    readonly property string iconEdit:              getIcon("\uE3C9", "\uE70F", "edit")
    readonly property string iconCoffee:            getIcon("\uEFEF", "\uEC32", "coffee")
    readonly property string iconClock:             getIcon("\uEFD6", "\uE823", "clock")
    readonly property string iconCpu:               getIcon("\uE322", "\uEEA1", "cpu")
    readonly property string iconThermo:            getIcon("\uE846", "\uE9CA", "thermo")
    readonly property string iconEye:               getIcon("\uE8F4", "\uE7B3", "eye")
    readonly property string iconEyeOff:            getIcon("\uE8F5", "\uED1A", "eyeOff")
    readonly property string iconHeart:             getIcon("\uE87E", "\uEB51", "heart")
    readonly property string iconPin:               getIcon("\uE6AA", "\uE718", "pin")
    readonly property string iconDownload:          getIcon("\uF090", "\uE896", "download")
    readonly property string iconFolder:            getIcon("\uE2C7", "\uE838", "folder")
    readonly property string iconGlobe:             getIcon("\uE64C", "\uE774", "globe")
    readonly property string iconCamera:            getIcon("\uE3AF", "\uE722", "camera")
    readonly property string iconCrop:              getIcon("\uE3BE", "\uE7A8", "crop")
    readonly property string iconScreenshot:        getIcon("\uF7D2", "\uE722", "screenshot")

    readonly property string iconVolMute:           getIcon("\uE04F", "\uE74F", "volMute")
    readonly property string iconVolHigh:           getIcon("\uE050", "\uE995", "volHigh")
    readonly property string iconMic:               getIcon("\uE31D", "\uE720", "mic")
    readonly property string iconMicMute:           getIcon("\uE02B", "\uF781", "micMute")
    readonly property string iconPalette:           getIcon("\uE40A", "\uE790", "palette")
    readonly property string iconHeadphones:        getIcon("\uF01F", "\uE7F6", "headphones")
    readonly property string iconEqualizer:         getIcon("\uE01D", "\uE9E9", "equalizer")

    readonly property string iconBatFull:           getIcon("\uE1A5", "\uE83F", "batFull")
    readonly property string iconBatCharge:         getIcon("\uE1A3", "\uE83E", "batCharge")

    readonly property string iconSun:               getIcon("\uE518", "\uE706", "sun")
    readonly property string iconMoon:              getIcon("\uE51C", "\uE708", "moon")
    readonly property string iconBrightness:        iconSun

    readonly property string iconMusic:             getIcon("\uE405", "\uE8D6", "music")
    readonly property string iconPlay:              getIcon("\uE037", "\uE768", "play")
    readonly property string iconPause:             getIcon("\uE034", "\uE769", "pause")
    readonly property string iconNext:              getIcon("\uE044", "\uE893", "next")
    readonly property string iconPrev:              getIcon("\uE045", "\uE892", "prev")
    readonly property string iconShuffle:           getIcon("\uE043", "\uE8B1", "shuffle")
    readonly property string iconRepeat:            getIcon("\uE040", "\uE8EE", "repeat")
    readonly property string iconRepeatOne:         getIcon("\uE041", "\uE8ED", "repeatOne")

    readonly property string iconWallpaper:         getIcon("\uE1BC", "\uE91B", "wallpaper")
    readonly property string iconBell:              getIcon("\uE7F5", "\uEA8F", "bell")
    readonly property string iconBellOutline:       getIcon("\uE7F5", "\uEA8F", "bellOutline")
    readonly property string iconBellOff:           getIcon("\uE7F6", "\uEE79", "bellOff")

    readonly property string iconEthernet:          getIcon("\uEB2F", "\uE839", "ethernet")
    readonly property string iconWifi:              getIcon("\uE63E", "\uE701", "wifi")
    readonly property string iconWifiHigh:          getIcon("\uE63E", "\uE874", "wifiHigh")
    readonly property string iconWifiOff:           getIcon("\uE648", "\uE998", "wifiOff")
    readonly property string iconBluetooth:         getIcon("\uE1A7", "\uE702", "bluetooth")
    readonly property string iconBluetoothConnected:getIcon("\uE1A8", "\uE702", "bluetoothConnected")
    readonly property string iconBluetoothOff:      getIcon("\uE1A9", "\uE702", "bluetoothOff")

    readonly property string iconPower:             getIcon("\uF8C7", "\uE7E8", "power")
    readonly property string iconLock:              getIcon("\uE899", "\uE72E", "lock")
    readonly property string iconLogout:            getIcon("\uE9BA", "\uF3B1", "logout")
    readonly property string iconReboot:            getIcon("\uF053", "\uE777", "reboot")
    readonly property string iconSuspend:           getIcon("\uF159", "\uE708", "suspend")
    readonly property string iconHibernate:         getIcon("\uE046", "\uE9CA", "hibernate")

    readonly property string iconChevronRight:      getIcon("\uE5CC", "\uE974", "chevronRight")
    readonly property string iconChevronLeft:       getIcon("\uE5CB", "\uE973", "chevronLeft")
    readonly property string iconChevronDown:       getIcon("\uE5CF", "\uE972", "chevronDown")
    readonly property string iconChevronUp:         getIcon("\uE5CE", "\uE971", "chevronUp")
    readonly property string iconFlame:             getIcon("\uEF55", "\uE945", "flame")
    readonly property string iconSparkles:          getIcon("\uE65F", "\uE794", "sparkles")
    readonly property string iconRadio:             getIcon("\uE03E", "\uE93E", "radio")
    readonly property string iconSliders:           getIcon("\uE429", "\uE9E9", "sliders")
    readonly property string iconTerminal:          getIcon("\uEB8E", "\uE756", "terminal")
    readonly property string iconCalendar:          getIcon("\uE935", "\uE787", "calendar")
    readonly property string iconHistory:           getIcon("\uE8B3", "\uE81C", "history")
    readonly property string iconCopy:              getIcon("\uE14D", "\uE8C8", "copy")
    readonly property string iconExternalLink:      getIcon("\uE89E", "\uE8A7", "externalLink")
    readonly property string iconFilter:            getIcon("\uE152", "\uE71C", "filter")
    readonly property string iconUser:              getIcon("\uF0D3", "\uE77B", "user")
    readonly property string iconShield:            getIcon("\uE9E0", "\uEA18", "shield")
    readonly property string iconExpand:            getIcon("\uE5D0", "\uE740", "expand")
    readonly property string iconKeyboard:          getIcon("\uE312", "\uE765", "keyboard")
    readonly property string iconUndo:              getIcon("\uE166", "\uE7A7", "undo")
    readonly property string iconRedo:              getIcon("\uE15A", "\uE7A6", "redo")
    readonly property string iconBrush:             getIcon("\uE746", "\uE70F", "brush")
    readonly property string iconHighlight:         getIcon("\uF82B", "\uE76C", "highlight")
    readonly property string iconArrow:             getIcon("\uF8CE", "\uE72A", "arrow")
    readonly property string iconRect:              getIcon("\uE3C6", "\uE739", "rect")
    readonly property string iconCircle:            getIcon("\uEF4A", "\uEA3A", "circle")
    readonly property string iconBlur:              getIcon("\uE3A5", "\uE81E", "blur")
    readonly property string iconStep:              getIcon("\uE400", "\uE8FD", "step")
    readonly property string iconEyedropper:        getIcon("\uE3B8", "\uEF3C", "eyedropper")
    readonly property string iconZoom:              getIcon("\uE8FF", "\uE8A3", "zoom")
    readonly property string iconFrame:             getIcon("\uF77B", "\uE794", "frame")
    readonly property string iconText:              getIcon("\uE264", "\uE8D2", "text")
    readonly property string iconQr:                getIcon("\uEF6B", "\uED14", "qr", "[qr]", "qr")
    readonly property string iconTag:               getIcon("\uE892", "\uE8EC", "tag", "[tag]", "tag")
    readonly property string iconMore:              getIcon("\uE5D3", "\uE712", "more")

    readonly property string kaoHappy:              "(ﾉ◕ヮ◕)ﾉ*:･ﾟ✧"
    readonly property string kaoSad:                "( ╥ω╥ )"
    readonly property string kaoCoffee:             "( -_-)旦~"
    readonly property string kaoShrug:              "¯\\_(ツ)_/¯"
    readonly property string kaoEmpty:              "( ´・ω・` )"
    readonly property string kaoMusic:              "ヽ(•‿•)ノ♪"
    readonly property string kaoSleepy:             "( -.- )zzZ"
    readonly property string kaoAnger:              "( ╬ Ò﹏Ó)"
    readonly property string kaoWink:               "( ¬‿¬ )"
    readonly property string kaoBolt:               "( ✧∇✧ )و"
    readonly property string kaoPanic:              "( °Д°；)"
    readonly property string kaoVibe:               "( ˘ ³˘)♥"
    readonly property string kaoJam:                "( ~‾▿‾)~"
    readonly property string kaoDJ:                 "d( -_- )b"
    readonly property string kaoSilent:             "( ˙×˙ )"
    readonly property string kaoCozy:               "(っ˘ω˘ς)"
    readonly property string kaoSparkle:            Icons.KAO_SPARKLE
    readonly property string kaoTableFlip:          "(╯°□°)╯︵ ┻━┻"

    function getVibe(kao: string, iconText: string, text: string): string {
        let style = cfg?.vibeStyle ?? "text";
        if (style === "kaomoji") return kao ?? "";
        if (style === "icon") return (iconText ?? "").toLowerCase();
        return (text ?? "").toLowerCase();
    }

    // --- flavor quotes & status actions (delegated to theme/quotes.mjs) ---
    readonly property var flavorQuotes: Quotes.ACTIONS

    function getFlavorPool(mode: string, category: string): var {
        return Quotes.getFlavorPool(mode, category);
    }

    function rollFlavor(category: string, mode: var, currentText: var, fallback: var): string {
        let m = (typeof mode === "string" && mode !== "") ? mode : (cfg?.flavorMode ?? "actions");
        return Quotes.rollFlavor(m, category, currentText ?? "", fallback ?? "");
    }

    function getFlavor(category: string, fallback: string, modeOverride: var): string {
        let m = (typeof modeOverride === "string" && modeOverride !== "")
            ? modeOverride
            : (cfg?.flavorMode ?? "actions");
        return Quotes.getFlavor(m, clock.hours, clock.minutes, category, fallback, hyprSplash);
    }
}
