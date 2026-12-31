import QtQuick
import ".."
import "../controls"
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

BarPill {
    id: cafRoot

    active: !IdleService.enabled
    hovered: cafMouse.containsMouse
    pressed: cafMouse.pressed
    activeBorder: Theme.isOutlined ? Theme.primary : "transparent"
    clip: true
    implicitWidth: Theme.isVertical
        ? pillSize
        : Math.max(pillSize, cafRow.implicitWidth + ((cafRoot.active || cafMouse.containsMouse || cafPopup.open) ? 20 : 16))

    Behavior on implicitWidth {
        NumberAnimation {
            duration: Theme.spatialFastDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.motionSpatialFast
        }
    }

    function toggleInhibit() {
        IdleService.enabled = !IdleService.enabled;
    }

    Row {
        id: cafRow
        anchors.centerIn: parent
        spacing: 5

        Text {
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: Theme.iconCoffee
            font.family: Theme.fontIcon
            font.variableAxes: Theme.iconAxes
            font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeMd
            color: cafRoot.active || cafPopup.open ? Theme.primary : Theme.on_surface

            Behavior on color {
                ColorAnimation {
                    duration: Theme.effectsFastDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.motionEffectsFast
                }
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: !Theme.isVertical && (cafRoot.active || cafMouse.containsMouse || cafPopup.open)
            text: cafRoot.active ? "awake" : "idle"
            font.family: Theme.fontFamily
            font.variableAxes: Theme.sansAxes
            font.pixelSize: Theme.fontSizeXs
            font.weight: cafRoot.active ? Theme.fontWeightBold : Theme.fontWeightMedium
            color: cafRoot.active ? Theme.primary : Theme.on_surface

            Behavior on color {
                ColorAnimation {
                    duration: Theme.effectsFastDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.motionEffectsFast
                }
            }
        }
    }

    IdlePopup {
        id: cafPopup
        screen: cafRoot.barScreen
    }

    function syncAnchor() {
        let pt = cafRoot.mapToItem(null, 0, 0);
        if (!pt) return;
        if (Theme.isVertical) {
            cafPopup.targetRelativeY = pt.y + (cafRoot.height / 2);
        } else {
            cafPopup.targetRelativeX = pt.x + (cafRoot.width / 2);
        }
    }

    HoverFlyoutHandler {
        id: idleHoverHandler
        popup: cafPopup
        mouseArea: cafMouse
        updatePos: () => cafRoot.syncAnchor()
    }

    MouseArea {
        id: cafMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                idleHoverHandler.handlePillClick();
            } else {
                cafRoot.toggleInhibit();
            }
        }
    }

    Connections {
        target: Settings
        function onRequestIdleToggle() {
            if (!cafRoot.barScreen || Quickshell.screens.length <= 1 || (cafRoot.barMonitor && Hyprland.focusedMonitor && cafRoot.barMonitor.id === Hyprland.focusedMonitor.id)) {
                cafRoot.syncAnchor();
                cafPopup.open = !cafPopup.open;
            }
        }
        function onRequestIdleOpen() {
            if (!cafRoot.barScreen || Quickshell.screens.length <= 1 || (cafRoot.barMonitor && Hyprland.focusedMonitor && cafRoot.barMonitor.id === Hyprland.focusedMonitor.id)) {
                cafRoot.syncAnchor();
                cafPopup.pinned = true;
                cafPopup.open = true;
            }
        }
        function onRequestIdleClose() {
            cafPopup.pinned = false;
            cafPopup.open = false;
        }
    }
}
