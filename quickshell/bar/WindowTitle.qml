import QtQuick
import QtQuick.Layouts
import ".."
import "../controls"
import Quickshell
import Quickshell.Widgets
import Quickshell.Hyprland

BarPill {
    id: windowTitleRoot

    readonly property var activeTop: Hyprland?.activeToplevel
    readonly property string rawTitle: (activeTop?.title ?? activeTop?.wayland?.title ?? "").trim()
    readonly property string rawClass: {
        if (!activeTop) return "";
        let ipc = activeTop.lastIpcObject;
        let c = ipc ? (ipc["class"] || ipc.initialClass || "") : "";
        if (!c && activeTop.wayland) c = activeTop.wayland.appId;
        if (!c && activeTop.handle) c = activeTop.handle.appId;
        return (c || "").trim();
    }
    readonly property bool isDesktop: !activeTop || rawTitle.length === 0
    readonly property string fallbackText: Theme?.getFlavor
        ? Theme.getFlavor("system", (Theme?.getVibe ? Theme.getVibe(Theme?.kaoEmpty, Theme?.iconDistro ?? Theme?.iconArch ?? "desktop", "desktop") : "desktop"))
        : "desktop"
    readonly property string displayTitle: (!isDesktop ? rawTitle : fallbackText).toLowerCase()

    // let Theme.qml do the heavy lifting instead of duplicating the desktop entry crawl here
    readonly property string resolvedIcon: (!isDesktop && rawClass && Theme?.resolveAppIcon)
        ? Theme.resolveAppIcon(rawClass)
        : ""
    readonly property bool showAppIcon: (Settings?.windowTitleShowIcon ?? true)
    readonly property bool hasAppIcon: showAppIcon && resolvedIcon !== ""
    readonly property string iconName: resolvedIcon

    // invisible ghost text just to figure out how wide this pill wants to be
    Text {
        id: titleMeasure
        visible: false
        text: windowTitleRoot.displayTitle
        textFormat: Text.PlainText
        font.family: Theme?.fontFamily ?? "sans-serif"
        font.variableAxes: Theme?.sansAxes ?? ({})
        font.weight: windowTitleRoot.isDesktop ? (Theme?.fontWeightRegular ?? Font.Normal) : (Theme?.fontWeightMedium ?? Font.Medium)
        font.pixelSize: Theme?.fontSizeSm ?? 12
    }

    readonly property real iconTotalWidth: showAppIcon ? ((hasAppIcon ? 16 : Math.max(12, fallbackIcon.implicitWidth)) + 7) : 0
    readonly property real naturalWidth: Math.ceil(titleMeasure.implicitWidth) + iconTotalWidth + 24
    readonly property real desiredWidth: {
        if (Theme?.isVertical ?? false) return 0;
        let mode = Settings?.windowTitleMode ?? "auto";
        let maxW = Settings?.windowTitleMaxWidth ?? 760;
        if (mode === "compact") {
            return Math.max(56, Math.min(naturalWidth, 280));
        }
        return Math.max(56, Math.min(naturalWidth, maxW));
    }

    visible: !(Theme?.isVertical ?? false) && (Settings?.showWindowTitle ?? true)
    hovered: wtMouse.containsMouse
    pressed: wtMouse.pressed
    active: winPopup.open
    implicitWidth: (Theme?.isVertical ?? false) ? 0 : desiredWidth
    implicitHeight: (Theme?.isVertical ?? false) ? 0 : pillSize
    clip: true

    Behavior on implicitWidth { NumberAnimation { duration: Theme?.spatialFastDuration ?? 260; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }

    WindowTitlePopup {
        id: winPopup
        screen: windowTitleRoot.barScreen
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        spacing: 6

        IconImage {
            id: appIcon
            Layout.preferredWidth: 16
            Layout.preferredHeight: 16
            width: 16
            height: 16
            Layout.alignment: Qt.AlignVCenter
            source: windowTitleRoot.resolvedIcon
            visible: windowTitleRoot.hasAppIcon
        }

        Text {
            id: fallbackIcon
            Layout.alignment: Qt.AlignVCenter
            verticalAlignment: Text.AlignVCenter
            text: windowTitleRoot.isDesktop ? (Theme.iconDistro ?? Theme.iconArch ?? "") : (Theme.iconTerminal ?? "")
            font.family: Theme.fontIcon
            font.variableAxes: Theme.iconAxes
            font.pixelSize: Theme.fontSizeSm
            color: Theme.primary
            visible: windowTitleRoot.showAppIcon && (!appIcon.visible || appIcon.status === Image.Error)
        }

        Text {
            id: titleText
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            verticalAlignment: Text.AlignVCenter
            text: windowTitleRoot.displayTitle
            textFormat: Text.PlainText
            font.family: Theme?.fontFamily ?? "sans-serif"
            font.variableAxes: Theme?.sansAxes ?? ({})
            font.weight: windowTitleRoot.isDesktop ? (Theme?.fontWeightRegular ?? Font.Normal) : (Theme?.fontWeightMedium ?? Font.Medium)
            font.pixelSize: Theme?.fontSizeSm ?? 12
            color: winPopup.open ? Theme.primary : (Theme?.on_surface ?? "#ffffff")
            elide: Text.ElideRight
            maximumLineCount: 1
            opacity: (!windowTitleRoot.isDesktop) ? 1.0 : 0.62

            Behavior on opacity { NumberAnimation { duration: Theme?.effectsFastDuration ?? 150; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
            Behavior on color { ColorAnimation { duration: Theme?.effectsFastDuration ?? 150; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
        }
    }

    function updatePopupPos() {
        let pt = windowTitleRoot.mapToItem(null, 0, 0);
        winPopup.targetRelativeX = pt ? (pt.x + (windowTitleRoot.width / 2)) : 0;
    }

    HoverFlyoutHandler {
        popup: winPopup
        mouseArea: wtMouse
        updatePos: () => windowTitleRoot.updatePopupPos()
    }

    MouseArea {
        id: wtMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        z: 10
        onClicked: (mouse) => {
            if (mouse.button === Qt.LeftButton) {
                windowTitleRoot.updatePopupPos();
                if (!winPopup.open) {
                    winPopup.pinned = true;
                    winPopup.open = true;
                } else if (!winPopup.pinned) {
                    winPopup.pinned = true;
                } else {
                    winPopup.pinned = false;
                    winPopup.open = false;
                }
            } else if (mouse.button === Qt.RightButton) {
                winPopup.dispatchWindowAction("close");
            } else if (mouse.button === Qt.MiddleButton) {
                winPopup.dispatchWindowAction("float");
            }
        }
    }

    Connections {
        target: Settings
        function onRequestWindowTitleToggle() {
            if (!windowTitleRoot.barScreen || Quickshell.screens.length <= 1 || (windowTitleRoot.barMonitor && Hyprland.focusedMonitor && windowTitleRoot.barMonitor.id === Hyprland.focusedMonitor.id)) {
                windowTitleRoot.updatePopupPos();
                winPopup.pinned = !winPopup.open;
                winPopup.open = !winPopup.open;
            }
        }
        function onRequestWindowTitleOpen() {
            if (!windowTitleRoot.barScreen || Quickshell.screens.length <= 1 || (windowTitleRoot.barMonitor && Hyprland.focusedMonitor && windowTitleRoot.barMonitor.id === Hyprland.focusedMonitor.id)) {
                windowTitleRoot.updatePopupPos();
                winPopup.pinned = true;
                winPopup.open = true;
            }
        }
        function onRequestWindowTitleClose() {
            winPopup.pinned = false;
            winPopup.open = false;
        }
    }
}
