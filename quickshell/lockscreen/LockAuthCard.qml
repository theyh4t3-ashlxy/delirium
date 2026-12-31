// LockAuthCard.qml
import QtQuick
import QtQuick.Layouts
import ".."
import Quickshell

ColumnLayout {
    id: passwordBlock

    property var root: null
    property var lockSurface: null
    property var stage: null

    property alias pwInput: pwInput
    property bool revealPassword: false

    readonly property bool isSharp: (root?.shapePreset === "sharp") || ((root?.shapePreset ?? "theme") === "theme" && Theme.widgetRadius === 0)

                            width: parent.width
                            y: stage.blockY("password")
                            spacing: 8
                            opacity: root.zenMode ? 0.0 : 1.0

                            Behavior on y { NumberAnimation { duration: Theme.spatialDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialDefault } }
                            Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                            Rectangle {
                                id: pwContainer
                                Layout.fillWidth: true
                                Layout.preferredHeight: 52
                                radius: passwordBlock.isSharp ? 0 : Math.min(root.uiRadiusPill, Math.round(height / 2))
                                color: pwInput.activeFocus ? root.uiPillHover : root.uiPillBg
                                border.color: root.authFailed
                                    ? root.uiError
                                    : (root.capsLockActive && root.sharedPassword.length > 0
                                        ? root.uiWarn
                                        : (root.sharedPassword.length > 0 || root.unlocking
                                            ? root.uiAccent
                                            : (pwInput.activeFocus ? Theme.alpha(root.uiAccent, 0.72) : root.uiPillBorder)))
                                border.width: (pwInput.activeFocus || root.authFailed || root.capsLockActive || root.sharedPassword.length > 0 || root.unlocking)
                                    ? Math.max(2, root.cardBorderWidth)
                                    : ((Theme.isOutlined || root.cardBorderWidth > 1) ? root.cardBorderWidth : 0)

                                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                                Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                MouseArea {
                                    anchors.fill: parent
                                    z: -1
                                    cursorShape: Qt.IBeamCursor
                                    onClicked: {
                                        if (lockSurface?.claimSurfaceFocus) lockSurface.claimSurfaceFocus();
                                        pwInput.forceActiveFocus();
                                    }
                                }

                                transform: Translate { id: pwShake }

                                SequentialAnimation {
                                    id: shakeAnim
                                    NumberAnimation { target: pwShake; property: "x"; from: 0; to: -14; duration: 48; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast }
                                    NumberAnimation { target: pwShake; property: "x"; from: -14; to: 14; duration: 64; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast }
                                    NumberAnimation { target: pwShake; property: "x"; from: 14; to: -8; duration: 56; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast }
                                    NumberAnimation { target: pwShake; property: "x"; from: -8; to: 6; duration: 52; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast }
                                    NumberAnimation { target: pwShake; property: "x"; from: 6; to: 0; duration: 60; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast }
                                }

                                SequentialAnimation {
                                    id: keyPulseAnim
                                    NumberAnimation { target: lockGlyph; property: "scale"; from: 1.0; to: 1.22; duration: 75; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast }
                                    NumberAnimation { target: lockGlyph; property: "scale"; from: 1.22; to: 1.0; duration: Math.max(120, Math.round(Theme.spatialFastDuration * 0.55)); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast }
                                }

                                Connections {
                                    target: root
                                    function onTriggerShake() {
                                        shakeAnim.restart();
                                    }
                                    function onClearAllInputs() {
                                        if (pwInput.text !== "") pwInput.text = "";
                                        passwordBlock.revealPassword = false;
                                    }
                                    function onSharedPasswordChanged() {
                                        if (pwInput.text !== root.sharedPassword) {
                                            pwInput.text = root.sharedPassword;
                                        }
                                    }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 18
                                    anchors.rightMargin: 8
                                    spacing: 10

                                    Text {
                                        id: lockGlyph
                                        text: root.isChecking ? Theme.iconRefresh : Theme.iconLock
                                        font.family: Theme.fontIcon
                                        font.variableAxes: Theme.iconAxes
                                        font.pixelSize: Theme.fontSizeMd
                                        color: root.authFailed
                                            ? root.uiError
                                            : (pwInput.activeFocus ? root.uiAccent : root.uiTextSecondary)

                                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                        RotationAnimator on rotation {
                                            running: root.isChecking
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
                                        echoMode: passwordBlock.revealPassword
                                            ? TextInput.Normal
                                            : (root.pwMaskChar === "none" ? TextInput.NoEcho : TextInput.Password)
                                        font.family: Theme.fontMono
                                        font.variableAxes: Theme.monoAxes
                                        font.weight: Theme.monoWeightRegular
                                        font.pixelSize: Theme.fontSizeMd
                                        color: root.uiTextPrimary
                                        selectionColor: root.uiAccentOverlay
                                        selectedTextColor: root.uiTextPrimary
                                        readOnly: root.isChecking
                                        inputMethodHints: Qt.ImhHiddenText | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | Qt.ImhSensitiveData
                                        passwordCharacter: (root.pwMaskChar !== "" && root.pwMaskChar !== "none") ? root.pwMaskChar : "•"
                                        passwordMaskDelay: 0
                                        clip: true

                                        Text {
                                            anchors.fill: parent
                                            verticalAlignment: Text.AlignVCenter
                                            textFormat: Text.PlainText
                                            text: root.fmtText(
                                                root.isChecking
                                                    ? "verifying..."
                                                    : (root.pwMaskChar === "none" && root.sharedPassword.length > 0
                                                        ? "typing (stealth)..."
                                                        : (root.passwordPlaceholder.trim() !== "" ? root.passwordPlaceholder : "enter password to unlock..."))
                                            )
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.weight: Theme.fontWeightRegular
                                            font.pixelSize: Theme.fontSizeSm
                                            color: root.pwMaskChar === "none" && root.sharedPassword.length > 0
                                                ? root.uiAccent
                                                : root.uiTextDisabled
                                            visible: pwInput.text.length === 0 || (root.pwMaskChar === "none" && !passwordBlock.revealPassword)
                                        }

                                        onTextEdited: {
                                            lockSurface.wakeFromZen();
                                            root.sharedPassword = pwInput.text;
                                            if (root.authFailed) root.authFailed = false;
                                            keyPulseAnim.restart();
                                            if (root.autoSubmitLength && root.autoSubmitTargetLen >= 4 && pwInput.text.length >= root.autoSubmitTargetLen && !root.isChecking) {
                                                const p = pwInput.text;
                                                root.sharedPassword = "";
                                                pwInput.text = "";
                                                root.tryUnlock(p);
                                            }
                                        }

                                        Keys.onPressed: (event) => {
                                            lockSurface.wakeFromZen();
                                            if (event.key === Qt.Key_CapsLock) {
                                                if (root?.scheduleKeyboardPoll) root.scheduleKeyboardPoll();
                                                else if (root?.pollKeyboardState) root.pollKeyboardState();
                                            } else if (event.key === Qt.Key_Tab && pwInput.text.length === 0 && !lockSurface.optionsOpen) {
                                                root.zenMode = !root.zenMode;
                                                event.accepted = true;
                                            } else if (root.freeDragMode && pwInput.text.length === 0) {
                                                let step = (event.modifiers & Qt.ShiftModifier) ? 0.04 : 0.01;
                                                if (event.key === Qt.Key_Left) {
                                                    root.customNormX = Math.max(0.02, root.customNormX - step);
                                                    root.layoutPosition = "custom";
                                                    root.saveSandbox();
                                                    event.accepted = true;
                                                } else if (event.key === Qt.Key_Right) {
                                                    root.customNormX = Math.min(0.98, root.customNormX + step);
                                                    root.layoutPosition = "custom";
                                                    root.saveSandbox();
                                                    event.accepted = true;
                                                } else if (event.key === Qt.Key_Up) {
                                                    root.customNormY = Math.max(0.05, root.customNormY - step);
                                                    root.layoutPosition = "custom";
                                                    root.saveSandbox();
                                                    event.accepted = true;
                                                } else if (event.key === Qt.Key_Down) {
                                                    root.customNormY = Math.min(0.95, root.customNormY + step);
                                                    root.layoutPosition = "custom";
                                                    root.saveSandbox();
                                                    event.accepted = true;
                                                }
                                            }
                                        }

                                        Keys.onEscapePressed: {
                                            if (root.zenMode) {
                                                root.zenMode = false;
                                            } else if (lockSurface.optionsOpen) {
                                                lockSurface.optionsOpen = false;
                                            } else if (root?.isChecking) {
                                                if (root.cancelAuth) root.cancelAuth();
                                            } else {
                                                root.sharedPassword = "";
                                                passwordBlock.revealPassword = false;
                                                root.authFailed = false;
                                                pwInput.text = "";
                                            }
                                        }

                                        onAccepted: {
                                            if (root.isChecking) return;
                                            const p = pwInput.text !== "" ? pwInput.text : root.sharedPassword;
                                            root.sharedPassword = "";
                                            passwordBlock.revealPassword = false;
                                            pwInput.text = "";
                                            root.tryUnlock(p);
                                        }

                                        Connections {
                                            target: root
                                            function onLockedChanged() {
                                                if (root.locked) {
                                                    pwInput.text = "";
                                                    if (root.activeSurface === null || root.activeSurface === lockSurface) {
                                                        root.activeSurface = lockSurface;
                                                        pwInput.forceActiveFocus();
                                                    }
                                                }
                                            }
                                            function onIsCheckingChanged() {
                                                if (!root.isChecking && root.locked && (root.activeSurface === null || root.activeSurface === lockSurface)) {
                                                    root.activeSurface = lockSurface;
                                                    pwInput.forceActiveFocus();
                                                }
                                            }
                                        }
                                    }

                                    Rectangle {
                                        visible: root.capsLockActive
                                        height: 24
                                        implicitWidth: capsTxt.implicitWidth + 12
                                        radius: passwordBlock.isSharp ? 0 : Math.min(12, Theme.innerRadius(pwContainer.radius, 10))
                                        color: root.uiWarnOverlay
                                        border.color: Theme.isOutlined ? Theme.alpha(root.uiWarn, 0.65) : "transparent"
                                        border.width: Theme.isOutlined ? 1 : 0

                                        Text {
                                            id: capsTxt
                                            anchors.centerIn: parent
                                            text: root.fmtText("caps")
                                            font.family: Theme.fontMono
                                            font.variableAxes: Theme.monoAxes
                                            font.pixelSize: Math.max(10, Theme.fontSizeXs)
                                            font.weight: Theme.monoWeightBold
                                            color: root.uiWarn
                                        }
                                    }

                                    IconButton {
                                        icon: Theme.iconClose
                                        tooltip: "clear"
                                        iconSize: Theme.fontSizeXs
                                        iconColor: root.uiTextPrimary
                                        visible: root.sharedPassword.length > 0 && !root.isChecking
                                        onClicked: {
                                            root.sharedPassword = "";
                                            passwordBlock.revealPassword = false;
                                            root.authFailed = false;
                                            pwInput.text = "";
                                            pwInput.forceActiveFocus();
                                        }
                                    }

                                    IconButton {
                                        icon: passwordBlock.revealPassword ? Theme.iconEyeOff : Theme.iconEye
                                        tooltip: passwordBlock.revealPassword ? "hide password" : "show password"
                                        iconSize: Theme.fontSizeSm
                                        iconColor: root.uiTextPrimary
                                        visible: root.sharedPassword.length > 0 && !root.isChecking
                                        onClicked: {
                                            passwordBlock.revealPassword = !passwordBlock.revealPassword;
                                            pwInput.forceActiveFocus();
                                        }
                                    }

                                    Rectangle {
                                        id: submitBtn
                                        readonly property bool canSubmit: root.sharedPassword.length > 0 && !root.isChecking
                                        Layout.preferredWidth: canSubmit ? 40 : 0
                                        Layout.minimumWidth: 0
                                        Layout.maximumWidth: 40
                                        Layout.preferredHeight: 36
                                        Layout.alignment: Qt.AlignVCenter
                                        clip: true
                                        opacity: canSubmit ? 1.0 : 0.0
                                        visible: width > 0 || canSubmit
                                        scale: submitMouse.pressed ? 0.90 : 1.0
                                        radius: passwordBlock.isSharp
                                            ? 0
                                            : (submitMouse.pressed
                                                ? 10
                                                : Math.min(root.uiRadiusPill, Math.round(Layout.preferredHeight / 2)))
                                        color: submitMouse.pressed
                                            ? Theme.statePress(root.uiAccent, root.uiOnAccent)
                                            : (submitMouse.containsMouse
                                                ? Theme.stateHover(root.uiAccent, root.uiOnAccent)
                                                : root.uiAccent)

                                        Behavior on Layout.preferredWidth { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                        Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                        Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                        Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                        Text {
                                            anchors.centerIn: parent
                                            visible: submitBtn.width > 12
                                            text: Theme.iconChevronRight
                                            font.family: Theme.fontIcon
                                            font.variableAxes: Theme.iconAxes
                                            font.pixelSize: Theme.fontSizeSm
                                            font.weight: Theme.fontWeightBold
                                            color: root.uiOnAccent
                                        }

                                        MouseArea {
                                            id: submitMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (root.isChecking) return;
                                                const p = pwInput.text !== "" ? pwInput.text : root.sharedPassword;
                                                root.sharedPassword = "";
                                                passwordBlock.revealPassword = false;
                                                pwInput.text = "";
                                                root.tryUnlock(p);
                                            }
                                        }
                                    }
                                }
                            }

                            Item {
                                Layout.fillWidth: true
                                Layout.preferredHeight: feedbackTxt.text !== "" ? Math.max(18, feedbackTxt.implicitHeight + 2) : 0
                                visible: opacity > 0.01
                                opacity: feedbackTxt.text !== "" ? 1.0 : 0.0
                                Behavior on Layout.preferredHeight { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                Text {
                                    id: feedbackTxt
                                    anchors.centerIn: parent
                                    width: parent.width
                                    horizontalAlignment: root.stageAlign === "left" ? Text.AlignLeft : (root.stageAlign === "right" ? Text.AlignRight : Text.AlignHCenter)
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                    text: root.fmtText(
                                        root.unlocking
                                            ? (root.unlockedText.trim() !== "" ? root.unlockedText : "welcome back...")
                                            : (root.pamFeedback !== ""
                                                ? root.pamFeedback
                                                : (root.isChecking
                                                    ? (root.checkingText.trim() !== "" ? root.checkingText : "authenticating...")
                                                    : (root.authFailed
                                                        ? (root.faillockTripped
                                                            ? "account locked by pam_faillock (run 'faillock --reset' in tty)"
                                                            : ((root.wrongPasswordText.trim() !== "" ? root.wrongPasswordText : "incorrect password, try again")
                                                                + (root.showAttemptBadge && root.failedAttempts > 0 ? (" (#" + root.failedAttempts + ")") : "")))
                                                        : (root.noNewPrivsActive
                                                            ? "NoNewPrivs=1 active: unix_chkpwd blocked — run 'cli reload' in a normal terminal"
                                                            : (root.capsLockActive ? "caps lock is on" : "")))))
                                    )
                                    font.family: Theme.fontFamily
                                    font.variableAxes: Theme.sansAxes
                                    font.pixelSize: Math.max(11, Theme.fontSizeXs)
                                    font.weight: Theme.fontWeightMedium
                                    color: root.unlocking
                                        ? root.uiAccent
                                        : ((root.authFailed || root.pamFeedbackIsError || root.noNewPrivsActive)
                                            ? root.uiError
                                            : (root.capsLockActive ? root.uiWarn : root.uiTextSecondary))
                                }
                            }
                        }
