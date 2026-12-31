import QtQuick
import QtQuick.Layouts
import ".."
import "../controls"
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

BarPill {
    id: root

    readonly property bool isSharp: Theme.widgetRadius <= 0

    active: popup.open
    hovered: pwrMouse.containsMouse
    pressed: pwrMouse.pressed
    activeBg: Theme.error_overlay
    activeBorder: Theme.isOutlined ? Theme.error : "transparent"
    implicitWidth: (Theme?.isVertical ?? false) ? pillSize : Math.max(pillSize, pwrRow.implicitWidth + 16)

    Row {
        id: pwrRow
        anchors.centerIn: parent
        spacing: 4

        Text {
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: Theme.iconPower ?? "\uF8C7"
            font.family: Theme.fontIcon
            font.variableAxes: Theme.iconAxes
            font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeMd
            color: popup.open || pwrMouse.containsMouse ? Theme.error : Theme.on_surface

            Behavior on color {
                ColorAnimation {
                    duration: Theme.effectsFastDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.motionEffectsFast
                }
            }
        }
    }

    function syncAnchor() {
        let pos = root.mapToItem(null, 0, 0);
        if (!pos) return;
        popup.targetRelativeX = pos.x + (root.width / 2);
        popup.targetRelativeY = pos.y + (root.height / 2);
    }

    HoverFlyoutHandler {
        popup: popup
        mouseArea: pwrMouse
        updatePos: () => root.syncAnchor()
    }

    MouseArea {
        id: pwrMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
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
    }

    Connections {
        target: Settings
        function onRequestPowerMenuToggle() {
            root.syncAnchor();
            popup.open = !popup.open;
        }
        function onRequestPowerMenuOpen() {
            root.syncAnchor();
            popup.open = true;
        }
        function onRequestPowerMenuClose() {
            popup.open = false;
        }
    }

    PopupPanel {
        id: popup
        wantsFocus: true
        screen: root.barScreen
        cardWidth: 428
        cardHeight: Math.max(Theme.popupMinHeight, Math.min(Theme.popupMaxHeight, powerContentLayout.implicitHeight + (Theme.popupPadding * 2)))

        property string pendingAction: ""
        property int confirmCountdown: 0
        property int selectedIndex: -1

        function tonalCard(level) {
            return Theme.alpha(Theme.tonalSurface(level), Theme.isGlass ? Math.min(Theme.cardOpacity, 0.42 + level * 0.10) : Theme.cardOpacity);
        }

        readonly property var actionModel: [
            { key: "lock",      label: "lock",      sub: "lock current session", icon: Theme.iconLock ?? "\uE899",      span: 3, confirm: false, role: "primary" },
            { key: "suspend",   label: "sleep",     sub: "suspend to ram",       icon: Theme.iconSuspend ?? "\uF159",   span: 3, confirm: false, role: "primary" },
            { key: "hibernate", label: "hibernate", sub: "suspend to disk",      icon: Theme.iconHibernate ?? "\uE046", span: 3, confirm: true,  role: "warn" },
            { key: "logout",    label: "log out",   sub: "end wayland session",  icon: Theme.iconLogout ?? "\uE9BA",    span: 3, confirm: true,  role: "warn" },
            { key: "reboot",    label: "restart",   sub: "reboot machine",       icon: Theme.iconReboot ?? "\uF053",    span: 3, confirm: true,  role: "danger-soft" },
            { key: "poweroff",  label: "shut down", sub: Theme.getVibe(Theme.kaoSleepy + " goodnight", "power off system", "power off system"), icon: Theme.iconPower ?? "\uF8C7", span: 3, confirm: true, role: "error" }
        ]

        onOpenChanged: {
            if (!open) {
                confirmTimer.stop();
                pendingAction = "";
                confirmCountdown = 0;
                selectedIndex = -1;
            } else {
                powerKeyItem.forceActiveFocus();
            }
        }

        Timer {
            id: confirmTimer
            interval: 1000
            repeat: true
            onTriggered: {
                if (popup.confirmCountdown > 1) {
                    popup.confirmCountdown -= 1;
                } else {
                    popup.pendingAction = "";
                    popup.confirmCountdown = 0;
                    confirmTimer.stop();
                }
            }
        }

        readonly property string sessionScriptPath: decodeURIComponent(Qt.resolvedUrl("../scripts/session.py").toString().replace(/^file:\/\//, ""))

        function executeSessionAction(actionKey: string) {
            if (actionKey === "logout") {
                Hyprland?.dispatch?.("hl.dsp.exit()");
            }
            Quickshell.execDetached(["python3", sessionScriptPath, actionKey]);
        }

        function triggerAction(actionKey: string, needsConfirm: bool) {
            if (needsConfirm) {
                if (popup.pendingAction === actionKey) {
                    confirmTimer.stop();
                    popup.pendingAction = "";
                    popup.confirmCountdown = 0;
                    popup.open = false;
                    executeSessionAction(actionKey);
                } else {
                    popup.pendingAction = actionKey;
                    popup.confirmCountdown = 3;
                    confirmTimer.restart();
                }
            } else {
                popup.open = false;
                executeSessionAction(actionKey);
            }
        }

        content: ColumnLayout {
            id: powerContentLayout
            anchors.fill: parent
            spacing: Theme.popupSpacing + 2

            Item {
                id: powerKeyItem
                focus: popup.open
                width: 0
                height: 0

                Keys.onPressed: (event) => {
                    if (event.key === Qt.Key_Escape) {
                        if (popup.pendingAction !== "") {
                            confirmTimer.stop();
                            popup.pendingAction = "";
                            popup.confirmCountdown = 0;
                        } else {
                            popup.open = false;
                        }
                        event.accepted = true;
                        return;
                    }
                    let count = popup.actionModel.length;
                    if (event.key === Qt.Key_Right || event.key === Qt.Key_Down || event.key === Qt.Key_Tab) {
                        popup.selectedIndex = (popup.selectedIndex + 1) % count;
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Up) {
                        popup.selectedIndex = (popup.selectedIndex - 1 + count) % count;
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                        if (popup.selectedIndex >= 0 && popup.selectedIndex < count) {
                            let item = popup.actionModel[popup.selectedIndex];
                            popup.triggerAction(item.key, item.confirm);
                            event.accepted = true;
                        }
                    } else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_6) {
                        let idx = event.key - Qt.Key_1;
                        popup.selectedIndex = idx;
                        let item = popup.actionModel[idx];
                        popup.triggerAction(item.key, item.confirm);
                        event.accepted = true;
                    }
                }
            }

            // Hero header
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 42
                    Layout.preferredHeight: 42
                    radius: root.isSharp ? 0 : Math.min(Theme.radiusLg, Math.round(height / 2))
                    color: popup.pendingAction !== "" ? Theme.error_container : Theme.error_overlay
                    border.width: Theme.isOutlined ? 1 : 0
                    border.color: Theme.alpha(Theme.error, 0.45)

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.effectsFastDuration
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Theme.motionEffectsFast
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: Theme.iconPower ?? "\uF8C7"
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeSm : Theme.fontSizeLg
                        color: popup.pendingAction !== "" ? Theme.on_error_container : Theme.error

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
                        text: popup.pendingAction !== "" ? ("confirm " + popup.pendingAction + "?") : "session & power"
                        font.family: Theme.fontDisplay
                        font.variableAxes: Theme.displayAxes
                        font.pixelSize: Theme.fontSizeMd
                        font.weight: Theme.fontWeightBold
                        color: popup.pendingAction !== "" ? Theme.error : Theme.on_surface
                        elide: Text.ElideRight
                        Layout.fillWidth: true

                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.effectsFastDuration
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Theme.motionEffectsFast
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: popup.pendingAction !== ""
                            ? ("press again within " + popup.confirmCountdown + "s or hit esc to cancel")
                            : Theme.getFlavor(
                                "system",
                                Theme.getVibe(Theme.kaoTableFlip + " choose your destiny", "keys 1–6 or arrows · enter to run", "keys 1–6 or arrows · enter to run")
                            )
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.weight: Theme.fontWeightRegular
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.on_surface_variant
                        elide: Text.ElideRight
                    }
                }

                IconButton {
                    icon: Theme.iconClose ?? "✕"
                    iconSize: Theme.fontSizeSm
                    tooltip: "close menu"
                    onClicked: popup.open = false
                }
            }

            // Expressive squircle <-> pill action grid
            GridLayout {
                Layout.fillWidth: true
                columns: 6
                rowSpacing: 8
                columnSpacing: 8

                Repeater {
                    model: popup.actionModel

                    delegate: Rectangle {
                        id: actionCard
                        required property var modelData
                        required property int index

                        Layout.fillWidth: true
                        Layout.columnSpan: modelData.span
                        Layout.preferredWidth: modelData.span
                        implicitHeight: 68
                        clip: true

                        readonly property bool isConfirming: popup.pendingAction === modelData.key
                        readonly property bool isKeyFocus: popup.selectedIndex === index
                        readonly property bool isHoverOrFocus: cardMouse.containsMouse || isKeyFocus
                        readonly property bool isHardDanger: modelData.role === "error"
                        readonly property bool isSoftDanger: modelData.role === "danger-soft"
                        readonly property bool isWarn: modelData.role === "warn"

                        readonly property color accentColor: {
                            if (isHardDanger || isSoftDanger) return Theme.error;
                            if (isWarn) return Theme.warn;
                            return Theme.primary;
                        }
                        readonly property color confirmBg: (isHardDanger || isSoftDanger) ? Theme.error_container : Theme.warn_container
                        readonly property color confirmFg: (isHardDanger || isSoftDanger) ? Theme.on_error_container : Theme.on_warn_container

                        readonly property color restingBg: {
                            if (isHardDanger) return Theme.blend(popup.tonalCard(2), Theme.error, Theme.isOled ? 0.16 : 0.14);
                            if (isSoftDanger) return Theme.blend(popup.tonalCard(2), Theme.error, Theme.isOled ? 0.08 : 0.07);
                            if (isWarn) return Theme.blend(popup.tonalCard(2), Theme.warn, 0.06);
                            return popup.tonalCard(1);
                        }

                        readonly property color baseBg: {
                            if (isConfirming) return confirmBg;
                            if (isHoverOrFocus) return Theme.stateHover(restingBg, accentColor);
                            return restingBg;
                        }

                        readonly property real cardPad: 10
                        readonly property real restR: root.isSharp ? 0 : Math.min(Math.round(height / 2), Math.max(12, Theme.radiusLg))
                        readonly property real activeR: root.isSharp ? 0 : Math.round(height / 2)

                        radius: (isConfirming || cardMouse.pressed) ? activeR : (isHoverOrFocus ? Math.min(activeR, restR + 6) : restR)
                        color: cardMouse.pressed ? Theme.statePress(baseBg, accentColor) : baseBg
                        border.width: (isConfirming || isKeyFocus || cardMouse.containsMouse || Theme.isOutlined) ? (isConfirming || isKeyFocus ? 1.5 : 1) : 0
                        border.color: {
                            if (isConfirming || isKeyFocus) return accentColor;
                            if (cardMouse.containsMouse) return Theme.alpha(accentColor, 0.55);
                            return Theme.isOutlined ? Theme.widgetBorder : "transparent";
                        }

                        scale: cardMouse.pressed ? 0.96 : (cardMouse.containsMouse ? 1.015 : 1.0)

                        Behavior on radius {
                            NumberAnimation {
                                duration: Theme.spatialFastDuration
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Theme.motionSpatialFast
                            }
                        }
                        Behavior on scale {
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
                        Behavior on border.color {
                            ColorAnimation {
                                duration: Theme.effectsFastDuration
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Theme.motionEffectsFast
                            }
                        }

                        // live 3s countdown bar inset inside card corners so rounded radii never clip/poke
                        Item {
                            visible: actionCard.isConfirming
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: root.isSharp ? 4 : Math.max(10, Math.round(actionCard.radius * 0.65))
                            anchors.rightMargin: root.isSharp ? 4 : Math.max(10, Math.round(actionCard.radius * 0.65))
                            anchors.bottomMargin: 5
                            height: 3

                            Rectangle {
                                anchors.fill: parent
                                radius: root.isSharp ? 0 : 1.5
                                color: Theme.alpha(actionCard.accentColor, 0.22)
                            }

                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: Math.max(0, parent.width * (popup.confirmCountdown / 3.0))
                                radius: root.isSharp ? 0 : 1.5
                                color: actionCard.accentColor

                                Behavior on width {
                                    NumberAnimation {
                                        duration: 280
                                        easing.type: Easing.OutCubic
                                    }
                                }
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: actionCard.cardPad
                            anchors.rightMargin: actionCard.cardPad
                            spacing: 10

                            Rectangle {
                                Layout.preferredWidth: 38
                                Layout.preferredHeight: 38
                                readonly property real maxIconR: Math.round(height / 2)
                                radius: root.isSharp
                                    ? 0
                                    : (actionCard.isConfirming || actionCard.isHoverOrFocus
                                        ? maxIconR
                                        : Math.min(maxIconR, Math.max(8, Theme.innerRadius(actionCard.restR, actionCard.cardPad))))
                                color: actionCard.isConfirming
                                    ? Theme.alpha(actionCard.confirmFg, 0.16)
                                    : Theme.alpha(actionCard.accentColor, actionCard.isHardDanger ? 0.22 : 0.14)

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
                                    text: actionCard.modelData.icon
                                    font.family: Theme.fontIcon
                                    font.variableAxes: Theme.iconAxes
                                    font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeMd
                                    color: actionCard.isConfirming ? actionCard.confirmFg : actionCard.accentColor
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                Text {
                                    text: actionCard.isConfirming
                                        ? ("confirm (" + popup.confirmCountdown + "s)")
                                        : actionCard.modelData.label
                                    font.family: Theme.fontFamily
                                    font.variableAxes: Theme.sansAxes
                                    font.pixelSize: Theme.fontSizeSm
                                    font.weight: Theme.fontWeightBold
                                    color: actionCard.isConfirming
                                        ? actionCard.confirmFg
                                        : (actionCard.isHardDanger ? Theme.error : Theme.on_surface)
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                Text {
                                    text: actionCard.isConfirming ? "click again to run" : actionCard.modelData.sub
                                    font.family: Theme.fontFamily
                                    font.variableAxes: Theme.sansAxes
                                    font.weight: Theme.fontWeightRegular
                                    font.pixelSize: 10
                                    color: actionCard.isConfirming ? actionCard.confirmFg : Theme.on_surface_variant
                                    opacity: actionCard.isConfirming ? 0.9 : 0.85
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: 20
                                Layout.preferredHeight: 20
                                Layout.alignment: Qt.AlignTop
                                Layout.topMargin: 2
                                radius: root.isSharp ? 0 : Math.min(Math.round(height / 2), 6)
                                color: actionCard.isConfirming
                                    ? Theme.alpha(actionCard.confirmFg, 0.16)
                                    : Theme.alpha(Theme.on_surface, Theme.isLightMode ? 0.06 : 0.08)

                                Text {
                                    anchors.centerIn: parent
                                    text: String(actionCard.index + 1)
                                    font.family: Theme.fontMono
                                    font.variableAxes: Theme.monoAxes
                                    font.pixelSize: 10
                                    font.weight: Theme.monoWeightBold
                                    color: actionCard.isConfirming ? actionCard.confirmFg : Theme.on_surface_variant
                                }
                            }
                        }

                        MouseArea {
                            id: cardMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                popup.selectedIndex = actionCard.index;
                                popup.triggerAction(actionCard.modelData.key, actionCard.modelData.confirm);
                            }
                        }
                    }
                }
            }

            // Footer keycap hint strip
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Repeater {
                    model: [
                        { key: "1–6", act: "run" },
                        { key: "arrows", act: "move" },
                        { key: "esc", act: "cancel" }
                    ]
                    delegate: RowLayout {
                        required property var modelData
                        spacing: 4

                        Rectangle {
                            height: 18
                            implicitWidth: kHintTxt.implicitWidth + 10
                            radius: root.isSharp ? 0 : Math.min(Math.round(height / 2), 6)
                            color: popup.tonalCard(0)
                            border.width: Theme.isOutlined ? 1 : 0
                            border.color: Theme.widgetBorder

                            Text {
                                id: kHintTxt
                                anchors.centerIn: parent
                                text: modelData.key
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.pixelSize: 10
                                color: Theme.textSecondary
                            }
                        }
                        Text {
                            text: modelData.act
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.pixelSize: 10
                            color: Theme.on_surface_variant
                        }
                    }
                }

                Item { Layout.fillWidth: true }
            }
        }
    }
}
