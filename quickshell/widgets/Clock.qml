import QtQuick
import QtQuick.Layouts
import ".."
import "../controls"
import "../theme/confFormat.mjs" as ConfFmt
import Quickshell
import Quickshell.Io

BarPill {
    id: clockRoot

    readonly property int currentBarHeight: Theme?.barHeight ?? 48
    readonly property bool isSharp: (Theme?.widgetRadius ?? 8) <= 0
    readonly property real cardOuterR: isSharp ? 0 : Math.min(Theme.radiusLg, 16)
    readonly property real innerR: isSharp ? 0 : Theme.innerRadius(cardOuterR, 8)

    function pillR(h) {
        return clockRoot.isSharp ? 0 : Math.round(h / 2);
    }

    function surfaceTier(level) {
        if (Theme.isGlass) {
            if (level <= 1) return Theme.alpha(Theme.surface_container_low, 0.56);
            if (level === 2) return Theme.alpha(Theme.surface_container, 0.64);
            return Theme.alpha(Theme.surface_container_high, 0.74);
        }
        return Theme.tonalSurface(level);
    }

    active: calPopup.open
    hovered: clkMouse.containsMouse
    pressed: clkMouse.pressed

    implicitWidth: (Theme?.isVertical ?? false) ? pillSize : Math.max(pillSize, clockRow.implicitWidth + 24)
    implicitHeight: (Theme?.isVertical ?? false) ? Math.max(pillSize, clockRow.implicitHeight + 12) : pillSize
    visible: Settings?.showClock ?? true
    clip: true

    Behavior on implicitWidth { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
    Behavior on implicitHeight { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }

    property date now: new Date()
    readonly property int todayYear: now.getFullYear()
    readonly property int todayMonth: now.getMonth()
    readonly property int todayDate: now.getDate()

    property int selectedYear: todayYear
    property int selectedMonth: todayMonth // 0-11
    property int focusedDay: todayDate
    property int focusedMonth: todayMonth
    property int focusedYear: todayYear

    // weather telemetry via scripts/weather.py
    readonly property string weatherScript: decodeURIComponent(Qt.resolvedUrl("../scripts/weather.py").toString().replace(/^file:\/\//, ""))
    property bool weatherLoading: false
    property bool weatherOk: false
    property string weatherCity: ""
    property real weatherTempC: 0
    property real weatherTempF: 0
    property real weatherFeelsC: 0
    property real weatherFeelsF: 0
    property real weatherHighC: 0
    property real weatherHighF: 0
    property real weatherLowC: 0
    property real weatherLowF: 0
    property int weatherHumidity: 0
    property real weatherWindKmh: 0
    property int weatherCode: 0
    property string weatherCond: ""
    property bool weatherIsDay: true
    property string weatherError: ""
    property real _lastWeatherFetchMs: 0
    property bool editingCity: false

    function parseKv(text) {
        let raw = ConfFmt.parseFlatConf(text || "");
        let out = {};
        for (let k in raw) out[k] = ConfFmt.unescapeField(raw[k]);
        return out;
    }

    function refreshWeather(force) {
        if (!(Settings?.weatherEnabled ?? true)) return;
        let nowMs = Date.now();
        if (!force && weatherOk && (nowMs - _lastWeatherFetchMs) < 600000) return;
        if (weatherProc.running) {
            if (!force) return;
            weatherProc.running = false;
        }
        weatherLoading = true;
        let args = ["python3", weatherScript];
        if (force) args.push("--force");
        if (Settings?.weatherLocation && Settings.weatherLocation.trim() !== "") {
            args.push(Settings.weatherLocation.trim());
        }
        weatherProc.command = args;
        weatherProc.running = true;
    }

    Process {
        id: weatherProc
        stdout: StdioCollector {
            onStreamFinished: {
                clockRoot.weatherLoading = false;
                let kv = clockRoot.parseKv(text);
                if (kv.ok === "true") {
                    clockRoot.weatherOk = true;
                    clockRoot.weatherError = "";
                    clockRoot.weatherCity = kv.city || "local";
                    clockRoot.weatherTempC = parseFloat(kv.temp_c || "0") || 0;
                    clockRoot.weatherTempF = parseFloat(kv.temp_f || "0") || 0;
                    clockRoot.weatherFeelsC = parseFloat(kv.feels_c || "0") || 0;
                    clockRoot.weatherFeelsF = parseFloat(kv.feels_f || "0") || 0;
                    clockRoot.weatherHighC = parseFloat(kv.high_c || "0") || 0;
                    clockRoot.weatherHighF = parseFloat(kv.high_f || "0") || 0;
                    clockRoot.weatherLowC = parseFloat(kv.low_c || "0") || 0;
                    clockRoot.weatherLowF = parseFloat(kv.low_f || "0") || 0;
                    clockRoot.weatherHumidity = parseInt(kv.humidity || "0", 10) || 0;
                    clockRoot.weatherWindKmh = parseFloat(kv.wind_kmh || "0") || 0;
                    clockRoot.weatherCode = parseInt(kv.code || "0", 10) || 0;
                    clockRoot.weatherCond = kv.cond || "clear";
                    clockRoot.weatherIsDay = kv.is_day !== "false";
                    clockRoot._lastWeatherFetchMs = Date.now();
                } else {
                    clockRoot.weatherOk = false;
                    clockRoot.weatherError = kv.error || "weather unavailable";
                }
            }
        }
    }

    SystemClock {
        precision: SystemClock.Minutes
        onDateChanged: {
            if (!clockSecondTimer.running) clockRoot.now = date;
        }
    }

    Timer {
        id: clockSecondTimer
        interval: 1000
        running: Boolean(Settings?.clockShowSeconds ?? false) || calPopup.open
        repeat: true
        onTriggered: clockRoot.now = new Date()
    }

    Timer {
        interval: 900000
        running: Settings?.weatherEnabled ?? true
        repeat: true
        onTriggered: clockRoot.refreshWeather(false)
    }

    Component.onCompleted: {
        if (Settings?.weatherEnabled ?? true) refreshWeather(false);
    }

    function getDayOfYear(d) {
        let target = d || clockRoot.now;
        let start = new Date(target.getFullYear(), 0, 0);
        let diff = (target - start) + ((start.getTimezoneOffset() - target.getTimezoneOffset()) * 60 * 1000);
        return Math.floor(diff / 86400000);
    }

    function getSelectedDayHint() {
        let today = new Date(todayYear, todayMonth, todayDate);
        let sel = new Date(focusedYear, focusedMonth, focusedDay);
        let diffDays = Math.round((sel - today) / 86400000);
        if (diffDays === 0) return Math.round(((now.getHours() * 60 + now.getMinutes()) / 1440) * 100) + "% day elapsed";
        let label = Qt.formatDate(sel, "ddd, MMM d").toLowerCase();
        if (diffDays === 1) return label + " • tomorrow";
        if (diffDays === -1) return label + " • yesterday";
        return label + " • " + (diffDays > 0 ? ("in " + diffDays + "d") : (Math.abs(diffDays) + "d ago"));
    }

    function getClockMoodIcon(hrs) {
        if (!Theme) return "";
        if (hrs < 6) return Theme?.iconMoon ?? "\u263E";
        if (hrs < 12) return Theme?.iconCoffee ?? "\u2615";
        if (hrs < 18) return Theme?.iconSun ?? "\u2600";
        return Theme?.iconMusic ?? "\u266B";
    }

    Row {
        id: clockRow
        anchors.centerIn: parent
        spacing: 6

        Text {
            id: clockMoodText
            anchors.verticalCenter: parent.verticalCenter
            verticalAlignment: Text.AlignVCenter
            text: {
                if (Theme?.isVertical ?? false) return "";
                return clockRoot.getClockMoodIcon(clockRoot.now.getHours());
            }
            visible: text !== "" && !(Theme?.isVertical ?? false)
            font.family: Theme?.fontIcon ?? "sans-serif"
            font.variableAxes: Theme?.iconAxes ?? ({})
            font.pixelSize: Theme.isTextIconSet ? (Theme?.fontSizeXs ?? 10) : (Theme?.fontSizeSm ?? 12)
            color: calPopup.open ? Theme.primary : Theme.on_surface_variant
        }

        Text {
            id: timeText
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            lineHeight: (Theme?.isVertical ?? false) ? 0.9 : 1.0
            text: {
                let military = Settings?.clockMilitary ?? true;
                let is12 = (Settings?.clockFormat && /ap/i.test(Settings.clockFormat)) || !military;
                let showSec = Settings?.clockShowSeconds ?? (Settings?.clockFormat && /:ss/i.test(Settings.clockFormat));

                if (Theme?.isVertical ?? false) {
                    if (is12) {
                        let h = clockRoot.now.getHours() % 12;
                        if (h === 0) h = 12;
                        let m = clockRoot.now.getMinutes();
                        return ((h < 10 ? "0" : "") + h) + "\n" + ((m < 10 ? "0" : "") + m);
                    }
                    return Qt.formatDateTime(clockRoot.now, "HH\nmm");
                }

                let timeFmt = Settings?.clockFormat;
                if (!timeFmt || timeFmt.trim() === "") {
                    timeFmt = is12 ? (showSec ? "h:mm:ss ap" : "h:mm ap") : (showSec ? "HH:mm:ss" : "HH:mm");
                }
                let timeStr = Qt.formatDateTime(clockRoot.now, timeFmt).toLowerCase();
                let dateFmt = (Settings?.dateFormat && Settings.dateFormat !== "none") ? Settings.dateFormat : "";
                let showDate = (Settings?.showBarDate ?? false) && dateFmt !== "";
                let dateStr = showDate ? Qt.formatDateTime(clockRoot.now, dateFmt).toLowerCase() : "";
                return (dateStr !== "") ? (dateStr + "  " + timeStr) : timeStr;
            }
            font.family: Theme?.fontFamily ?? "sans-serif"
            font.variableAxes: Theme?.sansAxes ?? ({})
            font.features: ({ "tnum": 1 })
            font.pixelSize: (Theme?.isVertical ?? false) ? 10 : (Theme?.fontSizeMd ?? 14)
            font.weight: Theme?.fontWeightMedium ?? Font.Medium
            color: calPopup.open ? Theme.primary : Theme.on_surface
        }

        // compact weather temp pill on hover when loaded
        Text {
            visible: !(Theme?.isVertical ?? false) && clkMouse.containsMouse && clockRoot.weatherOk
            anchors.verticalCenter: parent.verticalCenter
            readonly property bool useF: (Settings?.weatherUnit || "F").toUpperCase() === "F"
            text: Math.round(useF ? clockRoot.weatherTempF : clockRoot.weatherTempC) + "°" + (useF ? "f" : "c")
            font.family: Theme?.fontMono ?? "monospace"
            font.variableAxes: Theme?.monoAxes ?? ({})
            font.features: ({ "tnum": 1 })
            font.pixelSize: Theme?.fontSizeXs ?? 10
            font.weight: Theme?.monoWeightBold ?? Font.Bold
            color: Theme.primary
        }

        Row {
            visible: !(Theme?.isVertical ?? false) && (typeof TimerService !== "undefined" && TimerService) && (TimerService.timerRunning || TimerService.timerPaused || TimerService.stopwatchRunning)
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            Text {
                id: timerBullet
                anchors.verticalCenter: parent.verticalCenter
                text: "•"
                font.pixelSize: Theme?.fontSizeSm ?? 12
                color: (typeof TimerService !== "undefined" && TimerService?.timerRunning && TimerService?.timerRemaining <= 30) ? Theme.error : Theme.primary
                SequentialAnimation on opacity {
                    loops: Animation.Infinite
                    running: typeof TimerService !== "undefined" && (TimerService?.timerRunning ?? false) && ((TimerService?.timerRemaining ?? 999) <= 30)
                    NumberAnimation { from: 1.0; to: 0.2; duration: 400; easing.type: Easing.InOutQuad }
                    NumberAnimation { from: 0.2; to: 1.0; duration: 400; easing.type: Easing.InOutQuad }
                    onRunningChanged: {
                        if (!running) timerBullet.opacity = 1.0;
                    }
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: {
                    if (typeof TimerService === "undefined" || !TimerService) return "";
                    if (TimerService.stopwatchRunning) return TimerService.stopwatchDisplay;
                    let prefix = TimerService.pomodoroActive ? (TimerService.pomodoroPhase === "focus" ? "p·" : "b·") : "";
                    return prefix + TimerService.timerDisplay;
                }
                font.family: Theme?.fontMono ?? "monospace"
                font.variableAxes: Theme?.monoAxes ?? ({})
                font.features: ({ "tnum": 1 })
                font.pixelSize: Theme?.fontSizeSm ?? 11
                font.weight: Theme?.monoWeightBold ?? Font.Bold
                color: (typeof TimerService !== "undefined" && TimerService?.timerRunning && TimerService?.timerRemaining <= 30) ? Theme.error : Theme.primary
            }
        }
    }

    function updatePopupPos() {
        let pt = clockRoot.mapToItem(null, 0, 0);
        if (pt) {
            calPopup.targetRelativeX = pt.x + (clockRoot.width / 2);
            calPopup.targetRelativeY = pt.y + (clockRoot.height / 2);
        }
    }

    HoverFlyoutHandler {
        popup: calPopup
        mouseArea: clkMouse
        updatePos: () => clockRoot.updatePopupPos()
    }

    MouseArea {
        id: clkMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: (mouse) => {
            if (mouse.button === Qt.LeftButton) {
                clockRoot.updatePopupPos();
                if (!calPopup.open) {
                    calPopup.pinned = true;
                    calPopup.open = true;
                } else if (!calPopup.pinned) {
                    calPopup.pinned = true;
                } else {
                    calPopup.pinned = false;
                    calPopup.open = false;
                }
                if (calPopup.open) {
                    clockRoot.selectedYear = clockRoot.todayYear;
                    clockRoot.selectedMonth = clockRoot.todayMonth;
                    clockRoot.focusedYear = clockRoot.todayYear;
                    clockRoot.focusedMonth = clockRoot.todayMonth;
                    clockRoot.focusedDay = clockRoot.todayDate;
                }
            } else if (mouse.button === Qt.RightButton) {
                if (Settings) {
                    Settings.showBarDate = !Settings.showBarDate;
                    if (Settings.showBarDate && (!Settings.dateFormat || Settings.dateFormat === "none")) {
                        Settings.dateFormat = "ddd, MMM d";
                    }
                }
            } else if (mouse.button === Qt.MiddleButton) {
                if (Settings) {
                    let curIs12 = (Settings?.clockFormat && /ap/i.test(Settings.clockFormat)) || (Settings?.clockMilitary === false);
                    let nextIs12 = !curIs12;
                    let showSec = Settings?.clockShowSeconds ?? (Settings?.clockFormat && /:ss/i.test(Settings.clockFormat));
                    Settings.clockMilitary = !nextIs12;
                    Settings.clockFormat = nextIs12 ? (showSec ? "h:mm:ss ap" : "h:mm ap") : (showSec ? "HH:mm:ss" : "HH:mm");
                }
            }
        }

        onWheel: (wheel) => {
            if (wheel.angleDelta.y === 0 || !Settings) return;
            const formats = ["ddd, MMM d", "MMM d, yyyy", "yyyy-MM-dd", "ddd, d MMM", "MM/dd"];
            let idx = formats.indexOf(Settings.dateFormat);
            if (idx === -1) idx = 0;
            idx = wheel.angleDelta.y > 0 ? ((idx + 1) % formats.length) : ((idx - 1 + formats.length) % formats.length);
            Settings.dateFormat = formats[idx];
            Settings.showBarDate = true;
        }
    }

    Connections {
        target: Settings
        function onRequestClockToggle() {
            clockRoot.updatePopupPos();
            calPopup.open = !calPopup.open;
            if (calPopup.open) {
                clockRoot.selectedYear = clockRoot.todayYear;
                clockRoot.selectedMonth = clockRoot.todayMonth;
                clockRoot.focusedYear = clockRoot.todayYear;
                clockRoot.focusedMonth = clockRoot.todayMonth;
                clockRoot.focusedDay = clockRoot.todayDate;
            }
        }
        function onRequestClockOpen() {
            clockRoot.updatePopupPos();
            calPopup.open = true;
            clockRoot.selectedYear = clockRoot.todayYear;
            clockRoot.selectedMonth = clockRoot.todayMonth;
            clockRoot.focusedYear = clockRoot.todayYear;
            clockRoot.focusedMonth = clockRoot.todayMonth;
            clockRoot.focusedDay = clockRoot.todayDate;
        }
        function onRequestClockClose() { calPopup.open = false; }
        function onWeatherLocationChanged() { clockRoot.refreshWeather(true); }
    }

    PopupPanel {
        id: calPopup
        wantsFocus: true
        cardWidth: 386
        cardHeight: Math.max(Theme?.popupMinHeight ?? 300, Math.min(Theme?.popupMaxHeight ?? 680, calContentLayout.implicitHeight + ((Theme?.popupPadding ?? 16) * 2)))
        targetRelativeX: {
            let pt = clockRoot.mapToItem(null, 0, 0);
            return pt ? (pt.x + (clockRoot.width / 2)) : (clockRoot.x + (clockRoot.width / 2));
        }
        targetRelativeY: {
            let pt = clockRoot.mapToItem(null, 0, 0);
            return pt ? (pt.y + (clockRoot.height / 2)) : (clockRoot.y + (clockRoot.height / 2));
        }
        property string activeTab: "calendar"
        onOpenChanged: {
            if (open) {
                activeTab = "calendar";
                clockRoot.editingCity = false;
                clockRoot.refreshWeather(false);
            }
        }

        content: ColumnLayout {
            id: calContentLayout
            anchors.fill: parent
            spacing: 10

            // Connected Expressive Mode Pills
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                ConnectedButtonGroup {
                    Layout.fillWidth: true
                    fillWidth: true
                    accentSelected: true
                    buttonHeight: 32
                    model: [
                        { value: "calendar", label: "calendar", icon: Theme.isTextIconSet ? "" : Theme.iconCalendar },
                        { value: "timer", label: "timer & pomo", icon: Theme.isTextIconSet ? "" : Theme.iconClock }
                    ]
                    currentValue: calPopup.activeTab
                    onSelected: (val) => calPopup.activeTab = val
                }

                IconButton {
                    icon: Theme?.iconClose ?? "✕"
                    iconSize: Theme?.fontSizeSm ?? 12
                    implicitWidth: 32
                    implicitHeight: 32
                    tooltip: "close"
                    onClicked: calPopup.open = false
                }
            }

            // ================= CALENDAR + WEATHER TAB =================
            ColumnLayout {
                id: calendarSection
                Layout.fillWidth: true
                spacing: 10
                visible: calPopup.activeTab === "calendar"

                // Expressive Hero Date & Live Clock Card
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: heroClockRow.implicitHeight + 28
                    radius: clockRoot.cardOuterR
                    color: clockRoot.surfaceTier(1)
                    border.color: Theme.isOutlined ? Theme.cardBorder : "transparent"
                    border.width: Theme.isOutlined ? 1 : 0

                    RowLayout {
                        id: heroClockRow
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 14
                        spacing: 12

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            Text {
                                text: {
                                    let is12 = (Settings?.clockFormat && /ap/i.test(Settings.clockFormat)) || (Settings?.clockMilitary === false);
                                    return Qt.formatDateTime(clockRoot.now, is12 ? "h:mm:ss ap" : "HH:mm:ss").toLowerCase();
                                }
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.features: ({ "tnum": 1 })
                                font.pixelSize: Math.round(24 * Theme.fontScale)
                                font.weight: Theme.monoWeightBold
                                color: Theme.primary
                            }

                            Text {
                                text: {
                                    let dFmt = (Settings?.dateFormat && Settings.dateFormat !== "none" && Settings.dateFormat !== "")
                                        ? Settings.dateFormat
                                        : "dddd, MMMM d, yyyy";
                                    return Qt.formatDateTime(clockRoot.now, dFmt).toLowerCase();
                                }
                                font.family: Theme.fontDisplay
                                font.variableAxes: Theme.displayAxes
                                font.pixelSize: Theme.fontSizeSm
                                font.weight: Theme.fontWeightDemiBold
                                color: Theme.on_surface
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }

                        Rectangle {
                            Layout.alignment: Qt.AlignVCenter
                            implicitWidth: doyCol.implicitWidth + 18
                            implicitHeight: doyCol.implicitHeight + 12
                            radius: clockRoot.isSharp ? 0 : Theme.innerRadius(clockRoot.cardOuterR, 6)
                            color: clockRoot.surfaceTier(2)

                            ColumnLayout {
                                id: doyCol
                                anchors.centerIn: parent
                                spacing: 0

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: "day " + clockRoot.getDayOfYear(clockRoot.now)
                                    font.family: Theme.fontMono
                                    font.variableAxes: Theme.monoAxes
                                    font.features: ({ "tnum": 1 })
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Theme.monoWeightBold
                                    color: Theme.primary
                                }

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: String(clockRoot.now.getFullYear())
                                    font.family: Theme.fontMono
                                    font.variableAxes: Theme.monoAxes
                                    font.features: ({ "tnum": 1 })
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.on_surface_variant
                                }
                            }
                        }
                    }
                }

                // Weather Card (tonal, borderless at rest)
                Rectangle {
                    visible: Settings?.weatherEnabled ?? true
                    Layout.fillWidth: true
                    implicitHeight: weatherCol.implicitHeight + 20
                    radius: clockRoot.cardOuterR
                    color: clockRoot.surfaceTier(1)
                    border.color: Theme.isOutlined ? Theme.cardBorder : "transparent"
                    border.width: Theme.isOutlined ? 1 : 0

                    ColumnLayout {
                        id: weatherCol
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10
                            visible: !clockRoot.editingCity

                            Rectangle {
                                Layout.preferredWidth: 34
                                Layout.preferredHeight: 34
                                radius: clockRoot.pillR(height)
                                color: Theme.primary_overlay

                                Text {
                                    anchors.centerIn: parent
                                    text: clockRoot.weatherIsDay ? Theme.iconSun : Theme.iconMoon
                                    font.family: Theme.fontIcon
                                    font.variableAxes: Theme.iconAxes
                                    font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeMd
                                    color: Theme.primary
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                Text {
                                    readonly property bool useF: (Settings?.weatherUnit || "F").toUpperCase() === "F"
                                    text: clockRoot.weatherOk
                                        ? (Math.round(useF ? clockRoot.weatherTempF : clockRoot.weatherTempC) + "°" + (useF ? "f" : "c") + "  •  " + clockRoot.weatherCond.toLowerCase())
                                        : (clockRoot.weatherLoading ? "fetching weather..." : (clockRoot.weatherError || "weather offline"))
                                    textFormat: Text.PlainText
                                    font.family: Theme.fontFamily
                                    font.variableAxes: Theme.sansAxes
                                    font.features: ({ "tnum": 1 })
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Theme.fontWeightBold
                                    color: Theme.on_surface
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                Text {
                                    visible: clockRoot.weatherOk
                                    readonly property bool useF: (Settings?.weatherUnit || "F").toUpperCase() === "F"
                                    text: {
                                        let fl = Math.round(useF ? clockRoot.weatherFeelsF : clockRoot.weatherFeelsC);
                                        let hi = Math.round(useF ? clockRoot.weatherHighF : clockRoot.weatherHighC);
                                        let lo = Math.round(useF ? clockRoot.weatherLowF : clockRoot.weatherLowC);
                                        return clockRoot.weatherCity.toLowerCase() + " • feels " + fl + "° • h " + hi + "° / l " + lo + "° • " + clockRoot.weatherHumidity + "% rh";
                                    }
                                    textFormat: Text.PlainText
                                    font.family: Theme.fontMono
                                    font.variableAxes: Theme.monoAxes
                                    font.features: ({ "tnum": 1 })
                                    font.pixelSize: 10
                                    color: Theme.on_surface_variant
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }

                            Rectangle {
                                Layout.preferredHeight: 24
                                implicitWidth: 32
                                radius: clockRoot.pillR(24)
                                color: unitMouse.containsMouse ? Theme.primary_overlay : clockRoot.surfaceTier(2)
                                border.color: Theme.isOutlined ? Theme.widgetBorder : "transparent"
                                border.width: Theme.isOutlined ? 1 : 0

                                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "°" + (Settings?.weatherUnit || "F").toLowerCase()
                                    font.family: Theme.fontMono
                                    font.variableAxes: Theme.monoAxes
                                    font.pixelSize: 10
                                    font.weight: Theme.monoWeightBold
                                    color: Theme.primary
                                }

                                MouseArea {
                                    id: unitMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (!Settings) return;
                                        Settings.weatherUnit = (Settings.weatherUnit || "F").toUpperCase() === "F" ? "C" : "F";
                                    }
                                }
                            }

                            IconButton {
                                icon: Theme.iconEdit
                                iconSize: 11
                                implicitWidth: 24
                                implicitHeight: 24
                                tooltip: "set weather city"
                                onClicked: {
                                    cityInput.text = Settings?.weatherLocation || "";
                                    clockRoot.editingCity = true;
                                    cityInput.forceActiveFocus();
                                }
                            }

                            IconButton {
                                icon: Theme.iconRefresh
                                iconSize: 11
                                implicitWidth: 24
                                implicitHeight: 24
                                tooltip: "refresh weather"
                                onClicked: clockRoot.refreshWeather(true)
                            }
                        }

                        RowLayout {
                            visible: clockRoot.editingCity
                            Layout.fillWidth: true
                            spacing: 6

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 30
                                radius: clockRoot.pillR(30)
                                color: clockRoot.surfaceTier(2)
                                border.color: cityInput.activeFocus ? Theme.primary : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                                border.width: (cityInput.activeFocus || Theme.isOutlined) ? 1 : 0

                                TextInput {
                                    id: cityInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    verticalAlignment: TextInput.AlignVCenter
                                    font.family: Theme.fontFamily
                                    font.variableAxes: Theme.sansAxes
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.on_surface
                                    selectByMouse: true

                                    Text {
                                        anchors.fill: parent
                                        verticalAlignment: Text.AlignVCenter
                                        text: "city name (blank for auto ip)..."
                                        font: parent.font
                                        color: Theme.on_surface_disabled
                                        visible: parent.text === ""
                                    }

                                    onAccepted: {
                                        if (Settings) Settings.weatherLocation = text.trim();
                                        clockRoot.editingCity = false;
                                        clockRoot.refreshWeather(true);
                                    }
                                }
                            }

                            IconButton {
                                icon: Theme.iconCheck
                                iconSize: 11
                                implicitWidth: 26
                                implicitHeight: 26
                                onClicked: {
                                    if (Settings) Settings.weatherLocation = cityInput.text.trim();
                                    clockRoot.editingCity = false;
                                    clockRoot.refreshWeather(true);
                                }
                            }

                            IconButton {
                                icon: Theme.iconClose
                                iconSize: 11
                                implicitWidth: 26
                                implicitHeight: 26
                                onClicked: clockRoot.editingCity = false
                            }
                        }
                    }
                }

                // Tonal Calendar Sheet
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: calGridCol.implicitHeight + 24
                    radius: clockRoot.cardOuterR
                    color: clockRoot.surfaceTier(1)
                    border.color: Theme.isOutlined ? Theme.cardBorder : "transparent"
                    border.width: Theme.isOutlined ? 1 : 0

                    ColumnLayout {
                        id: calGridCol
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 8

                        // Month Navigation Bar
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            Text {
                                id: monthTitle
                                text: Qt.formatDate(new Date(clockRoot.selectedYear, clockRoot.selectedMonth, 1), "MMMM yyyy").toLowerCase()
                                font.family: Theme.fontDisplay
                                font.variableAxes: Theme.displayAxes
                                font.pixelSize: Theme.fontSizeMd
                                font.weight: Theme.fontWeightBold
                                color: Theme.primary
                            }

                            Item { Layout.fillWidth: true }

                            Row {
                                spacing: Theme.connectedGap

                                Repeater {
                                    model: [
                                        { id: "prev", icon: Theme?.iconChevronLeft ?? "◀" },
                                        { id: "today", icon: Theme?.iconClock ?? "\uEFD6" },
                                        { id: "next", icon: Theme?.iconChevronRight ?? "▶" }
                                    ]

                                    delegate: Rectangle {
                                        required property var modelData
                                        required property int index
                                        readonly property real outerR: clockRoot.pillR(26)
                                        readonly property real seamR: clockRoot.isSharp ? 0 : Math.min(outerR, 5)
                                        readonly property real lR: (index === 0 || navM.pressed) ? outerR : seamR
                                        readonly property real rR: (index === 2 || navM.pressed) ? outerR : seamR

                                        width: 28
                                        height: 26
                                        topLeftRadius: lR
                                        bottomLeftRadius: lR
                                        topRightRadius: rR
                                        bottomRightRadius: rR
                                        color: navM.pressed ? Theme.primary : (navM.containsMouse ? Theme.primary_overlay : clockRoot.surfaceTier(2))

                                        Behavior on topLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                        Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                        Behavior on topRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                        Behavior on bottomRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: modelData.icon
                                            font.family: Theme.fontIcon
                                            font.variableAxes: Theme.iconAxes
                                            font.pixelSize: Theme.isTextIconSet ? 9 : Theme.fontSizeXs
                                            color: navM.pressed ? Theme.on_primary : (navM.containsMouse ? Theme.primary : Theme.on_surface_variant)
                                        }

                                        MouseArea {
                                            id: navM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (modelData.id === "prev") {
                                                    if (clockRoot.selectedMonth === 0) { clockRoot.selectedMonth = 11; clockRoot.selectedYear--; }
                                                    else clockRoot.selectedMonth--;
                                                } else if (modelData.id === "next") {
                                                    if (clockRoot.selectedMonth === 11) { clockRoot.selectedMonth = 0; clockRoot.selectedYear++; }
                                                    else clockRoot.selectedMonth++;
                                                } else {
                                                    clockRoot.selectedYear = clockRoot.todayYear;
                                                    clockRoot.selectedMonth = clockRoot.todayMonth;
                                                    clockRoot.focusedYear = clockRoot.todayYear;
                                                    clockRoot.focusedMonth = clockRoot.todayMonth;
                                                    clockRoot.focusedDay = clockRoot.todayDate;
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Days of Week Headers
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            Repeater {
                                model: ["mo", "tu", "we", "th", "fr", "sa", "su"]

                                delegate: Item {
                                    required property string modelData
                                    required property int index
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1
                                    Layout.preferredHeight: 20

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData
                                        font.family: Theme.fontMono
                                        font.variableAxes: Theme.monoAxes
                                        font.pixelSize: 10
                                        font.weight: Theme.monoWeightBold
                                        color: (index >= 5) ? Theme.primary : Theme.on_surface_variant
                                    }
                                }
                            }
                        }

                        // Interactive Calendar Grid
                        GridLayout {
                            Layout.fillWidth: true
                            columns: 7
                            rowSpacing: 4
                            columnSpacing: 4

                            Repeater {
                                model: {
                                    let y = clockRoot.selectedYear;
                                    let m = clockRoot.selectedMonth;
                                    let firstDay = new Date(y, m, 1).getDay();
                                    let offset = (firstDay === 0) ? 6 : firstDay - 1;
                                    let daysInMonth = new Date(y, m + 1, 0).getDate();
                                    let prevDaysInMonth = new Date(y, m, 0).getDate();
                                    let cells = [];

                                    for (let i = offset - 1; i >= 0; i--) {
                                        cells.push({ day: prevDaysInMonth - i, currentMonth: false, isToday: false });
                                    }
                                    for (let d = 1; d <= daysInMonth; d++) {
                                        let isToday = (y === clockRoot.todayYear && m === clockRoot.todayMonth && d === clockRoot.todayDate);
                                        cells.push({ day: d, currentMonth: true, isToday: isToday });
                                    }
                                    let totalCells = (cells.length > 35) ? 42 : 35;
                                    let nextDay = 1;
                                    while (cells.length < totalCells) {
                                        cells.push({ day: nextDay++, currentMonth: false, isToday: false });
                                    }
                                    return cells;
                                }

                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool isTodayActive: modelData.currentMonth && modelData.isToday
                                    readonly property bool isSelected: modelData.currentMonth
                                        && clockRoot.focusedYear === clockRoot.selectedYear
                                        && clockRoot.focusedMonth === clockRoot.selectedMonth
                                        && clockRoot.focusedDay === modelData.day
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1
                                    Layout.preferredHeight: 30
                                    radius: clockRoot.isSharp ? 0 : (isTodayActive ? Math.round(height / 2) : (isSelected ? 9 : Math.min(8, clockRoot.innerR)))
                                    color: isTodayActive
                                        ? Theme.primary
                                        : (isSelected ? Theme.primary_overlay : (dayMouse.containsMouse ? clockRoot.surfaceTier(3) : "transparent"))

                                    border.color: isSelected && !isTodayActive ? Theme.primary : "transparent"
                                    border.width: (isSelected && !isTodayActive) ? 1 : 0
                                    scale: dayMouse.pressed ? 0.90 : 1.0

                                    Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                    Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.day
                                        font.family: Theme.fontMono
                                        font.variableAxes: Theme.monoAxes
                                        font.features: ({ "tnum": 1 })
                                        font.pixelSize: 11
                                        font.weight: (isTodayActive || isSelected) ? Theme.monoWeightBold : Theme.monoWeightRegular
                                        color: isTodayActive
                                            ? Theme.on_primary
                                            : (isSelected ? Theme.primary : (modelData.currentMonth ? Theme.on_surface : Theme.on_surface_disabled))
                                    }

                                    MouseArea {
                                        id: dayMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (!modelData.currentMonth) {
                                                if (modelData.day > 15) {
                                                    if (clockRoot.selectedMonth === 0) {
                                                        clockRoot.selectedMonth = 11;
                                                        clockRoot.selectedYear--;
                                                    } else {
                                                        clockRoot.selectedMonth--;
                                                    }
                                                } else {
                                                    if (clockRoot.selectedMonth === 11) {
                                                        clockRoot.selectedMonth = 0;
                                                        clockRoot.selectedYear++;
                                                    } else {
                                                        clockRoot.selectedMonth++;
                                                    }
                                                }
                                            }
                                            clockRoot.focusedYear = clockRoot.selectedYear;
                                            clockRoot.focusedMonth = clockRoot.selectedMonth;
                                            clockRoot.focusedDay = modelData.day;
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Footer: gapped day-elapsed progress bar + offset hint + notes shortcut pill
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 6
                        readonly property real frac: Math.min(1.0, Math.max(0.0, ((clockRoot.now.getHours() * 60 + clockRoot.now.getMinutes()) / 1440)))
                        readonly property real activeW: Math.max(0, width * frac)

                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: parent.activeW
                            radius: clockRoot.pillR(height)
                            color: Theme.primary
                            Behavior on width { NumberAnimation { duration: Theme.spatialDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialDefault } }
                        }

                        Rectangle {
                            readonly property real startX: parent.activeW > 0 ? Math.min(parent.width, parent.activeW + 4) : 0
                            x: startX
                            width: Math.max(0, parent.width - startX)
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            radius: clockRoot.pillR(height)
                            color: clockRoot.surfaceTier(3)
                        }
                    }

                    Text {
                        text: clockRoot.getSelectedDayHint()
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.features: ({ "tnum": 1 })
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.on_surface_variant
                    }

                    Rectangle {
                        Layout.preferredHeight: 22
                        implicitWidth: noteLinkTxt.implicitWidth + 14
                        radius: clockRoot.pillR(22)
                        color: noteLinkMouse.containsMouse ? Theme.primary_overlay : clockRoot.surfaceTier(2)
                        border.color: Theme.isOutlined ? Theme.widgetBorder : "transparent"
                        border.width: Theme.isOutlined ? 1 : 0

                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        Text {
                            id: noteLinkTxt
                            anchors.centerIn: parent
                            text: "notes"
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Theme.monoWeightBold
                            color: Theme.primary
                        }

                        MouseArea {
                            id: noteLinkMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                calPopup.open = false;
                                if (Settings?.requestQuickNotesOpen) Settings.requestQuickNotesOpen();
                            }
                        }
                    }
                }
            }

            // ================= TIMER, POMODORO & STOPWATCH TAB =================
            ColumnLayout {
                id: timerSection
                Layout.fillWidth: true
                spacing: 10
                visible: calPopup.activeTab === "timer"
                property bool showStopwatch: typeof TimerService !== "undefined" && Boolean(TimerService?.stopwatchRunning)
                readonly property bool isRunningNow: typeof TimerService !== "undefined" && Boolean(timerSection.showStopwatch ? TimerService?.stopwatchRunning : TimerService?.timerRunning)
                readonly property bool isUrgentNow: !timerSection.showStopwatch && typeof TimerService !== "undefined" && Boolean(TimerService?.timerRunning) && (TimerService?.timerRemaining ?? 999) <= 30

                // Focal Readout Card
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: timerInnerLayout.implicitHeight + 28
                    radius: clockRoot.cardOuterR
                    color: timerSection.isUrgentNow
                        ? Theme.blend(clockRoot.surfaceTier(1), Theme.error, 0.14)
                        : clockRoot.surfaceTier(1)
                    border.color: (typeof TimerService !== "undefined" && TimerService?.pomodoroActive)
                        ? Theme.primary
                        : (timerSection.isUrgentNow ? Theme.error : (Theme.isOutlined ? Theme.cardBorder : "transparent"))
                    border.width: ((typeof TimerService !== "undefined" && TimerService?.pomodoroActive) || timerSection.isUrgentNow || Theme.isOutlined) ? 1 : 0

                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                    ColumnLayout {
                        id: timerInnerLayout
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 14

                        // Mode Switcher: Timer vs Stopwatch (Connected Pills)
                        ConnectedButtonGroup {
                            Layout.fillWidth: true
                            fillWidth: true
                            buttonHeight: 28
                            model: [
                                { value: false, label: "countdown" },
                                { value: true, label: "stopwatch" }
                            ]
                            currentValue: timerSection.showStopwatch
                            onSelected: (val) => timerSection.showStopwatch = val
                        }

                        // Pomodoro phase banner when active
                        RowLayout {
                            Layout.fillWidth: true
                            visible: typeof TimerService !== "undefined" && TimerService?.pomodoroActive

                            Rectangle {
                                Layout.preferredHeight: 22
                                implicitWidth: pomoBannerTxt.implicitWidth + 14
                                radius: clockRoot.pillR(22)
                                color: Theme.primary_overlay

                                Text {
                                    id: pomoBannerTxt
                                    anchors.centerIn: parent
                                    text: TimerService?.pomodoroPhase === "break" ? "pomodoro break" : "pomodoro focus"
                                    font.family: Theme.fontDisplay
                                    font.variableAxes: Theme.displayAxes
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Theme.fontWeightBold
                                    color: Theme.primary
                                }
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                text: "cycle #" + ((TimerService?.pomodoroCycles ?? 0) + 1)
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.features: ({ "tnum": 1 })
                                font.pixelSize: 10
                                font.weight: Theme.monoWeightBold
                                color: Theme.on_surface_variant
                            }
                        }

                        // Giant Digital Readout with Tabular Numerals
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: {
                                if (typeof TimerService === "undefined" || !TimerService) return "00:00";
                                if (timerSection.showStopwatch) return TimerService.stopwatchDisplay;
                                return TimerService.timerDisplay;
                            }
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.features: ({ "tnum": 1 })
                            font.pixelSize: Math.round(48 * Theme.fontScale)
                            font.weight: Theme.monoWeightBold
                            color: timerSection.isUrgentNow ? Theme.error : Theme.primary

                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                        }

                        // Gapped M3 Expressive Timer Progress Bar
                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 8
                            visible: !timerSection.showStopwatch && typeof TimerService !== "undefined" && (TimerService?.timerRunning || TimerService?.timerPaused)
                            readonly property real frac: Math.max(0, Math.min(1, TimerService?.timerProgress ?? 0))
                            readonly property real activeW: width * frac

                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: parent.activeW
                                radius: clockRoot.pillR(height)
                                color: timerSection.isUrgentNow ? Theme.error : Theme.primary
                                Behavior on width { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                            }

                            Rectangle {
                                readonly property real startX: parent.activeW > 0 ? Math.min(parent.width, parent.activeW + 5) : 0
                                x: startX
                                width: Math.max(0, parent.width - startX)
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                radius: clockRoot.pillR(height)
                                color: clockRoot.surfaceTier(3)
                            }
                        }

                        // Quick Preset Connected Strip (+30s, +1m, +5m, +15m, +25m)
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Theme.connectedGap

                            Repeater {
                                model: [
                                    { label: "+30s", sec: 30 },
                                    { label: "+1m", sec: 60 },
                                    { label: "+5m", sec: 300 },
                                    { label: "+15m", sec: 900 },
                                    { label: "+25m", sec: 1500 }
                                ]
                                delegate: Rectangle {
                                    required property var modelData
                                    required property int index
                                    readonly property real outerR: clockRoot.pillR(32)
                                    readonly property real seamR: clockRoot.isSharp ? 0 : Math.min(outerR, 6)
                                    readonly property real lR: (index === 0 || pChipMouse.pressed) ? outerR : seamR
                                    readonly property real rR: (index === 4 || pChipMouse.pressed) ? outerR : seamR

                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 32
                                    topLeftRadius: lR
                                    bottomLeftRadius: lR
                                    topRightRadius: rR
                                    bottomRightRadius: rR
                                    color: pChipMouse.pressed
                                        ? Theme.primary
                                        : (pChipMouse.containsMouse ? Theme.primary_overlay : clockRoot.surfaceTier(2))
                                    border.color: Theme.isOutlined ? Theme.widgetBorder : "transparent"
                                    border.width: Theme.isOutlined ? 1 : 0

                                    Behavior on topLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                    Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                    Behavior on topRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                    Behavior on bottomRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.label
                                        font.family: Theme.fontMono
                                        font.variableAxes: Theme.monoAxes
                                        font.features: ({ "tnum": 1 })
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.monoWeightBold
                                        color: pChipMouse.pressed ? Theme.on_primary : (pChipMouse.containsMouse ? Theme.primary : Theme.on_surface)
                                    }
                                    MouseArea {
                                        id: pChipMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            timerSection.showStopwatch = false;
                                            TimerService?.addTimerSeconds(modelData.sec);
                                        }
                                    }
                                }
                            }
                        }

                        // Custom duration input + Pomodoro toggle
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 32
                                radius: clockRoot.pillR(32)
                                color: customMinInput.activeFocus ? clockRoot.surfaceTier(3) : clockRoot.surfaceTier(2)
                                border.color: customMinInput.activeFocus ? Theme.primary : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                                border.width: (customMinInput.activeFocus || Theme.isOutlined) ? 1 : 0

                                TextInput {
                                    id: customMinInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    verticalAlignment: TextInput.AlignVCenter
                                    font.family: Theme.fontMono
                                    font.variableAxes: Theme.monoAxes
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.on_surface
                                    selectByMouse: true

                                    Text {
                                        anchors.fill: parent
                                        verticalAlignment: Text.AlignVCenter
                                        text: "custom mins (or mm:ss)..."
                                        font: parent.font
                                        color: Theme.on_surface_disabled
                                        visible: parent.text === ""
                                    }

                                    onAccepted: {
                                        let raw = text.trim();
                                        let sec = 0;
                                        if (raw.indexOf(":") !== -1) {
                                            let p = raw.split(":");
                                            sec = (parseInt(p[0], 10) || 0) * 60 + (parseInt(p[1], 10) || 0);
                                        } else {
                                            sec = Math.round((parseFloat(raw) || 0) * 60);
                                        }
                                        if (sec > 0) {
                                            TimerService?.startTimer(sec);
                                            text = "";
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                readonly property bool pomoOn: Boolean(TimerService?.pomodoroActive ?? false)
                                Layout.preferredHeight: 32
                                implicitWidth: pomoTxt.implicitWidth + (pomoOn ? 20 : 16)
                                radius: clockRoot.isSharp ? 0 : (pomoOn ? 10 : 16)
                                color: pomoOn ? Theme.primary : (pomoMouse.containsMouse ? clockRoot.surfaceTier(3) : clockRoot.surfaceTier(2))
                                border.color: Theme.isOutlined ? (pomoOn ? Theme.primary : Theme.widgetBorder) : "transparent"
                                border.width: Theme.isOutlined ? 1 : 0

                                Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                Behavior on implicitWidth { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                Text {
                                    id: pomoTxt
                                    anchors.centerIn: parent
                                    text: parent.pomoOn
                                        ? "stop pomo"
                                        : ("pomo " + (Settings?.pomodoroFocusMin ?? 25) + "/" + (Settings?.pomodoroBreakMin ?? 5))
                                    font.family: Theme.fontMono
                                    font.variableAxes: Theme.monoAxes
                                    font.pixelSize: 10
                                    font.weight: Theme.monoWeightBold
                                    color: parent.pomoOn ? Theme.on_primary : Theme.primary
                                }

                                MouseArea {
                                    id: pomoMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (TimerService?.pomodoroActive) TimerService.stopPomodoro();
                                        else TimerService?.startPomodoro(Settings?.pomodoroFocusMin ?? 25, Settings?.pomodoroBreakMin ?? 5);
                                    }
                                }
                            }
                        }

                        // Expressive Start / Pause / Reset Transport Pair
                        RowLayout {
                            Layout.alignment: Qt.AlignHCenter
                            spacing: 8

                            Rectangle {
                                Layout.preferredWidth: timerSection.isRunningNow ? 140 : 120
                                Layout.preferredHeight: 42
                                radius: clockRoot.isSharp ? 0 : (timerSection.isRunningNow ? 12 : 21)
                                color: timerSection.isRunningNow ? Theme.error : Theme.primary
                                scale: startMouse.pressed ? 0.94 : 1.0

                                Behavior on Layout.preferredWidth { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                RowLayout {
                                    anchors.centerIn: parent
                                    spacing: 6
                                    Text {
                                        text: timerSection.isRunningNow ? (Theme?.iconPause ?? "\uE034") : (Theme?.iconPlay ?? "\uE037")
                                        font.family: Theme.fontIcon
                                        font.variableAxes: Theme.iconAxes
                                        font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
                                        color: timerSection.isRunningNow ? Theme.on_error : Theme.on_primary
                                    }
                                    Text {
                                        text: timerSection.isRunningNow ? "pause" : "start"
                                        font.family: Theme.fontSans
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeSm
                                        font.weight: Theme.fontWeightBold
                                        color: timerSection.isRunningNow ? Theme.on_error : Theme.on_primary
                                    }
                                }

                                MouseArea {
                                    id: startMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (typeof TimerService === "undefined" || !TimerService) return;
                                        if (timerSection.showStopwatch) TimerService.toggleStopwatch();
                                        else TimerService.toggleTimer();
                                    }
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: timerSection.isRunningNow ? 86 : 96
                                Layout.preferredHeight: 42
                                radius: clockRoot.pillR(height)
                                color: resetMouse.containsMouse ? clockRoot.surfaceTier(3) : clockRoot.surfaceTier(2)
                                border.color: Theme.isOutlined ? Theme.widgetBorder : "transparent"
                                border.width: Theme.isOutlined ? 1 : 0
                                scale: resetMouse.pressed ? 0.94 : 1.0

                                Behavior on Layout.preferredWidth { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "reset"
                                    font.family: Theme.fontSans
                                    font.variableAxes: Theme.sansAxes
                                    font.pixelSize: Theme.fontSizeSm
                                    font.weight: Theme.fontWeightMedium
                                    color: Theme.on_surface
                                }

                                MouseArea {
                                    id: resetMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (typeof TimerService === "undefined" || !TimerService) return;
                                        if (timerSection.showStopwatch) TimerService.resetStopwatch();
                                        else TimerService.resetTimer();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
