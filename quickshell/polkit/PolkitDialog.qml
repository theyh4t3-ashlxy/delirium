import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import ".."
import "../controls"
import "../services"
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland
import Quickshell.Services.Polkit

Scope {
    id: root

    PolkitAgent {
        id: agent
    }

    QtObject {
        id: dialogState
        property string passwordText: ""
        property string feedbackMessage: ""
        property bool isError: false
        property bool isSubmitting: false
        property bool revealPassword: false
        property bool showDetails: false
        property bool showSettings: false
        property bool peekBehind: false
        property string copiedKey: ""
        property bool capsLockActive: false
        property int attemptCount: 0
        property bool _failedCountedThisAttempt: false
        property bool windowActive: false

        readonly property var flow: agent.flow
        readonly property bool hasActiveFlow: agent.isActive && flow !== null && !flow.isCompleted && !flow.isCancelled
        readonly property bool waitingForInput: hasActiveFlow && (flow?.isResponseRequired ?? false)
        readonly property bool waitingForBiometric: hasActiveFlow && !(flow?.isResponseRequired ?? true) && !isSubmitting

        readonly property string activeIdentityName: {
            let idObj = flow?.selectedIdentity;
            if (!idObj) return Quickshell.env("USER") || "admin";
            if (typeof idObj === "string") return idObj;
            return idObj.displayName || idObj.name || idObj.user || idObj.id || String(idObj);
        }

        readonly property string resolvedActionIcon: {
            let ic = (flow?.iconName ?? "").trim();
            if (!ic) return "";
            if (Quickshell.iconPath) {
                let p = Quickshell.iconPath(ic, true);
                if (p && p !== "") return p;
            }
            return "";
        }

        /*
        polkit messages for pkexec embed commands in `...' or '...' (like nixos store paths).
        extracting the command lets us render it in a dedicated terminal pill instead of an ugly text wrap!
        */
        readonly property string rawMessage: (flow?.message ?? "").trim()
        readonly property var quotedCommandMatches: {
            if (!rawMessage) return [];
            let out = [];
            let re = /`([^']+)'|'([^']+)'|"([^"]+)"/g;
            let m;
            while ((m = re.exec(rawMessage)) !== null) {
                let val = (m[1] || m[2] || m[3] || "").trim();
                if (val !== "") out.push({ full: m[0], val: val });
            }
            return out;
        }
        readonly property string extractedCommand: {
            if (quotedCommandMatches.length !== 1) return "";
            let cmd = quotedCommandMatches[0].val;
            if (cmd.startsWith("/") || cmd.includes(" ")) {
                return cmd;
            }
            return "";
        }
        readonly property string shortCommand: {
            if (!extractedCommand) return "";
            // shorten "/run/current-system/sw/bin/echo hello" -> "echo hello" for the main readout
            return extractedCommand.replace(/^\/(?:run\/current-system\/sw\/bin|nix\/store\/[^/]+\/bin|usr\/local\/bin|usr\/bin|bin)\//, "");
        }
        readonly property bool showCommandCard: extractedCommand !== "" && (Settings?.polkitShowCommand ?? true)
        readonly property string cleanPromptMessage: {
            if (!rawMessage) return "an application is requesting privileges to perform an administrative action.";
            if (!showCommandCard || !extractedCommand || quotedCommandMatches.length !== 1) return rawMessage;
            let stripped = rawMessage
                .replace(quotedCommandMatches[0].full, "")
                .replace(/\s+/g, " ")
                .trim();
            if (!stripped.endsWith(".") && !stripped.endsWith(":")) stripped += ":";
            return stripped.toLowerCase();
        }

        function resetFlowState(active) {
            passwordText = "";
            isSubmitting = false;
            revealPassword = false;
            showSettings = false;
            peekBehind = false;
            attemptCount = 0;
            _failedCountedThisAttempt = false;
            if (active) {
                polkitLingerTimer.stop();
                windowActive = true;
                feedbackMessage = (flow?.supplementaryMessage ?? "").trim().toLowerCase();
                isError = Boolean(flow?.supplementaryIsError);
                showDetails = Settings?.polkitDefaultDetails ?? false;
                root.clearAllInputs();
                root.pollCapsLock();
            } else {
                polkitLingerTimer.restart();
                feedbackMessage = "";
                isError = false;
                showDetails = false;
                root.clearAllInputs();
            }
        }

        function recordFailureAttempt() {
            if (_failedCountedThisAttempt) return;
            _failedCountedThisAttempt = true;
            attemptCount += 1;
            root.triggerShake();
        }

        onFlowChanged: resetFlowState(hasActiveFlow)
        onHasActiveFlowChanged: resetFlowState(hasActiveFlow)
    }

    Timer {
        id: polkitLingerTimer
        interval: 350
        repeat: false
        onTriggered: {
            if (!dialogState.hasActiveFlow) dialogState.windowActive = false;
        }
    }

    signal triggerShake()
    signal clearAllInputs()

    readonly property string capsScript: Qt.resolvedUrl("../scripts/detect-capslock.zsh").toString().replace(/^file:\/\//, "")

    property Process capsPollProc: Process {
        command: [root.capsScript]
        stdout: StdioCollector {
            onStreamFinished: {
                dialogState.capsLockActive = (text || "").trim() === "1";
            }
        }
    }

    function pollCapsLock() {
        if (!capsPollProc.running) capsPollProc.running = true;
    }

    Timer {
        id: capsDelayTimer
        interval: 80
        repeat: false
        onTriggered: root.pollCapsLock()
    }

    Timer {
        id: copiedResetTimer
        interval: 1500
        repeat: false
        onTriggered: dialogState.copiedKey = ""
    }

    function copyToClipboard(key: string, val: string) {
        if (!val) return;
        Quickshell.execDetached(["wl-copy", "--", val]);
        dialogState.copiedKey = key;
        copiedResetTimer.restart();
    }

    function submitResponse(textVal: string) {
        if (!dialogState.flow || !dialogState.flow.isResponseRequired || dialogState.isSubmitting) return;
        dialogState.isSubmitting = true;
        dialogState._failedCountedThisAttempt = false;
        dialogState.isError = false;
        dialogState.passwordText = "";
        root.clearAllInputs();
        dialogState.flow.submit(textVal);
    }

    function cancelFlow() {
        if (dialogState.flow) {
            dialogState.passwordText = "";
            root.clearAllInputs();
            dialogState.flow.cancelAuthenticationRequest();
        }
    }

    Connections {
        target: dialogState.flow
        ignoreUnknownSignals: true

        function onSupplementaryMessageChanged() {
            let msg = (dialogState.flow?.supplementaryMessage ?? "").trim();
            dialogState.feedbackMessage = msg;
            if (msg !== "") {
                dialogState.isError = Boolean(dialogState.flow?.supplementaryIsError);
            }
        }

        function onSupplementaryIsErrorChanged() {
            if (dialogState.flow?.supplementaryIsError) {
                dialogState.isError = true;
            }
        }

        function onFailedChanged() {
            if (dialogState.flow?.failed) {
                dialogState.isError = true;
                dialogState.isSubmitting = false;
                dialogState.recordFailureAttempt();
                dialogState.passwordText = "";
                root.clearAllInputs();
            }
        }

        function onIsResponseRequiredChanged() {
            if (!dialogState.flow) return;
            if (dialogState.flow.isResponseRequired) {
                if (dialogState.isSubmitting && dialogState.flow.failed) {
                    dialogState.isError = true;
                    dialogState.recordFailureAttempt();
                }
                dialogState.isSubmitting = false;
                dialogState.passwordText = "";
                root.clearAllInputs();
            }
        }

        function onIsCompletedChanged() {
            if (dialogState.flow?.isCompleted) {
                dialogState.isSubmitting = false;
                if (!dialogState.flow.isSuccessful && dialogState.flow.failed) {
                    dialogState.isError = true;
                }
            }
        }
    }

    Variants {
        model: dialogState.windowActive ? Quickshell.screens : []

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell:popup:polkit"

            property real dragOffsetX: 0
            property real dragOffsetY: 0

            readonly property bool isFocusedScreen: {
                const screens = Quickshell.screens || [];
                const focused = Hyprland?.focusedMonitor?.name;
                if (focused && screen?.name) {
                    if (screen.name === focused) return true;
                    let found = false;
                    for (let i = 0; i < screens.length; i++) {
                        if (screens[i]?.name === focused) {
                            found = true;
                            break;
                        }
                    }
                    if (found) return false;
                }
                return !screen || (screens.length > 0 && screen === screens[0]);
            }

            readonly property bool shouldShow: dialogState.hasActiveFlow && isFocusedScreen

            visible: animProgress > 0.001
            WlrLayershell.keyboardFocus: shouldShow ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            property real animProgress: shouldShow ? 1.0 : 0.0
            Behavior on animProgress {
                NumberAnimation {
                    duration: win.shouldShow ? Theme.spatialFastDuration : Theme.effectsDefaultDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: win.shouldShow ? Theme.motionSpatialFast : Theme.motionEffectsDefault
                }
            }

            Timer {
                id: focusTimer
                interval: 40
                onTriggered: {
                    if (win.shouldShow) pwInput.forceActiveFocus();
                }
            }

            onShouldShowChanged: {
                if (shouldShow) {
                    dragOffsetX = 0;
                    dragOffsetY = 0;
                    focusTimer.restart();
                }
            }

            // backdrop scrim
            Rectangle {
                anchors.fill: parent
                color: Theme.isLightMode
                    ? Theme.blend(Theme.surface, Theme.primary_container, 0.08)
                    : Theme.scrim
                opacity: (dialogState.peekBehind ? 0.06 : (Theme.isLightMode ? 0.62 : 0.56)) * win.animProgress

                Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.cancelFlow()
                }
            }

            // floating elevated authentication card
            Rectangle {
                id: card
                readonly property bool isSharp: Theme.widgetRadius <= 0
                readonly property bool compactCard: Settings?.polkitCompactMode ?? false
                width: Math.min((dialogState.showSettings ? 544 : 484), parent.width - 32)
                implicitHeight: cardLayout.implicitHeight + (compactCard ? 28 : 40)
                height: implicitHeight
                x: Math.max(16, Math.min(parent.width - width - 16, ((parent.width - width) / 2) + win.dragOffsetX))
                y: Math.max(16, Math.min(parent.height - height - 16, ((parent.height - height) / 2) + win.dragOffsetY))

                scale: 0.94 + (0.06 * win.animProgress)
                opacity: (dialogState.peekBehind ? 0.25 : 1.0) * Math.min(1.0, win.animProgress * 1.15)

                radius: Theme.popupRadius <= 0 ? 0 : Theme.radiusXl
                color: Theme.popupBg
                border.color: dialogState.isError
                    ? Theme.error
                    : (pwInput.activeFocus ? Theme.alpha(Theme.primary, 0.55) : (Theme.isOutlined ? Theme.popupBorderColor : "transparent"))
                border.width: dialogState.isError ? 2 : (pwInput.activeFocus ? 1 : (Theme.isOutlined ? Theme.popupBorderWidth : 0))

                Behavior on width {
                    NumberAnimation {
                        duration: Theme.spatialFastDuration
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.motionSpatialFast
                    }
                }
                Behavior on height {
                    enabled: !settingsPanel.heightAnimating
                    NumberAnimation {
                        duration: Theme.spatialFastDuration
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.motionSpatialFast
                    }
                }
                Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                transform: Translate { id: cardShake }

                SequentialAnimation {
                    id: shakeAnim
                    NumberAnimation { target: cardShake; property: "x"; from: 0; to: -12; duration: 40; easing.type: Easing.OutQuad }
                    NumberAnimation { target: cardShake; property: "x"; from: -12; to: 12; duration: 45; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: cardShake; property: "x"; from: 12; to: -8; duration: 45; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: cardShake; property: "x"; from: -8; to: 8; duration: 45; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: cardShake; property: "x"; from: 8; to: 0; duration: 40; easing.type: Easing.OutQuad }
                }

                SequentialAnimation {
                    id: keyPulseAnim
                    NumberAnimation { target: lockGlyph; property: "scale"; from: 1.0; to: 1.22; duration: 60; easing.type: Easing.OutQuad }
                    NumberAnimation { target: lockGlyph; property: "scale"; from: 1.22; to: 1.0; duration: 120; easing.type: Easing.OutBack }
                }

                Connections {
                    target: root
                    function onTriggerShake() {
                        if (win.shouldShow) shakeAnim.restart();
                    }
                    function onClearAllInputs() {
                        if (pwInput.text !== "") pwInput.text = "";
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: if (!dialogState.showSettings) pwInput.forceActiveFocus()
                }

                ColumnLayout {
                    id: cardLayout
                    anchors.fill: parent
                    anchors.margins: card.compactCard ? 14 : 20
                    spacing: card.compactCard ? 10 : 14

                    // draggable header bar
                    PolkitHeader {
                        Layout.fillWidth: true
                        isError: dialogState.isError
                        resolvedActionIcon: dialogState.resolvedActionIcon
                        actionId: (dialogState.flow && dialogState.flow.actionId) ? dialogState.flow.actionId : ""
                        showDetails: dialogState.showDetails
                        activeIdentityName: dialogState.activeIdentityName
                        identityCount: dialogState.flow?.identities?.length ?? 0
                        peekBehind: dialogState.peekBehind
                        showSettings: dialogState.showSettings
                        onDragDelta: (dx, dy) => {
                            win.dragOffsetX += dx;
                            win.dragOffsetY += dy;
                        }
                        onDragReset: {
                            win.dragOffsetX = 0;
                            win.dragOffsetY = 0;
                        }
                        onToggleDetailsRequested: {
                            dialogState.showDetails = !dialogState.showDetails;
                            pwInput.forceActiveFocus();
                        }
                        onCycleIdentityRequested: {
                            let list = dialogState.flow?.identities;
                            if (!list || list.length <= 1) return;
                            let curIdx = list.indexOf(dialogState.flow.selectedIdentity);
                            let nextIdx = (curIdx + 1) % list.length;
                            dialogState.flow.selectedIdentity = list[nextIdx];
                            dialogState.passwordText = "";
                            dialogState.revealPassword = false;
                            dialogState.isError = false;
                            root.clearAllInputs();
                            pwInput.forceActiveFocus();
                        }
                        onTogglePeekRequested: {
                            dialogState.peekBehind = !dialogState.peekBehind;
                            if (!dialogState.showSettings) pwInput.forceActiveFocus();
                        }
                        onToggleSettingsRequested: {
                            dialogState.showSettings = !dialogState.showSettings;
                            if (!dialogState.showSettings) pwInput.forceActiveFocus();
                        }
                    }

                    // clean prompt sentence (with ugly nixos/store paths extracted into the terminal pill below)
                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: dialogState.cleanPromptMessage
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.weight: Theme.fontWeightRegular
                        font.pixelSize: Theme.fontSizeSm
                        color: Theme.textSecondary
                        wrapMode: Text.WordWrap
                    }

                    // dedicated terminal command box when pkexec/polkit includes a command path
                    PolkitCommandCard {
                        visible: dialogState.showCommandCard
                        Layout.fillWidth: true
                        shortCommand: dialogState.shortCommand
                        extractedCommand: dialogState.extractedCommand
                        copied: dialogState.copiedKey === "cmd"
                        onCopyRequested: {
                            root.copyToClipboard("cmd", dialogState.extractedCommand);
                            pwInput.forceActiveFocus();
                        }
                    }

                    // expandable Polkit rule inspector card
                    PolkitDetailsCard {
                        visible: dialogState.showDetails
                        Layout.fillWidth: true
                        actionId: dialogState.flow?.actionId ?? ""
                        cookie: dialogState.flow?.cookie ?? ""
                        copied: dialogState.copiedKey === "id"
                        onCopyRequested: {
                            root.copyToClipboard("id", dialogState.flow?.actionId ?? "");
                            pwInput.forceActiveFocus();
                        }
                    }

                    // biometric / security key waiting banner
                    Rectangle {
                        visible: dialogState.waitingForBiometric
                        Layout.fillWidth: true
                        Layout.preferredHeight: 46
                        radius: card.isSharp ? 0 : Theme.radiusLg
                        color: Theme.primary_overlay
                        border.color: Theme.isOutlined ? Theme.alpha(Theme.primary, 0.55) : "transparent"
                        border.width: Theme.isOutlined ? 1 : 0

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 8

                            Text {
                                text: Theme.iconShield
                                font.family: Theme.fontIcon
                                font.variableAxes: Theme.iconAxes
                                font.pixelSize: Theme.fontSizeMd
                                color: Theme.primary

                                SequentialAnimation on opacity {
                                    running: dialogState.waitingForBiometric
                                    loops: Animation.Infinite
                                    NumberAnimation { from: 1.0; to: 0.45; duration: 900; easing.type: Easing.InOutSine }
                                    NumberAnimation { from: 0.45; to: 1.0; duration: 900; easing.type: Easing.InOutSine }
                                }
                            }

                            Text {
                                textFormat: Text.PlainText
                                text: dialogState.feedbackMessage !== ""
                                    ? dialogState.feedbackMessage.toLowerCase()
                                    : "waiting for fingerprint or security key..."
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Theme.fontWeightBold
                                color: Theme.primary
                            }
                        }
                    }

                    // password input capsule
                    Rectangle {
                        id: inputContainer
                        visible: !dialogState.waitingForBiometric
                        Layout.fillWidth: true
                        Layout.preferredHeight: 48
                        radius: card.isSharp ? 0 : Math.min(24, Theme.radiusLg)
                        color: pwInput.activeFocus
                            ? (Theme.isGlass ? Theme.pillHover : Theme.tonalSurface(3))
                            : (Theme.isGlass ? Theme.pillBg : Theme.tonalSurface(2))
                        border.color: dialogState.isError
                            ? Theme.error
                            : (dialogState.capsLockActive && dialogState.passwordText.length > 0
                                ? Theme.warn
                                : (pwInput.activeFocus ? Theme.primary : (Theme.isOutlined ? Theme.pillBorder : "transparent")))
                        border.width: (pwInput.activeFocus || dialogState.isError || (dialogState.capsLockActive && dialogState.passwordText.length > 0)) ? 2 : (Theme.isOutlined ? 1 : 0)

                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 10
                            spacing: 10

                            Text {
                                id: lockGlyph
                                text: dialogState.isSubmitting ? Theme.iconRefresh : Theme.iconLock
                                font.family: Theme.fontIcon
                                font.variableAxes: Theme.iconAxes
                                font.pixelSize: Theme.fontSizeMd
                                color: dialogState.isError
                                    ? Theme.error
                                    : (pwInput.activeFocus ? Theme.primary : Theme.textSecondary)

                                RotationAnimator on rotation {
                                    running: dialogState.isSubmitting
                                    loops: Animation.Infinite
                                    from: 0
                                    to: 360
                                    duration: 900
                                }
                            }

                            TextInput {
                                id: pwInput
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                verticalAlignment: TextInput.AlignVCenter
                                echoMode: (dialogState.revealPassword || (dialogState.flow && dialogState.flow.responseVisible))
                                    ? TextInput.Normal
                                    : TextInput.Password
                                inputMethodHints: Qt.ImhHiddenText | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | Qt.ImhSensitiveData
                                passwordCharacter: "•"
                                passwordMaskDelay: 0
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.weight: Theme.monoWeightRegular
                                font.pixelSize: Theme.fontSizeMd
                                color: Theme.textPrimary
                                selectionColor: Theme.primary_container
                                selectedTextColor: Theme.on_primary_container
                                selectByMouse: true
                                readOnly: dialogState.isSubmitting
                                clip: true

                                Text {
                                    anchors.fill: parent
                                    verticalAlignment: Text.AlignVCenter
                                    textFormat: Text.PlainText
                                    text: {
                                        if (dialogState.isSubmitting) return "verifying credentials...";
                                        let customPrompt = (Settings?.polkitPromptPlaceholder ?? "").trim();
                                        if (customPrompt !== "") return customPrompt;
                                        let prompt = (dialogState.flow?.inputPrompt ?? "").trim().replace(/[:\s]+$/, "").toLowerCase();
                                        return prompt !== "" ? (prompt + "...") : "enter password...";
                                    }
                                    font.family: Theme.fontFamily
                                    font.variableAxes: Theme.sansAxes
                                    font.weight: Theme.fontWeightRegular
                                    font.pixelSize: Theme.fontSizeSm
                                    color: Theme.on_surface_disabled
                                    visible: pwInput.text.length === 0
                                }

                                onTextEdited: {
                                    dialogState.passwordText = pwInput.text;
                                    if (dialogState.isError) dialogState.isError = false;
                                    keyPulseAnim.restart();
                                }

                                Keys.onPressed: (event) => {
                                    if (event.key === Qt.Key_CapsLock) {
                                        capsDelayTimer.restart();
                                    }
                                }

                                onAccepted: {
                                    root.submitResponse(pwInput.text);
                                }

                                Keys.onEscapePressed: {
                                    if (dialogState.showSettings) {
                                        dialogState.showSettings = false;
                                        return;
                                    }
                                    root.cancelFlow();
                                }
                            }

                            Rectangle {
                                visible: dialogState.capsLockActive
                                height: 22
                                implicitWidth: capsTxt.implicitWidth + 12
                                radius: card.isSharp ? 0 : 11
                                color: Theme.warn_overlay
                                border.color: Theme.isOutlined ? Theme.alpha(Theme.warn, 0.55) : "transparent"
                                border.width: Theme.isOutlined ? 1 : 0

                                Text {
                                    id: capsTxt
                                    anchors.centerIn: parent
                                    text: "caps"
                                    font.family: Theme.fontMono
                                    font.variableAxes: Theme.monoAxes
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Theme.monoWeightBold
                                    color: Theme.warn
                                }
                            }

                            IconButton {
                                visible: dialogState.passwordText.length > 0 && !dialogState.isSubmitting
                                icon: Theme.iconClose
                                iconSize: Theme.fontSizeXs
                                tooltip: "clear"
                                onClicked: {
                                    dialogState.passwordText = "";
                                    dialogState.isError = false;
                                    pwInput.text = "";
                                    pwInput.forceActiveFocus();
                                }
                            }

                            IconButton {
                                visible: dialogState.passwordText.length > 0 && !dialogState.isSubmitting && !(dialogState.flow?.responseVisible ?? false)
                                icon: dialogState.revealPassword ? Theme.iconEyeOff : Theme.iconEye
                                iconSize: Theme.fontSizeSm
                                tooltip: dialogState.revealPassword ? "hide password" : "show password"
                                onClicked: {
                                    dialogState.revealPassword = !dialogState.revealPassword;
                                    pwInput.forceActiveFocus();
                                }
                            }
                        }
                    }

                    // supplementary feedback / error line
                    Text {
                        Layout.fillWidth: true
                        visible: !dialogState.waitingForBiometric && (dialogState.feedbackMessage !== "" || dialogState.isError)
                        textFormat: Text.PlainText
                        text: {
                            let fb = dialogState.feedbackMessage.trim();
                            let showTries = Settings?.polkitShowAttempts ?? true;
                            let suffix = (showTries && dialogState.attemptCount > 1) ? (" (" + dialogState.attemptCount + " tries)") : "";
                            let customWrong = (Settings?.polkitWrongPasswordText ?? "").trim();
                            if (dialogState.isError && customWrong !== "" && (fb === "" || /^(authentication fail(?:ed|ure)|incorrect password(?:, try again)?|sorry, try again)\.?$/i.test(fb))) {
                                return customWrong + suffix;
                            }
                            if (fb !== "") return fb.toLowerCase();
                            return "authentication failed" + (suffix !== "" ? suffix : " — try again");
                        }
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Theme.fontWeightMedium
                        color: dialogState.isError ? Theme.error : Theme.primary
                        wrapMode: Text.WordWrap
                    }

                    // dynamically expanding inline settings drawer (live updates dialog above)
                    PolkitStudioPanel {
                        id: settingsPanel
                        Layout.fillWidth: true
                        open: dialogState.showSettings
                        onCloseRequested: {
                            dialogState.showSettings = false;
                            pwInput.forceActiveFocus();
                        }
                        onDefaultDetailsChanged: (value) => {
                            dialogState.showDetails = value;
                        }
                    }

                    // action buttons (sized dynamically by implicitWidth + padding so nothing gets cramped)
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 2
                        spacing: 10

                        Text {
                            visible: win.dragOffsetX !== 0 || win.dragOffsetY !== 0
                            text: "double-click header to center"
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.weight: Theme.monoWeightRegular
                            font.pixelSize: Theme.fontSizeXs
                            color: Theme.on_surface_disabled
                        }

                        Item { Layout.fillWidth: true }

                        Rectangle {
                            implicitWidth: cancelLbl.implicitWidth + 28
                            height: 38
                            scale: cancelMouse.pressed ? 0.96 : 1.0
                            radius: card.isSharp ? 0 : (cancelMouse.pressed ? Math.min(19, Theme.radiusSm + 2) : 19)
                            color: cancelMouse.pressed
                                ? Theme.widgetActive
                                : (cancelMouse.containsMouse
                                    ? (Theme.isGlass ? Theme.widgetHover : Theme.tonalSurface(3))
                                    : (Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(2)))
                            border.color: cancelMouse.containsMouse ? Theme.alpha(Theme.primary, 0.35) : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                            border.width: (cancelMouse.containsMouse || Theme.isOutlined) ? 1 : 0

                            Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                            Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                            Text {
                                id: cancelLbl
                                anchors.centerIn: parent
                                text: "cancel (esc)"
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Theme.fontWeightDemiBold
                                color: cancelMouse.containsMouse ? Theme.on_surface : Theme.textSecondary
                            }

                            MouseArea {
                                id: cancelMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.cancelFlow()
                            }
                        }

                        Rectangle {
                            readonly property bool canAuth: dialogState.waitingForInput && !dialogState.isSubmitting
                            implicitWidth: authBtnRow.implicitWidth + 30
                            height: 38
                            opacity: canAuth ? 1.0 : 0.55
                            scale: authMouse.pressed ? 0.96 : 1.0
                            radius: card.isSharp ? 0 : (authMouse.pressed ? Math.min(19, Theme.radiusSm + 2) : 19)
                            color: authMouse.pressed
                                ? Theme.statePress(Theme.primary, Theme.on_primary)
                                : (authMouse.containsMouse
                                    ? Theme.stateHover(Theme.primary, Theme.on_primary)
                                    : Theme.primary)

                            Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                            Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                            RowLayout {
                                id: authBtnRow
                                anchors.centerIn: parent
                                spacing: 6

                                Text {
                                    text: dialogState.isSubmitting ? Theme.iconRefresh : Theme.iconCheck
                                    font.family: Theme.fontIcon
                                    font.variableAxes: Theme.iconAxes
                                    font.pixelSize: Theme.fontSizeSm
                                    color: Theme.on_primary

                                    RotationAnimator on rotation {
                                        running: dialogState.isSubmitting
                                        loops: Animation.Infinite
                                        from: 0
                                        to: 360
                                        duration: 900
                                    }
                                }

                                Text {
                                    textFormat: Text.PlainText
                                    text: dialogState.isSubmitting
                                        ? "verifying..."
                                        : ((Settings?.polkitButtonText ?? "").trim() !== ""
                                            ? Settings.polkitButtonText.trim()
                                            : "authenticate")
                                    font.family: Theme.fontDisplay
                                    font.variableAxes: Theme.displayAxes
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Theme.fontWeightBold
                                    color: Theme.on_primary
                                }
                            }

                            MouseArea {
                                id: authMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: parent.canAuth
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: root.submitResponse(pwInput.text)
                            }
                        }
                    }
                }
            }
        }
    }
}
