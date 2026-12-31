// Workspaces.qml
import QtQuick
import QtQuick.Layouts
import ".."
import "../controls"
import Quickshell
import Quickshell.Hyprland

BarPill {
    id: wsContainer

    readonly property bool isFloatingBar: (Settings?.barFloating ?? false) || Theme.isIslands
    readonly property int effectiveBarMargin: isFloatingBar ? ((Settings?.barMargin > 0) ? Settings.barMargin : 8) : 0

    // extra padding on the ends of the pill so the outer dots don't hug the curved caps
    readonly property int trackPadding: Math.max(Theme.workspaceWidgetPadding * 2, 10)

    active: popup.open
    hovered: wsMouse.containsMouse
    pressed: wsMouse.pressed

    implicitWidth: Theme.isVertical
        ? pillSize
        : (wsRow.implicitWidth + trackPadding * 2)
    implicitHeight: Theme.isVertical
        ? (wsCol.implicitHeight + trackPadding * 2)
        : pillSize

    readonly property int dotRadius: Theme.barWidgetRadius === 0
        ? 0
        : (Theme.barWidgetRadius < 12
            ? Math.min(4, Theme.barWidgetRadius, Math.round(Theme.workspaceDotSize / 2))
            : Math.round(Theme.workspaceDotSize / 2))
    readonly property int trackPad: 3
    readonly property int trackThickness: Math.min(pillSize - 2, Math.max(Theme.workspaceDotSize, Theme.workspaceIndicatorSize) + trackPad * 2)
    readonly property int trackRadius: Theme.barWidgetRadius === 0
        ? 0
        : Math.min(Theme.barWidgetRadius, Math.round(trackThickness / 2))
    readonly property int popupInnerR: Theme.widgetRadius === 0
        ? 0
        : Theme.innerRadius(Theme.popupRadius, Theme.popupPadding)

    property var workspaceList: []
    property var workspaceMap: ({})
    property int scratchpadWindows: 0

    // routes through Settings' Hyprland Lua dispatcher (hl.dsp.focus)
    function dispatchWs(target) {
        if (Settings?.dispatchWorkspace) {
            Settings.dispatchWorkspace(target);
        } else if (typeof target === "number") {
            if (!Number.isFinite(target)) return;
            Hyprland.dispatch(`hl.dsp.focus({ workspace = ${Math.trunc(target)} })`);
        } else {
            let clean = String(target).replace(/[^a-zA-Z0-9_.:-]/g, "");
            if (!clean) return;
            Hyprland.dispatch(`hl.dsp.focus({ workspace = "${clean}" })`);
        }
    }

    // hl.dsp.workspace.toggle_special() applies the "special:" prefix itself
    function toggleSpecialWs(name) {
        let cleanName = String(name || "scratchpad").replace(/^special:/, "").replace(/[^a-zA-Z0-9_.:-]/g, "");
        if (!cleanName) return;
        if (Settings?.dispatchToggleSpecial) {
            Settings.dispatchToggleSpecial(cleanName);
        } else {
            Hyprland.dispatch(`hl.dsp.workspace.toggle_special("${cleanName}")`);
        }
    }

    // send active window to a regular or special workspace (right-click action in popup)
    function moveWindowToWs(target, followWindow) {
        let follow = followWindow ?? false;
        let arg;
        if (typeof target === "number") {
            if (!Number.isFinite(target)) return;
            arg = Math.trunc(target);
        } else {
            let clean = String(target).replace(/[^a-zA-Z0-9_.:-]/g, "");
            if (!clean) return;
            arg = `"${clean}"`;
        }
        Hyprland.dispatch(`hl.dsp.window.move({ workspace = ${arg}, follow = ${follow ? "true" : "false"} })`);
    }

    function updateWorkspaceList() {
        let vals = Hyprland.workspaces?.values || [];
        let list = [];
        let map = {};
        let scratchCount = 0;

        for (let i = 0; i < vals.length; i++) {
            let w = vals[i];
            if (!w) continue;
            if (w.id > 0) {
                list.push(w);
                map[w.id] = w;
            } else if (w.name === "special:scratchpad" || w.name === "scratchpad" || String(w.name).startsWith("special:")) {
                scratchCount += (w.windows ?? 0);
            }
        }

        list.sort((a, b) => a.id - b.id);
        workspaceList = list;
        workspaceMap = map;
        scratchpadWindows = scratchCount;
    }

    Component.onCompleted: updateWorkspaceList()

    Connections {
        target: Hyprland.workspaces
        function onValuesChanged() {
            wsDebounce.restart();
        }
    }

    Timer {
        id: wsDebounce
        interval: 10
        repeat: false
        onTriggered: wsContainer.updateWorkspaceList()
    }

    Timer {
        id: wsWheelCooldown
        interval: 110
        repeat: false
    }

    readonly property int currentWsId: Hyprland.focusedWorkspace?.id ?? 1
    readonly property int currentWsIdx: {
        for (let i = 0; i < workspaceList.length; i++) {
            if (workspaceList[i].id === currentWsId) return i;
        }
        return 0;
    }

    property int prevWsIdx: 0
    property bool movingForward: true
    onCurrentWsIdxChanged: {
        movingForward = currentWsIdx >= prevWsIdx;
        prevWsIdx = currentWsIdx;
    }

    readonly property string wsMode: Settings?.workspaceMode ?? "slide"
    readonly property bool fluidTrailActive: wsMode === "fluid-trail" && (Theme?.workspaceActiveTrail ?? true)

    function syncAnchor() {
        let pt = wsContainer.mapToItem(null, 0, 0);
        if (pt && wsContainer.visible) {
            if (Theme.isVertical) {
                popup.targetRelativeX = 0;
                popup.targetRelativeY = pt.y + (wsContainer.height / 2) + wsContainer.effectiveBarMargin;
            } else {
                popup.targetRelativeX = pt.x + (wsContainer.width / 2) + wsContainer.effectiveBarMargin;
                popup.targetRelativeY = 0;
            }
        } else {
            popup.targetRelativeX = 0;
            popup.targetRelativeY = 0;
        }
    }

    function togglePopup() {
        wsContainer.syncAnchor();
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

    // vertical bar track
    Item {
        id: wsTrackV
        visible: Theme.isVertical
        anchors.centerIn: parent
        implicitWidth: Math.max(Theme.workspaceDotSize, Theme.workspaceIndicatorSize)
        implicitHeight: wsCol.implicitHeight

        Rectangle {
            anchors.centerIn: parent
            width: wsContainer.trackThickness
            height: wsCol.implicitHeight + (wsContainer.trackPad * 2)
            radius: wsContainer.trackRadius
            visible: wsContainer.workspaceList.length > 0
            color: Theme.isOled
                ? Theme.surface_container_low
                : (Theme.isLightMode ? Theme.alpha(Theme.on_surface, 0.06) : Theme.alpha(Theme.on_surface, 0.08))
            border.color: Theme.isOutlined ? Theme.alpha(Theme.primary, 0.35) : "transparent"
            border.width: Theme.isOutlined ? 1 : 0
        }

        Rectangle {
            id: fluidIndicatorV
            visible: wsContainer.workspaceList.length > 0 && wsContainer.wsMode !== "discrete"
            width: Theme.workspaceDotSize
            radius: wsContainer.dotRadius
            color: Theme.primary
            z: 2
            anchors.horizontalCenter: parent.horizontalCenter

            readonly property var activeItem: wsRepeaterV.itemAt(wsContainer.currentWsIdx)
            readonly property real targetY: activeItem ? activeItem.y : 0
            readonly property real targetH: activeItem ? activeItem.height : Theme.workspaceActiveSize

            property real topEdge: targetY
            property real bottomEdge: targetY + targetH

            Behavior on topEdge {
                enabled: wsContainer.fluidTrailActive
                NumberAnimation {
                    duration: wsContainer.movingForward ? Theme.workspaceTrailDuration : Theme.spatialFastDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.motionSpatialFast
                }
            }
            Behavior on bottomEdge {
                enabled: wsContainer.fluidTrailActive
                NumberAnimation {
                    duration: wsContainer.movingForward ? Theme.spatialFastDuration : Theme.workspaceTrailDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.motionSpatialFast
                }
            }

            y: wsContainer.fluidTrailActive ? topEdge : targetY
            height: wsContainer.fluidTrailActive
                ? Math.max(Theme.workspaceDotSize, bottomEdge - topEdge)
                : targetH

            Behavior on y {
                enabled: wsContainer.wsMode === "slide" || (wsContainer.wsMode === "fluid-trail" && !wsContainer.fluidTrailActive)
                NumberAnimation { duration: Theme.spatialDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialDefault }
            }
            Behavior on height {
                enabled: wsContainer.wsMode === "slide" || (wsContainer.wsMode === "fluid-trail" && !wsContainer.fluidTrailActive)
                NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast }
            }
        }

        Column {
            id: wsCol
            spacing: Theme.workspaceSpacing
            anchors.centerIn: parent
            z: 1

            Repeater {
                id: wsRepeaterV
                model: wsContainer.workspaceList

                Item {
                    id: wsItemV
                    required property var modelData
                    readonly property bool isFocused: wsContainer.currentWsId === modelData.id
                    readonly property bool isActive: modelData.windows > 0

                    width: Theme.workspaceDotSize
                    height: isFocused ? Theme.workspaceActiveSize : Theme.workspaceDotSize

                    Behavior on height {
                        NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast }
                    }

                    Rectangle {
                        anchors.centerIn: parent
                        width: Theme.workspaceDotSize
                        height: parent.height
                        radius: wsContainer.dotRadius
                        color: (wsContainer.wsMode === "discrete" && parent.isFocused)
                            ? Theme.primary
                            : (parent.isActive ? Theme.on_surface_variant : Theme.outline_variant)
                        opacity: (wsContainer.wsMode !== "discrete" && parent.isFocused)
                            ? 0.25
                            : (parent.isActive ? 0.88 : 0.36)

                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                        Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                    }
                }
            }
        }
    }

    // horizontal bar track
    Item {
        id: wsTrackH
        visible: !Theme.isVertical
        anchors.centerIn: parent
        implicitWidth: wsRow.implicitWidth
        implicitHeight: Math.max(Theme.workspaceDotSize, Theme.workspaceIndicatorSize)

        Rectangle {
            anchors.centerIn: parent
            width: wsRow.implicitWidth + (wsContainer.trackPad * 2)
            height: wsContainer.trackThickness
            radius: wsContainer.trackRadius
            visible: wsContainer.workspaceList.length > 0
            color: Theme.isOled
                ? Theme.surface_container_low
                : (Theme.isLightMode ? Theme.alpha(Theme.on_surface, 0.06) : Theme.alpha(Theme.on_surface, 0.08))
            border.color: Theme.isOutlined ? Theme.alpha(Theme.primary, 0.35) : "transparent"
            border.width: Theme.isOutlined ? 1 : 0
        }

        Rectangle {
            id: fluidIndicatorH
            visible: wsContainer.workspaceList.length > 0 && wsContainer.wsMode !== "discrete"
            height: Theme.workspaceDotSize
            radius: wsContainer.dotRadius
            color: Theme.primary
            z: 2
            anchors.verticalCenter: parent.verticalCenter

            readonly property var activeItem: wsRepeaterH.itemAt(wsContainer.currentWsIdx)
            readonly property real targetX: activeItem ? activeItem.x : 0
            readonly property real targetW: activeItem ? activeItem.width : Theme.workspaceActiveSize

            property real leftEdge: targetX
            property real rightEdge: targetX + targetW

            Behavior on leftEdge {
                enabled: wsContainer.fluidTrailActive
                NumberAnimation {
                    duration: wsContainer.movingForward ? Theme.workspaceTrailDuration : Theme.spatialFastDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.motionSpatialFast
                }
            }
            Behavior on rightEdge {
                enabled: wsContainer.fluidTrailActive
                NumberAnimation {
                    duration: wsContainer.movingForward ? Theme.spatialFastDuration : Theme.workspaceTrailDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.motionSpatialFast
                }
            }

            x: wsContainer.fluidTrailActive ? leftEdge : targetX
            width: wsContainer.fluidTrailActive
                ? Math.max(Theme.workspaceDotSize, rightEdge - leftEdge)
                : targetW

            Behavior on x {
                enabled: wsContainer.wsMode === "slide" || (wsContainer.wsMode === "fluid-trail" && !wsContainer.fluidTrailActive)
                NumberAnimation { duration: Theme.spatialDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialDefault }
            }
            Behavior on width {
                enabled: wsContainer.wsMode === "slide" || (wsContainer.wsMode === "fluid-trail" && !wsContainer.fluidTrailActive)
                NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast }
            }
        }

        Row {
            id: wsRow
            spacing: Theme.workspaceSpacing
            anchors.verticalCenter: parent.verticalCenter
            z: 1

            Repeater {
                id: wsRepeaterH
                model: wsContainer.workspaceList

                Item {
                    id: wsItemH
                    required property var modelData
                    readonly property bool isFocused: wsContainer.currentWsId === modelData.id
                    readonly property bool isActive: modelData.windows > 0

                    width: isFocused ? Theme.workspaceActiveSize : Theme.workspaceDotSize
                    height: Theme.workspaceDotSize

                    Behavior on width {
                        NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast }
                    }

                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.width
                        height: Theme.workspaceDotSize
                        radius: wsContainer.dotRadius
                        color: (wsContainer.wsMode === "discrete" && parent.isFocused)
                            ? Theme.primary
                            : (parent.isActive ? Theme.on_surface_variant : Theme.outline_variant)
                        opacity: (wsContainer.wsMode !== "discrete" && parent.isFocused)
                            ? 0.25
                            : (parent.isActive ? 0.88 : 0.36)

                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                        Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                    }
                }
            }
        }
    }

    Connections {
        target: Settings
        function onRequestWorkspacesToggle() {
            wsContainer.syncAnchor();
            popup.pinned = !popup.open;
            popup.open = !popup.open;
        }
        function onRequestWorkspacesOpen() {
            wsContainer.syncAnchor();
            popup.pinned = true;
            popup.open = true;
        }
        function onRequestWorkspacesClose() {
            popup.pinned = false;
            popup.open = false;
        }
    }

    HoverFlyoutHandler {
        popup: popup
        mouseArea: wsMouse
        updatePos: () => wsContainer.syncAnchor()
    }

    // click an unfocused dot to jump straight to that workspace, click active dot (or right-click) to open popup
    MouseArea {
        id: wsMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

        onClicked: (mouse) => {
            if (mouse.button === Qt.MiddleButton) {
                wsContainer.toggleSpecialWs("scratchpad");
                return;
            }
            if (mouse.button === Qt.RightButton) {
                wsContainer.togglePopup();
                return;
            }

            // hit-test which dot was clicked before falling back to toggling the popup
            if (Theme.isVertical) {
                let lp = wsCol.mapFromItem(wsMouse, mouse.x, mouse.y);
                for (let i = 0; i < wsContainer.workspaceList.length; i++) {
                    let item = wsRepeaterV.itemAt(i);
                    if (item && lp.y >= item.y - 3 && lp.y <= item.y + item.height + 3) {
                        let targetId = wsContainer.workspaceList[i].id;
                        if (targetId !== wsContainer.currentWsId) {
                            wsContainer.dispatchWs(targetId);
                            return;
                        }
                        break;
                    }
                }
            } else {
                let lp = wsRow.mapFromItem(wsMouse, mouse.x, mouse.y);
                for (let i = 0; i < wsContainer.workspaceList.length; i++) {
                    let item = wsRepeaterH.itemAt(i);
                    if (item && lp.x >= item.x - 3 && lp.x <= item.x + item.width + 3) {
                        let targetId = wsContainer.workspaceList[i].id;
                        if (targetId !== wsContainer.currentWsId) {
                            wsContainer.dispatchWs(targetId);
                            return;
                        }
                        break;
                    }
                }
            }

            wsContainer.togglePopup();
        }

        onWheel: (wheel) => {
            wheel.accepted = true;
            if (wsWheelCooldown.running) return;
            let delta = wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : wheel.angleDelta.x;
            if (Math.abs(delta) < 12) return;
            wsWheelCooldown.restart();
            if (delta < 0) {
                wsContainer.dispatchWs("r+1");
            } else if (delta > 0) {
                wsContainer.dispatchWs("r-1");
            }
        }
    }

    PopupPanel {
        id: popup
        cardWidth: Math.max(
            Theme.popupMinWidth,
            Math.min(
                Theme.popupMaxWidth,
                Math.max(
                    popupHeader.implicitWidth,
                    (Theme.popupCardMinWidth * Theme.popupColumns) + (Theme.widgetSpacing * (Theme.popupColumns - 1))
                ) + (Theme.popupPadding * 2)
            )
        )
        cardHeight: Math.max(
            Theme.popupMinHeight,
            Math.min(Theme.popupMaxHeight, popupContent.implicitHeight + (Theme.popupPadding * 2))
        )
        targetRelativeX: 0
        targetRelativeY: 0

        content: ColumnLayout {
            id: popupContent
            width: Math.max(0, popup.cardWidth - (Theme.popupPadding * 2))
            spacing: Theme.popupSpacing

            // header matching ScreenCapture, Bluetooth, NetworkStatus & WallpaperBrowser
            RowLayout {
                id: popupHeader
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    radius: Theme.widgetRadius === 0 ? 0 : Math.min(Theme.radiusMd, Math.round(wsContainer.popupInnerR))
                    color: Theme.primary_container
                    border.color: Theme.isOutlined ? Theme.primary : "transparent"
                    border.width: Theme.isOutlined ? 1 : 0

                    Text {
                        anchors.centerIn: parent
                        text: Theme.iconWorkspaces
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeSm : Theme.fontSizeLg
                        color: Theme.on_primary_container
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: "workspaces & scratchpad"
                        font.family: Theme.fontDisplay
                        font.variableAxes: Theme.displayAxes
                        font.pixelSize: Theme.fontSizeMd
                        font.weight: Theme.fontWeightBold
                        color: Theme.on_surface
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Text {
                        text: "left-click to focus • right-click to send active window"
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
                    implicitWidth: wsBadgeTxt.implicitWidth + 16
                    radius: Theme.widgetRadius === 0 ? 0 : Math.round(height / 2)
                    color: Theme.secondary_container
                    border.color: Theme.isOutlined ? Theme.primary : "transparent"
                    border.width: Theme.isOutlined ? 1 : 0

                    Text {
                        id: wsBadgeTxt
                        anchors.centerIn: parent
                        text: "ws " + wsContainer.currentWsId
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Theme.monoWeightBold
                        color: Theme.on_secondary_container
                    }
                }
            }

            // workspace grid container card
            Rectangle {
                id: wsGridShell
                Layout.fillWidth: true
                implicitHeight: Math.min(workspaceGrid.implicitHeight + 20, Theme.popupWorkspaceMaxHeight)
                radius: wsContainer.popupInnerR
                color: Theme.isOled ? Theme.surface_container_low : Theme.tonalSurface(1)
                border.color: (Theme.isOutlined || Theme.isOled) ? Theme.cardBorder : "transparent"
                border.width: (Theme.isOutlined || Theme.isOled) ? 1 : 0
                clip: true

                Rectangle {
                    visible: Theme.isGlass && (wsGridShell.width > wsContainer.popupInnerR * 2)
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: wsContainer.popupInnerR
                    anchors.rightMargin: wsContainer.popupInnerR
                    height: 1
                    color: Theme.glassHighlight
                }

                Flickable {
                    id: workspaceScroller
                    anchors.fill: parent
                    anchors.margins: 10
                    anchors.rightMargin: contentHeight > height ? 14 : 10
                    clip: true
                    contentWidth: width
                    contentHeight: workspaceGrid.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    flickableDirection: Flickable.VerticalFlick
                    interactive: contentHeight > height

                    Grid {
                        id: workspaceGrid
                        width: workspaceScroller.width
                        columns: Math.max(1, Math.min(Theme.popupColumns, Settings?.workspaceCount ?? Theme.popupColumns))
                        columnSpacing: 6
                        rowSpacing: 6

                        readonly property real cardWidth: Math.max(
                            0,
                            Math.floor((width - (columnSpacing * (columns - 1))) / columns)
                        )

                        Repeater {
                            model: Settings?.workspaceCount ?? 10

                            delegate: Rectangle {
                                id: cardDelegate
                                required property int index
                                readonly property int wsId: index + 1
                                readonly property var wsObj: wsContainer.workspaceMap[wsId] ?? null
                                readonly property bool isCurrent: wsContainer.currentWsId === wsId
                                readonly property int winCount: wsObj?.windows ?? 0
                                readonly property bool hasWindows: winCount > 0
                                readonly property int baseCardR: Theme.widgetRadius === 0 ? 0 : Theme.innerRadius(wsContainer.popupInnerR, 10)

                                width: workspaceGrid.cardWidth
                                height: Theme.popupCardHeight
                                radius: Theme.widgetRadius === 0
                                    ? 0
                                    : Math.min(Math.round(height / 2), isCurrent ? (baseCardR + 6) : baseCardR)
                                color: isCurrent
                                    ? Theme.primary_container
                                    : (cardMouse.pressed
                                        ? Theme.statePress(Theme.tonalSurface(2), Theme.on_surface)
                                        : (cardMouse.containsMouse ? Theme.tonalSurface(3) : Theme.tonalSurface(2)))
                                border.color: isCurrent
                                    ? Theme.alpha(Theme.primary, Theme.isOutlined ? 1.0 : 0.65)
                                    : (cardMouse.containsMouse ? Theme.alpha(Theme.primary, 0.35) : (Theme.isOutlined ? Theme.widgetBorder : "transparent"))
                                border.width: (isCurrent || cardMouse.containsMouse || Theme.isOutlined) ? 1 : 0
                                scale: cardMouse.pressed ? 0.97 : 1.0

                                Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                                Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: Theme.popupCardPadding
                                    spacing: 8

                                    Rectangle {
                                        Layout.preferredWidth: Theme.popupCardIconSize
                                        Layout.preferredHeight: Theme.popupCardIconSize
                                        radius: Theme.widgetRadius === 0
                                            ? 0
                                            : Math.min(Math.round(Theme.popupCardIconSize / 2), Theme.innerRadius(cardDelegate.radius, Theme.popupCardPadding))
                                        color: isCurrent
                                            ? Theme.primary
                                            : (hasWindows ? Theme.primary_overlay : Theme.tonalSurface(3))
                                        border.color: (isCurrent || Theme.isOutlined) ? (isCurrent ? Theme.primary : Theme.widgetBorder) : "transparent"
                                        border.width: Theme.isOutlined ? 1 : 0

                                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                                        Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }

                                        Text {
                                            text: wsId
                                            font.family: Theme.fontMono
                                            font.variableAxes: Theme.monoAxes
                                            font.pixelSize: Theme.fontSizeSm
                                            font.weight: Theme.monoWeightBold
                                            color: isCurrent ? Theme.on_primary : (hasWindows ? Theme.primary : Theme.on_surface_variant)
                                            anchors.centerIn: parent
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1

                                        Text {
                                            text: "workspace " + wsId
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.pixelSize: Theme.fontSizeSm
                                            font.weight: isCurrent ? Theme.fontWeightBold : Theme.fontWeightDemiBold
                                            color: isCurrent ? Theme.on_primary_container : Theme.on_surface
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }

                                        Text {
                                            readonly property string appSummary: {
                                                let wins = Hyprland.toplevels?.values ?? [];
                                                let names = [];
                                                for (let i = 0; i < wins.length; i++) {
                                                    let t = wins[i];
                                                    let wsid = t?.workspace?.id ?? t?.lastIpcObject?.workspace?.id ?? -1;
                                                    if (wsid !== wsId) continue;
                                                    let cls = t?.lastIpcObject?.class || t?.lastIpcObject?.initialClass || t?.wayland?.appId || t?.title || "";
                                                    if (cls) names.push(String(cls).toLowerCase().replace(/^.*\./, ""));
                                                }
                                                return names.slice(0, 3).join(", ");
                                            }
                                            text: appSummary !== ""
                                                ? appSummary
                                                : (isCurrent ? "active workspace" : (hasWindows ? (winCount + (winCount === 1 ? " window" : " windows")) : "empty"))
                                            font.family: Theme.fontMono
                                            font.variableAxes: Theme.monoAxes
                                            font.weight: Theme.monoWeightRegular
                                            font.pixelSize: Theme.fontSizeXs
                                            color: isCurrent ? Theme.on_primary_container : Theme.on_surface_variant
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }
                                    }

                                    // use Theme.fontIcon for iconCheck so Material mode doesn't turn it into a tofu box
                                    Rectangle {
                                        Layout.preferredWidth: 22
                                        Layout.preferredHeight: 22
                                        radius: Theme.widgetRadius === 0 ? 0 : 11
                                        color: isCurrent
                                            ? Theme.primary
                                            : (cardMouse.containsMouse ? Theme.primary_overlay : "transparent")
                                        opacity: (isCurrent || cardMouse.containsMouse) ? 1.0 : 0.0

                                        Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: isCurrent ? Theme.iconCheck : Theme.iconChevronRight
                                            font.family: Theme.fontIcon
                                            font.variableAxes: Theme.iconAxes
                                            font.pixelSize: Theme.fontSizeXs
                                            color: isCurrent ? Theme.on_primary : Theme.primary
                                        }
                                    }
                                }

                                MouseArea {
                                    id: cardMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: (mouse) => {
                                        if (mouse.button === Qt.RightButton) {
                                            wsContainer.moveWindowToWs(wsId, false);
                                            return;
                                        }
                                        if (mouse.button === Qt.MiddleButton) {
                                            wsContainer.moveWindowToWs(wsId, true);
                                            popup.pinned = false;
                                            popup.open = false;
                                            return;
                                        }
                                        wsContainer.dispatchWs(wsId);
                                        popup.pinned = false;
                                        popup.open = false;
                                    }
                                }
                            }
                        }
                    }
                }

                TabScrollTrack {
                    target: workspaceScroller
                    anchors.right: parent.right
                    rightInset: 4
                    verticalInset: 2
                }
            }

            // scratchpad footer action (left-click toggles scratchpad, right-click stashes active window)
            Rectangle {
                Layout.preferredHeight: 38
                Layout.fillWidth: true
                radius: Theme.widgetRadius === 0 ? 0 : Math.min(Math.round(height / 2), wsContainer.popupInnerR)
                color: specialMouse.pressed
                    ? Theme.statePress(Theme.primary_container, Theme.on_primary_container)
                    : (specialMouse.containsMouse ? Theme.primary_container : Theme.tonalSurface(2))
                border.color: (specialMouse.containsMouse || Theme.isOutlined) ? Theme.primary : (Theme.isOled ? Theme.cardBorder : "transparent")
                border.width: (specialMouse.containsMouse || Theme.isOutlined || Theme.isOled) ? 1 : 0
                scale: specialMouse.pressed ? 0.985 : 1.0

                Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 8

                    Text {
                        text: Theme.iconSparkles
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
                        color: specialMouse.containsMouse ? Theme.on_primary_container : Theme.primary
                    }

                    Text {
                        text: "go to scratchpad"
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Theme.fontWeightBold
                        color: specialMouse.containsMouse ? Theme.on_primary_container : Theme.on_surface
                        Layout.fillWidth: true
                    }

                    Text {
                        text: wsContainer.scratchpadWindows > 0
                            ? (wsContainer.scratchpadWindows + (wsContainer.scratchpadWindows === 1 ? " stashed window" : " stashed windows"))
                            : "right-click to stash window"
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.weight: Theme.monoWeightRegular
                        font.pixelSize: Theme.fontSizeXs
                        color: specialMouse.containsMouse
                            ? Theme.on_primary_container
                            : (wsContainer.scratchpadWindows > 0 ? Theme.primary : Theme.on_surface_variant)
                    }
                }

                MouseArea {
                    id: specialMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: (mouse) => {
                        if (mouse.button === Qt.RightButton) {
                            wsContainer.moveWindowToWs("special:scratchpad", false);
                            return;
                        }
                        wsContainer.toggleSpecialWs("scratchpad");
                        popup.pinned = false;
                        popup.open = false;
                    }
                }
            }
        }
    }
}
