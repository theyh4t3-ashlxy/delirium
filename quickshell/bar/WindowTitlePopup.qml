import QtQuick
import QtQuick.Layouts
import ".."
import "../controls"
import Quickshell
import Quickshell.Widgets
import Quickshell.Hyprland

PopupPanel {
    id: root

    wantsFocus: true
    cardWidth: 424
    cardHeight: Math.max(Theme.popupMinHeight, Math.min(Theme.popupMaxHeight ?? 600, winContentLayout.implicitHeight + (Theme.popupPadding * 2)))
    readonly property int popupInnerR: Theme.widgetRadius === 0 ? 0 : Theme.innerRadius(Theme.popupRadius, Theme.popupPadding)
    property alias contentWidth: root.cardWidth
    property alias contentHeight: root.cardHeight
    property string filterQuery: ""

    readonly property var activeTop: Hyprland.activeToplevel
    readonly property string winTitle: (activeTop?.title ?? activeTop?.wayland?.title ?? "").trim()
    readonly property string winClass: {
        if (!activeTop) return "";
        let ipc = activeTop.lastIpcObject;
        let c = ipc ? (ipc["class"] || ipc.initialClass || "") : "";
        if (!c && activeTop.wayland) c = activeTop.wayland.appId;
        if (!c && activeTop.handle) c = activeTop.handle.appId;
        return (c || "").trim();
    }

    readonly property bool isWindowFloating: Boolean(activeTop?.lastIpcObject?.floating ?? false)
    readonly property bool isFullscreen: Boolean(activeTop?.wayland?.fullscreen ?? activeTop?.lastIpcObject?.fullscreen ?? false)
    readonly property bool isPinned: Boolean(activeTop?.lastIpcObject?.pinned ?? false)
    readonly property int activeWinWsId: activeTop?.workspace?.id ?? activeTop?.lastIpcObject?.workspace?.id ?? -1

    readonly property var allToplevels: Hyprland.toplevels?.values ?? []
    readonly property var filteredToplevels: {
        let list = [];
        let q = root.filterQuery.trim().toLowerCase();
        for (let i = 0; i < allToplevels.length; i++) {
            let t = allToplevels[i];
            if (!t) continue;
            let ttl = (t.title ?? t.wayland?.title ?? "").toLowerCase();
            let cls = (t.lastIpcObject?.class || t.lastIpcObject?.initialClass || t.wayland?.appId || "").toLowerCase();
            if (q === "" || ttl.includes(q) || cls.includes(q)) {
                list.push(t);
            }
        }
        return list;
    }

    function normalizeAddr(w) {
        let addr = String(w?.address || w?.lastIpcObject?.address || "").trim();
        if (!addr) return "";
        if (!addr.startsWith("0x")) addr = "0x" + addr;
        return /^0x[0-9a-fA-F]+$/.test(addr) ? addr : "";
    }

    function focusWindow(w) {
        if (!w) return;
        let addr = normalizeAddr(w);
        if (addr) {
            Hyprland.dispatch(`hl.dsp.focus({ window = "${addr}" })`);
        } else if (w.activate) {
            w.activate();
        }
        root.pinned = false;
        root.open = false;
    }

    function closeToplevel(w) {
        if (!w) return;
        if (w.wayland && typeof w.wayland.close === "function") {
            w.wayland.close();
            Hyprland.refreshToplevels();
            return;
        }
        let addr = normalizeAddr(w);
        if (!addr) return;
        Hyprland.dispatch(`hl.dsp.focus({ window = "${addr}" })`);
        Hyprland.dispatch("hl.dsp.window.close()");
        Hyprland.refreshToplevels();
    }

    function moveActiveToWorkspace(wsId: int, follow: bool) {
        if (!root.activeTop) return;
        Hyprland.dispatch(`hl.dsp.window.move({ workspace = ${wsId}, follow = ${follow ? "true" : "false"} })`);
        Hyprland.refreshToplevels();
    }

    // hl.dsp.window.kill() murders the whole pid tree, so keep close() here
    function dispatchWindowAction(action: string) {
        if (action === "float") {
            if (Settings?.dispatchToggleFloat) Settings.dispatchToggleFloat();
            else Hyprland.dispatch("hl.dsp.window.float({ action = 'toggle' })");
        } else if (action === "fullscreen") {
            if (Settings?.dispatchToggleFullscreen) Settings.dispatchToggleFullscreen();
            else Hyprland.dispatch("hl.dsp.window.fullscreen({ action = 'toggle' })");
        } else if (action === "pin") {
            if (Settings?.dispatchPinWindow) Settings.dispatchPinWindow();
            else Hyprland.dispatch("hl.dsp.window.pin()");
        } else if (action === "close") {
            if (Settings?.dispatchCloseWindow) Settings.dispatchCloseWindow();
            else Hyprland.dispatch("hl.dsp.window.close()");
        }
        Hyprland.refreshToplevels();
    }

    onOpenChanged: {
        if (open) {
            root.filterQuery = "";
            winSearchInput.text = "";
            Hyprland.refreshToplevels();
        }
    }

    // force quickshell to actually update lastIpcObject when window state mutates
    Connections {
        target: Hyprland
        enabled: root.open
        function onRawEvent(event) {
            let n = event?.name ?? "";
            if (n === "changefloatingmode" || n === "fullscreen" || n === "pin" || n === "activewindow" || n === "windowtitlev2") {
                Hyprland.refreshToplevels();
            }
        }
    }

    content: ColumnLayout {
        id: winContentLayout
        anchors.fill: parent
        spacing: Theme.popupSpacing

        // top bar with the app icon and whatever identity crisis the window is having
        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.popupSpacing

            Rectangle {
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                radius: Theme.widgetRadius === 0 ? 0 : Math.min(12, root.popupInnerR)
                color: root.activeTop ? Theme.tonalSurface(2) : Theme.primary_container
                border.color: Theme.isOutlined ? Theme.widgetBorder : "transparent"
                border.width: Theme.isOutlined ? 1 : 0

                IconImage {
                    id: popupAppIcon
                    anchors.centerIn: parent
                    width: 22
                    height: 22
                    source: (root.winClass !== "" && Theme.resolveAppIcon) ? Theme.resolveAppIcon(root.winClass) : ""
                    visible: source !== "" && status === Image.Ready
                }

                Text {
                    anchors.centerIn: parent
                    text: root.activeTop ? (Theme.iconTerminal ?? "") : (Theme.iconDistro ?? Theme.iconArch ?? "desktop")
                    font.family: Theme.fontIcon
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: Theme.fontSizeLg
                    color: root.activeTop ? Theme.primary : Theme.on_primary_container
                    visible: !popupAppIcon.visible
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    text: (root.winClass.length > 0 ? root.winClass : "desktop").toLowerCase()
                    textFormat: Text.PlainText
                    font.family: Theme.fontDisplay
                    font.variableAxes: Theme.displayAxes
                    font.pixelSize: Theme.fontSizeMd
                    font.weight: Theme.fontWeightBold
                    color: Theme.on_surface
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    text: root.activeTop
                        ? (root.isPinned ? "pinned & floating" : (root.activeWinWsId > 0 ? ("workspace " + root.activeWinWsId + " · focused") : "focused window"))
                        : Theme.getVibe(Theme.kaoEmpty, "no active window", "no active window")
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.weight: Theme.fontWeightRegular
                    font.pixelSize: Theme.fontSizeXs
                    color: Theme.on_surface_variant
                    elide: Text.ElideRight
                }
            }

            Rectangle {
                visible: root.activeTop !== null
                height: 24
                implicitWidth: statusText.implicitWidth + 16
                radius: Theme.widgetRadius === 0 ? 0 : Math.round(height / 2)
                color: root.isWindowFloating ? Theme.secondary_container : Theme.tonalSurface(2)
                border.color: Theme.isOutlined ? (root.isWindowFloating ? Theme.secondary : Theme.widgetBorder) : "transparent"
                border.width: Theme.isOutlined ? 1 : 0

                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                Text {
                    id: statusText
                    anchors.centerIn: parent
                    text: root.isPinned ? "pinned" : (root.isWindowFloating ? "floating" : "tiled")
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Theme.fontWeightDemiBold
                    color: root.isWindowFloating ? Theme.on_secondary_container : Theme.on_surface_variant
                }
            }
        }

        // hero card holding the full wrapped title or empty desktop state
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: Math.max(62, titleCol.implicitHeight + 24)
            radius: root.popupInnerR
            color: Theme.isOled ? Theme.surface_container_low : Theme.tonalSurface(1)
            border.color: (Theme.isOutlined || Theme.isOled) ? Theme.cardBorder : "transparent"
            border.width: (Theme.isOutlined || Theme.isOled) ? 1 : 0

            ColumnLayout {
                id: titleCol
                anchors.fill: parent
                anchors.margins: 12
                spacing: 4

                Text {
                    text: root.activeTop ? "window title" : "status"
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.weight: Theme.monoWeightMedium
                    font.pixelSize: Theme.fontSizeXs
                    color: Theme.on_surface_variant
                }

                Text {
                    Layout.fillWidth: true
                    text: (root.winTitle.length > 0
                        ? root.winTitle
                        : Theme.getFlavor("system", "no window focused")).toLowerCase()
                    textFormat: Text.PlainText
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.pixelSize: Theme.fontSizeSm
                    font.weight: Theme.fontWeightMedium
                    color: root.activeTop ? Theme.on_surface : Theme.on_surface_variant
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    lineHeight: 1.2
                }
            }
        }

        // connected expressive action strip for active window controls
        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.connectedGap

            Repeater {
                model: [
                    {
                        key: "float",
                        label: "float",
                        icon: Theme.iconCrop,
                        active: root.isWindowFloating,
                        danger: false,
                        enabled: root.activeTop !== null
                    },
                    {
                        key: "fullscreen",
                        label: "fullscreen",
                        icon: Theme.iconExpand,
                        active: root.isFullscreen,
                        danger: false,
                        enabled: root.activeTop !== null
                    },
                    {
                        key: "pin",
                        label: "pin",
                        icon: Theme.iconPin,
                        active: root.isPinned,
                        danger: false,
                        // hyprland silently ignores pinning tiled windows anyway
                        enabled: root.activeTop !== null && root.isWindowFloating
                    },
                    {
                        key: "close",
                        label: "kill",
                        icon: Theme.iconClose,
                        active: false,
                        danger: true,
                        enabled: root.activeTop !== null
                    }
                ]

                delegate: Rectangle {
                    id: actionBtn
                    required property var modelData
                    required property int index

                    readonly property real outerR: Theme.widgetRadius <= 0 ? 0 : Math.min(Theme.connectedOuterRadius, Math.round(height / 2))
                    readonly property real innerR: Math.min(outerR, Theme.connectedInnerRadius)
                    readonly property bool isFirst: index === 0
                    readonly property bool isLast: index === 3
                    readonly property bool popCorners: modelData.active || (btnMouse.pressed && modelData.enabled)
                    readonly property real leftCap: (popCorners || isFirst) ? outerR : innerR
                    readonly property real rightCap: (popCorners || isLast) ? outerR : innerR

                    Layout.fillWidth: true
                    height: Theme.popupActionHeight + 4
                    topLeftRadius: leftCap
                    bottomLeftRadius: leftCap
                    topRightRadius: rightCap
                    bottomRightRadius: rightCap
                    opacity: modelData.enabled ? 1.0 : 0.42

                    readonly property color baseBg: {
                        if (modelData.danger) return Theme.error_container;
                        if (modelData.active) return Theme.primary;
                        return Theme.tonalSurface(2);
                    }
                    readonly property color fgColor: {
                        if (modelData.danger) return Theme.on_error_container;
                        if (modelData.active) return Theme.on_primary;
                        return Theme.on_surface;
                    }

                    color: {
                        if (!modelData.enabled) return baseBg;
                        if (btnMouse.pressed) return Theme.statePress(baseBg, fgColor);
                        if (btnMouse.containsMouse) return Theme.stateHover(baseBg, fgColor);
                        return baseBg;
                    }

                    border.color: {
                        if (modelData.active) return Theme.primary;
                        if (modelData.danger && (btnMouse.containsMouse || Theme.isOutlined)) return Theme.error;
                        if (btnMouse.containsMouse) return Theme.alpha(Theme.primary, 0.4);
                        return Theme.isOutlined ? Theme.widgetBorder : "transparent";
                    }
                    border.width: (modelData.active || btnMouse.containsMouse || Theme.isOutlined) ? 1 : 0
                    scale: (btnMouse.pressed && modelData.enabled) ? 0.96 : 1.0

                    Behavior on topLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on topRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on bottomRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                    Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                    Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 5

                        Text {
                            visible: !Theme.isTextIconSet
                            text: actionBtn.modelData.icon
                            font.family: Theme.fontIcon
                            font.variableAxes: Theme.iconAxes
                            font.pixelSize: Theme.fontSizeSm
                            color: actionBtn.fgColor
                        }

                        Text {
                            text: actionBtn.modelData.label
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: (actionBtn.modelData.danger || actionBtn.modelData.active) ? Theme.fontWeightBold : Theme.fontWeightMedium
                            color: actionBtn.fgColor
                        }
                    }

                    MouseArea {
                        id: btnMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: actionBtn.modelData.enabled
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                        onClicked: {
                            root.dispatchWindowAction(actionBtn.modelData.key);
                            if (actionBtn.modelData.key === "close") {
                                root.open = false;
                            }
                        }
                    }
                }
            }
        }

        // connected quick workspace mover (left-click: send silently, right-click: send & follow)
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            visible: root.activeTop !== null

            Text {
                text: "ws"
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.pixelSize: 10
                font.weight: Theme.monoWeightBold
                color: Theme.on_surface_variant
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.connectedGap

                Repeater {
                    model: [1, 2, 3, 4, 5, 6, 7, 8, 9]

                    delegate: Rectangle {
                        required property int modelData
                        required property int index
                        readonly property bool isCurWs: root.activeWinWsId === modelData
                        readonly property real outerR: Theme.widgetRadius <= 0 ? 0 : Math.min(Theme.connectedOuterRadius, Math.round(height / 2))
                        readonly property real innerR: Math.min(outerR, Theme.connectedInnerRadius)
                        readonly property real leftCap: (isCurWs || index === 0) ? outerR : innerR
                        readonly property real rightCap: (isCurWs || index === 8) ? outerR : innerR

                        Layout.fillWidth: true
                        height: 26
                        topLeftRadius: leftCap
                        bottomLeftRadius: leftCap
                        topRightRadius: rightCap
                        bottomRightRadius: rightCap
                        color: isCurWs
                            ? Theme.primary
                            : (wsMoveMouse.pressed
                                ? Theme.statePress(Theme.tonalSurface(2), Theme.primary)
                                : (wsMoveMouse.containsMouse ? Theme.primary_overlay : Theme.tonalSurface(2)))
                        border.color: isCurWs
                            ? Theme.primary
                            : (wsMoveMouse.containsMouse ? Theme.alpha(Theme.primary, 0.4) : (Theme.isOutlined ? Theme.widgetBorder : "transparent"))
                        border.width: (isCurWs || wsMoveMouse.containsMouse || Theme.isOutlined) ? 1 : 0

                        Behavior on topLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on topRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on bottomRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        Text {
                            anchors.centerIn: parent
                            text: modelData
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.pixelSize: 10
                            font.weight: isCurWs ? Theme.monoWeightBold : Theme.monoWeightMedium
                            color: isCurWs ? Theme.on_primary : (wsMoveMouse.containsMouse ? Theme.primary : Theme.on_surface)
                        }

                        MouseArea {
                            id: wsMoveMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (mouse) => root.moveActiveToWorkspace(modelData, mouse.button === Qt.RightButton)
                        }
                    }
                }
            }
        }

        // open windows switcher & killer
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 2
            spacing: 6

            Text {
                text: "open windows (" + root.filteredToplevels.length + ")"
                font.family: Theme.fontFamily
                font.variableAxes: Theme.sansAxes
                font.pixelSize: Theme.fontSizeXs
                font.weight: Theme.fontWeightBold
                color: Theme.primary
            }

            Item { Layout.fillWidth: true }

            Text {
                text: "mid-click: close"
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.weight: Theme.monoWeightRegular
                font.pixelSize: 9
                color: Theme.on_surface_variant
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 32
            radius: Theme.widgetRadius === 0 ? 0 : Math.round(height / 2)
            color: Theme.isOled ? Theme.surface_container_low : Theme.tonalSurface(2)
            border.color: winSearchInput.activeFocus ? Theme.primary : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
            border.width: (winSearchInput.activeFocus || Theme.isOutlined) ? 1 : 0

            Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 6

                Text {
                    text: Theme.iconSearch
                    font.family: Theme.fontIcon
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: Theme.fontSizeXs
                    color: winSearchInput.activeFocus ? Theme.primary : Theme.on_surface_variant
                }

                TextInput {
                    id: winSearchInput
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.weight: Theme.fontWeightRegular
                    font.pixelSize: Theme.fontSizeXs
                    color: Theme.on_surface
                    selectByMouse: true
                    clip: true
                    onTextChanged: root.filterQuery = text

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        text: "filter open windows..."
                        font: parent.font
                        color: Theme.on_surface_disabled
                        visible: parent.text.length === 0
                    }

                    Keys.onPressed: (event) => {
                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            if (root.filteredToplevels.length > 0) {
                                root.focusWindow(root.filteredToplevels[0]);
                            }
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Escape) {
                            root.open = false;
                            event.accepted = true;
                        }
                    }
                }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(188, Math.max(38, winListCol.implicitHeight))

            Flickable {
                id: winListFlick
                anchors.fill: parent
                anchors.rightMargin: contentHeight > height ? 8 : 0
                contentWidth: width
                contentHeight: winListCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: winListCol
                    width: parent.width
                    spacing: 4

                Text {
                    visible: root.filteredToplevels.length === 0
                    text: "no matching windows"
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.weight: Theme.fontWeightRegular
                    font.pixelSize: Theme.fontSizeXs
                    color: Theme.on_surface_variant
                    Layout.alignment: Qt.AlignHCenter
                }

                Repeater {
                    model: root.filteredToplevels

                    delegate: Rectangle {
                        id: wRow
                        required property var modelData
                        readonly property string wClass: (modelData?.lastIpcObject?.class || modelData?.lastIpcObject?.initialClass || modelData?.wayland?.appId || "").trim()
                        readonly property string wTitle: (modelData?.title ?? modelData?.wayland?.title ?? wClass ?? "window").trim()
                        readonly property int wWs: modelData?.workspace?.id ?? modelData?.lastIpcObject?.workspace?.id ?? 0
                        readonly property bool isFocused: modelData === root.activeTop

                        Layout.fillWidth: true
                        height: 36
                        radius: Theme.widgetRadius === 0 ? 0 : Math.min(Math.round(height / 2), isFocused ? 14 : Math.min(Theme.radiusMd, 10))
                        color: isFocused
                            ? Theme.primary_container
                            : (rowMouse.containsMouse ? Theme.tonalSurface(2) : Theme.tonalSurface(1))
                        border.color: isFocused
                            ? Theme.alpha(Theme.primary, Theme.isOutlined ? 1.0 : 0.55)
                            : (rowMouse.containsMouse ? Theme.alpha(Theme.primary, 0.3) : (Theme.isOutlined ? Theme.cardBorder : "transparent"))
                        border.width: (isFocused || rowMouse.containsMouse || Theme.isOutlined) ? 1 : 0

                        Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.MiddleButton) {
                                    root.closeToplevel(wRow.modelData);
                                } else {
                                    root.focusWindow(wRow.modelData);
                                }
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 8
                            spacing: 8

                            IconImage {
                                id: rIcon
                                Layout.preferredWidth: 16
                                Layout.preferredHeight: 16
                                source: (wRow.wClass !== "" && Theme.resolveAppIcon) ? Theme.resolveAppIcon(wRow.wClass) : ""
                                visible: source !== "" && status !== Image.Error
                            }

                            Text {
                                visible: !rIcon.visible
                                text: Theme.iconTerminal
                                font.family: Theme.fontIcon
                                font.variableAxes: Theme.iconAxes
                                font.pixelSize: 13
                                color: wRow.isFocused ? Theme.on_primary_container : Theme.primary
                            }

                            Text {
                                text: wRow.wTitle.toLowerCase()
                                textFormat: Text.PlainText
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: wRow.isFocused ? Theme.fontWeightBold : Theme.fontWeightRegular
                                color: wRow.isFocused ? Theme.on_primary_container : Theme.on_surface
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            Rectangle {
                                visible: wRow.wWs > 0
                                height: 18
                                implicitWidth: wsBadgeTxt.implicitWidth + 10
                                radius: Theme.widgetRadius === 0 ? 0 : Math.round(height / 2)
                                color: wRow.isFocused ? Theme.alpha(Theme.on_primary_container, 0.14) : Theme.tonalSurface(3)

                                Text {
                                    id: wsBadgeTxt
                                    anchors.centerIn: parent
                                    text: "ws " + wRow.wWs
                                    font.family: Theme.fontMono
                                    font.variableAxes: Theme.monoAxes
                                    font.weight: Theme.monoWeightRegular
                                    font.pixelSize: 9
                                    color: wRow.isFocused ? Theme.on_primary_container : Theme.on_surface_variant
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: 22
                                Layout.preferredHeight: 22
                                radius: Theme.widgetRadius === 0 ? 0 : 11
                                color: closeWinMouse.containsMouse ? Theme.error_overlay : "transparent"

                                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                Text {
                                    anchors.centerIn: parent
                                    text: Theme.iconClose
                                    font.family: Theme.fontIcon
                                    font.variableAxes: Theme.iconAxes
                                    font.pixelSize: 11
                                    color: closeWinMouse.containsMouse ? Theme.error : (wRow.isFocused ? Theme.on_primary_container : Theme.on_surface_variant)
                                }

                                MouseArea {
                                    id: closeWinMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.closeToplevel(wRow.modelData)
                                }
                            }
                        }
                    }
                }
            }
            }

            TabScrollTrack {
                target: winListFlick
                anchors.right: parent.right
                rightInset: 0
                verticalInset: 4
            }
        }
    }
}
