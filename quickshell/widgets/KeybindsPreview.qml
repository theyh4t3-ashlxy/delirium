import QtQuick
import QtQuick.Layouts
import ".."
import "../controls"
import Quickshell

Item {
    id: root

    property string searchQuery: ""
    property string activeCategory: "all"
    property int itemHeight: 40

    implicitWidth: 440
    implicitHeight: 520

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

    function isModKey(label) {
        const up = String(label || "").toUpperCase();
        return up === "WIN" || up === "SUPER" || up === "CTRL" || up === "ALT" || up === "SHIFT";
    }

    readonly property var categoryOrder: ["shell", "windows", "navigation", "workspaces", "hardware"]
    readonly property var categoryLabels: ({
        shell: "shell & desktop",
        windows: "window management",
        navigation: "ijkl navigation",
        workspaces: "workspaces",
        hardware: "hardware controls"
    })

    readonly property var allBinds: [
        // shell & desktop (cli)
        { keys: ["WIN", "D"], desc: "toggle app launcher", category: "shell", action: "cli launcher" },
        { keys: ["WIN", "E"], desc: "open file manager (yazi / dolphin)", category: "shell", action: "cli files" },
        { keys: ["WIN", "S"], desc: "toggle shell dashboard", category: "shell", action: "cli dashboard" },
        { keys: ["WIN", "Z"], desc: "toggle quick notes & tasks", category: "shell", action: "cli notes" },
        { keys: ["WIN", "N"], desc: "toggle notification center", category: "shell", action: "cli notifs" },
        { keys: ["WIN", "V"], desc: "toggle clipboard history", category: "shell", action: "cli clipboard" },
        { keys: ["WIN", "W"], desc: "toggle wallpaper browser", category: "shell", action: "cli wallpaper" },
        { keys: ["WIN", "A"], desc: "toggle volume & audio menu", category: "shell", action: "cli audio" },
        { keys: ["WIN", "M"], desc: "open audio mixer", category: "shell", action: "cli mixer" },
        { keys: ["WIN", "B"], desc: "toggle do not disturb / focus", category: "shell", action: "cli focus" },
        { keys: ["WIN", "C"], desc: "open shell settings", category: "shell", action: "cli config" },
        { keys: ["WIN", "ESCAPE"], desc: "toggle power menu", category: "shell", action: "cli powermenu" },
        { keys: ["WIN", "END"], desc: "lock session", category: "shell", action: "cli lock" },
        { keys: ["WIN", "X"], desc: "lock session (quick key)", category: "shell", action: "cli lock" },
        { keys: ["WIN", "SHIFT", "END"], desc: "log out / stop session", category: "shell", action: "uwsm stop" },
        { keys: ["Print"], desc: "capture screenshot (interactive)", category: "shell", action: "cli screenshot" },
        { keys: ["ALT", "F9"], desc: "toggle screen recorder", category: "shell", action: "cli record" },
        { keys: ["CTRL", "SHIFT", "ESCAPE"], desc: "toggle system stats", category: "shell", action: "cli stats" },
        { keys: ["WIN", "ALT", "W"], desc: "toggle wi-fi drawer", category: "shell", action: "cli wifi" },
        { keys: ["WIN", "ALT", "B"], desc: "toggle bluetooth drawer", category: "shell", action: "cli bluetooth" },
        { keys: ["WIN", "ALT", "G"], desc: "toggle vpn menu", category: "shell", action: "cli vpn" },
        { keys: ["WIN", "ALT", "H"], desc: "toggle hotspot menu", category: "shell", action: "cli hotspot" },
        { keys: ["WIN", "ALT", "I"], desc: "toggle audio input devices", category: "shell", action: "cli audioin" },

        // window management
        { keys: ["WIN", "Q"], desc: "close active window", category: "windows", action: "hl.dsp.window.close()" },
        { keys: ["WIN", "T"], desc: "launch terminal (kitty)", category: "windows", action: "uwsm app -- kitty" },
        { keys: ["WIN", "F"], desc: "toggle fullscreen", category: "windows", action: "hl.dsp.window.fullscreen()" },
        { keys: ["WIN", "SPACE"], desc: "toggle floating (unpins sticky)", category: "windows", action: "unpin + hl.dsp.window.float" },
        { keys: ["WIN", "SHIFT", "SPACE"], desc: "sticky pip mode (float + pin)", category: "windows", action: "synchronized float+pin" },

        // navigation (ijkl)
        { keys: ["WIN", "I"], desc: "focus window up", category: "navigation", action: "focus up" },
        { keys: ["WIN", "K"], desc: "focus window down", category: "navigation", action: "focus down" },
        { keys: ["WIN", "J"], desc: "focus window left", category: "navigation", action: "focus left" },
        { keys: ["WIN", "L"], desc: "focus window right", category: "navigation", action: "focus right" },
        { keys: ["WIN", "SHIFT", "I"], desc: "swap window up", category: "navigation", action: "swap up" },
        { keys: ["WIN", "SHIFT", "K"], desc: "swap window down", category: "navigation", action: "swap down" },
        { keys: ["WIN", "SHIFT", "J"], desc: "swap window left", category: "navigation", action: "swap left" },
        { keys: ["WIN", "SHIFT", "L"], desc: "swap window right", category: "navigation", action: "swap right" },
        { keys: ["WIN", "L-Click"], desc: "drag / move window", category: "navigation", action: "mouse:272" },
        { keys: ["WIN", "R-Click"], desc: "resize window", category: "navigation", action: "mouse:273" },

        // workspaces
        { keys: ["WIN", "1..0"], desc: "switch to workspace 1-10", category: "workspaces", action: "focus workspace" },
        { keys: ["WIN", "SHIFT", "1..0"], desc: "move window to workspace 1-10", category: "workspaces", action: "hl.dsp.window.move" },

        // hardware controls
        { keys: ["Vol Up / Down"], desc: "adjust system volume (5%, max 1.5)", category: "hardware", action: "wpctl set-volume" },
        { keys: ["Brightness ±"], desc: "adjust display backlight (5%)", category: "hardware", action: "brightnessctl" },
        { keys: ["XF86Display"], desc: "toggle display power (dpms)", category: "hardware", action: "hl.dsp.dpms" },
        { keys: ["Mute / MicMute"], desc: "toggle output / input mute", category: "hardware", action: "wpctl set-mute" },
        { keys: ["WLAN"], desc: "toggle wi-fi radio", category: "hardware", action: "nmcli radio wifi" },
        { keys: ["XF86Favorites"], desc: "lock session", category: "hardware", action: "cli lock" },
        { keys: ["XF86NotificationCenter"], desc: "toggle notification center", category: "hardware", action: "cli notifs" },
        { keys: ["XF86PickupPhone"], desc: "mute microphone", category: "hardware", action: "wpctl set-mute" },
        { keys: ["XF86HangupPhone"], desc: "play / pause active player", category: "hardware", action: "playerctl play-pause" }
    ]

    readonly property var filteredBinds: {
        const q = (root.searchQuery ?? "").toLowerCase().trim();
        const cat = root.activeCategory;

        return allBinds.filter(item => {
            if (cat !== "all" && item.category !== cat) return false;
            if (q === "") return true;

            const matchesDesc = (item.desc ?? "").toLowerCase().includes(q);
            const matchesAction = (item.action ?? "").toLowerCase().includes(q);
            const matchesKey = item.keys && item.keys.some(k => k.toLowerCase().includes(q));

            return matchesDesc || matchesAction || matchesKey;
        });
    }

    readonly property var groupedBinds: {
        const map = {};
        const list = root.filteredBinds;
        for (let i = 0; i < list.length; i++) {
            const item = list[i];
            const key = item.category || "other";
            if (!map[key]) map[key] = [];
            map[key].push(item);
        }
        const groups = [];
        for (let i = 0; i < root.categoryOrder.length; i++) {
            const key = root.categoryOrder[i];
            if (map[key] && map[key].length > 0) {
                groups.push({
                    id: key,
                    label: root.categoryLabels[key] || key,
                    items: map[key]
                });
            }
        }
        return groups;
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        // Search Capsule & Count Badge
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 38
                radius: root.pillR(height)
                color: searchInput.activeFocus ? root.surfaceTier(3) : root.surfaceTier(2)
                border.width: (searchInput.activeFocus || Theme.isOutlined) ? 1 : 0
                border.color: searchInput.activeFocus ? Theme.primary : (Theme.isOutlined ? Theme.widgetBorder : "transparent")

                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 10
                    spacing: 8

                    Text {
                        text: Theme.iconSearch
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
                        color: searchInput.activeFocus ? Theme.primary : Theme.on_surface_variant

                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                    }

                    TextInput {
                        id: searchInput
                        Layout.fillWidth: true
                        verticalAlignment: TextInput.AlignVCenter
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.weight: Theme.fontWeightRegular
                        font.pixelSize: Theme.fontSizeSm
                        color: Theme.on_surface
                        selectionColor: Theme.primary_container
                        selectedTextColor: Theme.on_primary_container
                        clip: true
                        selectByMouse: true
                        text: root.searchQuery
                        onTextChanged: root.searchQuery = text

                        Text {
                            visible: parent.text === "" && !parent.activeFocus
                            text: "search keybinds, actions, or keys..."
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.weight: Theme.fontWeightRegular
                            font.pixelSize: Theme.fontSizeSm
                            color: Theme.on_surface_disabled
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    IconButton {
                        visible: searchInput.text !== ""
                        icon: Theme.iconClose
                        iconSize: Theme.fontSizeXs
                        implicitWidth: 22
                        implicitHeight: 22
                        onClicked: {
                            searchInput.text = "";
                            root.searchQuery = "";
                            searchInput.forceActiveFocus();
                        }
                    }
                }
            }

            Rectangle {
                implicitWidth: countText.implicitWidth + 18
                Layout.preferredHeight: 38
                radius: root.pillR(height)
                color: Theme.primary_overlay
                border.color: Theme.isOutlined ? Theme.primary : "transparent"
                border.width: Theme.isOutlined ? 1 : 0

                Text {
                    id: countText
                    anchors.centerIn: parent
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: root.filteredBinds.length + " binds"
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Theme.monoWeightBold
                    color: Theme.primary
                }
            }
        }

        // Category Filter Chips (Horizontal Scrollable Connected/Morphing Pills)
        Flickable {
            id: catFlick
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            contentWidth: catRow.implicitWidth
            flickableDirection: Flickable.HorizontalFlick
            boundsBehavior: Flickable.StopAtBounds
            clip: true

            WheelHandler {
                orientation: Qt.Vertical
                onWheel: (event) => {
                    const delta = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
                    const maxX = Math.max(0, catFlick.contentWidth - catFlick.width);
                    catFlick.contentX = Math.max(0, Math.min(maxX, catFlick.contentX - delta));
                }
            }

            RowLayout {
                id: catRow
                height: catFlick.height
                spacing: 4

                Repeater {
                    model: [
                        { id: "all", label: "all" },
                        { id: "shell", label: "shell & desktop" },
                        { id: "windows", label: "windows" },
                        { id: "navigation", label: "ijkl nav" },
                        { id: "workspaces", label: "workspaces" },
                        { id: "hardware", label: "hardware" }
                    ]

                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool isSelected: root.activeCategory === modelData.id

                        implicitWidth: catLabel.implicitWidth + (isSelected ? 22 : 18)
                        height: 28
                        radius: root.isSharp ? 0 : (isSelected ? Math.min(10, Math.round(height / 2)) : Math.round(height / 2))
                        color: isSelected
                            ? Theme.primary
                            : (catMouse.containsMouse ? root.surfaceTier(3) : root.surfaceTier(2))
                        border.width: Theme.isOutlined ? 1 : 0
                        border.color: isSelected ? Theme.primary : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                        scale: catMouse.pressed ? 0.94 : 1.0

                        Behavior on implicitWidth { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        Text {
                            id: catLabel
                            anchors.centerIn: parent
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: modelData.label
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: isSelected ? Theme.fontWeightBold : Theme.fontWeightMedium
                            color: isSelected ? Theme.on_primary : Theme.on_surface_variant

                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                        }

                        MouseArea {
                            id: catMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.activeCategory = modelData.id
                        }
                    }
                }
            }
        }

        // Grouped Shortcut Rows
        Flickable {
            id: bindsFlick
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentHeight: bindsCol.implicitHeight + 6
            flickableDirection: Flickable.VerticalFlick
            boundsBehavior: Flickable.StopAtBounds
            clip: true

            WheelHandler {
                orientation: Qt.Vertical
                onWheel: (event) => {
                    const step = 48 * 2;
                    const delta = event.angleDelta.y > 0 ? -step : step;
                    const maxY = Math.max(0, bindsFlick.contentHeight - bindsFlick.height);
                    bindsFlick.contentY = Math.max(0, Math.min(maxY, bindsFlick.contentY + delta));
                }
            }

            Column {
                id: bindsCol
                width: bindsFlick.width - (scrollTrack.visible ? 8 : 0)
                spacing: 12

                Repeater {
                    model: root.groupedBinds

                    delegate: Column {
                        id: groupBlock
                        required property var modelData
                        width: bindsCol.width
                        spacing: 3

                        // Group header
                        RowLayout {
                            width: groupBlock.width
                            spacing: 6

                            Text {
                                text: groupBlock.modelData.label
                                font.family: Theme.fontDisplay
                                font.variableAxes: Theme.displayAxes
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Theme.fontWeightBold
                                color: Theme.primary
                                Layout.leftMargin: 4
                            }

                            Rectangle {
                                Layout.preferredHeight: 16
                                implicitWidth: grpCountTxt.implicitWidth + 10
                                radius: root.pillR(16)
                                color: root.surfaceTier(2)

                                Text {
                                    id: grpCountTxt
                                    anchors.centerIn: parent
                                    text: String(groupBlock.modelData.items.length)
                                    font.family: Theme.fontMono
                                    font.variableAxes: Theme.monoAxes
                                    font.pixelSize: 9
                                    font.weight: Theme.monoWeightBold
                                    color: Theme.on_surface_variant
                                }
                            }

                            Item { Layout.fillWidth: true }
                        }

                        Column {
                            width: groupBlock.width
                            spacing: Theme.connectedGap

                            Repeater {
                                model: groupBlock.modelData.items

                                delegate: Rectangle {
                                    id: bindCard
                                    required property var modelData
                                    required property int index

                                    readonly property int groupLen: groupBlock.modelData.items.length
                                    readonly property bool isFirst: index === 0
                                    readonly property bool isLast: index === groupLen - 1
                                    readonly property real topR: isFirst ? root.cardOuterR : root.groupInnerR
                                    readonly property real botR: isLast ? root.cardOuterR : root.groupInnerR

                                    width: groupBlock.width
                                    height: Math.max(46, root.itemHeight + 8)
                                    topLeftRadius: topR
                                    topRightRadius: topR
                                    bottomLeftRadius: botR
                                    bottomRightRadius: botR
                                    color: cardMouse.containsMouse ? root.surfaceTier(3) : root.surfaceTier(1)
                                    border.width: (cardMouse.containsMouse || Theme.isOutlined) ? 1 : 0
                                    border.color: cardMouse.containsMouse
                                        ? Theme.alpha(Theme.primary, 0.48)
                                        : (Theme.isOutlined ? Theme.cardBorder : "transparent")
                                    clip: true

                                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                                    Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                    Rectangle {
                                        visible: Theme.isGlass && bindCard.isFirst
                                        anchors.top: parent.top
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.leftMargin: bindCard.topR
                                        anchors.rightMargin: bindCard.topR
                                        height: 1
                                        color: Theme.glassHighlight
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 12
                                        spacing: 10

                                        // Action & Description
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            Layout.alignment: Qt.AlignVCenter
                                            spacing: 1

                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.desc
                                                font.family: Theme.fontDisplay
                                                font.variableAxes: Theme.displayAxes
                                                font.pixelSize: Theme.fontSizeSm
                                                font.weight: Theme.fontWeightDemiBold
                                                color: Theme.on_surface
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.action
                                                font.family: Theme.fontMono
                                                font.variableAxes: Theme.monoAxes
                                                font.weight: Theme.monoWeightRegular
                                                font.pixelSize: Theme.fontSizeXs
                                                color: Theme.on_surface_variant
                                                elide: Text.ElideRight
                                            }
                                        }

                                        // Pill Keycaps
                                        Row {
                                            Layout.alignment: Qt.AlignVCenter
                                            spacing: 4

                                            Repeater {
                                                model: modelData.keys ?? []

                                                delegate: Rectangle {
                                                    required property string modelData
                                                    readonly property bool isMod: root.isModKey(modelData)

                                                    implicitWidth: Math.max(24, kbdText.implicitWidth + 14)
                                                    height: 24
                                                    radius: root.pillR(height)
                                                    color: isMod ? Theme.primary_overlay : root.surfaceTier(3)
                                                    border.width: Theme.isOutlined ? 1 : 0
                                                    border.color: isMod
                                                        ? Theme.alpha(Theme.primary, 0.5)
                                                        : (Theme.isOutlined ? Theme.widgetBorder : "transparent")

                                                    Text {
                                                        id: kbdText
                                                        anchors.centerIn: parent
                                                        horizontalAlignment: Text.AlignHCenter
                                                        verticalAlignment: Text.AlignVCenter
                                                        text: modelData
                                                        font.family: Theme.fontMono
                                                        font.variableAxes: Theme.monoAxes
                                                        font.pixelSize: Theme.fontSizeXs
                                                        font.weight: Theme.monoWeightBold
                                                        color: isMod ? Theme.primary : Theme.on_surface
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: cardMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                    }
                                }
                            }
                        }
                    }
                }

                // Empty state
                Rectangle {
                    visible: root.filteredBinds.length === 0
                    width: bindsCol.width
                    height: 150
                    radius: root.cardOuterR
                    color: root.surfaceTier(1)
                    border.width: Theme.isOutlined ? 1 : 0
                    border.color: Theme.isOutlined ? Theme.cardBorder : "transparent"

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 8

                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth: 44
                            Layout.preferredHeight: 44
                            radius: root.pillR(44)
                            color: root.surfaceTier(2)

                            Text {
                                anchors.centerIn: parent
                                text: Theme.iconSearch
                                font.family: Theme.fontIcon
                                font.variableAxes: Theme.iconAxes
                                font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeSm : Theme.fontSizeLg
                                color: Theme.on_surface_variant
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            Layout.leftMargin: 16
                            Layout.rightMargin: 16
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: "no keybinds match \"" + root.searchQuery + "\""
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.family: Theme.fontSans
                            font.variableAxes: Theme.sansAxes
                            font.weight: Theme.fontWeightRegular
                            font.pixelSize: Theme.fontSizeSm
                            color: Theme.on_surface_variant
                        }
                    }
                }
            }

            Rectangle {
                id: scrollTrack
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.margins: 2
                width: 3
                radius: root.isSharp ? 0 : 1.5
                color: "transparent"
                visible: bindsFlick.visibleArea.heightRatio < 1.0

                Rectangle {
                    width: parent.width
                    readonly property real trackH: scrollTrack.height
                    readonly property real thumbH: Math.max(16, Math.min(trackH, bindsFlick.visibleArea.heightRatio * trackH))
                    height: thumbH
                    y: Math.max(0, Math.min(trackH - thumbH, bindsFlick.visibleArea.yPosition * trackH))
                    radius: root.isSharp ? 0 : 1.5
                    color: Theme.alpha(Theme.primary, 0.55)
                }
            }
        }
    }
}
