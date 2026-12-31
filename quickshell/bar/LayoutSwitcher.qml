import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import ".."
import "../controls"
import "../services"
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

BarPill {
    id: root

    // actual built-in hyprland 0.54+ layout names (scrolling, not scroller)
    property string currentLayout: "dwindle"
    property int numWindows: 0
    property var availableLayouts: ["dwindle", "master", "scrolling", "monocle"]

    readonly property var layoutDefinitions: [
        {
            id: "dwindle",
            title: "dwindle layout",
            badge: "binary tree",
            icon: "⊞",
            desc: "arranges windows like a binary tree, dynamically splitting space as windows open."
        },
        {
            id: "master",
            title: "master layout",
            badge: "master + stack",
            icon: "◫",
            desc: "keeps a primary master window alongside stacked side windows."
        },
        {
            id: "scrolling",
            title: "scrolling layout",
            badge: "infinite tape",
            icon: "↔",
            desc: "places windows on an infinitely scrolling horizontal tape, great for ultrawides."
        },
        {
            id: "monocle",
            title: "monocle layout",
            badge: "deck stack",
            icon: "▣",
            desc: "stretches the focused window across the workspace and stacks the rest behind it."
        }
    ]

    active: popup.open
    hovered: lMouse.containsMouse
    pressed: lMouse.pressed
    activeBorder: Theme?.primary ?? "transparent"
    normalBorder: ((Theme?.isBarPills ?? true) && (Theme?.isOutlined ?? false)) ? (Theme?.primary ?? Theme.barPillBorder) : (Theme?.barPillBorder ?? "transparent")

    implicitWidth: {
        if (Theme?.isVertical ?? false) return pillSize;
        return (lMouse.containsMouse || popup.open)
            ? Math.max(pillSize, pillRow.implicitWidth + 20)
            : Math.max(pillSize, pillRow.implicitWidth + 14);
    }
    implicitHeight: (Theme?.isVertical ?? false) ? Math.max(pillSize, pillCol.implicitHeight + 12) : pillSize
    visible: Settings?.showLayoutSwitcher ?? true

    Behavior on implicitWidth {
        NumberAnimation {
            duration: Theme?.spatialFastDuration ?? 260
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.motionSpatialFast
        }
    }

    // normalize any old "scroller" configs to "scrolling" so nothing gets stuck
    function normalizeLayoutName(layout: string): string {
        let l = (layout || "").trim().toLowerCase();
        if (l === "scroller" || l === "scroll") return "scrolling";
        return l;
    }

    function getLayoutIcon(layout: string): string {
        let l = normalizeLayoutName(layout);
        if (l === "dwindle") return "⊞";
        if (l === "master") return "◫";
        if (l === "scrolling") return "↔";
        if (l === "monocle") return "▣";
        return "{}";
    }

    function getLayoutLabel(layout: string): string {
        let l = normalizeLayoutName(layout);
        if (l === "dwindle") return "dwindle";
        if (l === "master") return "master";
        if (l === "scrolling") return "scroll";
        if (l === "monocle") return "monocle";
        return l !== "" ? l : "layout";
    }

    /*
    ask hyprctl what the workspace is actually doing instead of trusting
    our own optimistic state
    */
    Process {
        id: queryProc
        command: ["hyprctl", "-j", "activeworkspace"]
        running: false
        stdout: StdioCollector {
            id: collector
            onStreamFinished: {
                try {
                    let obj = JSON.parse(collector.text);
                    if (obj) {
                        if (obj.windows !== undefined) {
                            root.numWindows = obj.windows;
                        }
                        if (obj.tiledLayout) {
                            root.currentLayout = root.normalizeLayoutName(obj.tiledLayout);
                        }
                    }
                } catch (e) {}
            }
        }
    }

    Timer {
        id: debounceTimer
        interval: 60
        repeat: false
        onTriggered: {
            if (!queryProc.running) queryProc.running = true;
        }
    }

    function refreshLayout() {
        debounceTimer.restart();
    }

    Component.onCompleted: refreshLayout()

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            let n = event?.name ?? "";
            if (n === "workspace" ||
                n === "workspacev2" ||
                n === "focusedmon" ||
                n === "focusedmonv2" ||
                n === "fullscreen" ||
                n === "openwindow" ||
                n === "closewindow" ||
                n === "configreloaded") {
                root.refreshLayout();
            }
        }
    }

    Timer {
        interval: 3500
        running: popup.open
        repeat: true
        onTriggered: root.refreshLayout()
    }

    /*
    shove the new layout into both general.layout and the active workspace rule
    so per-workspace rules don't silently ignore us
    */
    Process {
        id: setProc
        running: false
        onExited: root.refreshLayout()
    }

    function applyLayout(layoutName: string) {
        let target = normalizeLayoutName(layoutName);
        if (!target) return;

        root.currentLayout = target;

        if (setProc.running) setProc.running = false;

        let safeTarget = target.replace(/[^a-z0-9_:-]/gi, "");
        if (!safeTarget) return;

        let luaCode = `
            hl.config({ general = { layout = "${safeTarget}" } })
            local ws = hl.get_active_special_workspace() or hl.get_active_workspace()
            if ws then
                local sel = ws.special and tostring(ws.name) or (ws.id > 0 and tostring(ws.id) or ("name:" .. tostring(ws.name)))
                hl.workspace_rule({ workspace = sel, layout = "${safeTarget}" })
            end
        `.trim().replace(/\s+/g, " ");
        setProc.command = ["hyprctl", "eval", luaCode];
        setProc.running = true;
    }

    function addCustomLayout(layoutName: string) {
        let clean = normalizeLayoutName(layoutName);
        if (!clean) return;
        if (!availableLayouts.includes(clean)) {
            availableLayouts = [...availableLayouts, clean];
        }
        applyLayout(clean);
    }

    function cycleNextLayout() {
        let idx = availableLayouts.indexOf(root.currentLayout);
        if (idx === -1) idx = 0;
        let nextIdx = (idx + 1) % availableLayouts.length;
        applyLayout(availableLayouts[nextIdx]);
    }

    function cyclePrevLayout() {
        let idx = availableLayouts.indexOf(root.currentLayout);
        if (idx === -1) idx = 0;
        let prevIdx = (idx - 1 + availableLayouts.length) % availableLayouts.length;
        applyLayout(availableLayouts[prevIdx]);
    }

    function updatePosition() {
        let pt = root.mapToItem(null, 0, 0);
        let barFloats = Settings?.barFloating ?? false;
        let barMarg = barFloats ? ((Settings?.barMargin > 0) ? Settings.barMargin : 8) : 0;
        if (pt && pt.x !== undefined && root.visible) {
            popup.targetRelativeX = pt.x + (root.width / 2) + barMarg;
            popup.targetRelativeY = pt.y + (root.height / 2);
        } else {
            popup.targetRelativeX = 0;
            popup.targetRelativeY = 0;
        }
    }

    Row {
        id: pillRow
        visible: !(Theme?.isVertical ?? false)
        anchors.centerIn: parent
        spacing: 6

        Text {
            id: iconText
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: root.getLayoutIcon(root.currentLayout)
            font.family: Theme?.fontMono ?? "monospace"
            font.variableAxes: Theme?.monoAxes ?? ({})
            font.pixelSize: Theme?.fontSizeMd ?? 13
            font.weight: Theme?.monoWeightBold ?? Font.Bold
            color: popup.open ? Theme.primary : Theme.on_surface
        }

        Text {
            id: labelText
            anchors.verticalCenter: parent.verticalCenter
            verticalAlignment: Text.AlignVCenter
            text: root.getLayoutLabel(root.currentLayout)
            font.family: Theme?.fontFamily ?? "sans-serif"
            font.variableAxes: Theme?.sansAxes ?? ({})
            font.pixelSize: Theme?.fontSizeXs ?? 10
            font.weight: Theme?.fontWeightMedium ?? Font.Medium
            color: popup.open ? Theme.primary : Theme.on_surface_variant
        }

        Text {
            id: countText
            visible: root.numWindows > 0
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: root.numWindows.toString()
            font.family: Theme?.fontMono ?? "monospace"
            font.variableAxes: Theme?.monoAxes ?? ({})
            font.pixelSize: Theme?.fontSizeXs ?? 9
            font.weight: Theme?.monoWeightBold ?? Font.DemiBold
            color: Theme?.primary ?? "#00ffff"
            opacity: 0.85
        }
    }

    Column {
        id: pillCol
        visible: Theme?.isVertical ?? false
        anchors.centerIn: parent
        spacing: 2

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: root.getLayoutIcon(root.currentLayout)
            font.family: Theme?.fontMono ?? "monospace"
            font.variableAxes: Theme?.monoAxes ?? ({})
            font.pixelSize: Theme?.fontSizeSm ?? 12
            font.weight: Theme?.monoWeightBold ?? Font.Bold
            color: popup.open ? Theme.primary : Theme.on_surface
        }

        Text {
            visible: root.numWindows > 0
            anchors.horizontalCenter: parent.horizontalCenter
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: root.numWindows.toString()
            font.family: Theme?.fontMono ?? "monospace"
            font.variableAxes: Theme?.monoAxes ?? ({})
            font.pixelSize: Theme?.fontSizeXs ?? 9
            font.weight: Theme?.monoWeightBold ?? Font.DemiBold
            color: Theme?.primary ?? "#00ffff"
        }
    }

    HoverFlyoutHandler {
        popup: popup
        mouseArea: lMouse
        updatePos: () => root.updatePosition()
    }

    MouseArea {
        id: lMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor

        onWheel: (wheel) => {
            if (wheel.angleDelta.y > 0) {
                root.cyclePrevLayout();
            } else if (wheel.angleDelta.y < 0) {
                root.cycleNextLayout();
            }
        }

        onClicked: (mouse) => {
            if (mouse.button === Qt.LeftButton) {
                root.cycleNextLayout();
            } else if (mouse.button === Qt.RightButton || mouse.button === Qt.MiddleButton) {
                root.updatePosition();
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
        }
    }

    Connections {
        target: Settings
        function onRequestLayoutSwitcherToggle() {
            root.updatePosition();
            popup.open = !popup.open;
        }
        function onRequestLayoutSwitcherOpen() {
            root.updatePosition();
            popup.open = true;
        }
        function onRequestLayoutSwitcherClose() {
            popup.open = false;
        }
    }

    PopupPanel {
        id: popup
        cardWidth: 396
        cardHeight: Math.min(Theme.popupMaxHeight ?? 520, Math.round(lsCol.implicitHeight + (Theme.popupPadding * 2)))
        readonly property int popupInnerR: Theme.widgetRadius === 0 ? 0 : Theme.innerRadius(Theme.popupRadius, Theme.popupPadding)
        screen: root.barScreen

        onOpenChanged: {
            if (open) root.refreshLayout();
        }

        content: ColumnLayout {
            id: lsCol
            anchors.fill: parent
            spacing: Theme?.popupSpacing ?? 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    radius: Theme.widgetRadius === 0 ? 0 : Math.min(Theme.radiusMd, popup.popupInnerR)
                    color: Theme.primary_container
                    border.color: Theme.isOutlined ? Theme.primary : "transparent"
                    border.width: Theme.isOutlined ? 1 : 0

                    Text {
                        anchors.centerIn: parent
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: root.getLayoutIcon(root.currentLayout)
                        font.family: Theme?.fontMono ?? "monospace"
                        font.variableAxes: Theme?.monoAxes ?? ({})
                        font.pixelSize: Theme?.fontSizeLg ?? 15
                        font.weight: Theme?.monoWeightBold ?? Font.Bold
                        color: Theme.on_primary_container
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: "window tiling layouts"
                        font.family: Theme.fontDisplay
                        font.variableAxes: Theme.displayAxes
                        font.pixelSize: Theme.fontSizeMd
                        font.weight: Theme.fontWeightBold
                        color: Theme.on_surface
                    }

                    Text {
                        text: "switch tiling engine or eval custom lua layout"
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.weight: Theme.fontWeightRegular
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.on_surface_variant
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                IconButton {
                    icon: Theme.iconClose
                    iconSize: Theme.fontSizeSm
                    tooltip: "close"
                    onClicked: popup.open = false
                }
            }

            // connected expressive quick-switch pills
            ConnectedButtonGroup {
                fillWidth: true
                accentSelected: true
                buttonHeight: 32
                model: root.layoutDefinitions.map(d => ({
                    value: d.id,
                    label: root.getLayoutLabel(d.id),
                    icon: ""
                }))
                currentValue: root.currentLayout
                onSelected: (val) => {
                    root.applyLayout(String(val));
                    popup.open = false;
                }
            }

            ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                ColumnLayout {
                    width: ScrollView.view ? ScrollView.view.availableWidth : parent.width
                    spacing: Theme.connectedGap

                    Repeater {
                        model: root.layoutDefinitions

                        delegate: Rectangle {
                            id: layoutCard
                            required property var modelData
                            required property int index
                            readonly property bool isCurrent: root.currentLayout === modelData.id
                            readonly property bool isFirst: index === 0
                            readonly property bool isLast: index === root.layoutDefinitions.length - 1
                            readonly property real outerR: popup.popupInnerR
                            readonly property real innerR: Theme.widgetRadius === 0 ? 0 : Math.min(outerR, Math.max(4, Theme.connectedInnerRadius))
                            readonly property real topCap: (isCurrent || isFirst) ? outerR : innerR
                            readonly property real botCap: (isCurrent || isLast) ? outerR : innerR

                            Layout.fillWidth: true
                            implicitHeight: cardCol.implicitHeight + ((Theme?.popupCardPadding ?? 10) * 2)
                            topLeftRadius: topCap
                            topRightRadius: topCap
                            bottomLeftRadius: botCap
                            bottomRightRadius: botCap

                            color: isCurrent
                                ? Theme.primary_container
                                : (cardMouse.pressed
                                    ? Theme.statePress(Theme.tonalSurface(1), Theme.on_surface)
                                    : (cardMouse.containsMouse ? Theme.tonalSurface(2) : Theme.tonalSurface(1)))
                            border.color: isCurrent
                                ? Theme.alpha(Theme.primary, Theme.isOutlined ? 1.0 : 0.65)
                                : (cardMouse.containsMouse ? Theme.alpha(Theme.primary, 0.3) : (Theme.isOutlined ? Theme.cardBorder : "transparent"))
                            border.width: (isCurrent || cardMouse.containsMouse || Theme.isOutlined) ? 1 : 0
                            scale: cardMouse.pressed ? 0.985 : 1.0
                            clip: true

                            Behavior on topLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                            Behavior on topRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                            Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                            Behavior on bottomRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                            Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                            Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }

                            Rectangle {
                                visible: Theme.isGlass && (layoutCard.width > layoutCard.topCap * 2)
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.leftMargin: Math.round(layoutCard.topCap)
                                anchors.rightMargin: Math.round(layoutCard.topCap)
                                height: 1
                                color: Theme.glassHighlight
                            }

                            ColumnLayout {
                                id: cardCol
                                anchors.fill: parent
                                anchors.margins: Theme?.popupCardPadding ?? 10
                                spacing: 4

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Text {
                                        text: layoutCard.modelData.icon
                                        font.family: Theme?.fontMono ?? "monospace"
                                        font.variableAxes: Theme?.monoAxes ?? ({})
                                        font.pixelSize: Theme?.fontSizeLg ?? 15
                                        font.weight: Theme?.monoWeightBold ?? Font.Bold
                                        color: layoutCard.isCurrent ? Theme.on_primary_container : Theme.on_surface
                                    }

                                    Text {
                                        text: layoutCard.modelData.title
                                        font.family: Theme.fontDisplay
                                        font.variableAxes: Theme.displayAxes
                                        font.pixelSize: Theme?.fontSizeSm ?? 12
                                        font.weight: Theme?.fontWeightBold ?? Font.Bold
                                        color: layoutCard.isCurrent ? Theme.on_primary_container : Theme.on_surface
                                    }

                                    Rectangle {
                                        implicitWidth: badgeText.implicitWidth + 12
                                        height: 18
                                        radius: Theme.widgetRadius === 0 ? 0 : Math.round(height / 2)
                                        color: layoutCard.isCurrent
                                            ? Theme.alpha(Theme.on_primary_container, 0.14)
                                            : Theme.tonalSurface(3)
                                        border.color: Theme.isOutlined ? (layoutCard.isCurrent ? Theme.primary : Theme.widgetBorder) : "transparent"
                                        border.width: Theme.isOutlined ? 1 : 0

                                        Text {
                                            id: badgeText
                                            anchors.centerIn: parent
                                            horizontalAlignment: Text.AlignHCenter
                                            verticalAlignment: Text.AlignVCenter
                                            text: layoutCard.modelData.badge
                                            font.family: Theme.fontMono
                                            font.variableAxes: Theme.monoAxes
                                            font.pixelSize: 9
                                            font.weight: Theme.monoWeightMedium
                                            color: layoutCard.isCurrent ? Theme.on_primary_container : Theme.on_surface_variant
                                        }
                                    }

                                    Item { Layout.fillWidth: true }

                                    Text {
                                        visible: layoutCard.isCurrent
                                        text: Theme?.iconCheck ?? "✓"
                                        font.family: Theme?.fontIcon ?? "sans-serif"
                                        font.variableAxes: Theme?.iconAxes ?? ({})
                                        font.pixelSize: Theme?.fontSizeSm ?? 12
                                        font.weight: Theme?.fontWeightBold ?? Font.Bold
                                        color: Theme.on_primary_container
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: layoutCard.modelData.desc
                                    font.family: Theme.fontFamily
                                    font.variableAxes: Theme.sansAxes
                                    font.weight: Theme.fontWeightRegular
                                    font.pixelSize: Theme?.fontSizeXs ?? 10
                                    color: layoutCard.isCurrent ? Theme.on_primary_container : Theme.on_surface_variant
                                    opacity: layoutCard.isCurrent ? 0.85 : 1.0
                                    wrapMode: Text.Wrap
                                    lineHeight: 1.15
                                }
                            }

                            MouseArea {
                                id: cardMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.applyLayout(layoutCard.modelData.id);
                                    popup.open = false;
                                }
                            }
                        }
                    }

                    // escape hatch for people running custom lua layout generators
                    Rectangle {
                        id: customCard
                        Layout.fillWidth: true
                        Layout.topMargin: 8
                        implicitHeight: customCol.implicitHeight + ((Theme?.popupCardPadding ?? 10) * 2)
                        radius: popup.popupInnerR

                        readonly property bool isCustomActive: !root.layoutDefinitions.some(d => d.id === root.currentLayout)
                        color: isCustomActive ? Theme.primary_container : (Theme.isOled ? Theme.surface_container_low : Theme.tonalSurface(1))
                        border.color: isCustomActive ? Theme.primary : ((Theme.isOutlined || Theme.isOled) ? Theme.cardBorder : "transparent")
                        border.width: (isCustomActive || Theme.isOutlined || Theme.isOled) ? 1 : 0
                        clip: true

                        ColumnLayout {
                            id: customCol
                            anchors.fill: parent
                            anchors.margins: Theme?.popupCardPadding ?? 10
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Text {
                                    text: "{}"
                                    font.family: Theme?.fontMono ?? "monospace"
                                    font.variableAxes: Theme?.monoAxes ?? ({})
                                    font.pixelSize: Theme?.fontSizeMd ?? 13
                                    font.weight: Theme?.monoWeightBold ?? Font.Bold
                                    color: customCard.isCustomActive ? Theme.on_primary_container : Theme.primary
                                }

                                Text {
                                    text: "custom lua layout"
                                    font.family: Theme.fontDisplay
                                    font.variableAxes: Theme.displayAxes
                                    font.pixelSize: Theme?.fontSizeSm ?? 12
                                    font.weight: Theme?.fontWeightBold ?? Font.Bold
                                    color: customCard.isCustomActive ? Theme.on_primary_container : Theme.on_surface
                                }

                                Rectangle {
                                    implicitWidth: luaBadge.implicitWidth + 12
                                    height: 18
                                    radius: Theme.widgetRadius === 0 ? 0 : Math.round(height / 2)
                                    color: customCard.isCustomActive ? Theme.alpha(Theme.on_primary_container, 0.14) : Theme.tonalSurface(3)
                                    border.color: Theme.isOutlined ? (customCard.isCustomActive ? Theme.primary : Theme.widgetBorder) : "transparent"
                                    border.width: Theme.isOutlined ? 1 : 0

                                    Text {
                                        id: luaBadge
                                        anchors.centerIn: parent
                                        horizontalAlignment: Text.AlignHCenter
                                        verticalAlignment: Text.AlignVCenter
                                        text: "lua engine"
                                        font.family: Theme.fontMono
                                        font.variableAxes: Theme.monoAxes
                                        font.pixelSize: 9
                                        font.weight: Theme.monoWeightMedium
                                        color: customCard.isCustomActive ? Theme.on_primary_container : Theme.on_surface_variant
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                Text {
                                    visible: customCard.isCustomActive
                                    text: Theme?.iconCheck ?? "✓"
                                    font.family: Theme?.fontIcon ?? "sans-serif"
                                    font.variableAxes: Theme?.iconAxes ?? ({})
                                    font.pixelSize: Theme?.fontSizeSm ?? 12
                                    font.weight: Theme?.fontWeightBold ?? Font.Bold
                                    color: Theme.on_primary_container
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: "passes a custom layout or plugin name into hyprctl eval."
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.weight: Theme.fontWeightRegular
                                font.pixelSize: Theme?.fontSizeXs ?? 10
                                color: customCard.isCustomActive ? Theme.on_primary_container : Theme.on_surface_variant
                                opacity: customCard.isCustomActive ? 0.85 : 1.0
                                wrapMode: Text.Wrap
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Theme.connectedGap

                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 32
                                    readonly property real outerR: Theme.widgetRadius <= 0 ? 0 : Math.min(Theme.connectedOuterRadius, Math.round(height / 2))
                                    readonly property real innerR: Math.min(outerR, Theme.connectedInnerRadius)
                                    topLeftRadius: outerR
                                    bottomLeftRadius: outerR
                                    topRightRadius: innerR
                                    bottomRightRadius: innerR
                                    color: Theme.tonalSurface(2)
                                    border.color: luaInput.activeFocus ? Theme.primary : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                                    border.width: (luaInput.activeFocus || Theme.isOutlined) ? 1 : 0

                                    Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                    TextInput {
                                        id: luaInput
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 8
                                        verticalAlignment: TextInput.AlignVCenter
                                        font.family: Theme?.fontMono ?? "monospace"
                                        font.variableAxes: Theme?.monoAxes ?? ({})
                                        font.weight: Theme?.monoWeightRegular ?? Font.Normal
                                        font.pixelSize: Theme?.fontSizeSm ?? 11
                                        color: Theme.on_surface
                                        clip: true
                                        text: ""

                                        function submit() {
                                            if (luaInput.text.trim() !== "") {
                                                root.addCustomLayout(luaInput.text);
                                                popup.open = false;
                                                luaInput.text = "";
                                            }
                                        }

                                        Text {
                                            anchors.left: parent.left
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "enter custom layout name..."
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.weight: Theme.fontWeightRegular
                                            font.pixelSize: Theme?.fontSizeXs ?? 10
                                            color: Theme.on_surface_variant
                                            opacity: 0.6
                                            visible: luaInput.text === "" && !luaInput.activeFocus
                                        }

                                        onAccepted: submit()
                                    }
                                }

                                Rectangle {
                                    Layout.preferredWidth: applyBtnText.implicitWidth + 22
                                    Layout.preferredHeight: 32
                                    readonly property real outerR: Theme.widgetRadius <= 0 ? 0 : Math.min(Theme.connectedOuterRadius, Math.round(height / 2))
                                    readonly property real innerR: Math.min(outerR, Theme.connectedInnerRadius)
                                    topLeftRadius: applyMouse.pressed ? outerR : innerR
                                    bottomLeftRadius: applyMouse.pressed ? outerR : innerR
                                    topRightRadius: outerR
                                    bottomRightRadius: outerR
                                    color: applyMouse.pressed
                                        ? Theme.statePress(Theme.primary, Theme.on_primary)
                                        : (applyMouse.containsMouse ? Theme.stateHover(Theme.primary, Theme.on_primary) : Theme.primary)
                                    scale: applyMouse.pressed ? 0.94 : 1.0

                                    Behavior on topLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                    Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                                    Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }

                                    Text {
                                        id: applyBtnText
                                        anchors.centerIn: parent
                                        horizontalAlignment: Text.AlignHCenter
                                        verticalAlignment: Text.AlignVCenter
                                        text: "apply"
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme?.fontSizeXs ?? 10
                                        font.weight: Theme?.fontWeightBold ?? Font.Bold
                                        color: Theme.on_primary
                                    }

                                    MouseArea {
                                        id: applyMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: luaInput.submit()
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
