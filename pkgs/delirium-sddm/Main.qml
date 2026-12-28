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

    readonly property string syncDir: cfgStr("syncDir", "/var/lib/delirium-sddm")

    Loader {
        id: syncedTheme
        source: "file://" + root.syncDir + "/ThemeOverride.qml"
    }

    readonly property var ov: (syncedTheme.status === Loader.Ready && syncedTheme.item) ? syncedTheme.item : null

    FontLoader {
        id: customUiFont
        source: (ov && ov.uiFontPath !== "") ? ("file://" + ov.uiFontPath) : ""
    }

    FontLoader {
        id: customDisplayFont
        source: (ov && ov.displayFontPath !== "") ? ("file://" + ov.displayFontPath) : ""
    }

    FontLoader {
        id: customMonoFont
        source: (ov && ov.monoFontPath !== "") ? ("file://" + ov.monoFontPath) : ""
    }

    FontLoader {
        id: customSerifFont
        source: (ov && ov.serifFontPath !== "") ? ("file://" + ov.serifFontPath) : ""
    }

    FontLoader {
        id: customClockFont
        source: (ov && ov.customClockFontPath !== undefined && ov.customClockFontPath !== "") ? ("file://" + ov.customClockFontPath) : ""
    }

    FontLoader {
        id: materialIconFont
        source: (ov && ov.iconFontPath !== "") ? ("file://" + ov.iconFontPath) : ""
    }

    readonly property bool hasMaterialIcons: materialIconFont.status === FontLoader.Ready
    readonly property string iconFontName: materialIconFont.name

    readonly property string uiFont: customUiFont.status === FontLoader.Ready
        ? customUiFont.name
        : ((ov && ov.fontFamily) ? ov.fontFamily : cfgStr("fontFamily", "Noto Sans"))
    readonly property string displayFont: customDisplayFont.status === FontLoader.Ready
        ? customDisplayFont.name
        : ((ov && ov.displayFamily) ? ov.displayFamily : uiFont)
    readonly property string monoFont: customMonoFont.status === FontLoader.Ready
        ? customMonoFont.name
        : ((ov && ov.monoFamily) ? ov.monoFamily : cfgStr("monoFamily", "JetBrainsMono Nerd Font"))
    readonly property string serifFont: customSerifFont.status === FontLoader.Ready
        ? customSerifFont.name
        : ((ov && ov.serifFamily) ? ov.serifFamily : "Georgia")
    readonly property string customClockFontFamily: (ov && ov.customClockFontFamily !== undefined)
        ? String(ov.customClockFontFamily)
        : cfgStr("customClockFontFamily", "")
    readonly property real fontScale: ov && ov.fontScale !== undefined ? ov.fontScale : 1.0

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

    readonly property color colAccent: (ov && ov.primary) ? ov.primary : cfgStr("accentColor", "#d0bcff")
    readonly property color colOnAccent: (ov && ov.fgPrimary) ? ov.fgPrimary : cfgStr("onAccentColor", "#381e72")
    readonly property color colTertiary: (ov && ov.tertiary) ? ov.tertiary : colAccent
    readonly property color colBase: (ov && ov.surface) ? ov.surface : cfgStr("surfaceBase", "#141218")
    readonly property color colContainer: (ov && ov.surfaceContainer) ? ov.surfaceContainer : cfgStr("surfaceContainer", "#211f26")
    readonly property color colContainerHigh: (ov && ov.surfaceContainerHigh) ? ov.surfaceContainerHigh : cfgStr("surfaceContainerHigh", "#2b2930")
    readonly property color colOutline: (ov && ov.outlineVariant) ? ov.outlineVariant : cfgStr("outlineColor", "#49454f")
    readonly property color colText: (ov && ov.fgSurface) ? ov.fgSurface : cfgStr("textPrimary", "#e6e0e9")
    readonly property color colMuted: (ov && ov.fgSurfaceVariant) ? ov.fgSurfaceVariant : cfgStr("textMuted", "#938f99")
    readonly property color colError: (ov && ov.errorColor) ? ov.errorColor : cfgStr("errorColor", "#ffb4ab")
    readonly property color colOnError: (ov && ov.fgError) ? ov.fgError : "#690005"
    readonly property color colWarn: (ov && ov.warnColor) ? ov.warnColor : cfgStr("warnColor", "#f9e2af")
    readonly property color colScrim: (ov && ov.scrimColor) ? ov.scrimColor : "#000000"
    readonly property bool isLight: ov ? ov.isLight : false
    readonly property bool hasCustomClockColor: (ov && ov.clockColorOverride !== undefined && isValidHex(ov.clockColorOverride))
    readonly property color colClock: hasCustomClockColor ? Qt.color(ov.clockColorOverride) : colText
    readonly property bool hasCustomDateColor: (ov && ov.dateColorOverride !== undefined && isValidHex(ov.dateColorOverride))
    readonly property color colDate: hasCustomDateColor ? Qt.color(ov.dateColorOverride) : colAccent
    readonly property bool hasCustomQuoteColor: (ov && ov.quoteColorOverride !== undefined && isValidHex(ov.quoteColorOverride))
    readonly property color colQuote: hasCustomQuoteColor ? Qt.color(ov.quoteColorOverride) : colMuted

    readonly property string syncedWallpaperUrl: (ov && ov.wallpaperPath !== "")
        ? ("file://" + ov.wallpaperPath)
        : (typeof config !== "undefined" && config && config.background ? String(config.background) : "")

    readonly property bool showClock: ov && ov.showClock !== undefined ? ov.showClock : true
    readonly property bool showDate: ov && ov.showDate !== undefined ? ov.showDate : true
    readonly property bool clock24h: ov ? ov.clock24h : cfgBool("clock24h", true)
    readonly property bool showSeconds: ov ? ov.showSeconds : cfgBool("showSeconds", true)
    readonly property string dateFormat: (ov && ov.dateFormat) ? ov.dateFormat : "dddd, MMMM d"
    readonly property bool dateAboveClock: ov ? ov.dateAboveClock : true
    readonly property string clockStyle: (ov && ov.clockStyle) ? ov.clockStyle : cfgStr("clockStyle", "inline")
    readonly property string secondsStyle: (ov && ov.secondsStyle) ? ov.secondsStyle : cfgStr("secondsStyle", "badge")
    readonly property string clockFont: (ov && ov.clockFont) ? ov.clockFont : "display"
    readonly property string clockWeight: (ov && ov.clockWeight) ? ov.clockWeight : "bold"
    readonly property int clockWeightValue: (ov && ov.clockWeightValue !== undefined) ? ov.clockWeightValue : 0
    readonly property real clockLetterSpacing: (ov && ov.clockLetterSpacing !== undefined) ? ov.clockLetterSpacing : cfgReal("clockLetterSpacing", 0.0)
    readonly property real clockScale: ov ? ov.clockScale : 1.05
    readonly property real dateScale: (ov && ov.dateScale !== undefined) ? ov.dateScale : cfgReal("dateScale", 1.0)
    readonly property real quoteScale: (ov && ov.quoteScale !== undefined) ? ov.quoteScale : cfgReal("quoteScale", 1.0)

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

    readonly property string textCase: (ov && ov.textCase) ? ov.textCase : "lower"
    readonly property string layoutPosition: (ov && ov.layoutPosition) ? ov.layoutPosition : "center"
    readonly property real customNormX: (ov && ov.customNormX !== undefined) ? ov.customNormX : 0.50
    readonly property real customNormY: (ov && ov.customNormY !== undefined) ? ov.customNormY : 0.48
    readonly property int stageWidth: (ov && ov.stageWidth) ? ov.stageWidth : cfgInt("stageWidth", 448)
    readonly property int stageBlockGap: (ov && ov.stageBlockGap !== undefined) ? ov.stageBlockGap : cfgInt("stageBlockGap", 20)
    readonly property string stageAlign: (ov && ov.stageAlign) ? ov.stageAlign : cfgStr("stageAlign", "center")
    readonly property string shapePreset: (ov && ov.shapePreset) ? ov.shapePreset : cfgStr("shapePreset", "squircle")
    readonly property int customCornerRadius: (ov && ov.customCornerRadius !== undefined) ? ov.customCornerRadius : cfgInt("customCornerRadius", 18)
    readonly property int cardBorderWidth: (ov && ov.cardBorderWidth !== undefined) ? ov.cardBorderWidth : cfgInt("cardBorderWidth", 1)
    readonly property string backdropTexture: (ov && ov.backdropTexture !== undefined)
        ? ov.backdropTexture
        : cfgStr("backdropTexture", "dots")
    readonly property real backdropTexOpacity: (ov && ov.backdropTexOpacity !== undefined) ? ov.backdropTexOpacity : cfgReal("backdropTexOpacity", isLight ? 0.12 : 0.09)
    readonly property int backdropTexSpacing: (ov && ov.backdropTexSpacing !== undefined) ? ov.backdropTexSpacing : cfgInt("backdropTexSpacing", 28)
    readonly property bool ambientOrbs: (ov && ov.ambientOrbs !== undefined) ? ov.ambientOrbs : cfgBool("ambientOrbs", true)
    readonly property real orbOpacity: (ov && ov.orbOpacity !== undefined) ? ov.orbOpacity : cfgReal("orbOpacity", 0.85)
    readonly property real orbScale: (ov && ov.orbScale !== undefined) ? ov.orbScale : cfgReal("orbScale", 1.0)
    readonly property real scrimDim: ov ? ov.scrimDim : 0.60
    readonly property real vignetteStrength: (ov && ov.vignetteStrength !== undefined) ? ov.vignetteStrength : 0.35
    readonly property real cardOpacityBase: ov ? ov.cardOpacity : 0.92
    readonly property real cardOpacityBoost: (ov && ov.cardOpacityBoost !== undefined) ? ov.cardOpacityBoost : 0.0
    readonly property real cardOpacity: Math.max(0.30, Math.min(1.0, cardOpacityBase + cardOpacityBoost))
    readonly property int popupRadius: ov ? ov.popupRadius : 16

    readonly property int uiRadiusSm: shapePreset === "custom" ? Math.max(0, Math.round(customCornerRadius * 0.45)) : (shapePreset === "sharp" ? 0 : (shapePreset === "pill" ? 9999 : (shapePreset === "squircle" ? 10 : Math.max(4, Math.round(popupRadius * 0.5)))))
    readonly property int uiRadiusMd: shapePreset === "custom" ? Math.max(0, Math.round(customCornerRadius * 0.65)) : (shapePreset === "sharp" ? 2 : (shapePreset === "pill" ? 9999 : (shapePreset === "squircle" ? 14 : Math.max(6, Math.round(popupRadius * 0.65)))))
    readonly property int uiRadiusLg: shapePreset === "custom" ? Math.max(0, customCornerRadius) : (shapePreset === "sharp" ? 2 : (shapePreset === "pill" ? 32 : (shapePreset === "squircle" ? 22 : Math.max(10, popupRadius))))
    readonly property int uiRadiusXl: shapePreset === "custom" ? Math.max(0, Math.round(customCornerRadius * 1.25)) : (shapePreset === "sharp" ? 4 : (shapePreset === "pill" ? 42 : (shapePreset === "squircle" ? 28 : Math.max(14, Math.round(popupRadius * 1.5)))))
    readonly property int uiRadiusPill: shapePreset === "custom" ? (customCornerRadius <= 3 ? customCornerRadius : (customCornerRadius >= 22 ? 9999 : customCornerRadius)) : (shapePreset === "sharp" ? 2 : 9999)

    readonly property bool showUser: ov ? ov.showUser : true
    readonly property bool showStatusBar: ov ? ov.showStatusBar : true
    readonly property bool showPowerDock: ov ? ov.showPowerDock : true
    readonly property bool confirmPowerActions: ov ? ov.confirmPowerActions : true
    readonly property bool showAttemptBadge: (ov && ov.showAttemptBadge !== undefined) ? ov.showAttemptBadge : false
    readonly property bool autoSubmitLength: (ov && ov.autoSubmitLength !== undefined) ? ov.autoSubmitLength : false
    readonly property int autoSubmitTargetLen: (ov && ov.autoSubmitTargetLen !== undefined) ? ov.autoSubmitTargetLen : 8
    readonly property string sddmIdentityLabel: (ov && ov.sddmIdentityLabel !== undefined) ? String(ov.sddmIdentityLabel) : cfgStr("sddmIdentityLabel", "")
    readonly property bool sddmShowDateBadge: (ov && ov.sddmShowDateBadge !== undefined) ? ov.sddmShowDateBadge : cfgBool("sddmShowDateBadge", true)
    readonly property string sddmGreetingOverride: (ov && ov.sddmGreetingOverride !== undefined) ? String(ov.sddmGreetingOverride) : cfgStr("sddmGreetingOverride", "")

    readonly property var quotesPool: (ov && ov.quotesPool && ov.quotesPool.length > 0) ? ov.quotesPool : []
    property int quoteIndex: 0
    readonly property string greetingText: {
        if (sddmGreetingOverride.trim() !== "") return sddmGreetingOverride.trim();
        if (quotesPool.length > 0) {
            return String(quotesPool[quoteIndex % quotesPool.length] || "");
        }
        return ov ? String(ov.greeting || "") : "welcome back";
    }

    readonly property string placeholderText: (ov && ov.passwordPlaceholder) ? ov.passwordPlaceholder : "password..."
    readonly property string wrongPwText: (ov && ov.wrongPasswordText) ? ov.wrongPasswordText : "incorrect password"
    readonly property string checkingPwText: (ov && ov.checkingText) ? ov.checkingText : "authenticating..."
    readonly property string unlockedPwText: (ov && ov.unlockedText) ? ov.unlockedText : "unlocked"
    readonly property string pwMaskChar: (ov && ov.pwMaskChar) ? ov.pwMaskChar : "•"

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
        if (!user || isAuthenticating) return;
        isAuthenticating = true;
        authFailed = false;
        statusMessage = checkingPwText;
        if (typeof sddm !== "undefined" && sddm) {
            sddm.login(user, pwInput.text, currentSessionIdx);
        }
    }

    function cycleUser() {
        if (usersList.length <= 1) return;
        currentUserIdx = (currentUserIdx + 1) % usersList.length;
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
            root.isAuthenticating = false;
            root.authFailed = false;
            root.statusMessage = root.unlockedPwText;
        }
        function onLoginFailed() {
            // sddm 0.21 emits LoginFailed twice per failed pam transaction; only count once per submit
            if (!root.isAuthenticating) return;
            root.isAuthenticating = false;
            root.authFailed = true;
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
        scale: (pwInput.activeFocus && pwInput.text.length > 0) ? 1.04 : (root.entered ? 1.0 : 1.03)
        Behavior on scale { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
    }

    // Single light/dark backdrop scrim matching LockScreen.qml
    Rectangle {
        anchors.fill: parent
        color: root.isLight ? root.colBase : root.colScrim
        opacity: {
            let hasWp = (bgImage.status === Image.Ready);
            if (!hasWp) return 1.0;
            let base = root.scrimDim + ((pwInput.text.length > 0 || root.sessionPickerOpen) ? 0.06 : 0.0);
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
            readonly property real baseSize: Math.min(parent.width, parent.height) * 0.60
            width: Math.max(64, Math.round(baseSize))
            height: width
            x: centerStage.x - width * 0.28
            y: centerStage.y - height * 0.22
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
                let peak = lightMode ? 0.24 : 0.19;
                g.addColorStop(0.0, root.hexWithAlpha(orbColor, peak));
                g.addColorStop(0.45, root.hexWithAlpha(orbColor, peak * 0.36));
                g.addColorStop(1.0, root.hexWithAlpha(orbColor, 0.0));
                ctx.fillStyle = g;
                ctx.fillRect(0, 0, width, height);
            }
        }

        Canvas {
            id: orbTertiary
            readonly property real baseSize: Math.min(parent.width, parent.height) * 0.52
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
                let peak = lightMode ? 0.20 : 0.16;
                g.addColorStop(0.0, root.hexWithAlpha(orbColor, peak));
                g.addColorStop(0.45, root.hexWithAlpha(orbColor, peak * 0.34));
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

    // Top-left host / greeter identity pill (balances top-right status pill, twin of LockSessionPill)
    Rectangle {
        id: leftIdentityPill
        visible: root.showUser
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: 32
        anchors.topMargin: root.entered ? 32 : 12
        height: 36
        implicitWidth: leftPillRow.implicitWidth + 24
        radius: root.uiRadiusPill
        color: root.hexWithAlpha(root.colContainer, Math.min(0.95, root.cardOpacity))
        border.color: root.failedAttempts > 0
            ? root.hexWithAlpha(root.colError, 0.65)
            : root.hexWithAlpha(root.colAccent, 0.25)
        border.width: 1
        opacity: root.entered ? 1.0 : 0.0
        Behavior on anchors.topMargin { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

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
                text: root.hostLabel !== ""
                    ? (root.hostLabel + " • " + root.fmtText("sddm"))
                    : root.fmtText("delirium • sddm")
                font.family: root.monoFont
                font.pixelSize: 12
                font.weight: Font.Medium
                color: root.colText
            }

            Rectangle {
                visible: root.failedAttempts > 0
                height: 20
                implicitWidth: sddmFailTxt.implicitWidth + 12
                radius: root.uiRadiusPill
                color: root.hexWithAlpha(root.colError, 0.18)
                border.color: root.hexWithAlpha(root.colError, 0.55)
                border.width: 1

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
    }

    // Top-right LockStatusBar twin
    Rectangle {
        id: statusPill
        visible: root.showStatusBar
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 32
        anchors.topMargin: root.entered ? 32 : 12
        height: 36
        implicitWidth: statusRow.implicitWidth + 22
        radius: root.uiRadiusPill
        color: root.hexWithAlpha(root.colContainer, Math.min(0.95, root.cardOpacity))
        border.color: root.hexWithAlpha(root.colAccent, 0.25)
        border.width: 1
        opacity: root.entered ? 1.0 : 0.0
        Behavior on anchors.topMargin { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

        RowLayout {
            id: statusRow
            anchors.centerIn: parent
            spacing: 10

            Rectangle {
                visible: root.kbLayoutCount > 0 || true
                height: 22
                implicitWidth: kbRow.implicitWidth + 12
                radius: root.uiRadiusPill
                color: (root.kbLayoutCount > 1 && kbMouse.containsMouse)
                    ? root.colContainerHigh
                    : root.hexWithAlpha(root.colContainerHigh, 0.72)
                border.color: root.colOutline
                border.width: 1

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

            Rectangle {
                visible: root.capsLockOn
                height: 22
                implicitWidth: capsBadgeTxt.implicitWidth + 12
                radius: root.uiRadiusPill
                color: root.hexWithAlpha(root.colWarn, 0.18)
                border.color: root.hexWithAlpha(root.colWarn, 0.55)
                border.width: 1

                Text {
                    id: capsBadgeTxt
                    anchors.centerIn: parent
                    text: root.fmtText("caps")
                    font.family: root.monoFont
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    color: root.colWarn
                }
            }

            Text {
                visible: root.sddmShowDateBadge
                text: root.fmtText(Qt.formatDateTime(root.now, "ddd d"))
                font.family: root.monoFont
                font.pixelSize: 11
                font.weight: Font.Medium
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

            Text {
                visible: root.showDate && root.dateAboveClock && root.clockStyle !== "editorial"
                Layout.alignment: centerStage.stageHAlign
                horizontalAlignment: centerStage.stageTxtAlign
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
                radius: root.uiRadiusLg
                color: root.hexWithAlpha(root.colContainer, root.cardOpacity)
                border.color: root.hexWithAlpha(root.colAccent, 0.55)
                border.width: root.cardBorderWidth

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
                        radius: root.uiRadiusPill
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
                            color: root.colOnAccent
                        }
                    }

                    Rectangle {
                        visible: root.showDate
                        height: Math.max(30, Math.round(34 * root.dateScale))
                        implicitWidth: edDateTxt.implicitWidth + 24
                        radius: root.uiRadiusPill
                        color: root.hexWithAlpha(root.colContainer, root.cardOpacity)
                        border.color: root.colOutline
                        border.width: root.cardBorderWidth

                        Text {
                            id: edDateTxt
                            anchors.centerIn: parent
                            text: clockBlock.formattedDateText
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
                    radius: root.uiRadiusPill
                    color: quoteMouse.containsMouse
                        ? root.hexWithAlpha(root.colContainerHigh, Math.min(0.96, root.cardOpacity))
                        : root.hexWithAlpha(root.colContainer, Math.max(0.35, root.cardOpacity * 0.55))
                    border.color: quoteMouse.containsMouse
                        ? root.hexWithAlpha(root.colAccent, 0.45)
                        : root.hexWithAlpha(root.colOutline, 0.55)
                    border.width: root.cardBorderWidth

                    Behavior on color { ColorAnimation { duration: 140 } }

                    Text {
                        id: quoteTxt
                        anchors.centerIn: parent
                        width: parent.width - 24
                        text: root.fmtText(root.greetingText)
                        font.family: root.uiFont
                        font.pixelSize: quoteMetrics.font.pixelSize
                        font.weight: Font.Medium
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

        // Frosted LockAuthCard container (clean tonal card + single focused password pill)
        Rectangle {
            id: authCard
            Layout.fillWidth: true
            implicitHeight: authCol.implicitHeight + 24
            radius: root.uiRadiusLg
            color: root.hexWithAlpha(root.colContainer, root.cardOpacity)
            border.color: root.authFailed
                ? root.hexWithAlpha(root.colError, 0.70)
                : root.hexWithAlpha(root.colOutline, 0.75)
            border.width: root.cardBorderWidth

            Behavior on border.color { ColorAnimation { duration: 150 } }

            transform: Translate { id: pwShake }

            SequentialAnimation {
                id: shakeAnim
                NumberAnimation { target: pwShake; property: "x"; from: 0; to: -14; duration: 42; easing.type: Easing.OutQuad }
                NumberAnimation { target: pwShake; property: "x"; from: -14; to: 14; duration: 42; easing.type: Easing.InOutQuad }
                NumberAnimation { target: pwShake; property: "x"; from: 14; to: -8; duration: 42; easing.type: Easing.InOutQuad }
                NumberAnimation { target: pwShake; property: "x"; from: -8; to: 8; duration: 42; easing.type: Easing.InOutQuad }
                NumberAnimation { target: pwShake; property: "x"; from: 8; to: 0; duration: 42; easing.type: Easing.OutQuad }
            }

            SequentialAnimation {
                id: keyPulseAnim
                NumberAnimation { target: lockGlyph; property: "scale"; from: 1.0; to: 1.24; duration: 60; easing.type: Easing.OutQuad }
                NumberAnimation { target: lockGlyph; property: "scale"; from: 1.24; to: 1.0; duration: 120; easing.type: Easing.OutBack }
            }

            ColumnLayout {
                id: authCol
                anchors.fill: parent
                anchors.margins: 12
                spacing: 10

                // User & "which environment do you want?" trigger strip
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        visible: root.showUser
                        height: 28
                        implicitWidth: userChipRow.implicitWidth + 18
                        radius: root.uiRadiusPill
                        color: userMouse.containsMouse && root.usersList.length > 1
                            ? root.colContainerHigh
                            : root.hexWithAlpha(root.colBase, 0.42)
                        border.color: (userMouse.containsMouse && root.usersList.length > 1)
                            ? root.hexWithAlpha(root.colAccent, 0.55)
                            : root.hexWithAlpha(root.colOutline, 0.65)
                        border.width: 1

                        RowLayout {
                            id: userChipRow
                            anchors.centerIn: parent
                            spacing: 6

                            GlyphText {
                                materialCode: "\uF0D3"
                                fallbackGlyph: "@"
                                font.pixelSize: root.hasMaterialIcons ? 14 : 12
                                color: root.colAccent
                            }

                            Text {
                                text: root.activeDisplayName
                                font.family: root.monoFont
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: root.colText
                            }

                            GlyphText {
                                visible: root.usersList.length > 1
                                materialCode: "\uE5D5"
                                fallbackGlyph: "⇄"
                                font.pixelSize: root.hasMaterialIcons ? 12 : 10
                                color: root.colMuted
                            }
                        }

                        MouseArea {
                            id: userMouse
                            anchors.fill: parent
                            hoverEnabled: root.usersList.length > 1
                            enabled: root.usersList.length > 1
                            cursorShape: root.usersList.length > 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: root.cycleUser()
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Interactive environment button opening "which environment do you want?" sheet
                    Rectangle {
                        height: 28
                        implicitWidth: envBtnRow.implicitWidth + 18
                        radius: root.uiRadiusPill
                        color: envBtnMouse.containsMouse
                            ? root.hexWithAlpha(root.colAccent, 0.16)
                            : root.hexWithAlpha(root.colBase, 0.42)
                        border.color: envBtnMouse.containsMouse
                            ? root.colAccent
                            : root.hexWithAlpha(root.colAccent, 0.35)
                        border.width: 1

                        Behavior on color { ColorAnimation { duration: 140 } }
                        Behavior on border.color { ColorAnimation { duration: 140 } }

                        RowLayout {
                            id: envBtnRow
                            anchors.centerIn: parent
                            spacing: 6

                            GlyphText {
                                materialCode: "\uE1A0"
                                fallbackGlyph: "::"
                                font.pixelSize: root.hasMaterialIcons ? 14 : 11
                                color: root.colAccent
                            }

                            Text {
                                text: root.activeSessionName
                                font.family: root.monoFont
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: root.colText
                            }

                            GlyphText {
                                materialCode: "\uE5CF"
                                fallbackGlyph: "v"
                                font.pixelSize: root.hasMaterialIcons ? 14 : 10
                                color: root.colMuted
                            }
                        }

                        MouseArea {
                            id: envBtnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openSessionPicker()
                        }
                    }
                }

                // Rounded password pill
                Rectangle {
                    id: pwContainer
                    Layout.fillWidth: true
                    Layout.preferredHeight: 50
                    radius: root.uiRadiusPill
                    color: pwInput.activeFocus ? root.colContainerHigh : root.hexWithAlpha(root.colBase, 0.65)
                                border.color: root.authFailed
                                    ? root.colError
                                    : (root.capsLockOn && pwInput.text.length > 0
                                        ? root.colWarn
                                        : (pwInput.text.length > 0 || root.isAuthenticating
                                            ? root.colAccent
                                            : (pwInput.activeFocus ? root.hexWithAlpha(root.colAccent, 0.70) : root.colOutline)))
                                border.width: (pwInput.activeFocus || pwInput.text.length > 0 || root.authFailed || root.capsLockOn) ? Math.max(2, root.cardBorderWidth) : root.cardBorderWidth

                    Behavior on color { ColorAnimation { duration: 140 } }
                    Behavior on border.color { ColorAnimation { duration: 140 } }

                    MouseArea {
                        anchors.fill: parent
                        z: -1
                        cursorShape: Qt.IBeamCursor
                        onClicked: pwInput.forceActiveFocus()
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 8
                        spacing: 10

                        GlyphText {
                            id: lockGlyph
                            materialCode: root.authFailed ? "\uE5CD" : (root.isAuthenticating ? "\uE5D5" : "\uE899")
                            fallbackGlyph: root.authFailed ? "!" : (root.isAuthenticating ? "~" : "*")
                            font.pixelSize: root.hasMaterialIcons ? 17 : 14
                            color: root.authFailed ? root.colError : (pwInput.activeFocus ? root.colAccent : root.colMuted)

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
                                visible: pwInput.text.length === 0 || (root.pwMaskChar === "none" && !root.showPassword)
                                text: root.isAuthenticating
                                    ? root.fmtText(root.checkingPwText)
                                    : (root.pwMaskChar === "none" && pwInput.text.length > 0
                                        ? root.fmtText(pwInput.text.length + " chars typed (stealth)...")
                                        : root.fmtText(root.placeholderText))
                                font.family: root.monoFont
                                font.pixelSize: 13
                                color: (root.pwMaskChar === "none" && pwInput.text.length > 0)
                                    ? root.colAccent
                                    : root.hexWithAlpha(root.colMuted, 0.72)
                            }

                            TextInput {
                                id: pwInput
                                anchors.fill: parent
                                verticalAlignment: TextInput.AlignVCenter
                                echoMode: root.showPassword
                                    ? TextInput.Normal
                                    : (root.pwMaskChar === "none" ? TextInput.NoEcho : TextInput.Password)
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
                                    if (root.autoSubmitLength && root.autoSubmitTargetLen >= 4 && pwInput.text.length >= root.autoSubmitTargetLen && !root.isAuthenticating) {
                                        root.submitLogin();
                                    }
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
                            height: 22
                            implicitWidth: capsInnerTxt.implicitWidth + 12
                            radius: root.uiRadiusPill
                            color: root.hexWithAlpha(root.colWarn, 0.16)
                            border.color: root.hexWithAlpha(root.colWarn, 0.65)
                            border.width: 1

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
                            radius: root.uiRadiusPill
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
                            radius: root.uiRadiusPill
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
                            Layout.preferredWidth: 36
                            Layout.preferredHeight: 36
                            radius: root.uiRadiusPill
                            color: (pwInput.text.length > 0 || submitMouse.containsMouse)
                                ? root.colAccent
                                : root.colContainer
                            border.color: (pwInput.text.length > 0 || submitMouse.containsMouse) ? "transparent" : root.colOutline
                            border.width: 1

                            Behavior on color { ColorAnimation { duration: 140 } }

                            GlyphText {
                                anchors.centerIn: parent
                                materialCode: "\uE5CC"
                                fallbackGlyph: "->"
                                font.pixelSize: root.hasMaterialIcons ? 19 : 12
                                font.weight: Font.Bold
                                color: (pwInput.text.length > 0 || submitMouse.containsMouse) ? root.colOnAccent : root.colMuted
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
            }
        }

        // Wrapped auth status / caps feedback line
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: feedbackLabel.text !== "" ? Math.max(18, feedbackLabel.implicitHeight + 2) : 0
            visible: opacity > 0.01
            opacity: feedbackLabel.text !== "" ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 140 } }

            Text {
                id: feedbackLabel
                anchors.centerIn: parent
                width: parent.width
                horizontalAlignment: centerStage.stageTxtAlign
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
                text: {
                    if (root.statusMessage !== "") return root.fmtText(root.statusMessage);
                    if (root.capsLockOn) return root.fmtText("caps lock is on");
                    return "";
                }
                font.family: root.monoFont
                font.pixelSize: 12
                font.weight: Font.Medium
                color: root.authFailed ? root.colError : (root.capsLockOn ? root.colWarn : root.colAccent)
            }
        }
    }

    // Bottom LockPowerDock twin (matching LockPowerDock.qml action order: poweroff, reboot, suspend)
    RowLayout {
        visible: root.showPowerDock
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottomMargin: root.entered ? 36 : 12
        spacing: 12
        opacity: root.entered ? (root.sessionPickerOpen ? 0.0 : 1.0) : 0.0
        Behavior on anchors.bottomMargin { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

        component DockBtn: Rectangle {
            id: btnRoot
            property string actionId: ""
            property string materialCode: ""
            property string fallbackGlyph: ""
            property string label: ""
            readonly property bool armed: root.pendingPowerAction === actionId

            height: 40
            implicitWidth: armed ? (btnRow.implicitWidth + 28) : 40
            radius: armed ? root.uiRadiusMd : root.uiRadiusPill
            color: armed
                ? root.colError
                : (btnMouse.containsMouse ? root.colContainerHigh : root.hexWithAlpha(root.colContainer, root.cardOpacity))
            border.color: armed
                ? root.colError
                : (btnMouse.containsMouse ? root.hexWithAlpha(root.colAccent, 0.55) : root.colOutline)
            border.width: 1

            Behavior on implicitWidth { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on radius { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 140 } }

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
            visible: (typeof sddm === "undefined" || !sddm || sddm.canPowerOff)
            actionId: "poweroff"
            materialCode: "\uF8C7"
            fallbackGlyph: "pwr"
            label: "shut down"
        }

        DockBtn {
            visible: (typeof sddm === "undefined" || !sddm || sddm.canReboot)
            actionId: "reboot"
            materialCode: "\uF053"
            fallbackGlyph: "rst"
            label: "restart"
        }

        DockBtn {
            visible: (typeof sddm === "undefined" || !sddm || sddm.canSuspend)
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
                                            text: root.fmtText(modelData?.name || "session")
                                            font.family: root.monoFont
                                            font.pixelSize: 13
                                            font.weight: isSelected ? Font.Bold : Font.Medium
                                            color: isSelected ? root.colAccent : root.colText
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }

                                        Text {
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
                            text: root.fmtText("no sessions reported by sddm")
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
        entered = true;
        if (quotesPool.length > 1) {
            quoteIndex = Math.floor(Math.random() * quotesPool.length);
        }
        pwInput.forceActiveFocus();
    }
}
