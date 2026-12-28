import QtQuick
import QtQuick.Layouts
import ".."
import "../controls"
import Quickshell
import Quickshell.Io
import "../services"

PopupPanel {
    id: root

    cardWidth: 376
    cardHeight: Math.min(560, idleCol.implicitHeight + (Theme.popupPadding * 2))

    readonly property bool isSharp: Theme.widgetRadius <= 0

    function tonalCard(level) {
        return Theme.alpha(Theme.tonalSurface(level), Theme.isGlass ? Math.min(Theme.cardOpacity, 0.42 + level * 0.10) : Theme.cardOpacity);
    }

    property int remainingSecs: 0
    property int totalTimerSecs: 0
    property int activePresetMin: -1
    readonly property bool hasTimer: remainingSecs > 0
    readonly property bool isAwake: !IdleService.enabled
    readonly property real timerFrac: (hasTimer && totalTimerSecs > 0) ? Math.max(0.0, Math.min(1.0, remainingSecs / totalTimerSecs)) : (isAwake ? 1.0 : 0.0)
    property bool showTimeouts: false

    onRemainingSecsChanged: ringCanvas.requestPaint()
    onIsAwakeChanged: ringCanvas.requestPaint()
    onTotalTimerSecsChanged: ringCanvas.requestPaint()

    function formatDurationShort(sec) {
        let s = Math.max(0, Math.round(sec));
        if (s < 60) return s + "s";
        let m = Math.floor(s / 60);
        let rem = s % 60;
        if (rem === 0) return m + "m";
        return m + "m " + rem + "s";
    }

    function stepIdleSetting(propEnabled, propSec, deltaSec, minSec, maxSec) {
        if (!Settings) return;
        let next = Math.max(minSec, Math.min(maxSec, (Settings[propSec] ?? minSec) + deltaSec));
        Settings[propSec] = next;
        if (!Settings[propEnabled]) Settings[propEnabled] = true;
        if (Settings.save) Settings.save();
    }

    function toggleIdleSetting(propEnabled) {
        if (!Settings) return;
        Settings[propEnabled] = !Settings[propEnabled];
        if (Settings.save) Settings.save();
    }

    Timer {
        id: countdownTimer
        interval: 1000
        repeat: true
        running: root.hasTimer && !IdleService.enabled
        onTriggered: {
            if (root.remainingSecs > 1) {
                root.remainingSecs--;
            } else {
                root.remainingSecs = 0;
                root.totalTimerSecs = 0;
                root.activePresetMin = -1;
                IdleService.enabled = true; // resume normal idle
            }
        }
    }

    function setCaffeineTimer(minutes) {
        root.activePresetMin = minutes;
        if (minutes <= 0) {
            root.remainingSecs = 0;
            root.totalTimerSecs = 0;
            IdleService.enabled = false; // keep awake indefinitely
        } else {
            root.totalTimerSecs = minutes * 60;
            root.remainingSecs = minutes * 60;
            IdleService.enabled = false;
        }
    }

    function formatTime(totalSec) {
        return Theme.formatTime(totalSec, true);
    }

    readonly property int selectedPresetVal: {
        if (IdleService.enabled) return -1;
        if (!root.hasTimer) return 0;
        if (root.activePresetMin > 0) return root.activePresetMin;
        return Math.round(root.remainingSecs / 60);
    }

    content: ColumnLayout {
        id: idleCol
        anchors.fill: parent
        spacing: Theme.popupSpacing

        // Hero status card with arc ring gauge & bold metric readout
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: heroRow.implicitHeight + 24
            readonly property real outerR: root.isSharp ? 0 : Theme.radiusLg
            radius: outerR
            color: root.isAwake
                ? Theme.blend(root.tonalCard(1), Theme.primary, Theme.isLightMode ? 0.10 : 0.14)
                : root.tonalCard(1)
            border.width: Theme.isOutlined ? 1 : 0
            border.color: root.isAwake ? Theme.alpha(Theme.primary, 0.5) : Theme.cardBorder

            Behavior on color {
                ColorAnimation {
                    duration: Theme.effectsFastDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.motionEffectsFast
                }
            }

            RowLayout {
                id: heroRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: 12
                spacing: 12

                // Circular progress ring gauge
                Item {
                    Layout.preferredWidth: 56
                    Layout.preferredHeight: 56

                    Canvas {
                        id: ringCanvas
                        anchors.fill: parent
                        property color accentCol: root.isAwake ? Theme.primary : Theme.on_surface_variant
                        property color trackCol: Theme.alpha(Theme.on_surface, 0.10)
                        onAccentColChanged: requestPaint()
                        onTrackColChanged: requestPaint()
                        onVisibleChanged: if (visible) requestPaint()
                        onPaint: {
                            let ctx = getContext("2d");
                            if (!ctx) return;
                            ctx.clearRect(0, 0, width, height);
                            let cx = width / 2;
                            let cy = height / 2;
                            let r = Math.min(cx, cy) - 4;
                            ctx.lineWidth = 5;
                            ctx.lineCap = "round";

                            ctx.beginPath();
                            ctx.arc(cx, cy, r, 0, Math.PI * 2);
                            ctx.strokeStyle = trackCol.toString();
                            ctx.stroke();

                            if (root.isAwake) {
                                let frac = root.hasTimer ? root.timerFrac : 1.0;
                                if (frac > 0.001) {
                                    ctx.beginPath();
                                    ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * frac);
                                    ctx.strokeStyle = accentCol.toString();
                                    ctx.stroke();
                                }
                            }
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: Theme.iconCoffee
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeSm : Theme.fontSizeLg
                        color: root.isAwake ? Theme.primary : Theme.on_surface_variant

                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.effectsFastDuration
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Theme.motionEffectsFast
                            }
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: root.isAwake
                            ? (root.hasTimer ? root.formatTime(root.remainingSecs) : "awake")
                            : "sleepable"
                        font.family: root.hasTimer ? Theme.fontMono : Theme.fontDisplay
                        font.variableAxes: root.hasTimer ? Theme.monoAxes : Theme.displayAxes
                        font.pixelSize: Math.round(22 * Theme.fontScale)
                        font.weight: root.hasTimer ? Theme.monoWeightBold : Theme.fontWeightBold
                        color: root.isAwake ? Theme.primary : Theme.on_surface
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Text {
                        text: root.isAwake
                            ? (root.hasTimer ? "caffeine timer counting down" : "keeping screen & system awake")
                            : "normal idle sleep enabled"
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
                    height: 24
                    implicitWidth: statusBadge.implicitWidth + 14
                    radius: root.isSharp ? 0 : Math.round(height / 2)
                    color: root.isAwake ? Theme.primary : root.tonalCard(2)

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.effectsFastDuration
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Theme.motionEffectsFast
                        }
                    }

                    Text {
                        id: statusBadge
                        anchors.centerIn: parent
                        text: root.isAwake ? "on" : "off"
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: 10
                        font.weight: Theme.monoWeightBold
                        color: root.isAwake ? Theme.on_primary : Theme.on_surface_variant
                    }
                }
            }
        }

        // Connected timer preset pills card
        Rectangle {
            id: presetsCard
            Layout.fillWidth: true
            implicitHeight: presetsCol.implicitHeight + 20
            readonly property real outerR: root.isSharp ? 0 : Theme.radiusLg
            radius: outerR
            color: root.tonalCard(1)
            border.width: Theme.isOutlined ? 1 : 0
            border.color: Theme.cardBorder

            ColumnLayout {
                id: presetsCol
                anchors.fill: parent
                anchors.margins: 10
                spacing: 8

                Text {
                    text: "keep system awake for"
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.weight: Theme.fontWeightDemiBold
                    font.pixelSize: Theme.fontSizeXs
                    color: Theme.on_surface_variant
                }

                ConnectedButtonGroup {
                    fillWidth: true
                    buttonHeight: 34
                    accentSelected: true
                    model: [
                        { label: "15m", value: 15 },
                        { label: "30m", value: 30 },
                        { label: "1h", value: 60 },
                        { label: "2h", value: 120 },
                        { label: "always", value: 0 }
                    ]
                    currentValue: root.selectedPresetVal
                    onSelected: (val) => root.setCaffeineTimer(val)
                }

                Rectangle {
                    id: mainToggleBtn
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    readonly property real fullR: root.isSharp ? 0 : Math.round(height / 2)
                    readonly property real sqR: root.isSharp ? 0 : Math.min(fullR, Theme.innerRadius(presetsCard.outerR, 10))
                    radius: root.isAwake ? sqR : fullR
                    color: toggleBtnMouse.pressed
                        ? Theme.statePress(root.isAwake ? root.tonalCard(2) : Theme.primary_overlay, Theme.primary)
                        : (toggleBtnMouse.containsMouse
                            ? Theme.stateHover(root.isAwake ? root.tonalCard(2) : Theme.primary_overlay, Theme.primary)
                            : (root.isAwake ? root.tonalCard(2) : Theme.primary_overlay))
                    border.width: (toggleBtnMouse.containsMouse || Theme.isOutlined) ? 1 : 0
                    border.color: toggleBtnMouse.containsMouse ? Theme.primary : Theme.widgetBorder

                    Behavior on radius {
                        NumberAnimation {
                            duration: Theme.spatialFastDuration
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Theme.motionSpatialFast
                        }
                    }
                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.effectsFastDuration
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Theme.motionEffectsFast
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: root.isAwake ? "turn off inhibitor (allow sleep)" : "stay awake now"
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Theme.fontWeightBold
                        color: root.isAwake ? Theme.on_surface : Theme.primary
                    }

                    MouseArea {
                        id: toggleBtnMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.remainingSecs = 0;
                            root.totalTimerSecs = 0;
                            root.activePresetMin = -1;
                            IdleService.enabled = !IdleService.enabled;
                        }
                    }
                }
            }
        }

        // Connected display actions pair (blank screen | lock now)
        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.connectedGap

            Rectangle {
                Layout.fillWidth: true
                height: 38
                readonly property real outerR: root.isSharp ? 0 : Math.round(height / 2)
                readonly property real innerR: root.isSharp ? 0 : Math.min(outerR, Theme.connectedInnerRadius)
                topLeftRadius: outerR
                bottomLeftRadius: outerR
                topRightRadius: blankMouse.containsMouse ? outerR : innerR
                bottomRightRadius: blankMouse.containsMouse ? outerR : innerR
                color: blankMouse.pressed
                    ? Theme.statePress(root.tonalCard(1), Theme.primary)
                    : (blankMouse.containsMouse ? root.tonalCard(2) : root.tonalCard(1))
                border.width: (blankMouse.containsMouse || Theme.isOutlined) ? 1 : 0
                border.color: blankMouse.containsMouse ? Theme.alpha(Theme.primary, 0.55) : Theme.cardBorder
                scale: blankMouse.pressed ? 0.96 : 1.0

                Behavior on topRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on bottomRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        visible: !Theme.isTextIconSet
                        text: Theme.iconEyeOff
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.fontSizeSm
                        color: blankMouse.containsMouse ? Theme.primary : Theme.on_surface
                    }

                    Text {
                        text: "blank screen"
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.weight: Theme.fontWeightMedium
                        font.pixelSize: Theme.fontSizeXs
                        color: blankMouse.containsMouse ? Theme.primary : Theme.on_surface
                    }
                }

                MouseArea {
                    id: blankMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Settings.dispatchDpms("disable");
                        root.open = false;
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 38
                readonly property real outerR: root.isSharp ? 0 : Math.round(height / 2)
                readonly property real innerR: root.isSharp ? 0 : Math.min(outerR, Theme.connectedInnerRadius)
                topLeftRadius: lockNowMouse.containsMouse ? outerR : innerR
                bottomLeftRadius: lockNowMouse.containsMouse ? outerR : innerR
                topRightRadius: outerR
                bottomRightRadius: outerR
                color: lockNowMouse.pressed
                    ? Theme.statePress(root.tonalCard(1), Theme.primary)
                    : (lockNowMouse.containsMouse ? root.tonalCard(2) : root.tonalCard(1))
                border.width: (lockNowMouse.containsMouse || Theme.isOutlined) ? 1 : 0
                border.color: lockNowMouse.containsMouse ? Theme.alpha(Theme.primary, 0.55) : Theme.cardBorder
                scale: lockNowMouse.pressed ? 0.96 : 1.0

                Behavior on topLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        visible: !Theme.isTextIconSet
                        text: Theme.iconLock
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.fontSizeSm
                        color: lockNowMouse.containsMouse ? Theme.primary : Theme.on_surface
                    }

                    Text {
                        text: "lock now"
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.weight: Theme.fontWeightMedium
                        font.pixelSize: Theme.fontSizeXs
                        color: lockNowMouse.containsMouse ? Theme.primary : Theme.on_surface
                    }
                }

                MouseArea {
                    id: lockNowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Quickshell.execDetached(["qs", "ipc", "call", "lock", "lock"]);
                        root.open = false;
                    }
                }
            }
        }

        // Configurable automatic idle pipeline (dim -> lock -> dpms -> suspend)
        Rectangle {
            id: timeoutCard
            Layout.fillWidth: true
            implicitHeight: timeoutCol.implicitHeight + 20
            readonly property real outerR: root.isSharp ? 0 : Theme.radiusLg
            radius: outerR
            color: root.tonalCard(1)
            border.width: Theme.isOutlined ? 1 : 0
            border.color: Theme.cardBorder
            clip: true

            ColumnLayout {
                id: timeoutCol
                anchors.fill: parent
                anchors.margins: 10
                spacing: 8

                Item {
                    Layout.fillWidth: true
                    implicitHeight: Math.max(22, timeoutHeaderRow.implicitHeight)

                    RowLayout {
                        id: timeoutHeaderRow
                        anchors.fill: parent
                        spacing: 6

                        Text {
                            visible: !Theme.isTextIconSet
                            text: Theme.iconSliders
                            font.family: Theme.fontIcon
                            font.variableAxes: Theme.iconAxes
                            font.pixelSize: Theme.fontSizeXs
                            color: Theme.primary
                        }

                        Text {
                            text: "auto idle schedule"
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Theme.fontWeightBold
                            color: Theme.on_surface
                            Layout.fillWidth: true
                        }

                        Text {
                            text: root.showTimeouts ? "hide" : "edit"
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.weight: Theme.monoWeightMedium
                            font.pixelSize: 10
                            color: Theme.primary
                        }

                        Text {
                            visible: !Theme.isTextIconSet
                            text: Theme.iconChevronDown
                            font.family: Theme.fontIcon
                            font.variableAxes: Theme.iconAxes
                            font.pixelSize: Theme.fontSizeXs
                            color: Theme.primary
                            rotation: root.showTimeouts ? 180 : 0

                            Behavior on rotation {
                                NumberAnimation {
                                    duration: Theme.spatialFastDuration
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Theme.motionSpatialFast
                                }
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.showTimeouts = !root.showTimeouts
                    }
                }

                // summary strip when collapsed
                Text {
                    visible: !root.showTimeouts
                    Layout.fillWidth: true
                    text: [
                        "dim " + ((Settings?.idleDimEnabled ?? true) ? root.formatDurationShort(IdleService.scaledTimeout(Settings?.idleDimSeconds ?? 150, 10)) : "off"),
                        "lock " + ((Settings?.idleLockEnabled ?? true) ? root.formatDurationShort(IdleService.scaledTimeout(Settings?.idleLockSeconds ?? 300, 15)) : "off"),
                        "dpms " + ((Settings?.idleDpmsEnabled ?? true) ? root.formatDurationShort(IdleService.scaledTimeout(Settings?.idleDpmsSeconds ?? 330, 20)) : "off"),
                        "sleep " + ((Settings?.idleSuspendEnabled ?? true) ? root.formatDurationShort(IdleService.scaledTimeout(Settings?.idleSuspendSeconds ?? 600, 30)) : "off")
                    ].join(" · ") + (IdleService.onBattery && (Settings?.idleBatteryAware ?? true) ? " (bat)" : "")
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.weight: Theme.monoWeightRegular
                    font.pixelSize: 10
                    color: Theme.on_surface_variant
                    elide: Text.ElideRight
                }

                // battery auto-scaling pill (AC keeps full timers, battery tightens by configured factor)
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 28
                    readonly property bool batAware: Settings?.idleBatteryAware ?? true
                    readonly property real pillR: root.isSharp ? 0 : Math.round(height / 2)
                    readonly property real sqR: root.isSharp ? 0 : Math.min(pillR, 8)
                    radius: batAware ? sqR : pillR
                    color: mouseBatAware.containsMouse
                        ? Theme.stateHover(batAware ? Theme.primary_overlay : root.tonalCard(2), batAware ? Theme.primary : Theme.on_surface)
                        : (batAware ? Theme.primary_overlay : root.tonalCard(2))
                    border.width: (mouseBatAware.containsMouse || Theme.isOutlined) ? 1 : 0
                    border.color: batAware ? Theme.alpha(Theme.primary, 0.5) : Theme.widgetBorder

                    Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 6

                        Text {
                            text: {
                                let pct = Math.round((1.0 - (Settings?.idleBatteryScale ?? 0.5)) * 100);
                                let state = (Settings?.idleBatteryAware ?? true) ? (pct + "% faster") : "off";
                                return "on battery: " + state + (IdleService.onBattery && (Settings?.idleBatteryAware ?? true) ? " · active" : "");
                            }
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.pixelSize: 9
                            font.weight: Theme.monoWeightMedium
                            color: (Settings?.idleBatteryAware ?? true) ? Theme.primary : Theme.on_surface_variant
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }

                        Text {
                            text: (Settings?.idleBatteryAware ?? true) ? "on" : "off"
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.pixelSize: 9
                            font.weight: Theme.monoWeightBold
                            color: (Settings?.idleBatteryAware ?? true) ? Theme.primary : Theme.on_surface_variant
                        }
                    }

                    MouseArea {
                        id: mouseBatAware
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!Settings) return;
                            Settings.idleBatteryAware = !Settings.idleBatteryAware;
                            if (Settings.save) Settings.save();
                        }
                    }
                }

                Repeater {
                    model: root.showTimeouts ? [
                        { label: "dim screen",  enKey: "idleDimEnabled",     secKey: "idleDimSeconds",     step: 30, min: 30,  max: 900,  def: 150, effMin: 10 },
                        { label: "auto lock",   enKey: "idleLockEnabled",    secKey: "idleLockSeconds",    step: 60, min: 30,  max: 1800, def: 300, effMin: 15 },
                        { label: "screen off",  enKey: "idleDpmsEnabled",    secKey: "idleDpmsSeconds",    step: 60, min: 30,  max: 2400, def: 330, effMin: 20 },
                        { label: "auto sleep",  enKey: "idleSuspendEnabled", secKey: "idleSuspendSeconds", step: 60, min: 60,  max: 3600, def: 600, effMin: 30 }
                    ] : []

                    delegate: Rectangle {
                        id: idleRuleRow
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 34
                        readonly property bool isOn: Settings ? Boolean(Settings[modelData.enKey]) : true
                        readonly property int curSec: Settings ? (Settings[modelData.secKey] ?? modelData.def) : modelData.def
                        readonly property int effSec: IdleService.scaledTimeout(curSec, modelData.effMin)
                        radius: root.isSharp ? 0 : Math.min(Math.round(height / 2), Theme.innerRadius(timeoutCard.outerR, 10))
                        color: root.tonalCard(2)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 6
                            anchors.rightMargin: 6
                            spacing: 6

                            Rectangle {
                                height: 22
                                width: 38
                                radius: root.isSharp ? 0 : (idleRuleRow.isOn ? Math.min(Math.round(height / 2), 7) : Math.round(height / 2))
                                color: idleRuleRow.isOn ? Theme.primary : root.tonalCard(0)

                                Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                Text {
                                    anchors.centerIn: parent
                                    text: idleRuleRow.isOn ? "on" : "off"
                                    font.family: Theme.fontMono
                                    font.variableAxes: Theme.monoAxes
                                    font.pixelSize: 9
                                    font.weight: Theme.monoWeightBold
                                    color: idleRuleRow.isOn ? Theme.on_primary : Theme.on_surface_variant
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.toggleIdleSetting(idleRuleRow.modelData.enKey)
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: idleRuleRow.modelData.label + (idleRuleRow.isOn && idleRuleRow.effSec !== idleRuleRow.curSec ? (" (" + root.formatDurationShort(idleRuleRow.effSec) + " bat)") : "")
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.weight: Theme.fontWeightRegular
                                font.pixelSize: Theme.fontSizeXs
                                color: idleRuleRow.isOn ? Theme.on_surface : Theme.on_surface_disabled
                                elide: Text.ElideRight
                            }

                            IconButton {
                                icon: Theme.iconChevronLeft
                                iconSize: 10
                                implicitWidth: 22
                                implicitHeight: 22
                                tooltip: "-" + idleRuleRow.modelData.step + "s"
                                onClicked: root.stepIdleSetting(idleRuleRow.modelData.enKey, idleRuleRow.modelData.secKey, -idleRuleRow.modelData.step, idleRuleRow.modelData.min, idleRuleRow.modelData.max)
                            }

                            Text {
                                Layout.preferredWidth: 42
                                horizontalAlignment: Text.AlignHCenter
                                text: root.formatDurationShort(idleRuleRow.curSec)
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Theme.monoWeightBold
                                color: idleRuleRow.isOn ? Theme.primary : Theme.on_surface_disabled
                            }

                            IconButton {
                                icon: Theme.iconChevronRight
                                iconSize: 10
                                implicitWidth: 22
                                implicitHeight: 22
                                tooltip: "+" + idleRuleRow.modelData.step + "s"
                                onClicked: root.stepIdleSetting(idleRuleRow.modelData.enKey, idleRuleRow.modelData.secKey, idleRuleRow.modelData.step, idleRuleRow.modelData.min, idleRuleRow.modelData.max)
                            }
                        }
                    }
                }
            }
        }
    }
}
