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

    function hexWithAlpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, Math.max(0.0, Math.min(1.0, a)));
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
        id: customMonoFont
        source: (ov && ov.monoFontPath !== "") ? ("file://" + ov.monoFontPath) : ""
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
    readonly property string monoFont: customMonoFont.status === FontLoader.Ready
        ? customMonoFont.name
        : ((ov && ov.monoFamily) ? ov.monoFamily : cfgStr("monoFamily", "JetBrainsMono Nerd Font"))

    readonly property color colAccent: (ov && ov.primary) ? ov.primary : cfgStr("accentColor", "#00e1ad")
    readonly property color colOnAccent: (ov && ov.fgPrimary) ? ov.fgPrimary : cfgStr("onAccentColor", "#003829")
    readonly property color colBase: (ov && ov.surface) ? ov.surface : cfgStr("surfaceBase", "#0d0e12")
    readonly property color colContainer: (ov && ov.surfaceContainer) ? ov.surfaceContainer : cfgStr("surfaceContainer", "#17181f")
    readonly property color colContainerHigh: (ov && ov.surfaceContainerHigh) ? ov.surfaceContainerHigh : cfgStr("surfaceContainerHigh", "#21232d")
    readonly property color colOutline: (ov && ov.outlineVariant) ? ov.outlineVariant : cfgStr("outlineColor", "#323440")
    readonly property color colText: (ov && ov.fgSurface) ? ov.fgSurface : cfgStr("textPrimary", "#eeedf2")
    readonly property color colMuted: (ov && ov.fgSurfaceVariant) ? ov.fgSurfaceVariant : cfgStr("textMuted", "#a3a1ad")
    readonly property color colError: (ov && ov.errorColor) ? ov.errorColor : cfgStr("errorColor", "#ffb4ab")
    readonly property color colOnError: (ov && ov.fgError) ? ov.fgError : "#690005"
    readonly property color colWarn: (ov && ov.warnColor) ? ov.warnColor : cfgStr("warnColor", "#f9e2af")
    readonly property color colScrim: (ov && ov.scrimColor) ? ov.scrimColor : "#000000"
    readonly property bool isLight: ov ? ov.isLight : false

    readonly property string syncedWallpaperUrl: (ov && ov.wallpaperPath !== "")
        ? ("file://" + ov.wallpaperPath)
        : (typeof config !== "undefined" && config && config.background ? String(config.background) : "")

    readonly property bool clock24h: ov ? ov.clock24h : cfgBool("clock24h", true)
    readonly property bool showSeconds: ov ? ov.showSeconds : cfgBool("showSeconds", true)
    readonly property string dateFormat: (ov && ov.dateFormat) ? ov.dateFormat : "dddd, MMMM d"
    readonly property bool dateAboveClock: ov ? ov.dateAboveClock : true
    readonly property real clockScale: ov ? ov.clockScale : 1.05
    readonly property string textCase: (ov && ov.textCase) ? ov.textCase : "lower"
    readonly property bool showDots: ov ? (ov.backdropTexture !== "none") : cfgBool("dotTexture", true)
    readonly property real scrimDim: ov ? ov.scrimDim : 0.60
    readonly property real cardOpacity: ov ? ov.cardOpacity : 0.92
    readonly property int cardRadius: ov ? Math.max(12, Math.min(28, ov.popupRadius + 4)) : 22

    readonly property bool showUser: ov ? ov.showUser : true
    readonly property bool showStatusBar: ov ? ov.showStatusBar : true
    readonly property bool showPowerDock: ov ? ov.showPowerDock : true
    readonly property bool confirmPowerActions: ov ? ov.confirmPowerActions : true
    readonly property string greetingText: ov ? ov.greeting : "welcome back"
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

    function sessionSubtitle(rawName) {
        let low = String(rawName || "").toLowerCase();
        if (low.indexOf("uwsm") !== -1) return "wayland compositor • uwsm managed";
        if (low.indexOf("hyprland") !== -1) return "wayland dynamic tiling compositor";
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
        if (usersList.length > 0 && currentUserIdx >= 0 && currentUserIdx < usersList.length) {
            return usersList[currentUserIdx].name || "";
        }
        return (typeof userModel !== "undefined" && userModel && userModel.lastUser) ? String(userModel.lastUser) : "user";
    }

    readonly property string activeDisplayName: {
        if (usersList.length > 0 && currentUserIdx >= 0 && currentUserIdx < usersList.length) {
            let u = usersList[currentUserIdx];
            return fmtText(u.realName || u.name || "user");
        }
        return fmtText(activeUsername || "user");
    }

    readonly property string activeSessionName: {
        if (sessionsList.length > 0 && currentSessionIdx >= 0 && currentSessionIdx < sessionsList.length) {
            return fmtText(sessionsList[currentSessionIdx].name || "session");
        }
        return "session";
    }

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
        if (typeof keyboard === "undefined" || !keyboard || !keyboard.layouts || keyboard.layouts.length <= 1) return;
        keyboard.currentLayout = (keyboard.currentLayout + 1) % keyboard.layouts.length;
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
            property string realName: ""
            Component.onCompleted: {
                let copy = root.usersList.slice();
                copy[index] = { name: name, realName: realName || name };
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
            root.isAuthenticating = false;
            root.authFailed = false;
            root.statusMessage = root.unlockedPwText;
        }
        function onLoginFailed() {
            root.isAuthenticating = false;
            root.authFailed = true;
            root.statusMessage = root.wrongPwText;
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
        scale: root.entered ? 1.0 : 1.04
        Behavior on scale { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
    }

    // Scrim + ambient Matugen glow + subtle LockScreen dot matrix
    Canvas {
        id: backdropCanvas
        anchors.fill: parent
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        Connections {
            target: root
            function onColBaseChanged() { backdropCanvas.requestPaint(); }
            function onColAccentChanged() { backdropCanvas.requestPaint(); }
            function onShowDotsChanged() { backdropCanvas.requestPaint(); }
            function onScrimDimChanged() { backdropCanvas.requestPaint(); }
        }
        onPaint: {
            let ctx = getContext("2d");
            ctx.reset();

            let hasWp = (bgImage.status === Image.Ready);
            if (!hasWp) {
                ctx.fillStyle = root.colBase;
                ctx.fillRect(0, 0, width, height);
            }

            let scrimAlpha = hasWp ? Math.max(0.32, Math.min(0.92, root.scrimDim)) : 0.35;
            ctx.fillStyle = root.hexWithAlpha(root.colScrim, scrimAlpha);
            ctx.fillRect(0, 0, width, height);

            let grad = ctx.createRadialGradient(
                width * 0.5, height * 0.45, 30,
                width * 0.5, height * 0.5, Math.max(width, height) * 0.72
            );
            grad.addColorStop(0.0, root.hexWithAlpha(root.colAccent, hasWp ? 0.08 : 0.14));
            grad.addColorStop(0.55, root.hexWithAlpha(root.colBase, 0.28));
            grad.addColorStop(1.0, root.hexWithAlpha(root.colScrim, 0.48));
            ctx.fillStyle = grad;
            ctx.fillRect(0, 0, width, height);

            if (root.showDots) {
                ctx.fillStyle = root.hexWithAlpha(root.colText, root.isLight ? 0.07 : 0.055);
                let step = 28;
                for (let x = 14; x < width; x += step) {
                    for (let y = 14; y < height; y += step) {
                        ctx.fillRect(x, y, 1.5, 1.5);
                    }
                }
            }
        }
    }

    Connections {
        target: bgImage
        function onStatusChanged() { backdropCanvas.requestPaint(); }
    }

    // Top-right LockStatusBar twin
    Rectangle {
        id: statusPill
        visible: root.showStatusBar
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 28
        height: 36
        implicitWidth: statusRow.implicitWidth + 24
        radius: 18
        color: root.hexWithAlpha(root.colContainer, Math.min(0.95, root.cardOpacity))
        border.color: root.hexWithAlpha(root.colAccent, 0.25)
        border.width: 1
        opacity: root.entered ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 1
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            height: 1
            color: root.hexWithAlpha("#ffffff", root.isLight ? 0.4 : 0.14)
        }

        RowLayout {
            id: statusRow
            anchors.centerIn: parent
            spacing: 10

            Text {
                visible: (typeof sddm !== "undefined" && sddm && sddm.hostName) ? true : false
                text: (typeof sddm !== "undefined" && sddm && sddm.hostName) ? root.fmtText(sddm.hostName) : "host"
                font.family: root.monoFont
                font.pixelSize: 12
                font.weight: Font.Medium
                color: root.colMuted
            }

            Rectangle {
                visible: (typeof keyboard !== "undefined" && keyboard && keyboard.layouts && keyboard.layouts.length > 0)
                height: 22
                implicitWidth: kbRow.implicitWidth + 12
                radius: 11
                color: kbMouse.containsMouse ? root.colContainerHigh : root.hexWithAlpha(root.colContainerHigh, 0.72)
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
                        text: {
                            if (typeof keyboard === "undefined" || !keyboard || !keyboard.layouts || keyboard.layouts.length === 0) return "us";
                            let cur = keyboard.layouts[keyboard.currentLayout];
                            return root.fmtText(cur?.shortName || "us");
                        }
                        font.family: root.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: root.colText
                    }
                }

                MouseArea {
                    id: kbMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.cycleLayout()
                }
            }

            Rectangle {
                visible: (typeof keyboard !== "undefined" && keyboard && keyboard.capsLock) ? true : false
                height: 22
                implicitWidth: capsBadgeTxt.implicitWidth + 12
                radius: 11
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
        }
    }

    // Main centered LockScreen twin stage
    ColumnLayout {
        id: centerStage
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -16
        width: Math.min(430, parent.width - 48)
        spacing: 16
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

        // LockClockCard twin
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                visible: root.dateAboveClock
                Layout.alignment: Qt.AlignHCenter
                text: root.fmtText(Qt.formatDateTime(root.now, root.dateFormat))
                font.family: root.uiFont
                font.pixelSize: 15
                font.weight: Font.DemiBold
                color: root.colAccent
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: {
                    let h = root.clock24h ? root.now.getHours() : ((root.now.getHours() % 12) || 12);
                    let m = root.now.getMinutes();
                    let s = root.now.getSeconds();
                    let hs = (h < 10 ? "0" : "") + h;
                    let ms = (m < 10 ? "0" : "") + m;
                    let ss = (s < 10 ? "0" : "") + s;
                    let base = hs + ":" + ms + (root.showSeconds ? (":" + ss) : "");
                    if (!root.clock24h) base += " " + root.fmtText(root.now.getHours() >= 12 ? "pm" : "am");
                    return base;
                }
                font.family: root.uiFont
                font.pixelSize: Math.round((root.showSeconds ? 64 : 78) * root.clockScale)
                font.weight: Font.Black
                color: root.colText
            }

            Text {
                visible: !root.dateAboveClock
                Layout.alignment: Qt.AlignHCenter
                text: root.fmtText(Qt.formatDateTime(root.now, root.dateFormat))
                font.family: root.uiFont
                font.pixelSize: 15
                font.weight: Font.DemiBold
                color: root.colAccent
            }

            Text {
                visible: root.greetingText !== ""
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 4
                Layout.bottomMargin: 2
                text: root.fmtText(root.greetingText)
                font.family: root.monoFont
                font.pixelSize: 12
                color: root.hexWithAlpha(root.colText, 0.80)
            }
        }

        // Frosted LockAuthCard container
        Rectangle {
            id: authCard
            Layout.fillWidth: true
            implicitHeight: authCol.implicitHeight + 24
            radius: root.cardRadius
            color: root.hexWithAlpha(root.colContainer, root.cardOpacity)
            border.color: root.authFailed
                ? root.colError
                : ((typeof keyboard !== "undefined" && keyboard && keyboard.capsLock && pwInput.text.length > 0)
                    ? root.colWarn
                    : (pwInput.activeFocus ? root.hexWithAlpha(root.colAccent, 0.55) : root.colOutline))
            border.width: (root.authFailed || pwInput.activeFocus) ? 1.5 : 1

            Behavior on border.color { ColorAnimation { duration: 150 } }

            // Frosted top highlight rim
            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.topMargin: 1
                anchors.leftMargin: 22
                anchors.rightMargin: 22
                height: 1
                color: root.hexWithAlpha("#ffffff", root.isLight ? 0.45 : 0.14)
            }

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
                        radius: 14
                        color: userMouse.containsMouse && root.usersList.length > 1
                            ? root.colContainerHigh
                            : root.hexWithAlpha(root.colBase, 0.48)
                        border.color: root.colOutline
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
                        }

                        MouseArea {
                            id: userMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: root.usersList.length > 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: root.cycleUser()
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Interactive environment button opening "which environment do you want?" sheet
                    Rectangle {
                        height: 28
                        implicitWidth: envBtnRow.implicitWidth + 18
                        radius: 14
                        color: envBtnMouse.containsMouse
                            ? root.hexWithAlpha(root.colAccent, 0.16)
                            : root.hexWithAlpha(root.colBase, 0.48)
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
                    Layout.preferredHeight: 48
                    radius: 24
                    color: pwInput.activeFocus ? root.colContainerHigh : root.hexWithAlpha(root.colBase, 0.65)
                    border.color: root.authFailed
                        ? root.colError
                        : (pwInput.text.length > 0 || root.isAuthenticating
                            ? root.colAccent
                            : root.colOutline)
                    border.width: (pwInput.activeFocus || pwInput.text.length > 0 || root.authFailed) ? 1.5 : 1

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
                        anchors.rightMargin: 6
                        spacing: 10

                        GlyphText {
                            id: lockGlyph
                            materialCode: root.authFailed ? "\uE5CD" : "\uE899"
                            fallbackGlyph: root.authFailed ? "!" : "*"
                            font.pixelSize: root.hasMaterialIcons ? 17 : 14
                            color: root.authFailed ? root.colError : (pwInput.activeFocus ? root.colAccent : root.colMuted)
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                visible: pwInput.text.length === 0
                                text: root.isAuthenticating ? root.checkingPwText : root.fmtText(root.placeholderText)
                                font.family: root.monoFont
                                font.pixelSize: 13
                                color: root.hexWithAlpha(root.colMuted, 0.72)
                            }

                            TextInput {
                                id: pwInput
                                anchors.fill: parent
                                verticalAlignment: TextInput.AlignVCenter
                                echoMode: root.showPassword ? TextInput.Normal : TextInput.Password
                                passwordCharacter: root.pwMaskChar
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
                            visible: pwInput.text.length > 0
                            width: 30
                            height: 30
                            radius: 15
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
                            width: 36
                            height: 36
                            radius: 18
                            color: (pwInput.text.length > 0 || submitMouse.containsMouse)
                                ? root.colAccent
                                : root.colContainer
                            border.color: pwInput.text.length > 0 ? "transparent" : root.colOutline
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

        // Auth status / caps feedback line
        Text {
            Layout.alignment: Qt.AlignHCenter
            visible: root.statusMessage !== "" || (typeof keyboard !== "undefined" && keyboard && keyboard.capsLock)
            text: {
                if (root.statusMessage !== "") return root.fmtText(root.statusMessage);
                if (typeof keyboard !== "undefined" && keyboard && keyboard.capsLock) return root.fmtText("caps lock is on");
                return "";
            }
            font.family: root.monoFont
            font.pixelSize: 12
            font.weight: Font.Medium
            color: root.authFailed ? root.colError : ((typeof keyboard !== "undefined" && keyboard && keyboard.capsLock) ? root.colWarn : root.colAccent)
        }
    }

    // Bottom LockPowerDock twin
    RowLayout {
        visible: root.showPowerDock
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottomMargin: 28
        spacing: 12
        opacity: root.entered ? (root.sessionPickerOpen ? 0.0 : 1.0) : 0.0
        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

        component DockBtn: Rectangle {
            id: btnRoot
            property string actionId: ""
            property string materialCode: ""
            property string fallbackGlyph: ""
            property string label: ""
            readonly property bool armed: root.pendingPowerAction === actionId

            height: 38
            implicitWidth: armed ? (btnRow.implicitWidth + 24) : 38
            radius: 19
            color: armed
                ? root.colError
                : (btnMouse.containsMouse ? root.colContainerHigh : root.hexWithAlpha(root.colContainer, root.cardOpacity))
            border.color: armed
                ? root.colError
                : (btnMouse.containsMouse ? root.hexWithAlpha(root.colAccent, 0.55) : root.colOutline)
            border.width: 1

            Behavior on implicitWidth { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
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
            visible: (typeof sddm === "undefined" || !sddm || sddm.canSuspend)
            actionId: "suspend"
            materialCode: "\uF159"
            fallbackGlyph: "zzz"
            label: "sleep"
        }

        DockBtn {
            visible: (typeof sddm === "undefined" || !sddm || sddm.canReboot)
            actionId: "reboot"
            materialCode: "\uF053"
            fallbackGlyph: "rst"
            label: "restart"
        }

        DockBtn {
            visible: (typeof sddm === "undefined" || !sddm || sddm.canPowerOff)
            actionId: "poweroff"
            materialCode: "\uF8C7"
            fallbackGlyph: "pwr"
            label: "shut down"
        }
    }

    // "which environment do you want?" modal selector overlay
    Item {
        id: sessionModalOverlay
        anchors.fill: parent
        visible: opacity > 0.01
        opacity: root.sessionPickerOpen ? 1.0 : 0.0
        z: 50

        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Rectangle {
            anchors.fill: parent
            color: root.hexWithAlpha(root.colScrim, 0.56)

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
                } else if (ev.key === Qt.Key_Down || ev.key === Qt.Key_J) {
                    if (root.sessionsList.length > 0) {
                        root.sessionHoverIdx = (root.sessionHoverIdx + 1 + root.sessionsList.length) % root.sessionsList.length;
                    }
                    ev.accepted = true;
                } else if (ev.key === Qt.Key_Up || ev.key === Qt.Key_K) {
                    if (root.sessionsList.length > 0) {
                        root.sessionHoverIdx = (root.sessionHoverIdx - 1 + root.sessionsList.length) % root.sessionsList.length;
                    }
                    ev.accepted = true;
                } else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
                    let chosen = root.sessionHoverIdx >= 0 ? root.sessionHoverIdx : root.currentSessionIdx;
                    root.selectSession(chosen);
                    ev.accepted = true;
                }
            }
        }

        Rectangle {
            id: sessionCard
            anchors.centerIn: parent
            width: Math.min(440, parent.width - 48)
            implicitHeight: sessionCardCol.implicitHeight + 32
            radius: root.cardRadius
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

            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.topMargin: 1
                anchors.leftMargin: 24
                anchors.rightMargin: 24
                height: 1
                color: root.hexWithAlpha("#ffffff", root.isLight ? 0.45 : 0.16)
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
                    Layout.fillWidth: true
                    spacing: 10

                    Rectangle {
                        width: 34
                        height: 34
                        radius: 17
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
                        }

                        Text {
                            text: root.fmtText("desktop session for " + root.activeDisplayName)
                            font.family: root.monoFont
                            font.pixelSize: 11
                            color: root.colMuted
                        }
                    }

                    Rectangle {
                        width: 30
                        height: 30
                        radius: 15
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

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Repeater {
                        model: root.sessionsList
                        delegate: Rectangle {
                            required property var modelData
                            required property int index
                            readonly property bool isSelected: index === root.currentSessionIdx
                            readonly property bool isHighlighted: index === root.sessionHoverIdx || rowMouse.containsMouse

                            Layout.fillWidth: true
                            height: 52
                            radius: 16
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
                                    width: 28
                                    height: 28
                                    radius: 14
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
                                    }

                                    Text {
                                        text: root.fmtText(root.sessionSubtitle(modelData?.name))
                                        font.family: root.uiFont
                                        font.pixelSize: 11
                                        color: root.colMuted
                                    }
                                }

                                Rectangle {
                                    visible: isSelected
                                    height: 22
                                    implicitWidth: activeRow.implicitWidth + 12
                                    radius: 11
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

    Component.onCompleted: {
        entered = true;
        pwInput.forceActiveFocus();
    }
}
