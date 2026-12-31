import QtQuick
import QtQuick.Layouts
import SddmComponents 2.0

Rectangle {
    id: root
    width: 1280
    height: 800

    function cfgStr(key, fallback) {
        if (typeof config !== "undefined" && config && config[key] !== undefined && String(config[key]).trim() !== "") {
            return String(config[key]).trim();
        }
        return fallback;
    }

    function cfgBool(key, fallback) {
        let raw = cfgStr(key, fallback ? "true" : "false").toLowerCase();
        return raw === "true" || raw === "1" || raw === "yes";
    }

    function cfgInt(key, fallback) {
        let raw = cfgStr(key, "");
        if (raw === "") return fallback;
        let n = parseInt(raw, 10);
        return isNaN(n) ? fallback : n;
    }

    function cfgReal(key, fallback) {
        let raw = cfgStr(key, "");
        if (raw === "") return fallback;
        let n = parseFloat(raw);
        return isNaN(n) ? fallback : n;
    }

    function isValidHex(raw) {
        return /^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(String(raw || "").trim());
    }

    function hexWithAlpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, Math.max(0.0, Math.min(1.0, a)));
    }

    function blendColors(c1, c2, t) {
        let f = Math.max(0.0, Math.min(1.0, Number(t) || 0));
        let inv = 1.0 - f;
        return Qt.rgba(
            Math.sqrt((c1.r * c1.r * inv) + (c2.r * c2.r * f)),
            Math.sqrt((c1.g * c1.g * inv) + (c2.g * c2.g * f)),
            Math.sqrt((c1.b * c1.b * inv) + (c2.b * c2.b * f)),
            (c1.a * inv) + (c2.a * f)
        );
    }

    function isSafeAbsPath(raw) {
        let s = String(raw || "").trim();
        if (!s || !s.startsWith("/") || s.indexOf("\x00") !== -1 || s.indexOf("\\") !== -1) return false;
        if (/(^|\/)\.\.(\/|$)/.test(s)) return false;
        if (/^[a-zA-Z][a-zA-Z0-9+.-]*:/.test(s)) return false;
        if (/[\r\n]/.test(s)) return false;
        return true;
    }

    readonly property string syncDir: {
        let raw = cfgStr("syncDir", "/var/lib/delirium-sddm").replace(/\/+$/, "");
        return isSafeAbsPath(raw) ? raw : "/var/lib/delirium-sddm";
    }

    function confinedSyncUrl(rawPath) {
        let p = String(rawPath || "").trim();
        if (!p || !isSafeAbsPath(p)) return "";
        let prefix = root.syncDir + "/";
        if (!p.startsWith(prefix)) return "";
        let safe = p.replace(/%/g, "%25").replace(/#/g, "%23").replace(/\?/g, "%3F");
        return "file://" + safe;
    }

    property var themeData: null

    function loadSyncedTheme() {
        let url = confinedSyncUrl(root.syncDir + "/theme.json");
        if (!url) return;
        try {
            let xhr = new XMLHttpRequest();
            xhr.open("GET", url, false);
            xhr.send();
            if ((xhr.status === 200 || xhr.status === 0) && xhr.responseText && xhr.responseText.trim() !== "") {
                let parsed = JSON.parse(xhr.responseText);
                if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
                    root.themeData = parsed;
                }
            }
        } catch (e) {
            root.themeData = null;
        }
    }

    function tdObj(section) {
        if (!root.themeData || typeof root.themeData !== "object") return null;
        if (!section) return root.themeData;
        let sub = root.themeData[section];
        return (sub && typeof sub === "object" && !Array.isArray(sub)) ? sub : null;
    }

    function tdStr(section, key, fallback) {
        let o = tdObj(section);
        if (o && typeof o[key] === "string") return o[key];
        return fallback;
    }

    function tdBool(section, key, fallback) {
        let o = tdObj(section);
        if (o && typeof o[key] === "boolean") return o[key];
        return fallback;
    }

    function tdNum(section, key, fallback, lo, hi) {
        let o = tdObj(section);
        if (o && typeof o[key] === "number" && isFinite(o[key])) {
            return Math.max(lo, Math.min(hi, o[key]));
        }
        return fallback;
    }

    function tdInt(section, key, fallback, lo, hi) {
        return Math.round(tdNum(section, key, fallback, lo, hi));
    }

    function tdEnum(section, key, allowed, fallback) {
        let v = tdStr(section, key, "").trim();
        return allowed.indexOf(v) !== -1 ? v : fallback;
    }

    function tdHex(section, key, fallback) {
        let v = tdStr(section, key, "").trim();
        return isValidHex(v) ? v : fallback;
    }

    function tdFontUrl(key) {
        return confinedSyncUrl(tdStr("fonts", key, ""));
    }

    readonly property var tdQuotesPool: {
        let o = tdObj("ui");
        if (!o || !Array.isArray(o.quotesPool)) return [];
        let out = [];
        for (let i = 0; i < o.quotesPool.length && out.length < 64; i++) {
            if (typeof o.quotesPool[i] === "string" && o.quotesPool[i].trim() !== "") {
                out.push(o.quotesPool[i]);
            }
        }
        return out;
    }

    FontLoader {
        id: customUiFont
        source: root.tdFontUrl("ui")
    }

    FontLoader {
        id: customDisplayFont
        source: root.tdFontUrl("display")
    }

    FontLoader {
        id: customMonoFont
        source: root.tdFontUrl("mono")
    }

    FontLoader {
        id: customSerifFont
        source: root.tdFontUrl("serif")
    }

    FontLoader {
        id: customClockFont
        source: root.tdFontUrl("customClock")
    }

    FontLoader {
        id: materialIconFont
        source: root.tdFontUrl("icons")
    }

    readonly property bool hasMaterialIcons: materialIconFont.status === FontLoader.Ready
    readonly property string iconFontName: materialIconFont.name

    readonly property string uiFont: customUiFont.status === FontLoader.Ready
        ? customUiFont.name
        : (tdStr(null, "fontFamily", "").trim() || cfgStr("fontFamily", "Noto Sans"))
    readonly property string displayFont: customDisplayFont.status === FontLoader.Ready
        ? customDisplayFont.name
        : (tdStr(null, "displayFamily", "").trim() || uiFont)
    readonly property string monoFont: customMonoFont.status === FontLoader.Ready
        ? customMonoFont.name
        : (tdStr(null, "monoFamily", "").trim() || cfgStr("monoFamily", "JetBrainsMono Nerd Font"))
    readonly property string serifFont: customSerifFont.status === FontLoader.Ready
        ? customSerifFont.name
        : (tdStr(null, "serifFamily", "").trim() || "Georgia")
    readonly property string customClockFontFamily: tdStr(null, "customClockFontFamily", cfgStr("customClockFontFamily", ""))
    readonly property real fontScale: tdNum(null, "fontScale", 1.0, 0.75, 1.5)

    function axesFor(familyName, pxSize, isDisplay, isMono) {
        let key = String(familyName || "").toLowerCase();
        let px = Math.max(5, Number(pxSize) || 12);
        if (key.indexOf("google sans") !== -1) {
            return { "opsz": Math.max(8, Math.min(144, Math.round(px * (isDisplay ? 1.25 : 1.0) * 10) / 10)) };
        }
        if (key.indexOf("segoe") !== -1) {
            return { "opsz": Math.max(5, Math.min(36, Math.round(px * (isDisplay ? 1.25 : 1.0) * 10) / 10)) };
        }
        if (key.indexOf("adwaita") !== -1) {
            return { "opsz": Math.max(14, Math.min(32, Math.round(px * 10) / 10)) };
        }
        return ({});
    }

    readonly property color colAccent: tdHex("palette", "primary", cfgStr("accentColor", "#d0bcff"))
    readonly property color colOnAccent: tdHex("palette", "onPrimary", cfgStr("onAccentColor", "#381e72"))
    readonly property color colTertiary: tdHex("palette", "tertiary", String(colAccent))
    readonly property color colBase: tdHex("palette", "surface", cfgStr("surfaceBase", "#141218"))
    readonly property color colContainerLowest: tdHex("palette", "surfaceContainerLowest", String(colBase))
    readonly property color colContainerLow: tdHex("palette", "surfaceContainerLow", String(colBase))
    readonly property color colContainer: tdHex("palette", "surfaceContainer", cfgStr("surfaceContainer", "#211f26"))
    readonly property color colContainerHigh: tdHex("palette", "surfaceContainerHigh", cfgStr("surfaceContainerHigh", "#2b2930"))
    readonly property color colOutline: tdHex("palette", "outlineVariant", cfgStr("outlineColor", "#49454f"))
    readonly property color colText: tdHex("palette", "onSurface", cfgStr("textPrimary", "#e6e0e9"))
    readonly property color colMuted: tdHex("palette", "onSurfaceVariant", cfgStr("textMuted", "#938f99"))
    readonly property color colError: tdHex("palette", "error", cfgStr("errorColor", "#ffb4ab"))
    readonly property color colOnError: tdHex("palette", "onError", "#690005")
    readonly property color colWarn: tdHex("palette", "warn", cfgStr("warnColor", "#f9e2af"))
    readonly property color colScrim: tdHex("palette", "scrim", "#000000")
    readonly property bool isLight: tdBool("palette", "isLight", false)
    readonly property string _clockColorRaw: tdHex("palette", "clockColorOverride", "")
    readonly property bool hasCustomClockColor: _clockColorRaw !== ""
    readonly property color colClock: hasCustomClockColor ? Qt.color(_clockColorRaw) : colText
    readonly property string _dateColorRaw: tdHex("palette", "dateColorOverride", "")
    readonly property bool hasCustomDateColor: _dateColorRaw !== ""
    readonly property color colDate: hasCustomDateColor ? Qt.color(_dateColorRaw) : colAccent
    readonly property string _quoteColorRaw: tdHex("palette", "quoteColorOverride", "")
    readonly property bool hasCustomQuoteColor: _quoteColorRaw !== ""
    readonly property color colQuote: hasCustomQuoteColor ? Qt.color(_quoteColorRaw) : colMuted

    readonly property string syncedWallpaperUrl: {
        let wp = confinedSyncUrl(tdStr(null, "wallpaper", ""));
        if (wp !== "") return wp;
        if (typeof config !== "undefined" && config && config.background) {
            let bg = String(config.background).trim();
            if (isSafeAbsPath(bg)) return "file://" + bg.replace(/%/g, "%25").replace(/#/g, "%23").replace(/\?/g, "%3F");
        }
        return "";
    }

    readonly property bool showClock: tdBool("clock", "showClock", true)
    readonly property bool showDate: tdBool("clock", "showDate", true)
    readonly property bool clock24h: tdBool("clock", "clock24h", cfgBool("clock24h", false))
    readonly property bool showSeconds: tdBool("clock", "showSeconds", cfgBool("showSeconds", false))
    readonly property string dateFormat: tdStr("clock", "dateFormat", "").trim() || "dddd, MMMM d"
    readonly property bool dateAboveClock: tdBool("clock", "dateAboveClock", true)
    readonly property string clockStyle: tdEnum("clock", "clockStyle", ["inline", "stacked", "split", "typo", "digital", "editorial", "minimal"], cfgStr("clockStyle", "inline"))
    readonly property string secondsStyle: tdEnum("clock", "secondsStyle", ["badge", "supersub", "tower", "inline"], cfgStr("secondsStyle", "badge"))
    readonly property string clockFont: tdEnum("clock", "clockFont", ["display", "sans", "mono", "serif", "custom"], "display")
    readonly property string clockWeight: tdEnum("clock", "clockWeight", ["light", "bold", "black"], "bold")
    readonly property int clockWeightValue: tdInt("clock", "clockWeightValue", 0, 0, 900)
    readonly property real clockLetterSpacing: tdNum("clock", "clockLetterSpacing", cfgReal("clockLetterSpacing", 0.0), -4.0, 12.0)
    readonly property real clockScale: tdNum("clock", "clockScale", 1.05, 0.65, 1.65)
    readonly property real dateScale: tdNum("clock", "dateScale", cfgReal("dateScale", 1.0), 0.70, 1.60)
    readonly property real quoteScale: tdNum("clock", "quoteScale", cfgReal("quoteScale", 1.0), 0.80, 1.60)

    readonly property string resolvedClockFontFamily: {
        if (clockFont === "custom") {
            if (customClockFont.status === FontLoader.Ready) return customClockFont.name;
            if (customClockFontFamily.trim() !== "") return customClockFontFamily.trim();
            return displayFont;
        }
        if (clockFont === "mono") return monoFont;
        if (clockFont === "sans") return uiFont;
        if (clockFont === "serif") return serifFont;
        return displayFont;
    }

    function resolvedClockAxes(px) {
        if (clockFont === "serif" || clockFont === "custom") return ({});
        return axesFor(resolvedClockFontFamily, px, clockFont !== "sans", clockFont === "mono");
    }

    readonly property int resolvedClockWeight: {
        if (clockWeightValue >= 100 && clockWeightValue <= 900) return clockWeightValue;
        if (clockWeight === "light") return Font.Light;
        if (clockWeight === "black") return Font.Black;
        return Font.Bold;
    }

    readonly property string textCase: tdEnum("ui", "textCase", ["lower", "normal", "upper"], "lower")
    readonly property string layoutPosition: tdEnum("ui", "layoutPosition", ["center", "top", "bottom", "left", "right", "custom"], "center")
    readonly property real customNormX: tdNum("ui", "customNormX", 0.50, 0.02, 0.98)
    readonly property real customNormY: tdNum("ui", "customNormY", 0.48, 0.05, 0.95)
    readonly property int stageWidth: tdInt("ui", "stageWidth", cfgInt("stageWidth", 448), 340, 620)
    readonly property int stageBlockGap: tdInt("ui", "stageBlockGap", cfgInt("stageBlockGap", 20), 4, 48)
    readonly property string stageAlign: tdEnum("ui", "stageAlign", ["left", "center", "right"], cfgStr("stageAlign", "center"))
    readonly property string shapePreset: tdEnum("ui", "shapePreset", ["theme", "pill", "squircle", "sharp", "custom"], cfgStr("shapePreset", "theme"))
    readonly property int customCornerRadius: tdInt("ui", "customCornerRadius", cfgInt("customCornerRadius", 18), 0, 44)
    readonly property int cardBorderWidth: tdInt("ui", "cardBorderWidth", cfgInt("cardBorderWidth", 1), 0, 3)
    readonly property string backdropTexture: tdEnum("ui", "backdropTexture", ["none", "dots", "grid"], cfgStr("backdropTexture", "none"))
    readonly property real backdropTexOpacity: tdNum("ui", "backdropTexOpacity", cfgReal("backdropTexOpacity", isLight ? 0.12 : 0.09), 0.02, 0.40)
    readonly property int backdropTexSpacing: tdInt("ui", "backdropTexSpacing", cfgInt("backdropTexSpacing", 28), 12, 72)
    readonly property bool ambientOrbs: tdBool("ui", "ambientOrbs", cfgBool("ambientOrbs", true))
    readonly property real orbOpacity: tdNum("ui", "orbOpacity", cfgReal("orbOpacity", 0.85), 0.0, 1.0)
    readonly property real orbScale: tdNum("ui", "orbScale", cfgReal("orbScale", 1.0), 0.50, 1.80)
    readonly property real scrimDim: tdNum("ui", "scrimDim", 0.58, 0.05, 0.96)
    readonly property real vignetteStrength: tdNum("ui", "vignetteStrength", 0.35, 0.0, 0.95)
    readonly property real cardOpacityBase: tdNum("ui", "cardOpacity", 0.95, 0.35, 1.0)
    readonly property real cardOpacityBoost: tdNum("ui", "cardOpacityBoost", 0.0, -0.35, 0.35)
    readonly property real cardOpacity: Math.max(0.30, Math.min(1.0, cardOpacityBase + cardOpacityBoost))
    readonly property int popupRadius: tdInt("ui", "popupRadius", 16, 6, 32)

    readonly property string barStyle: tdEnum("ui", "barStyle", ["solid", "glass", "frosted", "outlined", "tinted", "oled", "islands", "monochrome"], "solid")
    readonly property bool isGlass: barStyle === "glass" || barStyle === "frosted"
    readonly property bool isOutlined: barStyle === "outlined"
    readonly property int widgetRadius: tdInt("ui", "widgetRadius", 8, 0, 9999)
    readonly property int connectedGap: tdInt("ui", "connectedGap", 2, 0, 16)
    readonly property int connectedInnerRadius: tdInt("ui", "connectedInnerRadius", widgetRadius <= 0 ? 0 : Math.max(2, Math.min(8, Math.round(widgetRadius * 0.5))), 0, 16)
    readonly property real focusZoom: tdNum("ui", "focusZoom", 1.05, 1.0, 1.25)
    readonly property string quoteMode: tdEnum("ui", "quoteMode", ["delirium", "hyprland", "quotes", "actions", "smart", "custom", "off"], "delirium")
    readonly property bool isSharp: shapePreset === "sharp" || (shapePreset === "theme" && widgetRadius === 0)
    readonly property int restingBorderW: (isOutlined || cardBorderWidth > 1) ? Math.max(1, cardBorderWidth) : 0

    function applyAlphaBoost(c, boost) {
        if (!boost) return c;
        return Qt.rgba(c.r, c.g, c.b, Math.max(0.08, Math.min(1.0, c.a + boost)));
    }

    readonly property color uiPillBg: {
        let base = !isLight
            ? hexWithAlpha(colContainer, isGlass ? 0.68 : 0.88)
            : hexWithAlpha(colContainerLowest, isGlass ? 0.82 : 0.92);
        return applyAlphaBoost(base, cardOpacityBoost);
    }
    readonly property color uiPillHover: {
        let base = !isLight
            ? blendColors(colContainer, colAccent, 0.12)
            : hexWithAlpha(colContainerHigh, 0.94);
        return applyAlphaBoost(base, cardOpacityBoost);
    }
    readonly property color uiPillBorder: hexWithAlpha(colAccent, isLight ? 0.24 : 0.28)
    readonly property color uiCardBg: {
        let base = !isLight
            ? hexWithAlpha(colContainerLow, isGlass ? 0.72 : 0.90)
            : hexWithAlpha(colContainerLow, isGlass ? 0.85 : 0.94);
        return applyAlphaBoost(base, cardOpacityBoost);
    }
    readonly property color uiCardBorder: hexWithAlpha(colAccent, isLight ? 0.22 : 0.26)

    readonly property int uiRadiusSm: shapePreset === "custom" ? Math.max(0, Math.round(customCornerRadius * 0.45)) : (shapePreset === "sharp" ? 0 : (shapePreset === "pill" ? 9999 : (shapePreset === "squircle" ? 10 : Math.max(3, Math.round(widgetRadius * 0.75)))))
    readonly property int uiRadiusMd: shapePreset === "custom" ? Math.max(0, Math.round(customCornerRadius * 0.65)) : (shapePreset === "sharp" ? 2 : (shapePreset === "pill" ? 9999 : (shapePreset === "squircle" ? 14 : Math.max(4, widgetRadius))))
    readonly property int uiRadiusLg: shapePreset === "custom" ? Math.max(0, customCornerRadius) : (shapePreset === "sharp" ? 2 : (shapePreset === "pill" ? 32 : (shapePreset === "squircle" ? 22 : Math.max(8, popupRadius))))
    readonly property int uiRadiusXl: shapePreset === "custom" ? Math.max(0, Math.round(customCornerRadius * 1.25)) : (shapePreset === "sharp" ? 4 : (shapePreset === "pill" ? 42 : (shapePreset === "squircle" ? 28 : Math.max(14, Math.round(popupRadius * 1.75)))))
    readonly property int uiRadiusPill: isSharp ? 0 : (shapePreset === "custom" ? (customCornerRadius <= 3 ? customCornerRadius : (customCornerRadius >= 22 ? 9999 : customCornerRadius)) : 9999)

    readonly property bool showUser: tdBool("ui", "showUser", true)
    readonly property bool showStatusBar: tdBool("ui", "showStatusBar", true)
    readonly property bool showPowerDock: tdBool("ui", "showPowerDock", true)
    readonly property bool confirmPowerActions: tdBool("ui", "confirmPowerActions", true)
    readonly property bool showAttemptBadge: tdBool("ui", "showAttemptBadge", false)
    readonly property string sddmIdentityLabel: tdStr("ui", "sddmIdentityLabel", cfgStr("sddmIdentityLabel", ""))
    readonly property bool sddmShowDateBadge: tdBool("ui", "sddmShowDateBadge", cfgBool("sddmShowDateBadge", false))
    readonly property string sddmGreetingOverride: tdStr("ui", "sddmGreetingOverride", cfgStr("sddmGreetingOverride", ""))

    readonly property var quotesPool: tdQuotesPool
    property int quoteIndex: 0
    readonly property string greetingText: {
        if (sddmGreetingOverride.trim() !== "") return sddmGreetingOverride.trim();
        if (quotesPool.length > 0) {
            return String(quotesPool[quoteIndex % quotesPool.length] || "");
        }
        return tdStr("ui", "greeting", "welcome back");
    }

    readonly property string placeholderText: {
        let raw = tdStr("ui", "passwordPlaceholder", "").trim();
        if (!raw || raw.toLowerCase() === "enter password to unlock...") return "enter password...";
        return raw;
    }
    readonly property string wrongPwText: tdStr("ui", "wrongPasswordText", "").trim() || "incorrect password"
    readonly property string checkingPwText: tdStr("ui", "checkingText", "").trim() || "authenticating..."
    readonly property string unlockedPwText: tdStr("ui", "unlockedText", "").trim() || "unlocked"
    readonly property string pwMaskChar: tdStr("ui", "pwMaskChar", "") || "•"

    function fmtText(s) {
        let str = String(s || "");
        if (textCase === "lower") return str.toLowerCase();
        if (textCase === "upper") return str.toUpperCase();
        return str;
    }

    function numberToWords(n) {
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

    function rollQuote() {
        if (quotesPool.length <= 1) return;
        let next = (quoteIndex + 1 + Math.floor(Math.random() * (quotesPool.length - 1))) % quotesPool.length;
        quoteIndex = next;
    }

    function sessionSubtitle(rawName) {
        let low = String(rawName || "").toLowerCase();
        if (low.indexOf("uwsm") !== -1 || low.indexOf("hyprland") !== -1) return "wayland compositor • uwsm managed";
        if (low.indexOf("gnome") !== -1 && low.indexOf("xorg") !== -1) return "gnome fallback session • x11";
        if (low.indexOf("gnome") !== -1) return "gnome desktop session • wayland";
        if (low.indexOf("plasma") !== -1 || low.indexOf("kde") !== -1) return "kde plasma desktop";
        if (low.indexOf("sway") !== -1) return "wayland tiling compositor";
        return "desktop session";
    }

    color: colBase

    property date now: new Date()
    property bool entered: false
    property bool isAuthenticating: false
    property bool authFailed: false
    property int failedAttempts: 0
    property string statusMessage: ""
    property bool showPassword: false
    property bool sessionPickerOpen: false
    property int sessionHoverIdx: -1
    property int currentUserIdx: (typeof userModel !== "undefined" && userModel && userModel.lastIndex >= 0) ? userModel.lastIndex : 0
    property int currentSessionIdx: (typeof sessionModel !== "undefined" && sessionModel && sessionModel.lastIndex >= 0) ? sessionModel.lastIndex : 0
    property string pendingPowerAction: ""

    property var usersList: []
    property var sessionsList: []

    readonly property string activeUsername: {
        if (usersList.length > 0 && currentUserIdx >= 0 && currentUserIdx < usersList.length && usersList[currentUserIdx]) {
            return usersList[currentUserIdx].name || "";
        }
        return (typeof userModel !== "undefined" && userModel && userModel.lastUser) ? String(userModel.lastUser) : "user";
    }

    readonly property string activeDisplayName: {
        if (sddmIdentityLabel.trim() !== "") return fmtText(sddmIdentityLabel.trim());
        if (usersList.length > 0 && currentUserIdx >= 0 && currentUserIdx < usersList.length && usersList[currentUserIdx]) {
            let u = usersList[currentUserIdx];
            return fmtText(u.realName || u.name || "user");
        }
        return fmtText(activeUsername || "user");
    }

    readonly property string activeSessionName: {
        if (sessionsList.length > 0 && currentSessionIdx >= 0 && currentSessionIdx < sessionsList.length && sessionsList[currentSessionIdx]) {
            return fmtText(sessionsList[currentSessionIdx].name || "session");
        }
        return fmtText("session");
    }

    readonly property bool capsLockOn: (typeof keyboard !== "undefined" && keyboard && keyboard.capsLock) ? true : false
    readonly property int kbLayoutCount: (typeof keyboard !== "undefined" && keyboard && keyboard.layouts) ? keyboard.layouts.length : 0
    readonly property string kbShortName: {
        if (typeof keyboard === "undefined" || !keyboard || !keyboard.layouts || keyboard.layouts.length === 0) return "us";
        let cur = keyboard.layouts[keyboard.currentLayout];
        return fmtText(cur?.shortName || "us");
    }
    readonly property string hostLabel: (typeof sddm !== "undefined" && sddm && sddm.hostName) ? fmtText(sddm.hostName) : ""

    function submitLogin() {
        let user = activeUsername;
        let pw = pwInput.text;
        if (!user || isAuthenticating) return;
        pwInput.text = "";
        showPassword = false;
        isAuthenticating = true;
        authFailed = false;
        statusMessage = checkingPwText;
        if (typeof sddm !== "undefined" && sddm) {
            authTimeoutTimer.restart();
            sddm.login(user, pw, currentSessionIdx);
        } else {
            isAuthenticating = false;
        }
    }

    function cycleUser() {
        if (usersList.length <= 1) return;
        currentUserIdx = (currentUserIdx + 1) % usersList.length;
        pwInput.text = "";
        showPassword = false;
        authFailed = false;
        statusMessage = "";
        pwInput.forceActiveFocus();
    }

    function openSessionPicker() {
        sessionHoverIdx = currentSessionIdx;
        sessionPickerOpen = true;
        sessionModalFocus.forceActiveFocus();
    }

    function selectSession(idx) {
        if (idx >= 0 && idx < sessionsList.length) {
            currentSessionIdx = idx;
        }
        sessionPickerOpen = false;
        pwInput.forceActiveFocus();
    }

    function cycleLayout() {
        if (kbLayoutCount <= 1) return;
        keyboard.currentLayout = (keyboard.currentLayout + 1) % kbLayoutCount;
        pwInput.forceActiveFocus();
    }

    function triggerPower(actionId) {
        if (confirmPowerActions && pendingPowerAction !== actionId) {
            pendingPowerAction = actionId;
            powerArmTimer.restart();
            return;
        }
        pendingPowerAction = "";
        powerArmTimer.stop();
        if (typeof sddm === "undefined" || !sddm) return;
        if (actionId === "poweroff") sddm.powerOff();
        else if (actionId === "reboot") sddm.reboot();
        else if (actionId === "suspend") sddm.suspend();
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }

    Timer {
        id: powerArmTimer
        interval: 3500
        repeat: false
        onTriggered: root.pendingPowerAction = ""
    }

    Timer {
        id: authTimeoutTimer
        interval: 9000
        repeat: false
        onTriggered: {
            if (!root.isAuthenticating) return;
            root.isAuthenticating = false;
            root.authFailed = true;
            root.showPassword = false;
            root.statusMessage = "authentication timed out";
            pwInput.text = "";
            pwInput.forceActiveFocus();
            failResetTimer.restart();
        }
    }

    Timer {
        id: failResetTimer
        interval: 3200
        repeat: false
        onTriggered: {
            root.authFailed = false;
            root.statusMessage = "";
        }
    }

    Repeater {
        model: (typeof userModel !== "undefined") ? userModel : null
        delegate: Item {
            visible: false
            width: 0
            height: 0
            required property int index
            required property string name
            required property string realName
            Component.onCompleted: {
                let copy = root.usersList.slice();
                copy[index] = { name: name, realName: (realName && realName.trim() !== "") ? realName : name };
                root.usersList = copy;
            }
        }
    }

    Repeater {
        model: (typeof sessionModel !== "undefined") ? sessionModel : null
        delegate: Item {
            visible: false
            width: 0
            height: 0
            required property int index
            required property string name
            Component.onCompleted: {
                let copy = root.sessionsList.slice();
                copy[index] = { name: name };
                root.sessionsList = copy;
            }
        }
    }

    Connections {
        target: (typeof sddm !== "undefined") ? sddm : null
        function onLoginSucceeded() {
            if (!root.isAuthenticating) return;
            authTimeoutTimer.stop();
            root.isAuthenticating = false;
            root.authFailed = false;
            root.showPassword = false;
            root.statusMessage = root.unlockedPwText;
        }
        function onLoginFailed() {
            // sddm 0.21 emits LoginFailed twice per failed pam transaction; only count once per submit
            if (!root.isAuthenticating) return;
            authTimeoutTimer.stop();
            root.isAuthenticating = false;
            root.authFailed = true;
            root.showPassword = false;
            root.failedAttempts += 1;
            let base = root.wrongPwText.trim() !== "" ? root.wrongPwText : "incorrect password";
            root.statusMessage = base + (root.showAttemptBadge ? (" (#" + root.failedAttempts + ")") : "");
            pwInput.text = "";
            pwInput.forceActiveFocus();
            shakeAnim.restart();
            failResetTimer.restart();
        }
        function onInformationMessage(message) {
            let msg = root.fmtText(String(message || "").trim());
            if (msg !== "") root.statusMessage = msg;
        }
    }

    // Crisp vector/material icon helper so missing icon fonts never turn into tofu boxes
    component GlyphText: Text {
        property string materialCode: ""
        property string fallbackGlyph: "•"
        text: root.hasMaterialIcons ? materialCode : fallbackGlyph
        font.family: root.hasMaterialIcons ? root.iconFontName : root.monoFont
        renderType: Text.NativeRendering
    }

    // Synced static wallpaper layer
    Image {
        id: bgImage
        anchors.fill: parent
        source: root.syncedWallpaperUrl
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        visible: status === Image.Ready
        scale: (pwInput.activeFocus && pwInput.text.length > 0) ? root.focusZoom : (root.entered ? 1.0 : 1.02)
        Behavior on scale { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
    }

    // Single light/dark backdrop scrim matching LockScreen.qml
    Rectangle {
        anchors.fill: parent
        color: (root.isLight || bgImage.status !== Image.Ready) ? root.colBase : root.colScrim
        opacity: {
            let hasWp = (bgImage.status === Image.Ready);
            if (!hasWp) return 1.0;
            let base = root.scrimDim + ((pwInput.text.length > 0 || root.isAuthenticating || root.sessionPickerOpen) ? 0.08 : 0.0);
            if (root.isLight) return Math.min(0.96, Math.max(0.32, base + 0.14));
            return Math.min(0.96, base);
        }
        Behavior on color { ColorAnimation { duration: 240 } }
        Behavior on opacity { NumberAnimation { duration: 240 } }
    }

    // Optional tactile architectural texture overlay (dots matrix or fine grid)
    Canvas {
        id: backdropCanvas
        anchors.fill: parent
        visible: root.backdropTexture !== "none"
        opacity: root.backdropTexOpacity
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        Connections {
            target: root
            function onBackdropTextureChanged() { backdropCanvas.requestPaint(); }
            function onBackdropTexSpacingChanged() { backdropCanvas.requestPaint(); }
            function onColTextChanged() { backdropCanvas.requestPaint(); }
            function onIsLightChanged() { backdropCanvas.requestPaint(); }
        }
        onPaint: {
            let ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            if (root.backdropTexture === "none" || width <= 0 || height <= 0) return;
            ctx.fillStyle = root.colText;
            ctx.strokeStyle = root.colText;
            if (root.backdropTexture === "dots") {
                const step = Math.max(8, root.backdropTexSpacing);
                const off = Math.floor(step * 0.5);
                for (let y = off; y < height; y += step) {
                    for (let x = off; x < width; x += step) {
                        ctx.fillRect(x, y, 1.5, 1.5);
                    }
                }
            } else if (root.backdropTexture === "grid") {
                const step = Math.max(12, Math.round(root.backdropTexSpacing * 1.6));
                ctx.lineWidth = 1;
                ctx.beginPath();
                for (let x = 0; x < width; x += step) {
                    ctx.moveTo(x + 0.5, 0);
                    ctx.lineTo(x + 0.5, height);
                }
                for (let y = 0; y < height; y += step) {
                    ctx.moveTo(0, y + 0.5);
                    ctx.lineTo(width, y + 0.5);
                }
                ctx.stroke();
            }
        }
    }

    // Subtle ambient Matugen radial glow orbs matching LockScreen
    Item {
        anchors.fill: parent
        visible: root.ambientOrbs
        opacity: root.entered ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 360 } }

        Canvas {
            id: orbPrimary
            readonly property real baseSize: Math.min(parent.width, parent.height) * 0.62
            width: Math.max(64, Math.round(baseSize))
            height: width
            x: centerStage.x - width * 0.30
            y: centerStage.y - height * 0.25
            scale: root.orbScale
            opacity: root.orbOpacity
            property color orbColor: root.colAccent
            property bool lightMode: root.isLight
            onOrbColorChanged: requestPaint()
            onLightModeChanged: requestPaint()
            onWidthChanged: requestPaint()
            onPaint: {
                let ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                if (width <= 0) return;
                let r = width * 0.5;
                let g = ctx.createRadialGradient(r, r, 0, r, r, r);
                let peak = lightMode ? 0.26 : 0.22;
                g.addColorStop(0.0, root.hexWithAlpha(orbColor, peak));
                g.addColorStop(0.45, root.hexWithAlpha(orbColor, peak * 0.38));
                g.addColorStop(1.0, root.hexWithAlpha(orbColor, 0.0));
                ctx.fillStyle = g;
                ctx.fillRect(0, 0, width, height);
            }
        }

        Canvas {
            id: orbTertiary
            readonly property real baseSize: Math.min(parent.width, parent.height) * 0.54
            width: Math.max(64, Math.round(baseSize))
            height: width
            x: centerStage.x + centerStage.width * 0.25
            y: centerStage.y + centerStage.height * 0.20
            scale: root.orbScale
            opacity: root.orbOpacity
            property color orbColor: root.colTertiary
            property bool lightMode: root.isLight
            onOrbColorChanged: requestPaint()
            onLightModeChanged: requestPaint()
            onWidthChanged: requestPaint()
            onPaint: {
                let ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                if (width <= 0) return;
                let r = width * 0.5;
                let g = ctx.createRadialGradient(r, r, 0, r, r, r);
                let peak = lightMode ? 0.22 : 0.18;
                g.addColorStop(0.0, root.hexWithAlpha(orbColor, peak));
                g.addColorStop(0.45, root.hexWithAlpha(orbColor, peak * 0.35));
                g.addColorStop(1.0, root.hexWithAlpha(orbColor, 0.0));
                ctx.fillStyle = g;
                ctx.fillRect(0, 0, width, height);
            }
        }
    }

    // Vignette framing matching LockScreen
    Rectangle {
        id: vigRect
        anchors.fill: parent
        visible: root.vignetteStrength > 0.01
        opacity: root.vignetteStrength

        readonly property color vigColor: root.isLight
            ? root.blendColors(Qt.rgba(0.84, 0.82, 0.88, 1.0), root.colAccent, 0.16)
            : root.colScrim

        gradient: Gradient {
            GradientStop { position: 0.0; color: root.hexWithAlpha(vigRect.vigColor, root.isLight ? 0.65 : 0.75) }
            GradientStop { position: 0.22; color: "transparent" }
            GradientStop { position: 0.78; color: "transparent" }
            GradientStop { position: 1.0; color: root.hexWithAlpha(vigRect.vigColor, root.isLight ? 0.75 : 0.85) }
        }
    }

    // Top-left user + host pill (mirrors LockSessionPill.qml; clickable to cycle users)
    Rectangle {
        id: leftIdentityPill
        visible: root.showUser && opacity > 0.01
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: 32
        anchors.topMargin: root.entered ? 32 : 12
        height: 38
        implicitWidth: leftPillRow.implicitWidth + 24
        radius: root.isSharp ? 0 : Math.min(root.uiRadiusPill, Math.round(height / 2))
        color: (userMouse.containsMouse && root.usersList.length > 1) ? root.uiPillHover : root.uiPillBg
        border.color: root.failedAttempts > 0
            ? root.hexWithAlpha(root.colError, 0.65)
            : ((userMouse.containsMouse && root.usersList.length > 1) ? root.hexWithAlpha(root.colAccent, 0.45) : root.uiPillBorder)
        border.width: (root.failedAttempts > 0 || (userMouse.containsMouse && root.usersList.length > 1) || root.restingBorderW > 0)
            ? Math.max(1, root.cardBorderWidth)
            : 0
        opacity: root.entered ? 1.0 : 0.0
        Behavior on anchors.topMargin { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 140 } }
        Behavior on border.color { ColorAnimation { duration: 140 } }

        RowLayout {
            id: leftPillRow
            anchors.centerIn: parent
            spacing: 8

            GlyphText {
                materialCode: "\uEB3B"
                fallbackGlyph: "nix"
                font.pixelSize: root.hasMaterialIcons ? 15 : 11
                color: root.colAccent
            }

            Text {
                textFormat: Text.PlainText
                text: root.activeDisplayName
                font.family: root.monoFont
                font.pixelSize: 12
                font.weight: Font.Bold
                color: root.colText
            }

            Text {
                visible: root.hostLabel !== ""
                textFormat: Text.PlainText
                text: "• " + root.hostLabel
                font.family: root.monoFont
                font.pixelSize: 11
                font.weight: Font.Normal
                color: root.colMuted
            }

            GlyphText {
                visible: root.usersList.length > 1
                materialCode: "\uE5D5"
                fallbackGlyph: "⇄"
                font.pixelSize: root.hasMaterialIcons ? 13 : 10
                color: root.colMuted
            }

            Rectangle {
                visible: root.failedAttempts > 0
                height: 22
                implicitWidth: sddmFailTxt.implicitWidth + 12
                radius: root.isSharp ? 0 : Math.min(Math.round(height / 2), Math.max(0, leftIdentityPill.radius - 8))
                color: root.hexWithAlpha(root.colError, 0.18)
                border.color: root.isOutlined ? root.hexWithAlpha(root.colError, 0.55) : "transparent"
                border.width: root.isOutlined ? 1 : 0

                Text {
                    id: sddmFailTxt
                    anchors.centerIn: parent
                    text: root.fmtText(root.failedAttempts + (root.failedAttempts === 1 ? " failed try" : " failed tries"))
                    font.family: root.monoFont
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    color: root.colError
                }
            }
        }

        MouseArea {
            id: userMouse
            anchors.fill: parent
            hoverEnabled: root.usersList.length > 1 && !root.isAuthenticating
            enabled: root.usersList.length > 1 && !root.isAuthenticating
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: root.cycleUser()
        }
    }

    // Top-right LockStatusBar twin (session picker + keymap + fallback date)
    Rectangle {
        id: statusPill
        visible: opacity > 0.01
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 32
        anchors.topMargin: root.entered ? 32 : 12
        height: 38
        implicitWidth: statusRow.implicitWidth + 20
        radius: root.isSharp ? 0 : Math.min(root.uiRadiusPill, Math.round(height / 2))
        color: root.sessionPickerOpen ? root.hexWithAlpha(root.colAccent, 0.22) : root.uiPillBg
        border.color: root.sessionPickerOpen ? root.hexWithAlpha(root.colAccent, 0.55) : root.uiPillBorder
        border.width: (root.sessionPickerOpen || root.restingBorderW > 0) ? Math.max(1, root.cardBorderWidth) : 0
        opacity: root.entered ? 1.0 : 0.0
        Behavior on anchors.topMargin { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 140 } }
        Behavior on border.color { ColorAnimation { duration: 140 } }

        RowLayout {
            id: statusRow
            anchors.centerIn: parent
            spacing: 12

            Rectangle {
                height: 24
                implicitWidth: envBtnRow.implicitWidth + 12
                radius: root.isSharp ? 0 : Math.min(Math.round(height / 2), Math.max(0, statusPill.radius - 7))
                color: envBtnMouse.containsMouse
                    ? root.uiPillHover
                    : root.hexWithAlpha(root.colContainer, root.isLight ? 0.65 : 0.55)
                border.color: envBtnMouse.containsMouse
                    ? root.hexWithAlpha(root.colAccent, 0.45)
                    : (root.isOutlined ? root.uiPillBorder : "transparent")
                border.width: (envBtnMouse.containsMouse || root.isOutlined) ? 1 : 0

                Behavior on color { ColorAnimation { duration: 140 } }

                RowLayout {
                    id: envBtnRow
                    anchors.centerIn: parent
                    spacing: 5

                    GlyphText {
                        materialCode: "\uE1A0"
                        fallbackGlyph: "::"
                        font.pixelSize: root.hasMaterialIcons ? 13 : 10
                        color: root.colAccent
                    }

                    Text {
                        textFormat: Text.PlainText
                        text: root.activeSessionName
                        font.family: root.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: root.colText
                    }

                    GlyphText {
                        materialCode: "\uE5CF"
                        fallbackGlyph: "v"
                        font.pixelSize: root.hasMaterialIcons ? 13 : 10
                        color: root.colMuted
                    }
                }

                MouseArea {
                    id: envBtnMouse
                    anchors.fill: parent
                    hoverEnabled: !root.isAuthenticating
                    enabled: !root.isAuthenticating
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.openSessionPicker()
                }
            }

            Rectangle {
                visible: root.showStatusBar
                height: 24
                implicitWidth: kbRow.implicitWidth + (root.kbLayoutCount > 1 ? 12 : 4)
                radius: root.isSharp ? 0 : Math.min(Math.round(height / 2), Math.max(0, statusPill.radius - 7))
                color: root.kbLayoutCount > 1
                    ? (kbMouse.containsMouse ? root.uiPillHover : root.hexWithAlpha(root.colContainer, root.isLight ? 0.65 : 0.55))
                    : "transparent"
                border.color: (root.kbLayoutCount > 1 && (kbMouse.containsMouse || root.isOutlined))
                    ? root.hexWithAlpha(root.colAccent, 0.45)
                    : "transparent"
                border.width: (root.kbLayoutCount > 1 && (kbMouse.containsMouse || root.isOutlined)) ? 1 : 0

                RowLayout {
                    id: kbRow
                    anchors.centerIn: parent
                    spacing: 4

                    GlyphText {
                        materialCode: "\uE312"
                        fallbackGlyph: "kb"
                        font.pixelSize: root.hasMaterialIcons ? 13 : 11
                        color: root.colAccent
                    }

                    Text {
                        textFormat: Text.PlainText
                        text: root.kbShortName
                        font.family: root.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: root.colText
                    }
                }

                MouseArea {
                    id: kbMouse
                    anchors.fill: parent
                    hoverEnabled: root.kbLayoutCount > 1
                    enabled: root.kbLayoutCount > 1
                    cursorShape: root.kbLayoutCount > 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.cycleLayout()
                }
            }

            Text {
                visible: root.showStatusBar && root.sddmShowDateBadge && !(root.showClock && root.showDate)
                text: root.fmtText(Qt.formatDateTime(root.now, "ddd d"))
                font.family: root.monoFont
                font.pixelSize: 11
                font.weight: Font.Medium
                font.features: ({ "tnum": 1 })
                color: root.colMuted
            }
        }
    }

    // Main centered LockScreen twin stage
    ColumnLayout {
        id: centerStage
        width: Math.min(root.stageWidth, Math.max(280, parent.width - 48))
        spacing: root.stageBlockGap

        readonly property int stageHAlign: root.stageAlign === "left" ? Qt.AlignLeft : (root.stageAlign === "right" ? Qt.AlignRight : Qt.AlignHCenter)
        readonly property int stageTxtAlign: root.stageAlign === "left" ? Text.AlignLeft : (root.stageAlign === "right" ? Text.AlignRight : Text.AlignHCenter)

        x: {
            let availW = Math.max(1, parent.width - width);
            if (root.layoutPosition === "custom") {
                return Math.max(24, Math.min(parent.width - width - 24, Math.round(parent.width * root.customNormX - width * 0.5)));
            }
            if (root.layoutPosition === "left") return 64;
            if (root.layoutPosition === "right") return Math.max(64, parent.width - width - 64);
            return availW / 2;
        }
        y: {
            let availH = Math.max(1, parent.height - height);
            if (root.layoutPosition === "custom") {
                return Math.max(76, Math.min(parent.height - height - 92, Math.round(parent.height * root.customNormY - height * 0.5)));
            }
            if (root.layoutPosition === "top") return 88;
            if (root.layoutPosition === "bottom") return Math.max(88, parent.height - height - 100);
            return availH / 2;
        }

        opacity: root.entered ? (root.sessionPickerOpen ? 0.0 : 1.0) : 0.0
        scale: root.entered ? (root.sessionPickerOpen ? 0.94 : 1.0) : 0.90

        transform: Translate {
            y: root.entered ? 0 : 20
            Behavior on y {
                NumberAnimation {
                    duration: 280
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: [0.18, 0.00, 0.36, 0.99, 1.0, 1.0]
                }
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: 260
                easing.type: Easing.BezierSpline
                easing.bezierCurve: [0.18, 0.00, 0.36, 0.99, 1.0, 1.0]
            }
        }
        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

        // LockClockCard twin supporting all 7 clock styles & 4 seconds styles
        ColumnLayout {
            id: clockBlock
            visible: root.showClock || root.showDate || root.greetingText !== ""
            Layout.fillWidth: true
            spacing: 6

            readonly property int baseClockPx: Math.round((root.clockStyle === "minimal" ? 56 : 86) * root.fontScale * root.clockScale)
            readonly property int rawHours: root.now.getHours()
            readonly property int displayHourNum: root.clock24h ? rawHours : ((rawHours % 12) || 12)
            readonly property int displayMinNum: root.now.getMinutes()
            readonly property int displaySecNum: root.now.getSeconds()

            readonly property string mainHoursText: (displayHourNum < 10 ? "0" : "") + displayHourNum
            readonly property string mainMinutesText: (displayMinNum < 10 ? "0" : "") + displayMinNum
            readonly property string secondsDigits: (displaySecNum < 10 ? "0" : "") + displaySecNum
            readonly property string amPmText: root.fmtText(rawHours >= 12 ? "PM" : "AM")
            readonly property string formattedDateText: root.fmtText(Qt.formatDateTime(root.now, root.dateFormat))
            readonly property string editorialDateText: {
                let fmt = root.dateFormat.replace(/\bdddd\b[\s,•·-]*/g, "").replace(/\bddd\b[\s,•·-]*/g, "").trim();
                return root.fmtText(Qt.formatDateTime(root.now, fmt || "MMMM d"));
            }

            Text {
                visible: root.showDate && root.dateAboveClock && root.clockStyle !== "editorial"
                Layout.alignment: centerStage.stageHAlign
                horizontalAlignment: centerStage.stageTxtAlign
                textFormat: Text.PlainText
                text: clockBlock.formattedDateText
                font.family: root.displayFont
                font.variableAxes: root.axesFor(root.displayFont, Math.round(14 * root.fontScale * root.dateScale), true, false)
                font.pixelSize: Math.max(10, Math.round(14 * root.fontScale * root.dateScale))
                font.weight: Font.DemiBold
                color: root.colDate
            }

            // style 1 & 2: inline or minimal
            RowLayout {
                visible: root.showClock && (root.clockStyle === "inline" || root.clockStyle === "minimal")
                Layout.alignment: centerStage.stageHAlign
                spacing: 10

                readonly property int mainPx: (root.showSeconds && root.secondsStyle === "inline")
                    ? Math.round(clockBlock.baseClockPx * 0.76)
                    : clockBlock.baseClockPx

                Text {
                    text: {
                        let hm = clockBlock.mainHoursText + ":" + clockBlock.mainMinutesText;
                        if (root.showSeconds && root.secondsStyle === "inline") {
                            return hm + ":" + clockBlock.secondsDigits + (!root.clock24h ? (" " + clockBlock.amPmText) : "");
                        }
                        if (!root.showSeconds && !root.clock24h) {
                            return hm + " " + clockBlock.amPmText;
                        }
                        return hm;
                    }
                    font.family: root.resolvedClockFontFamily
                    font.pixelSize: parent.mainPx
                    font.variableAxes: root.resolvedClockAxes(parent.mainPx)
                    font.weight: root.clockStyle === "minimal" ? (root.clockWeight === "black" ? Font.Bold : Font.Light) : root.resolvedClockWeight
                    font.letterSpacing: root.clockLetterSpacing
                    color: root.colClock
                    Layout.alignment: Qt.AlignVCenter
                }

                ColumnLayout {
                    visible: root.showSeconds && root.secondsStyle === "badge"
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 4

                    Rectangle {
                        readonly property int badgeFontPx: Math.max(18, Math.round(clockBlock.baseClockPx * 0.38))
                        Layout.preferredHeight: badgeFontPx + 14
                        implicitWidth: secBadgeTxt.implicitWidth + 20
                        radius: root.uiRadiusMd
                        color: root.hexWithAlpha(root.colAccent, 0.16)
                        border.color: root.hexWithAlpha(root.colAccent, 0.55)
                        border.width: root.cardBorderWidth

                        Text {
                            id: secBadgeTxt
                            anchors.centerIn: parent
                            text: clockBlock.secondsDigits
                            font.family: root.monoFont
                            font.pixelSize: parent.badgeFontPx
                            font.weight: Font.Bold
                            color: root.colAccent
                        }
                    }

                    Text {
                        visible: !root.clock24h
                        text: clockBlock.amPmText
                        font.family: root.monoFont
                        font.pixelSize: Math.max(11, Math.round(clockBlock.baseClockPx * 0.18))
                        font.weight: Font.Bold
                        color: root.colMuted
                        Layout.alignment: Qt.AlignHCenter
                    }
                }

                ColumnLayout {
                    visible: root.showSeconds && root.secondsStyle === "supersub"
                    Layout.alignment: Qt.AlignVCenter
                    spacing: -2

                    Text {
                        readonly property int subPx: Math.max(20, Math.round(clockBlock.baseClockPx * 0.44))
                        text: ":" + clockBlock.secondsDigits
                        font.family: root.resolvedClockFontFamily
                        font.pixelSize: subPx
                        font.variableAxes: root.resolvedClockAxes(subPx)
                        font.weight: root.resolvedClockWeight
                        font.letterSpacing: root.clockLetterSpacing
                        color: root.colAccent
                    }

                    Text {
                        visible: !root.clock24h
                        text: clockBlock.amPmText
                        font.family: root.monoFont
                        font.pixelSize: Math.max(12, Math.round(clockBlock.baseClockPx * 0.22))
                        font.weight: Font.Bold
                        color: root.colMuted
                    }
                }
            }

            // style 3: stacked m3 expressive clock
            RowLayout {
                visible: root.showClock && root.clockStyle === "stacked"
                Layout.alignment: centerStage.stageHAlign
                spacing: 14

                readonly property int stackPx: Math.round(92 * root.fontScale * root.clockScale)

                ColumnLayout {
                    spacing: -20

                    Text {
                        text: clockBlock.mainHoursText
                        font.family: root.resolvedClockFontFamily
                        font.pixelSize: parent.parent.stackPx
                        font.variableAxes: root.resolvedClockAxes(parent.parent.stackPx)
                        font.weight: root.resolvedClockWeight
                        font.letterSpacing: root.clockLetterSpacing
                        color: root.colClock
                        Layout.alignment: centerStage.stageHAlign
                    }

                    Text {
                        text: clockBlock.mainMinutesText
                        font.family: root.resolvedClockFontFamily
                        font.pixelSize: parent.parent.stackPx
                        font.variableAxes: root.resolvedClockAxes(parent.parent.stackPx)
                        font.weight: root.resolvedClockWeight
                        font.letterSpacing: root.clockLetterSpacing
                        color: root.colAccent
                        Layout.alignment: centerStage.stageHAlign
                    }

                    Text {
                        visible: root.showSeconds && root.secondsStyle === "tower"
                        text: clockBlock.secondsDigits
                        font.family: root.resolvedClockFontFamily
                        font.pixelSize: parent.parent.stackPx
                        font.variableAxes: root.resolvedClockAxes(parent.parent.stackPx)
                        font.weight: root.resolvedClockWeight
                        font.letterSpacing: root.clockLetterSpacing
                        color: root.colTertiary
                        Layout.alignment: centerStage.stageHAlign
                    }
                }

                ColumnLayout {
                    visible: (root.showSeconds && root.secondsStyle !== "tower") || !root.clock24h
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 8

                    Rectangle {
                        visible: !root.clock24h
                        readonly property int amPx: Math.max(14, Math.round(22 * root.fontScale * root.clockScale))
                        Layout.preferredHeight: amPx + 14
                        implicitWidth: stackAmTxt.implicitWidth + 18
                        radius: root.uiRadiusMd
                        color: root.hexWithAlpha(root.colContainer, root.cardOpacity)
                        border.color: root.colOutline
                        border.width: 1

                        Text {
                            id: stackAmTxt
                            anchors.centerIn: parent
                            text: clockBlock.amPmText
                            font.family: root.monoFont
                            font.pixelSize: parent.amPx
                            font.weight: Font.Bold
                            color: root.colMuted
                        }
                    }

                    Rectangle {
                        visible: root.showSeconds && root.secondsStyle !== "tower"
                        readonly property int secPx: Math.max(22, Math.round(38 * root.fontScale * root.clockScale))
                        Layout.preferredHeight: secPx + 18
                        implicitWidth: stackSecTxt.implicitWidth + 22
                        radius: root.uiRadiusLg
                        color: root.hexWithAlpha(root.colAccent, 0.16)
                        border.color: root.hexWithAlpha(root.colAccent, 0.55)
                        border.width: 1

                        Text {
                            id: stackSecTxt
                            anchors.centerIn: parent
                            text: ":" + clockBlock.secondsDigits
                            font.family: root.monoFont
                            font.pixelSize: parent.secPx
                            font.weight: Font.Bold
                            color: root.colAccent
                        }
                    }
                }
            }

            // style 4: split twin flip-cards
            RowLayout {
                visible: root.showClock && root.clockStyle === "split"
                Layout.alignment: centerStage.stageHAlign
                spacing: 10

                readonly property int cardSize: Math.round(108 * root.fontScale * root.clockScale)
                readonly property int digitPx: Math.round(60 * root.fontScale * root.clockScale)

                Rectangle {
                    Layout.preferredWidth: parent.cardSize
                    Layout.preferredHeight: parent.cardSize
                    radius: root.uiRadiusXl
                    color: root.hexWithAlpha(root.colContainer, root.cardOpacity)
                    border.color: root.hexWithAlpha(root.colAccent, 0.38)
                    border.width: root.cardBorderWidth

                    Text {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -4
                        text: clockBlock.mainHoursText
                        font.family: root.resolvedClockFontFamily
                        font.pixelSize: parent.parent.digitPx
                        font.variableAxes: root.resolvedClockAxes(parent.parent.digitPx)
                        font.weight: root.resolvedClockWeight
                        font.letterSpacing: root.clockLetterSpacing
                        color: root.colClock
                    }

                    Text {
                        visible: !root.clock24h
                        anchors.bottom: parent.bottom
                        anchors.right: parent.right
                        anchors.margins: 10
                        text: clockBlock.amPmText
                        font.family: root.monoFont
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        color: root.colAccent
                    }
                }

                ColumnLayout {
                    spacing: 10
                    Layout.alignment: Qt.AlignVCenter
                    Rectangle {
                        width: 8; height: 8; radius: 4
                        color: root.colAccent
                        opacity: (clockBlock.displaySecNum % 2 === 0) ? 1.0 : 0.35
                        Behavior on opacity { NumberAnimation { duration: 250 } }
                    }
                    Rectangle {
                        width: 8; height: 8; radius: 4
                        color: root.colAccent
                        opacity: (clockBlock.displaySecNum % 2 === 0) ? 1.0 : 0.35
                        Behavior on opacity { NumberAnimation { duration: 250 } }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: parent.cardSize
                    Layout.preferredHeight: parent.cardSize
                    radius: root.uiRadiusXl
                    color: root.blendColors(root.hexWithAlpha(root.colContainer, root.cardOpacity), root.colAccent, 0.14)
                    border.color: root.hexWithAlpha(root.colAccent, 0.55)
                    border.width: root.cardBorderWidth

                    Text {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -4
                        text: clockBlock.mainMinutesText
                        font.family: root.resolvedClockFontFamily
                        font.pixelSize: parent.parent.digitPx
                        font.variableAxes: root.resolvedClockAxes(parent.parent.digitPx)
                        font.weight: root.resolvedClockWeight
                        font.letterSpacing: root.clockLetterSpacing
                        color: root.colAccent
                    }

                    Text {
                        visible: root.showSeconds
                        anchors.bottom: parent.bottom
                        anchors.right: parent.right
                        anchors.margins: 10
                        text: ":" + clockBlock.secondsDigits
                        font.family: root.monoFont
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        color: root.colMuted
                    }
                }
            }

            // style 5: typo word clock
            ColumnLayout {
                visible: root.showClock && root.clockStyle === "typo"
                Layout.alignment: centerStage.stageHAlign
                spacing: -6

                Text {
                    readonly property int wPx: Math.round(56 * root.fontScale * root.clockScale)
                    text: root.numberToWords(clockBlock.displayHourNum)
                    font.family: root.resolvedClockFontFamily
                    font.pixelSize: wPx
                    font.variableAxes: root.resolvedClockAxes(wPx)
                    font.weight: root.resolvedClockWeight
                    font.letterSpacing: root.clockLetterSpacing
                    color: root.colClock
                    Layout.alignment: centerStage.stageHAlign
                }

                Text {
                    readonly property int mPx: Math.round(48 * root.fontScale * root.clockScale)
                    text: clockBlock.displayMinNum === 0
                        ? root.fmtText("o'clock")
                        : (clockBlock.displayMinNum < 10
                            ? (root.fmtText("oh ") + root.numberToWords(clockBlock.displayMinNum))
                            : root.numberToWords(clockBlock.displayMinNum))
                    font.family: root.resolvedClockFontFamily
                    font.pixelSize: mPx
                    font.variableAxes: root.resolvedClockAxes(mPx)
                    font.italic: true
                    font.weight: Font.DemiBold
                    font.letterSpacing: root.clockLetterSpacing
                    color: root.colAccent
                    Layout.alignment: centerStage.stageHAlign
                }
            }

            // style 6: digital terminal monospace readout
            Rectangle {
                visible: root.showClock && root.clockStyle === "digital"
                Layout.alignment: centerStage.stageHAlign
                implicitWidth: digRow.implicitWidth + 36
                implicitHeight: digRow.implicitHeight + 24
                radius: root.isSharp ? 0 : Math.min(Math.round(implicitHeight / 2), root.uiRadiusLg)
                color: root.uiCardBg
                border.color: root.hexWithAlpha(root.colAccent, 0.55)
                border.width: root.restingBorderW

                RowLayout {
                    id: digRow
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        text: clockBlock.mainHoursText + ":" + clockBlock.mainMinutesText + (root.showSeconds ? (":" + clockBlock.secondsDigits) : "")
                        font.family: root.monoFont
                        font.pixelSize: Math.round(54 * root.fontScale * root.clockScale)
                        font.weight: Font.Bold
                        font.letterSpacing: root.clockLetterSpacing
                        font.features: ({ "tnum": 1 })
                        color: root.hasCustomClockColor ? root.colClock : root.colAccent
                    }

                    Text {
                        visible: !root.clock24h
                        text: clockBlock.amPmText
                        font.family: root.monoFont
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: root.colMuted
                        Layout.alignment: Qt.AlignBottom
                        Layout.bottomMargin: 8
                    }
                }
            }

            // style 7: editorial magazine weekday banner + time pill
            ColumnLayout {
                visible: root.showClock && root.clockStyle === "editorial"
                Layout.alignment: centerStage.stageHAlign
                spacing: 6

                Text {
                    readonly property int edPx: Math.round(58 * root.fontScale * root.clockScale)
                    text: root.fmtText(Qt.formatDateTime(root.now, "dddd"))
                    font.family: root.resolvedClockFontFamily
                    font.pixelSize: edPx
                    font.variableAxes: root.resolvedClockAxes(edPx)
                    font.weight: root.resolvedClockWeight
                    font.letterSpacing: root.clockLetterSpacing
                    color: root.colClock
                    Layout.alignment: centerStage.stageHAlign
                }

                RowLayout {
                    Layout.alignment: centerStage.stageHAlign
                    spacing: 8

                    Rectangle {
                        height: 34
                        implicitWidth: edTimeTxt.implicitWidth + 24
                        radius: root.isSharp ? 0 : Math.min(root.uiRadiusPill, Math.round(height / 2))
                        color: root.colAccent

                        Text {
                            id: edTimeTxt
                            anchors.centerIn: parent
                            text: clockBlock.mainHoursText + ":" + clockBlock.mainMinutesText
                                + (root.showSeconds ? (":" + clockBlock.secondsDigits) : "")
                                + (!root.clock24h ? (" " + clockBlock.amPmText) : "")
                            font.family: root.monoFont
                            font.pixelSize: Math.round(13 * root.fontScale)
                            font.weight: Font.Bold
                            font.features: ({ "tnum": 1 })
                            color: root.colOnAccent
                        }
                    }

                    Rectangle {
                        visible: root.showDate
                        height: Math.max(30, Math.round(34 * root.dateScale))
                        implicitWidth: edDateTxt.implicitWidth + 24
                        radius: root.isSharp ? 0 : Math.min(root.uiRadiusPill, Math.round(height / 2))
                        color: root.uiPillBg
                        border.color: root.uiPillBorder
                        border.width: root.restingBorderW

                        Text {
                            id: edDateTxt
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: clockBlock.editorialDateText
                            font.family: root.uiFont
                            font.pixelSize: Math.max(10, Math.round(11 * root.fontScale * root.dateScale))
                            font.weight: Font.DemiBold
                            color: root.hasCustomDateColor ? root.colDate : root.colText
                        }
                    }
                }
            }

            // 60-second animated bar when secondsStyle === "tower"
            RowLayout {
                visible: root.showClock && root.clockStyle !== "stacked" && root.clockStyle !== "editorial" && root.showSeconds && (root.secondsStyle === "tower" || root.clockStyle === "typo")
                Layout.alignment: centerStage.stageHAlign
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 150
                    Layout.preferredHeight: 8
                    radius: root.uiRadiusPill
                    color: root.hexWithAlpha(root.colContainer, root.cardOpacity)
                    border.color: root.colOutline
                    border.width: 1

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: Math.max(parent.height, parent.width * ((clockBlock.displaySecNum + 1) / 60.0))
                        radius: root.uiRadiusPill
                        color: root.colAccent
                        Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                    }
                }

                Text {
                    text: clockBlock.secondsDigits + "s" + (!root.clock24h ? (" • " + clockBlock.amPmText) : "")
                    font.family: root.monoFont
                    font.pixelSize: Math.max(12, Math.round(11 * root.fontScale * root.clockScale))
                    font.weight: Font.Bold
                    color: root.colAccent
                }
            }

            Text {
                visible: root.showDate && !root.dateAboveClock && root.clockStyle !== "editorial"
                Layout.alignment: centerStage.stageHAlign
                horizontalAlignment: centerStage.stageTxtAlign
                textFormat: Text.PlainText
                text: clockBlock.formattedDateText
                font.family: root.displayFont
                font.variableAxes: root.axesFor(root.displayFont, Math.round(14 * root.fontScale * root.dateScale), true, false)
                font.pixelSize: Math.max(10, Math.round(14 * root.fontScale * root.dateScale))
                font.weight: Font.DemiBold
                color: root.colDate
            }

            // Interactive frosted quote pill (centered or stage-aligned inside full-width wrapper)
            Item {
                visible: root.greetingText !== ""
                Layout.fillWidth: true
                Layout.topMargin: 6
                Layout.preferredHeight: quotePill.height

                TextMetrics {
                    id: quoteMetrics
                    font.family: root.uiFont
                    font.pixelSize: Math.max(10, Math.round(11 * root.quoteScale))
                    font.weight: Font.Medium
                    font.italic: root.quoteMode === "quotes" || root.quoteMode === "custom"
                    text: root.fmtText(root.greetingText)
                }

                Rectangle {
                    id: quotePill
                    x: root.stageAlign === "left"
                        ? 0
                        : (root.stageAlign === "right"
                            ? Math.max(0, parent.width - width)
                            : Math.max(0, Math.round((parent.width - width) * 0.5)))
                    width: Math.min(parent.width - 16, Math.max(80, quoteMetrics.advanceWidth + 28))
                    height: quoteTxt.implicitHeight + 14
                    radius: root.isSharp ? 0 : Math.min(root.uiRadiusPill, Math.round(height / 2))
                    color: quoteMouse.containsMouse
                        ? root.uiPillHover
                        : root.hexWithAlpha(root.uiPillBg, root.isLight ? 0.76 : 0.56)
                    border.color: quoteMouse.containsMouse
                        ? root.uiPillBorder
                        : root.hexWithAlpha(root.uiPillBorder, 0.55)
                    border.width: quoteMouse.containsMouse ? 1 : root.restingBorderW

                    Behavior on color { ColorAnimation { duration: 140 } }
                    Behavior on border.color { ColorAnimation { duration: 140 } }

                    Text {
                        id: quoteTxt
                        anchors.centerIn: parent
                        width: parent.width - 24
                        textFormat: Text.PlainText
                        text: root.fmtText(root.greetingText)
                        font.family: root.uiFont
                        font.pixelSize: quoteMetrics.font.pixelSize
                        font.weight: Font.Medium
                        font.italic: root.quoteMode === "quotes" || root.quoteMode === "custom"
                        color: quoteMouse.containsMouse ? root.colText : root.colQuote
                        horizontalAlignment: centerStage.stageTxtAlign
                        wrapMode: Text.WordWrap
                    }

                    MouseArea {
                        id: quoteMouse
                        anchors.fill: parent
                        hoverEnabled: root.quotesPool.length > 1
                        enabled: root.quotesPool.length > 1
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            root.rollQuote();
                            pwInput.forceActiveFocus();
                        }
                    }
                }
            }
        }

        // Bare floating password pill matching LockAuthCard.qml
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                id: pwContainer
                Layout.fillWidth: true
                Layout.preferredHeight: 52
                radius: root.isSharp ? 0 : Math.min(root.uiRadiusPill, Math.round(height / 2))
                color: pwInput.activeFocus ? root.uiPillHover : root.uiPillBg
                border.color: root.authFailed
                    ? root.colError
                    : (root.capsLockOn && pwInput.text.length > 0
                        ? root.colWarn
                        : (pwInput.text.length > 0 || root.isAuthenticating
                            ? root.colAccent
                            : (pwInput.activeFocus ? root.hexWithAlpha(root.colAccent, 0.72) : root.uiPillBorder)))
                border.width: (pwInput.activeFocus || pwInput.text.length > 0 || root.authFailed || root.isAuthenticating)
                    ? Math.max(2, root.cardBorderWidth)
                    : root.restingBorderW

                Behavior on color { ColorAnimation { duration: 140 } }
                Behavior on border.color { ColorAnimation { duration: 140 } }

                transform: Translate { id: pwShake }

                SequentialAnimation {
                    id: shakeAnim
                    NumberAnimation { target: pwShake; property: "x"; from: 0; to: -14; duration: 48; easing.type: Easing.OutQuad }
                    NumberAnimation { target: pwShake; property: "x"; from: -14; to: 14; duration: 64; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: pwShake; property: "x"; from: 14; to: -8; duration: 56; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: pwShake; property: "x"; from: -8; to: 6; duration: 52; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: pwShake; property: "x"; from: 6; to: 0; duration: 60; easing.type: Easing.OutQuad }
                }

                SequentialAnimation {
                    id: keyPulseAnim
                    NumberAnimation { target: lockGlyph; property: "scale"; from: 1.0; to: 1.22; duration: 75; easing.type: Easing.OutQuad }
                    NumberAnimation { target: lockGlyph; property: "scale"; from: 1.22; to: 1.0; duration: 120; easing.type: Easing.OutBack }
                }

                MouseArea {
                    anchors.fill: parent
                    z: -1
                    cursorShape: Qt.IBeamCursor
                    onClicked: pwInput.forceActiveFocus()
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 18
                    anchors.rightMargin: 8
                    spacing: 10

                    GlyphText {
                        id: lockGlyph
                        materialCode: root.authFailed ? "\uE5CD" : (root.isAuthenticating ? "\uE5D5" : "\uE899")
                        fallbackGlyph: root.authFailed ? "!" : (root.isAuthenticating ? "~" : "*")
                        font.pixelSize: root.hasMaterialIcons ? 17 : 14
                        color: root.authFailed ? root.colError : (pwInput.activeFocus ? root.colAccent : root.colMuted)

                        Behavior on color { ColorAnimation { duration: 140 } }

                        RotationAnimator on rotation {
                            running: root.isAuthenticating
                            loops: Animation.Infinite
                            from: 0
                            to: 360
                            duration: 900
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.right: parent.right
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                            visible: pwInput.text.length === 0 || (root.pwMaskChar === "none" && !root.showPassword)
                            text: root.isAuthenticating
                                ? root.fmtText(root.checkingPwText)
                                : (root.pwMaskChar === "none" && pwInput.text.length > 0
                                    ? root.fmtText("typing (stealth)...")
                                    : root.fmtText(root.placeholderText))
                            font.family: root.uiFont
                            font.pixelSize: 13
                            color: (root.pwMaskChar === "none" && pwInput.text.length > 0)
                                ? root.colAccent
                                : root.hexWithAlpha(root.colMuted, 0.58)
                        }

                        TextInput {
                            id: pwInput
                            anchors.fill: parent
                            verticalAlignment: TextInput.AlignVCenter
                            echoMode: root.showPassword
                                ? TextInput.Normal
                                : (root.pwMaskChar === "none" ? TextInput.NoEcho : TextInput.Password)
                            inputMethodHints: Qt.ImhHiddenText | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | Qt.ImhSensitiveData
                            passwordCharacter: (root.pwMaskChar !== "" && root.pwMaskChar !== "none") ? root.pwMaskChar : "•"
                            passwordMaskDelay: 0
                            color: root.colText
                            selectionColor: root.hexWithAlpha(root.colAccent, 0.35)
                            selectedTextColor: root.colText
                            font.family: root.monoFont
                            font.pixelSize: 14
                            clip: true
                            enabled: !root.isAuthenticating && !root.sessionPickerOpen
                            onTextChanged: {
                                if (root.authFailed) {
                                    root.authFailed = false;
                                    root.statusMessage = "";
                                }
                                keyPulseAnim.restart();
                            }
                            Keys.onReturnPressed: root.submitLogin()
                            Keys.onEnterPressed: root.submitLogin()
                            Keys.onPressed: (ev) => {
                                if (ev.key === Qt.Key_F2 || (ev.modifiers & Qt.ControlModifier && ev.key === Qt.Key_E)) {
                                    root.openSessionPicker();
                                    ev.accepted = true;
                                } else if (ev.key === Qt.Key_Escape) {
                                    pwInput.text = "";
                                    root.authFailed = false;
                                    root.statusMessage = "";
                                    ev.accepted = true;
                                }
                            }
                        }
                    }

                    Rectangle {
                        visible: root.capsLockOn
                        height: 24
                        implicitWidth: capsInnerTxt.implicitWidth + 12
                        radius: root.isSharp ? 0 : Math.min(12, Math.max(0, pwContainer.radius - 10))
                        color: root.hexWithAlpha(root.colWarn, 0.16)
                        border.color: root.isOutlined ? root.hexWithAlpha(root.colWarn, 0.65) : "transparent"
                        border.width: root.isOutlined ? 1 : 0

                        Text {
                            id: capsInnerTxt
                            anchors.centerIn: parent
                            text: root.fmtText("caps")
                            font.family: root.monoFont
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            color: root.colWarn
                        }
                    }

                    Rectangle {
                        visible: pwInput.text.length > 0 && !root.isAuthenticating
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        radius: root.isSharp ? 0 : Math.min(root.uiRadiusPill, 14)
                        color: clearMouse.containsMouse ? root.hexWithAlpha(root.colText, 0.08) : "transparent"

                        GlyphText {
                            anchors.centerIn: parent
                            materialCode: "\uE5CD"
                            fallbackGlyph: "×"
                            font.pixelSize: root.hasMaterialIcons ? 14 : 11
                            color: clearMouse.containsMouse ? root.colText : root.colMuted
                        }

                        MouseArea {
                            id: clearMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                pwInput.text = "";
                                root.authFailed = false;
                                root.statusMessage = "";
                                pwInput.forceActiveFocus();
                            }
                        }
                    }

                    Rectangle {
                        visible: pwInput.text.length > 0 && !root.isAuthenticating
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        radius: root.isSharp ? 0 : Math.min(root.uiRadiusPill, 14)
                        color: eyeMouse.containsMouse ? root.hexWithAlpha(root.colText, 0.08) : "transparent"

                        GlyphText {
                            anchors.centerIn: parent
                            materialCode: root.showPassword ? "\uE8F5" : "\uE8F4"
                            fallbackGlyph: root.showPassword ? "hide" : "show"
                            font.pixelSize: root.hasMaterialIcons ? 16 : 10
                            color: eyeMouse.containsMouse ? root.colText : root.colMuted
                        }

                        MouseArea {
                            id: eyeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.showPassword = !root.showPassword;
                                pwInput.forceActiveFocus();
                            }
                        }
                    }

                    Rectangle {
                        id: submitBtn
                        readonly property bool canSubmit: pwInput.text.length > 0 && !root.isAuthenticating
                        Layout.preferredWidth: canSubmit ? 40 : 0
                        Layout.minimumWidth: 0
                        Layout.maximumWidth: 40
                        Layout.preferredHeight: 36
                        Layout.alignment: Qt.AlignVCenter
                        clip: true
                        opacity: canSubmit ? 1.0 : 0.0
                        visible: width > 0 || canSubmit
                        scale: submitMouse.pressed ? 0.90 : 1.0
                        radius: root.isSharp
                            ? 0
                            : (submitMouse.pressed
                                ? 10
                                : Math.min(root.uiRadiusPill, Math.round(Layout.preferredHeight / 2)))
                        color: submitMouse.pressed
                            ? root.blendColors(root.colAccent, root.colOnAccent, 0.16)
                            : (submitMouse.containsMouse
                                ? root.blendColors(root.colAccent, root.colOnAccent, 0.08)
                                : root.colAccent)

                        Behavior on Layout.preferredWidth { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                        Behavior on radius { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        Behavior on color { ColorAnimation { duration: 140 } }

                        GlyphText {
                            anchors.centerIn: parent
                            visible: submitBtn.width > 12
                            materialCode: "\uE5CC"
                            fallbackGlyph: "->"
                            font.pixelSize: root.hasMaterialIcons ? 19 : 12
                            font.weight: Font.Bold
                            color: root.colOnAccent
                        }

                        MouseArea {
                            id: submitMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.submitLogin()
                        }
                    }
                }
            }

            // Wrapped auth status feedback line (caps lock lives inline in pwContainer)
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: feedbackLabel.text !== "" ? Math.max(18, feedbackLabel.implicitHeight + 2) : 0
                visible: opacity > 0.01
                opacity: feedbackLabel.text !== "" ? 1.0 : 0.0
                Behavior on Layout.preferredHeight { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 140 } }

                Text {
                    id: feedbackLabel
                    anchors.centerIn: parent
                    width: parent.width
                    horizontalAlignment: centerStage.stageTxtAlign
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    text: root.statusMessage !== "" ? root.fmtText(root.statusMessage) : ""
                    font.family: root.uiFont
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: root.authFailed ? root.colError : root.colAccent
                }
            }
        }
    }

    // Connected expressive bottom LockPowerDock twin (poweroff, reboot, suspend)
    RowLayout {
        id: powerDock
        readonly property bool canOff: (typeof sddm === "undefined" || !sddm || sddm.canPowerOff)
        readonly property bool canReb: (typeof sddm === "undefined" || !sddm || sddm.canReboot)
        readonly property bool canSus: (typeof sddm === "undefined" || !sddm || sddm.canSuspend)
        readonly property int outerCap: root.isSharp ? 0 : Math.min(root.uiRadiusPill, 22)
        readonly property int innerCap: root.isSharp ? 0 : Math.min(outerCap, Math.max(4, root.connectedInnerRadius))

        visible: root.showPowerDock && (canOff || canReb || canSus) && opacity > 0.01
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottomMargin: root.entered ? 36 : 12
        spacing: root.connectedGap
        opacity: root.entered ? (root.sessionPickerOpen ? 0.0 : 1.0) : 0.0
        Behavior on anchors.bottomMargin { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

        component DockBtn: Rectangle {
            id: btnRoot
            property string actionId: ""
            property string materialCode: ""
            property string fallbackGlyph: ""
            property string label: ""
            property bool isFirst: false
            property bool isLast: false
            readonly property bool armed: root.pendingPowerAction === actionId
            readonly property real leftCap: (armed || isFirst) ? powerDock.outerCap : powerDock.innerCap
            readonly property real rightCap: (armed || isLast) ? powerDock.outerCap : powerDock.innerCap

            height: 44
            implicitWidth: armed ? (btnRow.implicitWidth + 28) : 46
            topLeftRadius: Math.min(leftCap, Math.round(height / 2))
            bottomLeftRadius: Math.min(leftCap, Math.round(height / 2))
            topRightRadius: Math.min(rightCap, Math.round(height / 2))
            bottomRightRadius: Math.min(rightCap, Math.round(height / 2))
            scale: btnMouse.pressed ? 0.93 : 1.0
            color: armed
                ? (btnMouse.pressed ? root.blendColors(root.colError, root.colOnError, 0.16) : root.colError)
                : (btnMouse.containsMouse ? root.uiPillHover : root.uiPillBg)
            border.color: armed
                ? root.colError
                : (btnMouse.containsMouse ? root.hexWithAlpha(root.colAccent, 0.55) : root.uiPillBorder)
            border.width: (armed || btnMouse.containsMouse || root.restingBorderW > 0) ? Math.max(1, root.cardBorderWidth) : 0

            Behavior on implicitWidth { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on topLeftRadius { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on bottomLeftRadius { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on topRightRadius { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on bottomRightRadius { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 140 } }
            Behavior on border.color { ColorAnimation { duration: 140 } }

            RowLayout {
                id: btnRow
                anchors.centerIn: parent
                spacing: 6

                GlyphText {
                    materialCode: btnRoot.armed ? "\uEF55" : btnRoot.materialCode
                    fallbackGlyph: btnRoot.armed ? "!" : btnRoot.fallbackGlyph
                    font.pixelSize: root.hasMaterialIcons ? 17 : 11
                    color: btnRoot.armed ? root.colOnError : (btnMouse.containsMouse ? root.colAccent : root.colText)
                }

                Text {
                    visible: btnRoot.armed
                    text: root.fmtText("confirm " + btnRoot.label + "?")
                    font.family: root.uiFont
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    color: root.colOnError
                }
            }

            MouseArea {
                id: btnMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.triggerPower(btnRoot.actionId)
            }
        }

        DockBtn {
            visible: powerDock.canOff
            isFirst: true
            isLast: !powerDock.canReb && !powerDock.canSus
            actionId: "poweroff"
            materialCode: "\uF8C7"
            fallbackGlyph: "pwr"
            label: "shut down"
        }

        DockBtn {
            visible: powerDock.canReb
            isFirst: !powerDock.canOff
            isLast: !powerDock.canSus
            actionId: "reboot"
            materialCode: "\uF053"
            fallbackGlyph: "rst"
            label: "restart"
        }

        DockBtn {
            visible: powerDock.canSus
            isFirst: !powerDock.canOff && !powerDock.canReb
            isLast: true
            actionId: "suspend"
            materialCode: "\uF159"
            fallbackGlyph: "zzz"
            label: "sleep"
        }
    }

    // "which environment do you want?" modal selector overlay (scrollable + keyboard accessible)
    Item {
        id: sessionModalOverlay
        anchors.fill: parent
        visible: opacity > 0.01
        opacity: root.sessionPickerOpen ? 1.0 : 0.0
        z: 50

        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Rectangle {
            anchors.fill: parent
            color: root.hexWithAlpha(root.colScrim, root.isLight ? 0.34 : 0.58)

            MouseArea {
                anchors.fill: parent
                onClicked: {
                    root.sessionPickerOpen = false;
                    pwInput.forceActiveFocus();
                }
            }
        }

        Item {
            id: sessionModalFocus
            focus: root.sessionPickerOpen
            Keys.onPressed: (ev) => {
                if (!root.sessionPickerOpen) return;
                if (ev.key === Qt.Key_Escape) {
                    root.sessionPickerOpen = false;
                    pwInput.forceActiveFocus();
                    ev.accepted = true;
                } else if (ev.key === Qt.Key_Down || ev.key === Qt.Key_J || ev.key === Qt.Key_Tab) {
                    if (root.sessionsList.length > 0) {
                        root.sessionHoverIdx = (root.sessionHoverIdx + 1 + root.sessionsList.length) % root.sessionsList.length;
                    }
                    ev.accepted = true;
                } else if (ev.key === Qt.Key_Up || ev.key === Qt.Key_K || ev.key === Qt.Key_Backtab) {
                    if (root.sessionsList.length > 0) {
                        root.sessionHoverIdx = (root.sessionHoverIdx - 1 + root.sessionsList.length) % root.sessionsList.length;
                    }
                    ev.accepted = true;
                } else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter || ev.key === Qt.Key_Space) {
                    let chosen = root.sessionHoverIdx >= 0 ? root.sessionHoverIdx : root.currentSessionIdx;
                    root.selectSession(chosen);
                    ev.accepted = true;
                } else if (ev.key >= Qt.Key_1 && ev.key <= Qt.Key_9) {
                    let numIdx = ev.key - Qt.Key_1;
                    if (numIdx < root.sessionsList.length) {
                        root.selectSession(numIdx);
                        ev.accepted = true;
                    }
                }
            }
        }

        Rectangle {
            id: sessionCard
            anchors.centerIn: parent
            width: Math.min(440, parent.width - 48)
            readonly property real headerHeight: sessionHeaderRow.implicitHeight
            readonly property real listMaxHeight: Math.max(140, parent.height - 200)
            implicitHeight: Math.min(parent.height - 80, headerHeight + Math.min(listMaxHeight, sessionListCol.implicitHeight) + 44)
            radius: root.uiRadiusLg
            color: root.hexWithAlpha(root.colContainer, 0.97)
            border.color: root.hexWithAlpha(root.colAccent, 0.45)
            border.width: 1
            scale: root.sessionPickerOpen ? 1.0 : 0.92

            Behavior on scale {
                NumberAnimation {
                    duration: 220
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: [0.18, 0.00, 0.36, 0.99, 1.0, 1.0]
                }
            }

            MouseArea {
                anchors.fill: parent
            }

            ColumnLayout {
                id: sessionCardCol
                anchors.fill: parent
                anchors.margins: 16
                spacing: 12

                RowLayout {
                    id: sessionHeaderRow
                    Layout.fillWidth: true
                    spacing: 10

                    Rectangle {
                        Layout.preferredWidth: 34
                        Layout.preferredHeight: 34
                        radius: root.uiRadiusPill
                        color: root.hexWithAlpha(root.colAccent, 0.16)
                        border.color: root.hexWithAlpha(root.colAccent, 0.40)
                        border.width: 1

                        GlyphText {
                            anchors.centerIn: parent
                            materialCode: "\uE1A0"
                            fallbackGlyph: "::"
                            font.pixelSize: root.hasMaterialIcons ? 17 : 12
                            color: root.colAccent
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            text: root.fmtText("which environment do you want?")
                            font.family: root.uiFont
                            font.pixelSize: 15
                            font.weight: Font.Bold
                            color: root.colText
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        Text {
                            textFormat: Text.PlainText
                            text: root.fmtText("desktop session for " + root.activeDisplayName)
                            font.family: root.monoFont
                            font.pixelSize: 11
                            color: root.colMuted
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        radius: root.uiRadiusPill
                        color: closeModalMouse.containsMouse ? root.colContainerHigh : "transparent"

                        GlyphText {
                            anchors.centerIn: parent
                            materialCode: "\uE5CD"
                            fallbackGlyph: "×"
                            font.pixelSize: root.hasMaterialIcons ? 16 : 14
                            color: closeModalMouse.containsMouse ? root.colText : root.colMuted
                        }

                        MouseArea {
                            id: closeModalMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.sessionPickerOpen = false;
                                pwInput.forceActiveFocus();
                            }
                        }
                    }
                }

                Flickable {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentHeight: sessionListCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: sessionListCol
                        width: parent.width
                        spacing: 8

                        Repeater {
                            model: root.sessionsList
                            delegate: Rectangle {
                                required property var modelData
                                required property int index
                                readonly property bool isSelected: index === root.currentSessionIdx
                                readonly property bool isHighlighted: index === root.sessionHoverIdx || rowMouse.containsMouse

                                Layout.fillWidth: true
                                height: 54
                                radius: root.uiRadiusMd
                                color: isSelected
                                    ? root.hexWithAlpha(root.colAccent, 0.16)
                                    : (isHighlighted ? root.colContainerHigh : root.hexWithAlpha(root.colBase, 0.50))
                                border.color: isSelected
                                    ? root.colAccent
                                    : (isHighlighted ? root.hexWithAlpha(root.colAccent, 0.45) : root.colOutline)
                                border.width: isSelected ? 1.5 : 1

                                Behavior on color { ColorAnimation { duration: 120 } }
                                Behavior on border.color { ColorAnimation { duration: 120 } }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 14
                                    spacing: 10

                                    Rectangle {
                                        Layout.preferredWidth: 28
                                        Layout.preferredHeight: 28
                                        radius: root.uiRadiusPill
                                        color: isSelected ? root.colAccent : root.colContainerHigh

                                        GlyphText {
                                            anchors.centerIn: parent
                                            materialCode: "\uE9B0"
                                            fallbackGlyph: ">"
                                            font.pixelSize: root.hasMaterialIcons ? 15 : 11
                                            color: isSelected ? root.colOnAccent : root.colMuted
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1

                                        Text {
                                            textFormat: Text.PlainText
                                            text: root.fmtText(modelData?.name || "session")
                                            font.family: root.monoFont
                                            font.pixelSize: 13
                                            font.weight: isSelected ? Font.Bold : Font.Medium
                                            color: isSelected ? root.colAccent : root.colText
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }

                                        Text {
                                            textFormat: Text.PlainText
                                            text: root.fmtText(root.sessionSubtitle(modelData?.name))
                                            font.family: root.uiFont
                                            font.pixelSize: 11
                                            color: root.colMuted
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }
                                    }

                                    Rectangle {
                                        visible: isSelected
                                        height: 22
                                        implicitWidth: activeRow.implicitWidth + 12
                                        radius: root.uiRadiusPill
                                        color: root.colAccent

                                        RowLayout {
                                            id: activeRow
                                            anchors.centerIn: parent
                                            spacing: 4

                                            GlyphText {
                                                materialCode: "\uE668"
                                                fallbackGlyph: "✓"
                                                font.pixelSize: root.hasMaterialIcons ? 12 : 10
                                                color: root.colOnAccent
                                            }

                                            Text {
                                                text: root.fmtText("selected")
                                                font.family: root.monoFont
                                                font.pixelSize: 10
                                                font.weight: Font.Bold
                                                color: root.colOnAccent
                                            }
                                        }
                                    }
                                }

                                MouseArea {
                                    id: rowMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: root.sessionHoverIdx = index
                                    onClicked: root.selectSession(index)
                                }
                            }
                        }

                        Text {
                            visible: root.sessionsList.length === 0
                            Layout.alignment: Qt.AlignHCenter
                            Layout.topMargin: 8
                            Layout.bottomMargin: 8
                            text: root.fmtText("no desktop sessions found")
                            font.family: root.monoFont
                            font.pixelSize: 12
                            color: root.colMuted
                        }
                    }
                }
            }
        }
    }

    Component.onCompleted: {
        loadSyncedTheme();
        entered = true;
        if (quotesPool.length > 1) {
            quoteIndex = Math.floor(Math.random() * quotesPool.length);
        }
        pwInput.forceActiveFocus();
    }
}
