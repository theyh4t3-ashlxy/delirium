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

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        // Header Title & Search Bar
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.fillWidth: true
                height: 36
                radius: Theme.radiusMd
                color: Theme.widgetBg
                border.width: 1
                border.color: searchInput.activeFocus ? Theme.primary : Theme.widgetBorder

                Behavior on border.color { ColorAnimation { duration: Theme.animFast; easing.type: Theme.animColorEasing } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 6

                    Text {
                        text: Theme.iconSearch
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.fontSizeSm
                        color: searchInput.activeFocus ? Theme.primary : Theme.on_surface_variant
                    }

                    TextInput {
                        id: searchInput
                        Layout.fillWidth: true
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.weight: Theme.fontWeightRegular
                        font.pixelSize: Theme.fontSizeSm
                        color: Theme.on_surface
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
                            color: Theme.on_surface_variant
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    IconButton {
                        visible: searchInput.text !== ""
                        icon: Theme.iconClose
                        iconSize: Theme.fontSizeXs
                        implicitWidth: 20
                        implicitHeight: 20
                        onClicked: {
                            searchInput.text = "";
                            root.searchQuery = "";
                        }
                    }
                }
            }

            Rectangle {
                implicitWidth: countText.implicitWidth + 14
                height: 36
                radius: Theme.radiusMd
                color: Theme.pillBg
                border.color: Theme.widgetBorder
                border.width: 1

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

        // Category Filter Chips (Horizontal Scrollable)
        Flickable {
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
                    parent.contentX = Math.max(0, Math.min(parent.contentWidth - parent.width, parent.contentX - delta));
                }
            }

            RowLayout {
                id: catRow
                spacing: 6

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

                        implicitWidth: catLabel.implicitWidth + 16
                        height: 28
                        radius: Theme.radiusPill
                        color: isSelected ? Theme.primary_overlay : (catMouse.containsMouse ? Theme.widgetHover : Theme.pillBg)
                        border.width: 1
                        border.color: isSelected ? Theme.primary : Theme.widgetBorder
                        scale: catMouse.pressed ? 0.95 : 1.0

                        Behavior on color { ColorAnimation { duration: Theme.animFast; easing.type: Theme.animColorEasing } }
                        Behavior on border.color { ColorAnimation { duration: Theme.animFast; easing.type: Theme.animColorEasing } }
                        Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Theme.animEasing } }

                        Text {
                            id: catLabel
                            anchors.centerIn: parent
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: modelData.label
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: isSelected ? Theme.fontWeightBold : Theme.fontWeightRegular
                            color: isSelected ? Theme.primary : Theme.on_surface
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

        // Keybinds Cards List
        Flickable {
            id: bindsFlick
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentHeight: bindsCol.implicitHeight
            flickableDirection: Flickable.VerticalFlick
            boundsBehavior: Flickable.StopAtBounds
            clip: true

            WheelHandler {
                orientation: Qt.Vertical
                onWheel: (event) => {
                    const step = 48 * 2;
                    const delta = event.angleDelta.y > 0 ? -step : step;
                    parent.contentY = Math.max(0, Math.min(parent.contentHeight - parent.height, parent.contentY + delta));
                }
            }

            Column {
                id: bindsCol
                width: bindsFlick.width - (scrollTrack.visible ? 6 : 0)
                spacing: 6

                Repeater {
                    model: root.filteredBinds

                    delegate: Rectangle {
                        id: bindCard
                        required property var modelData

                        width: bindsCol.width
                        height: 48
                        radius: Theme.radiusMd
                        color: cardMouse.containsMouse ? Theme.widgetHover : Theme.cardBg
                        border.width: Theme.popupBorderWidth
                        border.color: cardMouse.containsMouse ? Theme.primary : Theme.cardBorder
                        clip: true

                        Behavior on color { ColorAnimation { duration: Theme.animFast; easing.type: Theme.animColorEasing } }
                        Behavior on border.color { ColorAnimation { duration: Theme.animFast; easing.type: Theme.animColorEasing } }

                        Rectangle {
                            visible: Theme.isGlass
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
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
                                spacing: 2

                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.desc
                                    font.family: Theme.fontDisplay
                                    font.variableAxes: Theme.displayAxes
                                    font.pixelSize: Theme.fontSizeSm
                                    font.weight: Theme.fontWeightBold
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

                            // Keycap Badges (<kbd> style)
                            Row {
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 4

                                Repeater {
                                    model: modelData.keys ?? []

                                    delegate: Rectangle {
                                        required property string modelData
                                        implicitWidth: kbdText.implicitWidth + 10
                                        height: 24
                                        radius: Theme.radiusSm
                                        color: Theme.pillBg
                                        border.width: 1
                                        border.color: Theme.widgetBorder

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
                                            color: modelData === "WIN" ? Theme.primary : Theme.on_surface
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

                // Empty state if nothing matches
                Rectangle {
                    visible: root.filteredBinds.length === 0
                    width: bindsCol.width
                    height: 120
                    radius: Theme.widgetRadius
                    color: "transparent"

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: Theme.iconSearch
                            font.family: Theme.fontIcon
                            font.variableAxes: Theme.iconAxes
                            font.pixelSize: Theme.fontSizeXl
                            color: Theme.on_surface_variant
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: "no keybinds match \"" + root.searchQuery + "\""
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
                radius: 1.5
                color: "transparent"
                visible: bindsFlick.visibleArea.heightRatio < 1.0

                Rectangle {
                    width: parent.width
                    readonly property real trackH: scrollTrack.height
                    readonly property real thumbH: Math.max(16, Math.min(trackH, bindsFlick.visibleArea.heightRatio * trackH))
                    height: thumbH
                    y: Math.max(0, Math.min(trackH - thumbH, bindsFlick.visibleArea.yPosition * trackH))
                    radius: 1.5
                    color: Theme.primary_overlay
                }
            }
        }
    }
}
