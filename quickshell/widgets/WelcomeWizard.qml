// WelcomeWizard.qml
import QtQuick
import QtQuick.Layouts
import ".."
import "../controls"
import "../services"
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io

PanelWindow {
    id: root

    required property var modelData
    screen: modelData

    property bool open: false
    readonly property bool isOpen: root.open

    readonly property bool isSharp: Theme.widgetRadius <= 0
    readonly property real dialogR: isSharp ? 0 : Math.max(16, Math.min(24, Theme.radiusLgIncreased))
    readonly property real sectionR: isSharp ? 0 : Theme.innerRadius(dialogR, 8)
    readonly property real innerItemR: isSharp ? 0 : Theme.innerRadius(sectionR, 6)

    function pillR(h) {
        return root.isSharp ? 0 : Math.round(h / 2);
    }

    function surfaceTier(level) {
        if (Theme.isGlass) {
            if (level <= 1) return Theme.alpha(Theme.surface_container_low, 0.56);
            if (level === 2) return Theme.alpha(Theme.surface_container, 0.64);
            return Theme.alpha(Theme.surface_container_high, 0.74);
        }
        return Theme.tonalSurface(level);
    }

    property int _prevStep: 0
    property real stepSlideX: 0
    property real stepFade: 1.0

    function checkShouldOpen() {
        if (!Settings?.showWelcomeWizard) {
            root.open = false;
            return;
        }

        const focused = Hyprland?.focusedMonitor?.name;
        if (focused && root.screen?.name) {
            root.open = (root.screen.name === focused);
            return;
        }

        root.open = (!root.screen || (Quickshell.screens && Quickshell.screens.length > 0 && root.screen === Quickshell.screens[0]));
    }

    Connections {
        target: Settings
        function onShowWelcomeWizardChanged() {
            if (Settings?.showWelcomeWizard) {
                root.checkShouldOpen();
            } else {
                root.open = false;
            }
        }
        function onRequestWelcomeToggle() {
            if (root.open) {
                root.open = false;
            } else {
                root.checkShouldOpen();
            }
        }
        function onRequestWelcomeOpen() {
            root.checkShouldOpen();
        }
        function onRequestWelcomeClose() {
            root.open = false;
        }
    }

    Connections {
        target: Hyprland
        function onFocusedMonitorChanged() {
            if (root.open) {
                root.checkShouldOpen();
            }
        }
    }

    property int currentStep: Settings?.welcomeWizardStep ?? 0
    onCurrentStepChanged: {
        if (Settings && Settings.welcomeWizardStep !== currentStep) {
            Settings.welcomeWizardStep = currentStep;
        }
        let dir = currentStep >= _prevStep ? 1 : -1;
        _prevStep = currentStep;
        if (root.isOpen) {
            stepSlideAnim.from = dir * 24;
            stepSlideAnim.to = 0;
            stepFadeAnim.from = 0.0;
            stepFadeAnim.to = 1.0;
            stepTransAnim.restart();
            flickBody.contentY = 0;
        }
    }
    readonly property int totalSteps: 5

    readonly property string brainShellSrc: (Quickshell.env("HOME") || "") + "/.local/src/Brain_Shell"
    readonly property string brainShellConf: (Quickshell.env("HOME") || "") + "/.config/Brain_Shell"
    readonly property string brainShellCommit: "6b0c3e04d619130da94d684d05490d4a5b66f69f"
    readonly property string detectScript: Qt.resolvedUrl("../scripts/detect-brainshell.zsh").toString().replace(/^file:\/\//, "")
    readonly property string cliPath: (Quickshell.env("HOME") || "") + "/.local/bin/cli"

    property bool brainShellDetected: false
    property bool isInstallingBrainShell: false
    property string activeShellName: "quickshell"

    // user preferences read from ~/.config/zsh/user_prefs.conf
    property string prefEditor: "micro"
    property string prefFm: "yazi"

    FileView {
        id: userPrefsView
        path: (Quickshell.env("XDG_CONFIG_HOME") || ((Quickshell.env("HOME") || "") + "/.config")) + "/zsh/user_prefs.conf"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onLoaded: {
            let txt = text();
            let em = txt.match(/^PREFERRED_EDITOR=(.*)$/m);
            if (em) root.prefEditor = em[1].trim();
            let fm = txt.match(/^PREFERRED_FILE_MANAGER=(.*)$/m);
            if (fm) root.prefFm = fm[1].trim();
        }
    }

    FileView {
        id: currentShellView
        path: (Quickshell.env("XDG_CACHE_HOME") || ((Quickshell.env("HOME") || "") + "/.cache")) + "/current_shell"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onLoaded: {
            let txt = text().trim();
            if (txt) root.activeShellName = txt;
        }
    }

    Process {
        id: brainDetectProc
        command: [root.detectScript, root.brainShellSrc, root.brainShellConf]
        running: false
        onExited: (code) => {
            root.brainShellDetected = (code === 0);
        }
    }

    Process {
        id: brainInstallProc
        command: [
            "sh", "-eu", "-c",
            "dest=$1; pin=$2; repo='https://github.com/Brainitech/Brain_Shell.git'; " +
            "[ -n \"$dest\" ] && [ \"$dest\" != \"/\" ] || exit 1; " +
            "[ ! -e \"$dest\" ] || exit 1; " +
            "cleanup() { rm -rf -- \"$dest\"; }; " +
            "trap cleanup EXIT; " +
            "mkdir -p -- \"$(dirname -- \"$dest\")\"; " +
            "git clone --no-checkout -- \"$repo\" \"$dest\"; " +
            "git -C \"$dest\" checkout --detach \"$pin\"; " +
            "head=$(git -C \"$dest\" rev-parse HEAD); " +
            "[ \"$head\" = \"$pin\" ] || { echo \"brain_shell pin mismatch: $head != $pin\" >&2; exit 1; }; " +
            "trap - EXIT",
            "brain-install",
            root.brainShellSrc,
            root.brainShellCommit
        ]
        running: false
        onExited: (code) => {
            root.isInstallingBrainShell = false;
            root.checkBrainShell();
        }
    }

    function checkBrainShell() {
        brainDetectProc.running = false;
        brainDetectProc.running = true;
    }

    function saveEditor(choice) {
        root.prefEditor = choice;
        Quickshell.execDetached(["zsh", "-c", "source \"${XDG_CONFIG_HOME:-$HOME/.config}/zsh/settings.zsh\"; settings editor \"$1\"", "--", String(choice ?? "")]);
    }

    function saveFileManager(choice) {
        root.prefFm = choice;
        Quickshell.execDetached(["zsh", "-c", "source \"${XDG_CONFIG_HOME:-$HOME/.config}/zsh/settings.zsh\"; settings fm \"$1\"", "--", String(choice ?? "")]);
    }

    function selectShell(shellName) {
        root.activeShellName = shellName;
        Quickshell.execDetached([root.cliPath, "shell", shellName]);
    }

    ParallelAnimation {
        id: stepTransAnim
        NumberAnimation {
            id: stepSlideAnim
            target: root
            property: "stepSlideX"
            duration: Theme.spatialDefaultDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.motionSpatialDefault
        }
        NumberAnimation {
            id: stepFadeAnim
            target: root
            property: "stepFade"
            duration: Theme.effectsFastDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.motionEffectsFast
        }
    }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"
    visible: animReveal > 0.001
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:popup:welcome"
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    property real animReveal: isOpen ? 1.0 : 0.0
    Behavior on animReveal {
        NumberAnimation { duration: Theme.effectsDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsDefault }
    }

    function close() {
        if (Settings) {
            Settings.showWelcomeWizard = false;
            if (Settings.markWelcomeCompleted) Settings.markWelcomeCompleted();
            Settings.welcomeWizardStep = 0;
            if (Settings.save) Settings.save();
        }
        root.open = false;
    }

    function completeSetup() {
        if (Settings) {
            if (Settings.markWelcomeCompleted) Settings.markWelcomeCompleted();
            Settings.showWelcomeWizard = false;
            Settings.welcomeWizardStep = 0;
            if (Settings.save) Settings.save();
        }
        root.open = false;
        Quickshell.execDetached([
            "notify-send",
            "-a", "quickshell",
            "-i", "preferences-desktop-theme",
            "desktop initialized",
            "setup payload locked. remember: `cli` controls the shell without a mouse."
        ]);
    }

    onIsOpenChanged: {
        if (isOpen) {
            _prevStep = 0;
            currentStep = 0;
            stepSlideX = 0;
            stepFade = 1.0;
            checkBrainShell();
            focusTrap.forceActiveFocus();
        }
    }

    Component.onCompleted: {
        checkBrainShell();
        if (Settings?.showWelcomeWizard) {
            checkShouldOpen();
        }
    }

    Item {
        id: focusTrap
        anchors.fill: parent
        focus: root.isOpen
        opacity: root.animReveal

        Keys.onEscapePressed: root.close()
        Keys.onRightPressed: if (root.currentStep < root.totalSteps - 1) root.currentStep++
        Keys.onLeftPressed: if (root.currentStep > 0) root.currentStep--
        Keys.onReturnPressed: if (root.currentStep === root.totalSteps - 1) root.completeSetup()

        Rectangle {
            anchors.fill: parent
            color: Theme.scrim
            opacity: 0.78 * root.animReveal

            MouseArea {
                anchors.fill: parent
                onClicked: root.close()
            }
        }

        // ambient glow behind the wizard card when tinted or outlined is active
        Rectangle {
            visible: Theme.isTinted || Theme.isOutlined
            anchors.fill: dialogCard
            anchors.margins: -6
            radius: root.isSharp ? 0 : (dialogCard.radius + 6)
            color: Theme.alpha(Theme.primary, 0.22)
        }

        Rectangle {
            id: dialogCard
            width: Math.min(868, Math.max(660, ((typeof root !== "undefined" && root && root.screen) ? root.screen.width : 1920) - 80))
            height: Math.min(660, Math.max(520, ((typeof root !== "undefined" && root && root.screen) ? root.screen.height : 1080) - 100))
            anchors.centerIn: parent

            radius: root.dialogR
            color: Theme.popupBg
            border.color: Theme.isOutlined ? Theme.popupBorderColor : "transparent"
            border.width: Theme.isOutlined ? Math.max(1, Theme.popupBorderWidth) : 0
            clip: true

            scale: 0.94 + (0.06 * root.animReveal)
            Behavior on scale {
                NumberAnimation { duration: Theme.spatialDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialDefault }
            }
            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

            Rectangle {
                visible: Theme.isGlass
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: parent.radius
                anchors.rightMargin: parent.radius
                height: 1
                color: Theme.glassHighlight
                z: 5
            }

            MouseArea { anchors.fill: parent }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Theme.popupPadding
                spacing: 12

                // Hero Header
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Rectangle {
                        Layout.preferredWidth: 40
                        Layout.preferredHeight: 40
                        radius: root.isSharp ? 0 : 12
                        color: Theme.primary_overlay

                        Text {
                            anchors.centerIn: parent
                            text: Theme.iconDistro
                            font.family: Theme.fontIcon
                            font.variableAxes: Theme.iconAxes
                            font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeSm : Theme.fontSizeLg
                            color: Theme.primary
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        RowLayout {
                            spacing: 8

                            Text {
                                text: "welcome to lost"
                                font.family: Theme.fontDisplay
                                font.variableAxes: Theme.displayAxes
                                font.pixelSize: Theme.fontSizeLg
                                font.weight: Theme.fontWeightBold
                                color: Theme.on_surface
                            }

                            Rectangle {
                                Layout.preferredHeight: 20
                                implicitWidth: sysTag.implicitWidth + 14
                                radius: root.pillR(20)
                                color: Theme.primary_overlay

                                Text {
                                    id: sysTag
                                    anchors.centerIn: parent
                                    text: "delirium • nixos"
                                    font.family: Theme.fontMono
                                    font.variableAxes: Theme.monoAxes
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Theme.monoWeightBold
                                    color: Theme.primary
                                }
                            }
                        }

                        Text {
                            text: Theme.getFlavor("system", "keyboard-driven layer-shell environment configured for zero mouse friction")
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.weight: Theme.fontWeightRegular
                            font.pixelSize: Theme.fontSizeXs
                            color: Theme.on_surface_variant
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    Rectangle {
                        Layout.preferredHeight: 26
                        implicitWidth: stepBadgeTxt.implicitWidth + 16
                        radius: root.pillR(26)
                        color: root.surfaceTier(2)

                        Text {
                            id: stepBadgeTxt
                            anchors.centerIn: parent
                            text: "step " + (root.currentStep + 1) + "/" + root.totalSteps
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.features: ({ "tnum": 1 })
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Theme.monoWeightBold
                            color: Theme.primary
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        radius: root.pillR(height)
                        color: closeMouse.containsMouse ? Theme.error_overlay : root.surfaceTier(2)
                        scale: closeMouse.pressed ? 0.90 : 1.0

                        Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        Text {
                            anchors.centerIn: parent
                            text: Theme.iconClose
                            font.family: Theme.fontIcon
                            font.variableAxes: Theme.iconAxes
                            font.pixelSize: Theme.fontSizeXs
                            color: closeMouse.containsMouse ? Theme.error : Theme.on_surface
                        }

                        MouseArea {
                            id: closeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.close()
                        }
                    }
                }

                // Hero Connected Step Progress Strip + Gapped Progress Track
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.connectedGap

                        Repeater {
                            model: [
                                { label: "1. palette", step: 0, icon: Theme.iconPalette },
                                { label: "2. shell & style", step: 1, icon: Theme.iconGrid },
                                { label: "3. dev & thermals", step: 2, icon: Theme.iconTerminal },
                                { label: "4. keybinds", step: 3, icon: Theme.iconKeyboard },
                                { label: "5. launchpad", step: 4, icon: Theme.iconSparkles }
                            ]

                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool isActive: root.currentStep === modelData.step
                                readonly property bool isPassed: root.currentStep > modelData.step
                                readonly property real outerR: root.pillR(36)
                                readonly property real seamR: root.isSharp ? 0 : Math.min(outerR, 6)
                                readonly property real lR: (isActive || modelData.step === 0) ? outerR : seamR
                                readonly property real rR: (isActive || modelData.step === 4) ? outerR : seamR

                                Layout.fillWidth: true
                                Layout.preferredHeight: 36
                                topLeftRadius: lR; bottomLeftRadius: lR
                                topRightRadius: rR; bottomRightRadius: rR
                                color: isActive
                                    ? Theme.primary
                                    : (isPassed ? Theme.primary_overlay : (stepMouse.containsMouse ? root.surfaceTier(3) : root.surfaceTier(2)))
                                border.color: Theme.isOutlined ? (isActive || isPassed ? Theme.primary : Theme.widgetBorder) : "transparent"
                                border.width: Theme.isOutlined ? 1 : 0
                                scale: stepMouse.pressed ? 0.96 : 1.0

                                Behavior on topLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                Behavior on topRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                Behavior on bottomRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                RowLayout {
                                    anchors.centerIn: parent
                                    spacing: 5

                                    Text {
                                        visible: !Theme.isTextIconSet
                                        text: isPassed ? Theme.iconCheck : modelData.icon
                                        font.family: Theme.fontIcon
                                        font.variableAxes: Theme.iconAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        color: isActive ? Theme.on_primary : (isPassed ? Theme.primary : Theme.on_surface_variant)
                                    }

                                    Text {
                                        text: modelData.label
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: isActive ? Theme.fontWeightBold : Theme.fontWeightDemiBold
                                        color: isActive ? Theme.on_primary : (isPassed ? Theme.primary : Theme.on_surface_variant)
                                    }
                                }

                                MouseArea {
                                    id: stepMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.currentStep = modelData.step
                                }
                            }
                        }
                    }

                    // Gapped overall progress track
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 4
                        readonly property real frac: (root.currentStep + 1) / root.totalSteps
                        readonly property real activeW: width * frac

                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: parent.activeW
                            radius: root.pillR(height)
                            color: Theme.primary
                            Behavior on width { NumberAnimation { duration: Theme.spatialDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialDefault } }
                        }

                        Rectangle {
                            readonly property real startX: parent.activeW < parent.width ? Math.min(parent.width, parent.activeW + 5) : parent.width
                            x: startX
                            width: Math.max(0, parent.width - startX)
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            radius: root.pillR(height)
                            color: root.surfaceTier(2)
                        }
                    }
                }

                // Scrollable Step Content Area with Spatial Transition
                Flickable {
                    id: flickBody
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: width
                    contentHeight: stepContentCol.implicitHeight + 8
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true

                    ColumnLayout {
                        id: stepContentCol
                        width: flickBody.width
                        spacing: 12
                        opacity: root.stepFade
                        transform: Translate { x: root.stepSlideX }

                        // step 0: matugen & live palette extraction
                        ColumnLayout {
                            visible: root.currentStep === 0
                            Layout.fillWidth: true
                            spacing: 12

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: swatchCol.implicitHeight + 28
                                radius: root.sectionR
                                color: root.surfaceTier(1)
                                border.color: Theme.isOutlined ? Theme.cardBorder : "transparent"
                                border.width: Theme.isOutlined ? 1 : 0
                                clip: true

                                Rectangle {
                                    visible: Theme.isGlass
                                    anchors.top: parent.top
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.leftMargin: parent.radius
                                    anchors.rightMargin: parent.radius
                                    height: 1
                                    color: Theme.glassHighlight
                                }

                                ColumnLayout {
                                    id: swatchCol
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 10

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Text {
                                            text: Theme.iconPalette
                                            font.family: Theme.fontIcon
                                            font.variableAxes: Theme.iconAxes
                                            font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
                                            color: Theme.primary
                                        }

                                        Text {
                                            text: "ambient matugen palette"
                                            font.family: Theme.fontDisplay
                                            font.variableAxes: Theme.displayAxes
                                            font.pixelSize: Theme.fontSizeSm
                                            font.weight: Theme.fontWeightBold
                                            color: Theme.on_surface
                                        }

                                        Item { Layout.fillWidth: true }

                                        Rectangle {
                                            Layout.preferredHeight: 22
                                            implicitWidth: vibTxt.implicitWidth + 14
                                            radius: root.pillR(22)
                                            color: Theme.primary_overlay

                                            Text {
                                                id: vibTxt
                                                anchors.centerIn: parent
                                                text: "vibrancy " + Math.round((Theme.wallpaperVibrancy ?? 0.5) * 100) + "%"
                                                font.family: Theme.fontMono
                                                font.variableAxes: Theme.monoAxes
                                                font.features: ({ "tnum": 1 })
                                                font.weight: Theme.monoWeightBold
                                                font.pixelSize: 10
                                                color: Theme.primary
                                            }
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        wrapMode: Text.Wrap
                                        text: "every surface, border, and concave scoop is extracted in real-time from your wallpaper. roll a new wallpaper below to watch the whole desktop morph."
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.weight: Theme.fontWeightRegular
                                        font.pixelSize: Theme.fontSizeXs
                                        color: Theme.on_surface_variant
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        Repeater {
                                            model: [
                                                { name: "primary", c: Theme.primary, onC: Theme.on_primary },
                                                { name: "secondary", c: Theme.secondary, onC: Theme.on_secondary },
                                                { name: "tertiary", c: Theme.tertiary, onC: Theme.on_tertiary },
                                                { name: "surface", c: Theme.surface_container_high, onC: Theme.on_surface },
                                                { name: "outline", c: Theme.outline, onC: Theme.surface },
                                                { name: "error", c: Theme.error, onC: Theme.on_error }
                                            ]

                                            delegate: Rectangle {
                                                required property var modelData
                                                Layout.fillWidth: true
                                                height: 60
                                                radius: root.innerItemR
                                                color: modelData.c
                                                border.color: Theme.isOutlined ? Theme.widgetBorder : "transparent"
                                                border.width: Theme.isOutlined ? 1 : 0

                                                Behavior on color { ColorAnimation { duration: Theme.effectsDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsDefault } }

                                                ColumnLayout {
                                                    anchors.centerIn: parent
                                                    spacing: 2
                                                    Text {
                                                        Layout.alignment: Qt.AlignHCenter
                                                        text: modelData.name
                                                        font.family: Theme.fontMono
                                                        font.variableAxes: Theme.monoAxes
                                                        font.pixelSize: Theme.fontSizeXs
                                                        font.weight: Theme.monoWeightBold
                                                        color: modelData.onC
                                                    }
                                                    Text {
                                                        Layout.alignment: Qt.AlignHCenter
                                                        text: String(modelData.c).toLowerCase()
                                                        font.family: Theme.fontMono
                                                        font.variableAxes: Theme.monoAxes
                                                        font.weight: Theme.monoWeightRegular
                                                        font.pixelSize: 10
                                                        color: Theme.alpha(modelData.onC, 0.78)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 12

                                // dark / light mode card
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: modeCol.implicitHeight + 28
                                    radius: root.sectionR
                                    color: root.surfaceTier(1)
                                    border.color: Theme.isOutlined ? Theme.cardBorder : "transparent"
                                    border.width: Theme.isOutlined ? 1 : 0

                                    ColumnLayout {
                                        id: modeCol
                                        anchors.fill: parent
                                        anchors.margins: 14
                                        spacing: 10

                                        Text {
                                            text: "appearance mode"
                                            font.family: Theme.fontDisplay
                                            font.variableAxes: Theme.displayAxes
                                            font.pixelSize: Theme.fontSizeSm
                                            font.weight: Theme.fontWeightBold
                                            color: Theme.on_surface
                                        }

                                        ConnectedButtonGroup {
                                            Layout.fillWidth: true
                                            fillWidth: true
                                            accentSelected: true
                                            buttonHeight: 34
                                            model: [
                                                { value: "dark", label: "dark mode", icon: Theme.isTextIconSet ? "" : Theme.iconMoon },
                                                { value: "light", label: "light mode", icon: Theme.isTextIconSet ? "" : Theme.iconSun }
                                            ]
                                            currentValue: Settings?.matugenMode ?? "dark"
                                            onSelected: (val) => {
                                                if (typeof WallpaperService !== "undefined" && WallpaperService?.setMode) {
                                                    WallpaperService.setMode(val);
                                                }
                                            }
                                        }
                                    }
                                }

                                // wallpaper dice roller card
                                Rectangle {
                                    Layout.preferredWidth: 236
                                    implicitHeight: modeCol.implicitHeight + 28
                                    radius: root.sectionR
                                    color: rollMouse.pressed
                                        ? Theme.primary
                                        : (rollMouse.containsMouse ? Theme.primary_overlay : root.surfaceTier(1))
                                    border.color: (rollMouse.containsMouse || Theme.isOutlined) ? Theme.primary : "transparent"
                                    border.width: (rollMouse.containsMouse || Theme.isOutlined) ? 1 : 0
                                    scale: rollMouse.pressed ? 0.96 : 1.0

                                    Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                    ColumnLayout {
                                        anchors.centerIn: parent
                                        spacing: 4

                                        RowLayout {
                                            Layout.alignment: Qt.AlignHCenter
                                            spacing: 6
                                            Text {
                                                text: Theme.iconShuffle
                                                font.family: Theme.fontIcon
                                                font.variableAxes: Theme.iconAxes
                                                font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeMd
                                                color: rollMouse.pressed ? Theme.on_primary : Theme.primary
                                            }
                                            Text {
                                                text: "roll wallpaper"
                                                font.family: Theme.fontDisplay
                                                font.variableAxes: Theme.displayAxes
                                                font.pixelSize: Theme.fontSizeSm
                                                font.weight: Theme.fontWeightBold
                                                color: rollMouse.pressed ? Theme.on_primary : Theme.primary
                                            }
                                        }

                                        Text {
                                            Layout.alignment: Qt.AlignHCenter
                                            text: "randomize wallpaper + palette"
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.weight: Theme.fontWeightRegular
                                            font.pixelSize: Theme.fontSizeXs
                                            color: rollMouse.pressed ? Theme.on_primary : Theme.on_surface_variant
                                        }
                                    }

                                    MouseArea {
                                        id: rollMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (typeof WallpaperService !== "undefined" && WallpaperService?.applyRandomWallpaper) {
                                                WallpaperService.applyRandomWallpaper("all", "");
                                            }
                                        }
                                    }
                                }
                            }

                            // matugen scheme selector card
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: schemeCol.implicitHeight + 28
                                radius: root.sectionR
                                color: root.surfaceTier(1)
                                border.color: Theme.isOutlined ? Theme.cardBorder : "transparent"
                                border.width: Theme.isOutlined ? 1 : 0

                                ColumnLayout {
                                    id: schemeCol
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 10

                                    Text {
                                        text: "matugen color algorithm"
                                        font.family: Theme.fontDisplay
                                        font.variableAxes: Theme.displayAxes
                                        font.pixelSize: Theme.fontSizeSm
                                        font.weight: Theme.fontWeightBold
                                        color: Theme.on_surface
                                    }

                                    ConnectedButtonGroup {
                                        Layout.fillWidth: true
                                        fillWidth: true
                                        accentSelected: true
                                        buttonHeight: 34
                                        model: [
                                            { value: "scheme-tonal-spot", label: "tonal-spot" },
                                            { value: "scheme-vibrant", label: "vibrant" },
                                            { value: "scheme-expressive", label: "expressive" },
                                            { value: "scheme-neutral", label: "neutral" },
                                            { value: "scheme-fidelity", label: "fidelity" }
                                        ]
                                        currentValue: Settings?.matugenScheme ?? "scheme-tonal-spot"
                                        onSelected: (val) => {
                                            if (typeof WallpaperService !== "undefined" && WallpaperService?.setScheme) {
                                                WallpaperService.setScheme(val);
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // step 1: dual-engine shell + live bar style & icon set pickers
                        ColumnLayout {
                            visible: root.currentStep === 1
                            Layout.fillWidth: true
                            spacing: 12

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 12

                                // quickshell classic card
                                Rectangle {
                                    id: qsCard
                                    Layout.fillWidth: true
                                    implicitHeight: qsCol.implicitHeight + 28
                                    radius: root.sectionR
                                    readonly property bool isSelected: root.activeShellName === "quickshell"
                                    color: isSelected ? Theme.primary_overlay : root.surfaceTier(1)
                                    border.color: isSelected ? Theme.primary : (Theme.isOutlined ? Theme.cardBorder : "transparent")
                                    border.width: (isSelected || Theme.isOutlined) ? (isSelected ? 1.5 : 1) : 0

                                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                    ColumnLayout {
                                        id: qsCol
                                        anchors.fill: parent
                                        anchors.margins: 14
                                        spacing: 10

                                        RowLayout {
                                            spacing: 8
                                            Text {
                                                text: Theme.iconSparkles
                                                font.family: Theme.fontIcon
                                                font.variableAxes: Theme.iconAxes
                                                font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeMd
                                                color: Theme.primary
                                            }
                                            Text {
                                                text: "quickshell classic"
                                                font.family: Theme.fontDisplay
                                                font.variableAxes: Theme.displayAxes
                                                font.pixelSize: Theme.fontSizeSm
                                                font.weight: Theme.fontWeightBold
                                                color: Theme.on_surface
                                                Layout.fillWidth: true
                                            }
                                            Rectangle {
                                                Layout.preferredHeight: 20
                                                implicitWidth: qsStateTxt.implicitWidth + 12
                                                radius: root.pillR(20)
                                                color: qsCard.isSelected ? Theme.primary : root.surfaceTier(2)
                                                Text {
                                                    id: qsStateTxt
                                                    anchors.centerIn: parent
                                                    text: qsCard.isSelected ? "active" : "standby"
                                                    font.family: Theme.fontMono
                                                    font.variableAxes: Theme.monoAxes
                                                    font.pixelSize: 10
                                                    font.weight: Theme.monoWeightBold
                                                    color: qsCard.isSelected ? Theme.on_primary : Theme.on_surface_variant
                                                }
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.Wrap
                                            text: "lightweight layer-shell bar with concave screen scoops, hardware widgets, media controls, and fast flyout cards."
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.weight: Theme.fontWeightRegular
                                            font.pixelSize: Theme.fontSizeXs
                                            color: Theme.on_surface_variant
                                        }

                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 34
                                            radius: root.isSharp ? 0 : (qsCard.isSelected ? 10 : 17)
                                            color: qsCard.isSelected ? Theme.primary : (qsBtnMouse.containsMouse ? root.surfaceTier(3) : root.surfaceTier(2))
                                            scale: qsBtnMouse.pressed ? 0.96 : 1.0

                                            Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                            Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                            Text {
                                                anchors.centerIn: parent
                                                text: qsCard.isSelected ? "currently engaged" : "switch to quickshell"
                                                font.family: Theme.fontFamily
                                                font.variableAxes: Theme.sansAxes
                                                font.pixelSize: Theme.fontSizeXs
                                                font.weight: Theme.fontWeightBold
                                                color: qsCard.isSelected ? Theme.on_primary : Theme.on_surface
                                            }

                                            MouseArea {
                                                id: qsBtnMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.selectShell("quickshell")
                                            }
                                        }
                                    }
                                }

                                // brain_shell cyberdeck card
                                Rectangle {
                                    id: bsCard
                                    Layout.fillWidth: true
                                    implicitHeight: bsCol.implicitHeight + 28
                                    radius: root.sectionR
                                    readonly property bool isSelected: root.activeShellName === "brain_shell"
                                    color: isSelected ? Theme.primary_overlay : root.surfaceTier(1)
                                    border.color: isSelected ? Theme.primary : (Theme.isOutlined ? Theme.cardBorder : "transparent")
                                    border.width: (isSelected || Theme.isOutlined) ? (isSelected ? 1.5 : 1) : 0

                                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                    ColumnLayout {
                                        id: bsCol
                                        anchors.fill: parent
                                        anchors.margins: 14
                                        spacing: 10

                                        RowLayout {
                                            spacing: 8
                                            Text {
                                                text: Theme.iconWorkspaces
                                                font.family: Theme.fontIcon
                                                font.variableAxes: Theme.iconAxes
                                                font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeMd
                                                color: Theme.tertiary
                                            }
                                            Text {
                                                text: "brain_shell cyberdeck"
                                                font.family: Theme.fontDisplay
                                                font.variableAxes: Theme.displayAxes
                                                font.pixelSize: Theme.fontSizeSm
                                                font.weight: Theme.fontWeightBold
                                                color: Theme.on_surface
                                                Layout.fillWidth: true
                                            }
                                            Rectangle {
                                                Layout.preferredHeight: 20
                                                implicitWidth: bsStateTxt.implicitWidth + 12
                                                radius: root.pillR(20)
                                                color: bsCard.isSelected ? Theme.primary : root.surfaceTier(2)
                                                Text {
                                                    id: bsStateTxt
                                                    anchors.centerIn: parent
                                                    text: bsCard.isSelected ? "active" : "standby"
                                                    font.family: Theme.fontMono
                                                    font.variableAxes: Theme.monoAxes
                                                    font.pixelSize: 10
                                                    font.weight: Theme.monoWeightBold
                                                    color: bsCard.isSelected ? Theme.on_primary : Theme.on_surface_variant
                                                }
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.Wrap
                                            text: "cyberdeck workspace with built-in kanban board, quick notes, telemetry radar, and multi-monitor dashboard."
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.weight: Theme.fontWeightRegular
                                            font.pixelSize: Theme.fontSizeXs
                                            color: Theme.on_surface_variant
                                        }

                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 34
                                            radius: root.isSharp ? 0 : (bsCard.isSelected ? 10 : 17)
                                            color: bsCard.isSelected ? Theme.primary : (bsBtnMouse.containsMouse ? root.surfaceTier(3) : root.surfaceTier(2))
                                            scale: bsBtnMouse.pressed ? 0.96 : 1.0

                                            Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                            Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                            Text {
                                                anchors.centerIn: parent
                                                text: bsCard.isSelected
                                                    ? "currently engaged"
                                                    : (root.isInstallingBrainShell ? "cloning repo..." : (root.brainShellDetected ? "switch to brain_shell" : "clone brain_shell"))
                                                font.family: Theme.fontFamily
                                                font.variableAxes: Theme.sansAxes
                                                font.pixelSize: Theme.fontSizeXs
                                                font.weight: Theme.fontWeightBold
                                                color: bsCard.isSelected ? Theme.on_primary : Theme.on_surface
                                            }

                                            MouseArea {
                                                id: bsBtnMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    if (root.brainShellDetected) {
                                                        root.selectShell("brain_shell");
                                                    } else if (!root.isInstallingBrainShell) {
                                                        root.isInstallingBrainShell = true;
                                                        brainInstallProc.running = true;
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // live bar style + icon set customizer
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: styleCol.implicitHeight + 28
                                radius: root.sectionR
                                color: root.surfaceTier(1)
                                border.color: Theme.isOutlined ? Theme.cardBorder : "transparent"
                                border.width: Theme.isOutlined ? 1 : 0

                                ColumnLayout {
                                    id: styleCol
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 10

                                    Text {
                                        text: "bar surface material & icon set"
                                        font.family: Theme.fontDisplay
                                        font.variableAxes: Theme.displayAxes
                                        font.pixelSize: Theme.fontSizeSm
                                        font.weight: Theme.fontWeightBold
                                        color: Theme.on_surface
                                    }

                                    ConnectedButtonGroup {
                                        Layout.fillWidth: true
                                        fillWidth: true
                                        accentSelected: true
                                        buttonHeight: 32
                                        model: [
                                            { value: "glass", label: "glass" },
                                            { value: "frosted", label: "frosted" },
                                            { value: "islands", label: "islands" },
                                            { value: "outlined", label: "outlined" },
                                            { value: "tinted", label: "tinted" },
                                            { value: "oled", label: "oled" },
                                            { value: "solid", label: "solid" }
                                        ]
                                        currentValue: Theme.barStyle
                                        onSelected: (val) => {
                                            if (Settings) {
                                                Settings.barStyle = val;
                                                if (Settings.save) Settings.save();
                                            }
                                        }
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        Text {
                                            text: "icons"
                                            font.family: Theme.fontMono
                                            font.variableAxes: Theme.monoAxes
                                            font.weight: Theme.monoWeightRegular
                                            font.pixelSize: Theme.fontSizeXs
                                            color: Theme.on_surface_variant
                                        }

                                        ConnectedButtonGroup {
                                            Layout.fillWidth: true
                                            fillWidth: true
                                            accentSelected: true
                                            buttonHeight: 32
                                            model: [
                                                { value: "material", label: "material" },
                                                { value: "windows", label: "segoe icons" },
                                                { value: "kaomoji", label: "kaomoji (•̀ᴗ•́)و" },
                                                { value: "text", label: "minimal text" }
                                            ]
                                            currentValue: Theme.iconSet
                                            onSelected: (val) => {
                                                if (Settings) {
                                                    Settings.iconSet = val;
                                                    Settings.vibeStyle = (val === "kaomoji" || val === "text") ? val : "icon";
                                                    if (Settings.save) Settings.save();
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // step 2: developer flow & hardware telemetry
                        ColumnLayout {
                            visible: root.currentStep === 2
                            Layout.fillWidth: true
                            spacing: 12

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 12

                                // preferred editor card
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: edCol.implicitHeight + 28
                                    radius: root.sectionR
                                    color: root.surfaceTier(1)
                                    border.color: Theme.isOutlined ? Theme.cardBorder : "transparent"
                                    border.width: Theme.isOutlined ? 1 : 0

                                    ColumnLayout {
                                        id: edCol
                                        anchors.fill: parent
                                        anchors.margins: 14
                                        spacing: 10

                                        RowLayout {
                                            spacing: 6
                                            Text {
                                                text: Theme.iconEdit
                                                font.family: Theme.fontIcon
                                                font.variableAxes: Theme.iconAxes
                                                font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
                                                color: Theme.primary
                                            }
                                            Text {
                                                text: "preferred config editor"
                                                font.family: Theme.fontDisplay
                                                font.variableAxes: Theme.displayAxes
                                                font.pixelSize: Theme.fontSizeSm
                                                font.weight: Theme.fontWeightBold
                                                color: Theme.on_surface
                                            }
                                        }

                                        ConnectedButtonGroup {
                                            Layout.fillWidth: true
                                            fillWidth: true
                                            accentSelected: true
                                            buttonHeight: 34
                                            model: [
                                                { value: "micro", label: "micro" },
                                                { value: "nvim", label: "neovim" }
                                            ]
                                            currentValue: root.prefEditor
                                            onSelected: (val) => root.saveEditor(val)
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.Wrap
                                            text: root.prefEditor === "nvim" ? "modal editing with treesitter & telescope" : "intuitive terminal editor with standard keybinds"
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.weight: Theme.fontWeightRegular
                                            font.pixelSize: Theme.fontSizeXs
                                            color: Theme.on_surface_variant
                                        }
                                    }
                                }

                                // preferred file manager card
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: fmCol.implicitHeight + 28
                                    radius: root.sectionR
                                    color: root.surfaceTier(1)
                                    border.color: Theme.isOutlined ? Theme.cardBorder : "transparent"
                                    border.width: Theme.isOutlined ? 1 : 0

                                    ColumnLayout {
                                        id: fmCol
                                        anchors.fill: parent
                                        anchors.margins: 14
                                        spacing: 10

                                        RowLayout {
                                            spacing: 6
                                            Text {
                                                text: Theme.iconFolder
                                                font.family: Theme.fontIcon
                                                font.variableAxes: Theme.iconAxes
                                                font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
                                                color: Theme.primary
                                            }
                                            Text {
                                                text: "preferred file manager"
                                                font.family: Theme.fontDisplay
                                                font.variableAxes: Theme.displayAxes
                                                font.pixelSize: Theme.fontSizeSm
                                                font.weight: Theme.fontWeightBold
                                                color: Theme.on_surface
                                            }
                                        }

                                        ConnectedButtonGroup {
                                            Layout.fillWidth: true
                                            fillWidth: true
                                            accentSelected: true
                                            buttonHeight: 34
                                            model: [
                                                { value: "yazi", label: "yazi" },
                                                { value: "dolphin", label: "dolphin" },
                                                { value: "nautilus", label: "nautilus" }
                                            ]
                                            currentValue: root.prefFm
                                            onSelected: (val) => root.saveFileManager(val)
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.Wrap
                                            text: root.prefFm === "yazi" ? "blazing terminal file manager with image previews" : "native desktop graphical file explorer"
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.weight: Theme.fontWeightRegular
                                            font.pixelSize: Theme.fontSizeXs
                                            color: Theme.on_surface_variant
                                        }
                                    }
                                }
                            }

                            // hardware telemetry card
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: hwCol.implicitHeight + 28
                                radius: root.sectionR
                                color: root.surfaceTier(1)
                                border.color: Theme.isOutlined ? Theme.cardBorder : "transparent"
                                border.width: Theme.isOutlined ? 1 : 0

                                ColumnLayout {
                                    id: hwCol
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 10

                                    RowLayout {
                                        spacing: 6
                                        Text {
                                            text: Theme.iconThermo
                                            font.family: Theme.fontIcon
                                            font.variableAxes: Theme.iconAxes
                                            font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
                                            color: Theme.primary
                                        }
                                        Text {
                                            text: "hardware telemetry & thermal containment"
                                            font.family: Theme.fontDisplay
                                            font.variableAxes: Theme.displayAxes
                                            font.pixelSize: Theme.fontSizeSm
                                            font.weight: Theme.fontWeightBold
                                            color: Theme.on_surface
                                        }
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        Repeater {
                                            model: [
                                                { title: "fan control", val: "daemon active (fanctl)" },
                                                { title: "charge threshold", val: "75% - 80% (safe)" },
                                                { title: "energy policy", val: "dynamic hwp p-state" }
                                            ]

                                            delegate: Rectangle {
                                                required property var modelData
                                                Layout.fillWidth: true
                                                height: 58
                                                radius: root.innerItemR
                                                color: root.surfaceTier(2)

                                                ColumnLayout {
                                                    anchors.centerIn: parent
                                                    spacing: 2
                                                    Text {
                                                        Layout.alignment: Qt.AlignHCenter
                                                        text: modelData.title
                                                        font.family: Theme.fontMono
                                                        font.variableAxes: Theme.monoAxes
                                                        font.weight: Theme.monoWeightRegular
                                                        font.pixelSize: Theme.fontSizeXs
                                                        color: Theme.on_surface_variant
                                                    }
                                                    Text {
                                                        Layout.alignment: Qt.AlignHCenter
                                                        text: modelData.val
                                                        font.family: Theme.fontMono
                                                        font.variableAxes: Theme.monoAxes
                                                        font.pixelSize: Theme.fontSizeXs
                                                        font.weight: Theme.monoWeightBold
                                                        color: Theme.primary
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // step 3: interactive keybind playground
                        ColumnLayout {
                            visible: root.currentStep === 3
                            Layout.fillWidth: true
                            spacing: 12

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: bindCol.implicitHeight + 28
                                radius: root.sectionR
                                color: root.surfaceTier(1)
                                border.color: Theme.isOutlined ? Theme.cardBorder : "transparent"
                                border.width: Theme.isOutlined ? 1 : 0

                                ColumnLayout {
                                    id: bindCol
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 10

                                    RowLayout {
                                        spacing: 6
                                        Text {
                                            text: Theme.iconKeyboard
                                            font.family: Theme.fontIcon
                                            font.variableAxes: Theme.iconAxes
                                            font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
                                            color: Theme.primary
                                        }
                                        Text {
                                            text: "core keybindings • click any row to test live"
                                            font.family: Theme.fontDisplay
                                            font.variableAxes: Theme.displayAxes
                                            font.pixelSize: Theme.fontSizeSm
                                            font.weight: Theme.fontWeightBold
                                            color: Theme.on_surface
                                        }
                                    }

                                    GridLayout {
                                        Layout.fillWidth: true
                                        columns: 2
                                        rowSpacing: 8
                                        columnSpacing: 8

                                        Repeater {
                                            model: [
                                                { bind: "SUPER + D", desc: "app launcher", act: "launcher", note: "fuzzy search binaries" },
                                                { bind: "SUPER + E", desc: "file manager", act: "files", note: "yazi / desktop explorer" },
                                                { bind: "SUPER + V", desc: "clipboard", act: "clipboard", note: "cliphist frecency picker" },
                                                { bind: "SUPER + W", desc: "roll wallpaper", act: "wallpaper", note: "instant matugen refresh" },
                                                { bind: "SUPER + N", desc: "notifications", act: "notifs", note: "alert center & dnd" },
                                                { bind: "SUPER + ESC", desc: "power menu", act: "powermenu", note: "lock, reboot, shutdown" }
                                            ]

                                            delegate: Rectangle {
                                                required property var modelData
                                                Layout.fillWidth: true
                                                implicitHeight: 56
                                                radius: root.innerItemR
                                                color: testMouse.containsMouse ? root.surfaceTier(3) : root.surfaceTier(2)
                                                border.color: (testMouse.containsMouse || Theme.isOutlined)
                                                    ? (testMouse.containsMouse ? Theme.alpha(Theme.primary, 0.55) : Theme.widgetBorder)
                                                    : "transparent"
                                                border.width: (testMouse.containsMouse || Theme.isOutlined) ? 1 : 0
                                                scale: testMouse.pressed ? 0.97 : 1.0

                                                Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 12
                                                    anchors.rightMargin: 12
                                                    spacing: 10

                                                    Rectangle {
                                                        Layout.preferredHeight: 26
                                                        implicitWidth: keyTxt.implicitWidth + 14
                                                        radius: root.pillR(26)
                                                        color: Theme.primary_overlay

                                                        Text {
                                                            id: keyTxt
                                                            anchors.centerIn: parent
                                                            text: modelData.bind
                                                            font.family: Theme.fontMono
                                                            font.variableAxes: Theme.monoAxes
                                                            font.pixelSize: Theme.fontSizeXs
                                                            font.weight: Theme.monoWeightBold
                                                            color: Theme.primary
                                                        }
                                                    }

                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 1
                                                        Text {
                                                            text: modelData.desc
                                                            font.family: Theme.fontDisplay
                                                            font.variableAxes: Theme.displayAxes
                                                            font.pixelSize: Theme.fontSizeSm
                                                            font.weight: Theme.fontWeightBold
                                                            color: Theme.on_surface
                                                        }
                                                        Text {
                                                            text: modelData.note
                                                            font.family: Theme.fontFamily
                                                            font.variableAxes: Theme.sansAxes
                                                            font.weight: Theme.fontWeightRegular
                                                            font.pixelSize: Theme.fontSizeXs
                                                            color: Theme.on_surface_variant
                                                            elide: Text.ElideRight
                                                            Layout.fillWidth: true
                                                        }
                                                    }

                                                    Rectangle {
                                                        Layout.preferredHeight: 24
                                                        implicitWidth: testLbl.implicitWidth + 16
                                                        radius: root.pillR(24)
                                                        color: testMouse.containsMouse ? Theme.primary : root.surfaceTier(3)

                                                        Text {
                                                            id: testLbl
                                                            anchors.centerIn: parent
                                                            text: "test"
                                                            font.family: Theme.fontMono
                                                            font.variableAxes: Theme.monoAxes
                                                            font.pixelSize: Theme.fontSizeXs
                                                            font.weight: Theme.monoWeightBold
                                                            color: testMouse.containsMouse ? Theme.on_primary : Theme.primary
                                                        }
                                                    }
                                                }

                                                MouseArea {
                                                    id: testMouse
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: Quickshell.execDetached([root.cliPath, modelData.act])
                                                }
                                            }
                                        }
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 38
                                        radius: root.innerItemR
                                        color: root.surfaceTier(2)

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 12
                                            anchors.rightMargin: 12
                                            spacing: 8

                                            Text {
                                                text: Theme.iconKeyboard
                                                font.family: Theme.fontIcon
                                                font.variableAxes: Theme.iconAxes
                                                font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
                                                color: Theme.primary
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: "home-row window navigation: super + i (up), super + k (down), super + j (left), super + l (right)"
                                                font.family: Theme.fontMono
                                                font.variableAxes: Theme.monoAxes
                                                font.weight: Theme.monoWeightRegular
                                                font.pixelSize: Theme.fontSizeXs
                                                color: Theme.on_surface_variant
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // step 4: launchpad & terminal commands
                        ColumnLayout {
                            visible: root.currentStep === 4
                            Layout.fillWidth: true
                            spacing: 12

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: launchCol.implicitHeight + 28
                                radius: root.sectionR
                                color: root.surfaceTier(1)
                                border.color: Theme.isOutlined ? Theme.cardBorder : "transparent"
                                border.width: Theme.isOutlined ? 1 : 0

                                ColumnLayout {
                                    id: launchCol
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 12

                                    RowLayout {
                                        spacing: 6
                                        Text {
                                            text: Theme.iconTerminal
                                            font.family: Theme.fontIcon
                                            font.variableAxes: Theme.iconAxes
                                            font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
                                            color: Theme.primary
                                        }
                                        Text {
                                            text: "launchpad • 4 terminal commands to rule the desktop"
                                            font.family: Theme.fontDisplay
                                            font.variableAxes: Theme.displayAxes
                                            font.pixelSize: Theme.fontSizeSm
                                            font.weight: Theme.fontWeightBold
                                            color: Theme.on_surface
                                        }
                                    }

                                    GridLayout {
                                        Layout.fillWidth: true
                                        columns: 2
                                        rowSpacing: 8
                                        columnSpacing: 8

                                        Repeater {
                                            model: [
                                                { cmd: "cli", title: "shell & action hub", desc: "switch shells, reload, or toggle popups" },
                                                { cmd: "config", title: "modular dotfiles", desc: "jump into nvim, hyprland.lua, zsh, or nix" },
                                                { cmd: "fanctl", title: "hardware thermals", desc: "inspect fan rpm, curves, or thermal locks" },
                                                { cmd: "wp", title: "wallpaper & matugen", desc: "roll wallpapers and regenerate schemes" }
                                            ]

                                            delegate: Rectangle {
                                                required property var modelData
                                                Layout.fillWidth: true
                                                implicitHeight: 60
                                                radius: root.innerItemR
                                                color: root.surfaceTier(2)

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 12
                                                    anchors.rightMargin: 12
                                                    spacing: 12

                                                    Rectangle {
                                                        Layout.preferredHeight: 28
                                                        implicitWidth: cmdTxt.implicitWidth + 16
                                                        radius: root.pillR(28)
                                                        color: Theme.primary_overlay

                                                        Text {
                                                            id: cmdTxt
                                                            anchors.centerIn: parent
                                                            text: modelData.cmd
                                                            font.family: Theme.fontMono
                                                            font.variableAxes: Theme.monoAxes
                                                            font.pixelSize: Theme.fontSizeSm
                                                            font.weight: Theme.monoWeightBold
                                                            color: Theme.primary
                                                        }
                                                    }

                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 2
                                                        Text {
                                                            text: modelData.title
                                                            font.family: Theme.fontDisplay
                                                            font.variableAxes: Theme.displayAxes
                                                            font.pixelSize: Theme.fontSizeSm
                                                            font.weight: Theme.fontWeightBold
                                                            color: Theme.on_surface
                                                        }
                                                        Text {
                                                            text: modelData.desc
                                                            font.family: Theme.fontFamily
                                                            font.variableAxes: Theme.sansAxes
                                                            font.weight: Theme.fontWeightRegular
                                                            font.pixelSize: Theme.fontSizeXs
                                                            color: Theme.on_surface_variant
                                                            elide: Text.ElideRight
                                                            Layout.fillWidth: true
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Expressive launch CTA pill
                                    Rectangle {
                                        Layout.fillWidth: true
                                        implicitHeight: 48
                                        radius: root.isSharp ? 0 : Math.min(24, Math.round(implicitHeight / 2))
                                        color: ctaMouse.pressed
                                            ? Theme.statePress(Theme.primary, Theme.on_primary)
                                            : (ctaMouse.containsMouse ? Theme.stateHover(Theme.primary, Theme.on_primary) : Theme.primary)
                                        scale: ctaMouse.pressed ? 0.97 : 1.0

                                        Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                        RowLayout {
                                            anchors.centerIn: parent
                                            spacing: 8
                                            Text {
                                                text: Theme.iconSparkles
                                                font.family: Theme.fontIcon
                                                font.variableAxes: Theme.iconAxes
                                                font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeSm : Theme.fontSizeMd
                                                color: Theme.on_primary
                                            }
                                            Text {
                                                text: "lock configuration & engage desktop"
                                                font.family: Theme.fontDisplay
                                                font.variableAxes: Theme.displayAxes
                                                font.pixelSize: Theme.fontSizeSm
                                                font.weight: Theme.fontWeightBold
                                                color: Theme.on_primary
                                            }
                                        }

                                        MouseArea {
                                            id: ctaMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.completeSetup()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Footer Expressive Navigation Pill Bar
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Rectangle {
                        visible: root.currentStep > 0
                        Layout.preferredHeight: 36
                        implicitWidth: backRow.implicitWidth + 24
                        radius: root.pillR(36)
                        color: backMouse.containsMouse ? root.surfaceTier(3) : root.surfaceTier(2)
                        border.color: Theme.isOutlined ? Theme.widgetBorder : "transparent"
                        border.width: Theme.isOutlined ? 1 : 0
                        scale: backMouse.pressed ? 0.94 : 1.0

                        Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        RowLayout {
                            id: backRow
                            anchors.centerIn: parent
                            spacing: 6
                            Text {
                                text: Theme.iconChevronLeft
                                font.family: Theme.fontIcon
                                font.variableAxes: Theme.iconAxes
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.on_surface
                            }
                            Text {
                                text: "previous"
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Theme.fontWeightDemiBold
                                color: Theme.on_surface
                            }
                        }

                        MouseArea {
                            id: backMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.currentStep > 0) root.currentStep--
                        }
                    }

                    Text {
                        text: Theme.kaoCozy + " arrow keys (←/→) or enter to navigate"
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.weight: Theme.monoWeightRegular
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.on_surface_variant
                    }

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        readonly property bool isLastStep: root.currentStep === root.totalSteps - 1
                        Layout.preferredHeight: 36
                        implicitWidth: nextRow.implicitWidth + (isLastStep ? 30 : 24)
                        radius: root.isSharp ? 0 : (isLastStep ? 11 : Math.round(36 / 2))
                        color: nextMouse.pressed
                            ? Theme.statePress(Theme.primary, Theme.on_primary)
                            : (nextMouse.containsMouse ? Theme.stateHover(Theme.primary, Theme.on_primary) : Theme.primary)
                        scale: nextMouse.pressed ? 0.94 : 1.0

                        Behavior on implicitWidth { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        RowLayout {
                            id: nextRow
                            anchors.centerIn: parent
                            spacing: 6
                            Text {
                                text: parent.parent.isLastStep ? "finish & launch" : "next step"
                                font.family: Theme.fontDisplay
                                font.variableAxes: Theme.displayAxes
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Theme.fontWeightBold
                                color: Theme.on_primary
                            }
                            Text {
                                text: parent.parent.isLastStep ? Theme.iconCheck : Theme.iconChevronRight
                                font.family: Theme.fontIcon
                                font.variableAxes: Theme.iconAxes
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.on_primary
                            }
                        }

                        MouseArea {
                            id: nextMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.currentStep < root.totalSteps - 1) {
                                    root.currentStep++;
                                } else {
                                    root.completeSetup();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
