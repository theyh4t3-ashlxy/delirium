import QtQuick
import QtQuick.Layouts
import ".."
import "../controls"
import Quickshell
import Quickshell.Widgets
import Quickshell.Hyprland
import Quickshell.Services.Notifications

BarPill {
    id: root

    readonly property int notifCount: NotificationService?.trackedNotifications?.values?.length ?? NotificationService?.trackedNotifications?.count ?? 0
    readonly property bool isDnd: Settings?.dnd ?? false
    readonly property int dndSec: NotificationService?.dndRemainingSec ?? 0

    property string searchQuery: ""
    property string activeAppFilter: ""
    property bool showDndTimers: false
    property bool showNotifSettings: false

    readonly property bool isSharp: Theme.widgetRadius <= 0
    readonly property real cardOuterR: isSharp ? 0 : Math.min(Theme.radiusLg, 16)
    readonly property real groupInnerR: isSharp ? 0 : Math.max(2, Math.min(6, Theme.connectedInnerRadius))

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

    readonly property var rawNotifs: NotificationService?.trackedNotifications?.values ? [...NotificationService.trackedNotifications.values] : []
    readonly property var uniqueApps: {
        let seen = {};
        let apps = [];
        for (let i = 0; i < rawNotifs.length; i++) {
            let n = rawNotifs[i];
            if (!n) continue;
            let app = String(n.appName || n.desktopEntry || "system").toLowerCase().trim();
            if (app && !seen[app]) {
                seen[app] = true;
                apps.push(app);
            }
        }
        return apps;
    }

    readonly property var filteredNotifs: {
        let q = root.searchQuery.trim().toLowerCase();
        let appF = root.activeAppFilter.trim().toLowerCase();
        let out = [];
        for (let i = 0; i < rawNotifs.length; i++) {
            let n = rawNotifs[i];
            if (!n) continue;
            let app = String(n.appName || n.desktopEntry || "system").toLowerCase().trim();
            if (appF !== "" && app !== appF) continue;
            if (q !== "") {
                let sum = String(n.summary || "").toLowerCase();
                let body = String(n.body || "").toLowerCase();
                if (!sum.includes(q) && !body.includes(q) && !app.includes(q)) continue;
            }
            out.push(n);
        }
        return out;
    }

    readonly property var groupedNotifs: {
        let map = {};
        let order = [];
        let list = root.filteredNotifs;
        for (let i = 0; i < list.length; i++) {
            let n = list[i];
            let key = String(n.appName || n.desktopEntry || "system").toLowerCase().trim() || "system";
            if (!map[key]) {
                map[key] = [];
                order.push(key);
            }
            map[key].push(n);
        }
        let groups = [];
        for (let i = 0; i < order.length; i++) {
            let key = order[i];
            let items = map[key];
            let hasCrit = false;
            for (let j = 0; j < items.length; j++) {
                if (items[j]?.urgency === NotificationUrgency.Critical) {
                    hasCrit = true;
                    break;
                }
            }
            groups.push({ app: key, items: items, hasCritical: hasCrit });
        }
        return groups;
    }

    function dismissNotif(notif) {
        if (!notif) return;
        if (NotificationService?.dismiss && notif.id !== undefined) {
            NotificationService.dismiss(notif.id);
        } else if (NotificationService?._closeRawNotification) {
            NotificationService._closeRawNotification(notif);
        }
    }

    function dismissGroup(items) {
        if (!items || !items.length) return;
        for (let i = 0; i < items.length; i++) {
            root.dismissNotif(items[i]);
        }
    }

    active: popup.open
    hovered: notifMouse.containsMouse
    pressed: notifMouse.pressed
    activeBg: Theme.widgetActive
    activeBorder: Theme.alpha(Theme.primary, 0.55)
    normalBorder: root.isDnd ? Theme.alpha(Theme.tertiary, 0.7) : Theme.barPillBorder
    hoverBorder: normalBorder

    implicitWidth: {
        if (Theme.isVertical) return root.pillSize;
        if (root.notifCount === 0 && !Theme.isTextIconSet) return root.pillSize;
        return Math.max(root.pillSize, notifRow.implicitWidth + 20);
    }

    Behavior on implicitWidth { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }

    function resolveNotifIcon(notif): string {
        if (!notif) return "";
        let candidates = [notif.image, notif.appIcon];
        for (let i = 0; i < candidates.length; i++) {
            let img = candidates[i];
            if (!img || typeof img !== "string") continue;
            if (img.startsWith("image://icon/") || img.startsWith("file:///")) return img;
            if (img.startsWith("/")) return "file://" + img.split("/").map(encodeURIComponent).join("/");
            if (Quickshell?.hasThemeIcon && Quickshell.hasThemeIcon(img)) {
                return Quickshell.iconPath(img) || "";
            }
            let lower = img.toLowerCase();
            if (Quickshell?.hasThemeIcon && Quickshell.hasThemeIcon(lower)) {
                return Quickshell.iconPath(lower) || "";
            }
        }

        if (Theme?.resolveAppIcon) {
            let fallback = Theme.resolveAppIcon(notif.desktopEntry || notif.appIcon || notif.appName || "");
            if (fallback) return fallback;
        }
        return "";
    }

    function formatDndRemaining(sec) {
        let s = Math.max(0, Math.round(sec || 0));
        let m = Math.ceil(s / 60);
        if (m >= 60) {
            let h = Math.floor(m / 60);
            let rm = m % 60;
            return rm > 0 ? (h + "h " + rm + "m") : (h + "h");
        }
        return m + "m";
    }

    Row {
        id: notifRow
        anchors.centerIn: parent
        spacing: 5

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.isDnd
                ? Theme.iconBellOff
                : (root.notifCount > 0 ? Theme.iconBell : Theme.iconBellOutline)
            font.family: Theme.fontIcon
            font.variableAxes: Theme.iconAxes
            font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
            font.weight: Theme.isTextIconSet ? Theme.fontWeightBold : Theme.fontWeightRegular
            color: root.isDnd
                ? Theme.tertiary
                : (root.notifCount > 0 ? Theme.primary : Theme.textSecondary)

            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.notifCount > 0 && !Theme.isVertical
            text: root.notifCount.toString()
            font.family: Theme.fontMono
            font.variableAxes: Theme.monoAxes
            font.pixelSize: Theme.fontSizeXs
            font.weight: Theme.monoWeightBold
            color: root.isDnd ? Theme.tertiary : Theme.primary
        }
    }

    function syncAnchor() {
        if (!root.visible || (root.width <= 0 && root.height <= 0)) {
            popup.targetRelativeX = 0;
            popup.targetRelativeY = 0;
            return;
        }
        let pt = root.mapToItem(null, 0, 0);
        if (Theme.isVertical) {
            popup.targetRelativeY = pt ? (pt.y + (root.height / 2)) : ((popup.screen?.height ?? 1080) / 2);
        } else {
            popup.targetRelativeX = pt ? (pt.x + (root.width / 2)) : ((popup.screen?.width ?? 1920) / 2);
        }
    }

    function togglePopup() {
        root.syncAnchor();
        if (!popup.open) {
            popup.pinned = true;
            popup.open = true;
        } else if (!popup.pinned) {
            popup.pinned = true;
        } else {
            popup.pinned = false;
            popup.open = false;
        }
    }

    function openPopup() {
        root.syncAnchor();
        popup.open = true;
    }

    function closePopup() {
        popup.pinned = false;
        popup.open = false;
    }

    Connections {
        target: NotificationService ?? null
        ignoreUnknownSignals: true

        function onToggleRequested() {
            let myScreen = root.barScreen ?? root.QsWindow?.window?.screen;
            let focusedScreenName = Hyprland?.focusedMonitor?.name;
            if (popup.open) {
                root.closePopup();
            } else if (!focusedScreenName || !myScreen || myScreen.name === focusedScreenName) {
                popup.pinned = true;
                root.openPopup();
            }
        }

        function onOpenRequested() {
            let myScreen = root.barScreen ?? root.QsWindow?.window?.screen;
            let focusedScreenName = Hyprland?.focusedMonitor?.name;
            if (!focusedScreenName || !myScreen || myScreen.name === focusedScreenName) {
                popup.pinned = true;
                root.openPopup();
            }
        }

        function onCloseRequested() { root.closePopup(); }
    }

    HoverFlyoutHandler {
        popup: popup
        mouseArea: notifMouse
        updatePos: () => root.syncAnchor()
    }

    MouseArea {
        id: notifMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: (mouse) => {
            if (mouse.button === Qt.LeftButton) {
                root.togglePopup();
            } else if (mouse.button === Qt.RightButton || mouse.button === Qt.MiddleButton) {
                if (NotificationService) NotificationService.dndRemainingSec = 0;
                if (typeof Settings !== "undefined" && Settings) {
                    Settings.dnd = !Settings.dnd;
                }
            }
        }
    }

    PopupPanel {
        id: popup
        wantsFocus: true
        screen: root.barScreen
        cardWidth: 416
        cardHeight: 520

        onOpenChanged: {
            if (!open) {
                root.showDndTimers = false;
                root.showNotifSettings = false;
            }
        }

        content: ColumnLayout {
            anchors.fill: parent
            spacing: 10

            // Hero Header
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 38
                    Layout.preferredHeight: 38
                    radius: root.isSharp ? 0 : (root.isDnd ? 11 : 19)
                    color: root.isDnd ? Theme.tertiary_overlay : Theme.primary_overlay
                    border.color: Theme.isOutlined ? (root.isDnd ? Theme.tertiary : Theme.primary) : "transparent"
                    border.width: Theme.isOutlined ? 1 : 0

                    Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                    Text {
                        anchors.centerIn: parent
                        text: root.isDnd ? Theme.iconBellOff : Theme.iconBell
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeMd
                        color: root.isDnd ? Theme.tertiary : Theme.primary
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: "notifications"
                        font.family: Theme.fontDisplay
                        font.variableAxes: Theme.displayAxes
                        font.pixelSize: Theme.fontSizeMd
                        font.weight: Theme.fontWeightBold
                        color: Theme.textPrimary
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Text {
                        text: {
                            if (root.isDnd && root.dndSec > 0) return "dnd active • " + root.formatDndRemaining(root.dndSec) + " left";
                            if (root.isDnd) return "do not disturb active";
                            return root.notifCount > 0
                                ? (root.notifCount + " unread • " + root.groupedNotifs.length + (root.groupedNotifs.length === 1 ? " app" : " apps"))
                                : "inbox zero";
                        }
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.weight: Theme.monoWeightRegular
                        font.pixelSize: Theme.fontSizeXs
                        color: root.isDnd ? Theme.tertiary : Theme.textSecondary
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                IconButton {
                    icon: Theme.iconSettings
                    iconSize: Theme.fontSizeSm
                    highlighted: root.showNotifSettings
                    tooltip: "toast preferences"
                    onClicked: {
                        root.showNotifSettings = !root.showNotifSettings;
                        if (root.showNotifSettings) root.showDndTimers = false;
                    }
                }

                IconButton {
                    icon: Theme.iconClock
                    iconSize: Theme.fontSizeSm
                    highlighted: root.showDndTimers || root.dndSec > 0
                    tooltip: "timed do not disturb"
                    onClicked: {
                        root.showDndTimers = !root.showDndTimers;
                        if (root.showDndTimers) root.showNotifSettings = false;
                    }
                }

                // Morphing DND Pill -> Squircle
                Rectangle {
                    id: dndTogglePill
                    Layout.preferredHeight: 30
                    Layout.preferredWidth: dndChipRow.implicitWidth + (root.isDnd ? 22 : 16)
                    radius: root.isSharp ? 0 : (root.isDnd ? 9 : 15)
                    color: root.isDnd
                        ? Theme.tertiary
                        : (dndMouse.containsMouse ? root.surfaceTier(3) : root.surfaceTier(2))
                    border.color: Theme.isOutlined ? (root.isDnd ? Theme.tertiary : Theme.widgetBorder) : "transparent"
                    border.width: Theme.isOutlined ? 1 : 0
                    scale: dndMouse.pressed ? 0.94 : 1.0

                    Behavior on Layout.preferredWidth { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                    RowLayout {
                        id: dndChipRow
                        anchors.centerIn: parent
                        spacing: 5

                        Text {
                            text: root.isDnd ? Theme.iconBellOff : Theme.iconBell
                            font.family: Theme.fontIcon
                            font.variableAxes: Theme.iconAxes
                            font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
                            color: root.isDnd ? Theme.on_tertiary : Theme.textSecondary
                        }

                        Text {
                            text: root.isDnd ? "dnd on" : "dnd"
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: root.isDnd ? Theme.fontWeightBold : Theme.fontWeightMedium
                            color: root.isDnd ? Theme.on_tertiary : Theme.textSecondary
                        }
                    }

                    MouseArea {
                        id: dndMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (NotificationService) NotificationService.dndRemainingSec = 0;
                            if (Settings) Settings.dnd = !Settings.dnd;
                        }
                    }
                }

                IconButton {
                    icon: Theme.iconClose
                    iconSize: Theme.fontSizeXs
                    tooltip: "close panel"
                    onClicked: root.closePopup()
                }
            }

            // Timed DND drawer (smooth spatial reveal + ConnectedButtonGroup)
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: root.showDndTimers ? 34 : 0
                visible: Layout.preferredHeight > 0.5
                opacity: root.showDndTimers ? 1.0 : 0.0
                clip: true

                Behavior on Layout.preferredHeight { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                RowLayout {
                    anchors.fill: parent
                    spacing: 8

                    Text {
                        text: "silence"
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.on_surface_variant
                    }

                    ConnectedButtonGroup {
                        buttonHeight: 28
                        fillWidth: true
                        accentSelected: true
                        model: [
                            { value: 30, label: "30m" },
                            { value: 60, label: "1h" },
                            { value: 120, label: "2h" },
                            { value: 0, label: "off" }
                        ]
                        currentValue: {
                            if (!root.isDnd) return 0;
                            if (Math.abs((root.dndSec / 60) - 30) < 2) return 30;
                            if (Math.abs((root.dndSec / 60) - 60) < 2) return 60;
                            if (Math.abs((root.dndSec / 60) - 120) < 2) return 120;
                            return -1;
                        }
                        onSelected: (val) => NotificationService?.setDndForMinutes(val)
                    }
                }
            }

            // Collapsible toast notification preferences (moved out of QuickSettings)
            Rectangle {
                Layout.fillWidth: true
                visible: root.showNotifSettings
                implicitHeight: notifPrefsCol.implicitHeight + 20
                radius: root.cardOuterR
                color: root.surfaceTier(1)
                border.color: Theme.isOutlined ? Theme.alpha(Theme.primary, 0.45) : "transparent"
                border.width: Theme.isOutlined ? 1 : 0

                ColumnLayout {
                    id: notifPrefsCol
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    Text {
                        text: "toast preferences"
                        font.family: Theme.fontDisplay
                        font.variableAxes: Theme.displayAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Theme.fontWeightBold
                        color: Theme.primary
                    }

                    ChoiceRow {
                        Layout.fillWidth: true
                        title: "auto-dismiss timeout"
                        model: [
                            { label: "3s", value: 3000 },
                            { label: "5s", value: 5000 },
                            { label: "8s", value: 8000 },
                            { label: "12s", value: 12000 },
                            { label: "sticky", value: 0 }
                        ]
                        currentValue: Settings?.notificationTimeout ?? 5000
                        onSelected: (value) => { if (Settings) Settings.notificationTimeout = value; }
                    }

                    ChoiceRow {
                        Layout.fillWidth: true
                        title: "anchor edge"
                        model: [
                            { label: "right", value: "right" },
                            { label: "left", value: "left" },
                            { label: "top", value: "top" },
                            { label: "bottom", value: "bottom" }
                        ]
                        currentValue: Settings?.notificationEdge || "right"
                        onSelected: (value) => { if (Settings) Settings.notificationEdge = value; }
                    }

                    ChoiceRow {
                        Layout.fillWidth: true
                        title: "toast corner style"
                        model: [
                            { label: "concave scoop", value: "concave" },
                            { label: "rounded card", value: "rounded" }
                        ]
                        currentValue: Settings?.notificationCornerStyle || "concave"
                        onSelected: (value) => { if (Settings) Settings.notificationCornerStyle = value; }
                    }
                }
            }

            // Search Capsule, Clear-All Pill & App Filter Strip
            ColumnLayout {
                visible: root.notifCount > 0 || root.searchQuery !== ""
                Layout.fillWidth: true
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        radius: root.pillR(height)
                        color: notifSearchIn.activeFocus ? root.surfaceTier(3) : root.surfaceTier(2)
                        border.color: notifSearchIn.activeFocus ? Theme.primary : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                        border.width: (notifSearchIn.activeFocus || Theme.isOutlined) ? 1 : 0

                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 8
                            spacing: 6

                            Text {
                                text: Theme.iconSearch
                                font.family: Theme.fontIcon
                                font.variableAxes: Theme.iconAxes
                                font.pixelSize: Theme.fontSizeXs
                                color: notifSearchIn.activeFocus ? Theme.primary : Theme.on_surface_variant
                            }

                            TextInput {
                                id: notifSearchIn
                                Layout.fillWidth: true
                                verticalAlignment: TextInput.AlignVCenter
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.on_surface
                                selectionColor: Theme.primary_container
                                selectedTextColor: Theme.on_primary_container
                                selectByMouse: true
                                onTextChanged: root.searchQuery = text

                                Text {
                                    anchors.fill: parent
                                    verticalAlignment: Text.AlignVCenter
                                    text: "filter notifications or app..."
                                    font: parent.font
                                    color: Theme.on_surface_disabled
                                    visible: parent.text === ""
                                }
                            }

                            IconButton {
                                visible: notifSearchIn.text !== ""
                                icon: Theme.iconClose
                                iconSize: 10
                                implicitWidth: 20
                                implicitHeight: 20
                                onClicked: notifSearchIn.text = ""
                            }
                        }
                    }

                    // Crisp Clear-All Pill
                    Rectangle {
                        visible: root.notifCount > 0
                        Layout.preferredHeight: 34
                        implicitWidth: clearRow.implicitWidth + 18
                        radius: root.pillR(height)
                        color: clearAllMouse.pressed
                            ? Theme.error
                            : (clearAllMouse.containsMouse ? Theme.error_overlay : root.surfaceTier(2))
                        border.color: (clearAllMouse.containsMouse || Theme.isOutlined) ? Theme.alpha(Theme.error, clearAllMouse.containsMouse ? 0.7 : 0.35) : "transparent"
                        border.width: (clearAllMouse.containsMouse || Theme.isOutlined) ? 1 : 0
                        scale: clearAllMouse.pressed ? 0.94 : 1.0

                        Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        RowLayout {
                            id: clearRow
                            anchors.centerIn: parent
                            spacing: 4

                            Text {
                                text: Theme.iconTrash
                                font.family: Theme.fontIcon
                                font.variableAxes: Theme.iconAxes
                                font.pixelSize: Theme.isTextIconSet ? 9 : Theme.fontSizeXs
                                color: clearAllMouse.pressed ? Theme.on_error : Theme.error
                            }

                            Text {
                                text: "clear all"
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Theme.fontWeightBold
                                color: clearAllMouse.pressed ? Theme.on_error : Theme.error
                            }
                        }

                        MouseArea {
                            id: clearAllMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.activeAppFilter = "";
                                root.searchQuery = "";
                                if (NotificationService?.clearAll) NotificationService.clearAll();
                            }
                        }
                    }
                }

                Flickable {
                    visible: root.uniqueApps.length > 1
                    Layout.fillWidth: true
                    Layout.preferredHeight: 26
                    contentWidth: appChipRow.implicitWidth
                    contentHeight: 26
                    flickableDirection: Flickable.HorizontalFlick
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true

                    Row {
                        id: appChipRow
                        height: 26
                        spacing: 4

                        Repeater {
                            model: [""].concat(root.uniqueApps)

                            delegate: Rectangle {
                                required property string modelData
                                readonly property bool isSel: root.activeAppFilter === modelData
                                height: 24
                                implicitWidth: appTxt.implicitWidth + (isSel ? 18 : 14)
                                radius: root.isSharp ? 0 : (isSel ? Math.min(8, Math.round(height / 2)) : Math.round(height / 2))
                                color: isSel ? Theme.primary : (appChipMouse.containsMouse ? root.surfaceTier(3) : root.surfaceTier(2))
                                border.color: Theme.isOutlined ? (isSel ? Theme.primary : Theme.widgetBorder) : "transparent"
                                border.width: Theme.isOutlined ? 1 : 0
                                scale: appChipMouse.pressed ? 0.94 : 1.0

                                Behavior on implicitWidth { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                Text {
                                    id: appTxt
                                    anchors.centerIn: parent
                                    text: modelData === "" ? ("all · " + root.rawNotifs.length) : modelData
                                    textFormat: Text.PlainText
                                    font.family: Theme.fontMono
                                    font.variableAxes: Theme.monoAxes
                                    font.pixelSize: 10
                                    font.weight: isSel ? Theme.monoWeightBold : Theme.monoWeightRegular
                                    color: isSel ? Theme.on_primary : Theme.on_surface_variant
                                }

                                MouseArea {
                                    id: appChipMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.activeAppFilter = modelData
                                }
                            }
                        }
                    }
                }
            }

            // Grouped Notification List
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Flickable {
                    id: notifFlick
                    anchors.fill: parent
                    anchors.rightMargin: notifScrollTrack.visible ? 8 : 0
                    clip: true
                    contentHeight: groupsCol.implicitHeight + 4
                    boundsBehavior: Flickable.StopAtBounds
                    visible: root.groupedNotifs.length > 0

                    WheelHandler {
                        orientation: Qt.Vertical
                        onWheel: (event) => {
                            const delta = event.angleDelta.y > 0 ? -72 : 72;
                            const maxY = Math.max(0, notifFlick.contentHeight - notifFlick.height);
                            notifFlick.contentY = Math.max(0, Math.min(maxY, notifFlick.contentY + delta));
                        }
                    }

                    Column {
                        id: groupsCol
                        width: notifFlick.width
                        spacing: 12

                        Repeater {
                            model: root.groupedNotifs

                            delegate: Column {
                                id: notifGroup
                                required property var modelData
                                width: groupsCol.width
                                spacing: 4

                                // App group header
                                RowLayout {
                                    width: notifGroup.width
                                    spacing: 6

                                    Text {
                                        text: notifGroup.modelData.app
                                        textFormat: Text.PlainText
                                        font.family: Theme.fontDisplay
                                        font.variableAxes: Theme.displayAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightBold
                                        color: notifGroup.modelData.hasCritical ? Theme.error : Theme.primary
                                        Layout.leftMargin: 4
                                        elide: Text.ElideRight
                                    }

                                    Rectangle {
                                        Layout.preferredHeight: 16
                                        implicitWidth: gCountTxt.implicitWidth + 10
                                        radius: root.pillR(16)
                                        color: notifGroup.modelData.hasCritical ? Theme.error_overlay : root.surfaceTier(2)

                                        Text {
                                            id: gCountTxt
                                            anchors.centerIn: parent
                                            text: String(notifGroup.modelData.items.length)
                                            font.family: Theme.fontMono
                                            font.variableAxes: Theme.monoAxes
                                            font.pixelSize: Theme.fontSizeXs
                                            font.weight: Theme.monoWeightBold
                                            color: notifGroup.modelData.hasCritical ? Theme.error : Theme.on_surface_variant
                                        }
                                    }

                                    Item { Layout.fillWidth: true }

                                    Rectangle {
                                        visible: notifGroup.modelData.items.length > 1
                                        Layout.preferredHeight: 18
                                        implicitWidth: clearGrpTxt.implicitWidth + 12
                                        radius: root.pillR(18)
                                        color: clearGrpMouse.containsMouse ? Theme.error_overlay : "transparent"

                                        Text {
                                            id: clearGrpTxt
                                            anchors.centerIn: parent
                                            text: "dismiss group"
                                            font.family: Theme.fontMono
                                            font.variableAxes: Theme.monoAxes
                                            font.pixelSize: Theme.fontSizeXs
                                            color: clearGrpMouse.containsMouse ? Theme.error : Theme.on_surface_variant
                                        }

                                        MouseArea {
                                            id: clearGrpMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.dismissGroup(notifGroup.modelData.items)
                                        }
                                    }
                                }

                                // Connected notification cards within the group
                                Column {
                                    width: notifGroup.width
                                    spacing: Theme.connectedGap

                                    Repeater {
                                        model: notifGroup.modelData.items

                                        delegate: Rectangle {
                                            id: notifCard
                                            required property var modelData
                                            required property int index

                                            readonly property int groupLen: notifGroup.modelData.items.length
                                            readonly property bool isFirst: index === 0
                                            readonly property bool isLast: index === groupLen - 1
                                            readonly property real topR: isFirst ? root.cardOuterR : root.groupInnerR
                                            readonly property real botR: isLast ? root.cardOuterR : root.groupInnerR
                                            readonly property bool isCritical: modelData?.urgency === NotificationUrgency.Critical
                                            readonly property color cardAccent: isCritical ? Theme.error : Theme.primary
                                            readonly property string resolvedIcon: root.resolveNotifIcon(modelData)
                                            readonly property string previewImageUri: {
                                                let img = modelData?.image;
                                                if (!img || typeof img !== "string") return "";
                                                if (img.startsWith("image://icon/") || img.startsWith("file:///")) return img;
                                                if (img.startsWith("/")) return "file://" + img.split("/").map(encodeURIComponent).join("/");
                                                return "";
                                            }

                                            width: notifGroup.width
                                            implicitHeight: col.implicitHeight + 22
                                            topLeftRadius: topR
                                            topRightRadius: topR
                                            bottomLeftRadius: botR
                                            bottomRightRadius: botR
                                            color: isCritical
                                                ? Theme.blend(root.surfaceTier(1), Theme.error, cardMouse.containsMouse ? 0.22 : 0.14)
                                                : (cardMouse.containsMouse ? root.surfaceTier(3) : root.surfaceTier(1))
                                            border.color: isCritical
                                                ? Theme.alpha(Theme.error, cardMouse.containsMouse ? 0.72 : 0.45)
                                                : (cardMouse.containsMouse ? Theme.alpha(Theme.primary, 0.36) : (Theme.isOutlined ? Theme.cardBorder : "transparent"))
                                            border.width: (isCritical || cardMouse.containsMouse || Theme.isOutlined) ? 1 : 0

                                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                                            Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                            MouseArea {
                                                id: cardMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                acceptedButtons: Qt.MiddleButton
                                                onClicked: (mouse) => {
                                                    if (mouse.button === Qt.MiddleButton) {
                                                        root.dismissNotif(notifCard.modelData);
                                                    }
                                                }
                                            }

                                            ColumnLayout {
                                                id: col
                                                anchors.left: parent.left
                                                anchors.right: parent.right
                                                anchors.top: parent.top
                                                anchors.leftMargin: 12
                                                anchors.rightMargin: 10
                                                anchors.topMargin: 11
                                                spacing: 6

                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 8

                                                    ClippingRectangle {
                                                        Layout.preferredWidth: 26
                                                        Layout.preferredHeight: 26
                                                        radius: root.isSharp ? 0 : Theme.innerRadius(root.cardOuterR, 8)
                                                        color: root.surfaceTier(2)

                                                        Loader {
                                                            anchors.centerIn: parent
                                                            active: notifCard.resolvedIcon !== ""
                                                            sourceComponent: IconImage {
                                                                width: 16
                                                                height: 16
                                                                implicitSize: 16
                                                                source: notifCard.resolvedIcon
                                                            }
                                                        }

                                                        Text {
                                                            anchors.centerIn: parent
                                                            visible: notifCard.resolvedIcon === ""
                                                            text: notifCard.isCritical ? Theme.iconFlame : Theme.iconBell
                                                            font.family: Theme.fontIcon
                                                            font.variableAxes: Theme.iconAxes
                                                            font.pixelSize: Theme.isTextIconSet ? 9 : Theme.fontSizeXs
                                                            color: notifCard.cardAccent
                                                        }
                                                    }

                                                    Text {
                                                        text: (notifCard.modelData?.summary ?? "").toLowerCase()
                                                        textFormat: Text.PlainText
                                                        font.family: Theme.fontDisplay
                                                        font.variableAxes: Theme.displayAxes
                                                        font.pixelSize: Theme.fontSizeSm
                                                        font.weight: Theme.fontWeightBold
                                                        color: Theme.textPrimary
                                                        Layout.fillWidth: true
                                                        elide: Text.ElideRight
                                                    }

                                                    Rectangle {
                                                        visible: notifCard.isCritical
                                                        Layout.preferredHeight: 18
                                                        implicitWidth: critTxt.implicitWidth + 10
                                                        radius: root.pillR(18)
                                                        color: Theme.error

                                                        Text {
                                                            id: critTxt
                                                            anchors.centerIn: parent
                                                            text: "urgent"
                                                            font.family: Theme.fontMono
                                                            font.variableAxes: Theme.monoAxes
                                                            font.pixelSize: Theme.fontSizeXs
                                                            font.weight: Theme.monoWeightBold
                                                            color: Theme.on_error
                                                        }
                                                    }

                                                    IconButton {
                                                        icon: Theme.iconClose
                                                        iconSize: Theme.fontSizeXs
                                                        implicitWidth: 22
                                                        implicitHeight: 22
                                                        tooltip: "dismiss"
                                                        onClicked: root.dismissNotif(notifCard.modelData)
                                                    }
                                                }

                                                Text {
                                                    text: (notifCard.modelData?.body ?? "").toLowerCase()
                                                    textFormat: Text.PlainText
                                                    font.family: Theme.fontFamily
                                                    font.variableAxes: Theme.sansAxes
                                                    font.weight: Theme.fontWeightRegular
                                                    font.pixelSize: Theme.fontSizeXs
                                                    color: Theme.textSecondary
                                                    Layout.fillWidth: true
                                                    wrapMode: Text.Wrap
                                                    visible: text !== ""
                                                }

                                                ClippingRectangle {
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 112
                                                    radius: root.isSharp ? 0 : Theme.innerRadius(root.cardOuterR, 8)
                                                    color: root.surfaceTier(2)
                                                    visible: notifCard.previewImageUri !== "" && notifPreviewImg.status !== Image.Error

                                                    Image {
                                                        id: notifPreviewImg
                                                        anchors.fill: parent
                                                        source: notifCard.previewImageUri
                                                        fillMode: Image.PreserveAspectCrop
                                                        asynchronous: true
                                                    }
                                                }

                                                // Connected Action Pill Strip
                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    Layout.topMargin: 2
                                                    visible: (notifCard.modelData?.actions?.length ?? 0) > 0
                                                    spacing: Theme.connectedGap

                                                    Repeater {
                                                        model: notifCard.modelData?.actions ?? []

                                                        delegate: Rectangle {
                                                            required property var modelData
                                                            required property int index
                                                            readonly property int actCount: notifCard.modelData?.actions?.length ?? 1
                                                            readonly property real outerR: root.pillR(28)
                                                            readonly property real innerR: root.groupInnerR
                                                            readonly property bool isFirstAct: index === 0
                                                            readonly property bool isLastAct: index === actCount - 1
                                                            readonly property real leftCap: (actMouse.pressed || isFirstAct) ? outerR : innerR
                                                            readonly property real rightCap: (actMouse.pressed || isLastAct) ? outerR : innerR

                                                            Layout.fillWidth: true
                                                            Layout.preferredWidth: 1
                                                            Layout.preferredHeight: 28
                                                            topLeftRadius: leftCap
                                                            bottomLeftRadius: leftCap
                                                            topRightRadius: rightCap
                                                            bottomRightRadius: rightCap
                                                            color: actMouse.pressed
                                                                ? notifCard.cardAccent
                                                                : (actMouse.containsMouse
                                                                    ? (notifCard.isCritical ? Theme.error_overlay : Theme.primary_overlay)
                                                                    : root.surfaceTier(2))
                                                            border.color: Theme.isOutlined
                                                                ? Theme.alpha(notifCard.cardAccent, actMouse.containsMouse ? 0.7 : 0.35)
                                                                : "transparent"
                                                            border.width: Theme.isOutlined ? 1 : 0

                                                            Behavior on topLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                                            Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                                            Behavior on topRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                                            Behavior on bottomRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                                            Text {
                                                                anchors.fill: parent
                                                                anchors.margins: 4
                                                                text: (modelData?.text ?? "action").toLowerCase()
                                                                textFormat: Text.PlainText
                                                                font.family: Theme.fontFamily
                                                                font.variableAxes: Theme.sansAxes
                                                                font.pixelSize: Theme.fontSizeXs
                                                                font.weight: Theme.fontWeightBold
                                                                color: actMouse.pressed
                                                                    ? (notifCard.isCritical ? Theme.on_error : Theme.on_primary)
                                                                    : (actMouse.containsMouse ? notifCard.cardAccent : Theme.textPrimary)
                                                                horizontalAlignment: Text.AlignHCenter
                                                                verticalAlignment: Text.AlignVCenter
                                                                elide: Text.ElideRight
                                                            }

                                                            MouseArea {
                                                                id: actMouse
                                                                anchors.fill: parent
                                                                hoverEnabled: true
                                                                cursorShape: Qt.PointingHandCursor
                                                                onClicked: {
                                                                    if (modelData?.invoke) modelData.invoke();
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
                        }
                    }
                }

                Rectangle {
                    id: notifScrollTrack
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: 3
                    radius: root.isSharp ? 0 : 1.5
                    color: "transparent"
                    visible: notifFlick.visible && notifFlick.visibleArea.heightRatio < 1.0

                    Rectangle {
                        width: parent.width
                        readonly property real trackH: parent.height
                        readonly property real thumbH: Math.max(24, Math.min(trackH, notifFlick.visibleArea.heightRatio * trackH))
                        height: thumbH
                        y: Math.max(0, Math.min(trackH - thumbH, notifFlick.visibleArea.yPosition * trackH))
                        radius: root.isSharp ? 0 : 1.5
                        color: Theme.alpha(Theme.primary, 0.55)
                    }
                }

                // Clean Tonal Empty State
                Rectangle {
                    anchors.fill: parent
                    visible: root.filteredNotifs.length === 0
                    radius: root.cardOuterR
                    color: root.surfaceTier(1)
                    border.color: Theme.isOutlined ? Theme.cardBorder : "transparent"
                    border.width: Theme.isOutlined ? 1 : 0

                    ColumnLayout {
                        anchors.centerIn: parent
                        width: parent.width - 40
                        spacing: 12

                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth: 58
                            Layout.preferredHeight: 58
                            radius: root.isSharp ? 0 : (root.isDnd ? 16 : 29)
                            color: root.isDnd ? Theme.tertiary_overlay : Theme.primary_overlay

                            Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                            Text {
                                anchors.centerIn: parent
                                text: root.isDnd
                                    ? Theme.iconBellOff
                                    : (Theme.iconSet === "kaomoji" ? Theme.kaoSleepy : Theme.iconBellOutline)
                                font.family: Theme.fontIcon
                                font.variableAxes: Theme.iconAxes
                                font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeMd : Theme.fontSizeTitle
                                color: root.isDnd ? Theme.tertiary : Theme.primary
                            }
                        }

                        Text {
                            text: root.notifCount > 0 ? "no matching notifications" : (root.isDnd ? "do not disturb enabled" : "all caught up")
                            font.family: Theme.fontDisplay
                            font.variableAxes: Theme.displayAxes
                            font.pixelSize: Theme.fontSizeMd
                            font.weight: Theme.fontWeightBold
                            color: Theme.textPrimary
                            Layout.alignment: Qt.AlignHCenter
                        }

                        Text {
                            text: root.notifCount > 0
                                ? "clear search or app filter to view unread items"
                                : (root.isDnd
                                    ? Theme.getFlavor("dnd_on", "notifications are silenced right now")
                                    : Theme.getFlavor("notifs_empty", "zero unread notifications in the queue"))
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.weight: Theme.fontWeightRegular
                            font.pixelSize: Theme.fontSizeXs
                            color: Theme.textSecondary
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }
                    }
                }
            }

            // Tidy Footer Hints
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: root.isDnd ? Theme.iconBellOff : Theme.iconCheck
                    font.family: Theme.fontIcon
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: Theme.isTextIconSet ? 9 : Theme.fontSizeXs
                    color: root.isDnd ? Theme.tertiary : Theme.primary
                }

                Text {
                    text: "right-click bar icon to toggle dnd"
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.weight: Theme.fontWeightRegular
                    font.pixelSize: Theme.fontSizeXs
                    color: Theme.textSecondary
                    Layout.fillWidth: true
                }

                Text {
                    visible: root.notifCount > 0
                    text: "mid-click to dismiss"
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.weight: Theme.monoWeightRegular
                    font.pixelSize: Theme.fontSizeXs
                    color: Theme.textSecondary
                    opacity: 0.78
                }
            }
        }
    }
}
