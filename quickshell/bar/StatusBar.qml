// StatusBar.qml
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."
import "../widgets"
import "../controls"
import "../corners"
import "../theme/concaveCurves.mjs" as Curves
import Quickshell.Services.UPower

PanelWindow {
    id: root

    required property var modelData
    screen: modelData
    color: "transparent"

    function hasAdjacentMonitorAt(dir, corner) {
        if (!root.screen) return false;
        let all = Quickshell.screens;
        if (!all || all.length <= 1) return false;
        let sx = root.screen.x, sy = root.screen.y, sw = root.screen.width, sh = root.screen.height;
        for (let i = 0; i < all.length; i++) {
            let o = all[i];
            if (o === root.screen || o.name === root.screen.name) continue;
            let ox = o.x, oy = o.y, ow = o.width, oh = o.height;
            if (dir === "right" && Math.abs(ox - (sx + sw)) <= 4) {
                if (!corner) {
                    if (!(oy + oh <= sy || oy >= sy + sh)) return true;
                } else if (corner === "topRight" || corner === "top" || corner === "topLeft") {
                    if (oy <= sy + 4 && (oy + oh) >= sy + 4) return true;
                } else if (corner === "bottomRight" || corner === "bottom" || corner === "bottomLeft") {
                    if (oy <= sy + sh - 4 && (oy + oh) >= sy + sh - 4) return true;
                }
            }
            if (dir === "left" && Math.abs((ox + ow) - sx) <= 4) {
                if (!corner) {
                    if (!(oy + oh <= sy || oy >= sy + sh)) return true;
                } else if (corner === "topLeft" || corner === "top" || corner === "topRight") {
                    if (oy <= sy + 4 && (oy + oh) >= sy + 4) return true;
                } else if (corner === "bottomLeft" || corner === "bottom" || corner === "bottomRight") {
                    if (oy <= sy + sh - 4 && (oy + oh) >= sy + sh - 4) return true;
                }
            }
            if (dir === "top" && Math.abs((oy + oh) - sy) <= 4) {
                if (!corner) {
                    if (!(ox + ow <= sx || ox >= sx + sw)) return true;
                } else if (corner === "topLeft" || corner === "left" || corner === "bottomLeft") {
                    if (ox <= sx + 4 && (ox + ow) >= sx + 4) return true;
                } else if (corner === "topRight" || corner === "right" || corner === "bottomRight") {
                    if (ox <= sx + sw - 4 && (ox + ow) >= sx + sw - 4) return true;
                }
            }
            if (dir === "bottom" && Math.abs(oy - (sy + sh)) <= 4) {
                if (!corner) {
                    if (!(ox + ow <= sx || ox >= sx + sw)) return true;
                } else if (corner === "bottomLeft" || corner === "left" || corner === "topLeft") {
                    if (ox <= sx + 4 && (ox + ow) >= sx + 4) return true;
                } else if (corner === "bottomRight" || corner === "right" || corner === "topRight") {
                    if (ox <= sx + sw - 4 && (ox + ow) >= sx + sw - 4) return true;
                }
            }
        }
        return false;
    }

    function hasAdjacentMonitor(dir) {
        return hasAdjacentMonitorAt(dir, null);
    }

    readonly property var hyprMonitor: Hyprland.monitorFor ? Hyprland.monitorFor(root.screen) : null
    readonly property bool isFullscreen: (hyprMonitor?.activeWorkspace?.hasFullscreen) ?? (Hyprland.focusedWorkspace?.hasFullscreen ?? false)
    visible: !root.isFullscreen

    onIsFullscreenChanged: {
        if (root.isFullscreen && root.launcherOpen) {
            root.setLauncherOpen(false);
        }
    }

    readonly property string pos: Settings?.barPosition ?? "top"
    readonly property bool isTop: pos === "top"
    readonly property bool isBottom: pos === "bottom"
    readonly property bool isLeft: pos === "left"
    readonly property bool isRight: pos === "right"
    readonly property bool isVertical: isLeft || isRight

    readonly property int effectivePaddingH: Math.max(4, Math.round(Theme.widgetPaddingH * Theme.paddingScaleMult))
    readonly property int effectiveSpacing: Math.max(2, Math.round(Theme.widgetSpacing * Theme.paddingScaleMult))

    readonly property real maxWindowTitleWidth: {
        let halfScreen = root.width / 2;
        let centerHalf = centerZoneH.width / 2;
        let clockStart = halfScreen - centerHalf;
        return Math.max(160, clockStart - 260);
    }
    readonly property real maxRightRowWidth: {
        let halfScreen = root.width / 2;
        let centerHalf = centerZoneH.width / 2;
        let clockRight = halfScreen - centerHalf;
        return Math.max(380, clockRight - (root.effectivePaddingH * 2));
    }

    readonly property var moduleGroupMap: ({
        "launcher": "tools", "wallpaper": "tools", "quickNotes": "tools", "clipboard": "tools", "idleInhibitor": "tools",
        "workspaces": "nav", "layout": "nav", "layoutSwitcher": "nav",
        "windowTitle": "context",
        "clock": "center", "notifications": "center",
        "media": "media", "screenCapture": "media", "capture": "media",
        "systemTray": "status", "network": "status", "bluetooth": "status", "volume": "status", "battery": "status",
        "quickSettings": "session", "powerMenu": "session"
    })

    function buildClusters(modList) {
        if (!modList || modList.length === 0) return [];
        let visibleMods = [];
        for (let i = 0; i < modList.length; i++) {
            let id = modList[i];
            if (root.isModuleVisible(id) && root.getModuleComponent(id) !== null) {
                visibleMods.push(id);
            }
        }
        if (visibleMods.length === 0) return [];

        let grouping = Theme.barGrouping;
        if (grouping === "zones" || (grouping === "none" && root.isIslandMode)) {
            return [visibleMods];
        }
        if (grouping === "none") {
            return visibleMods.map(id => [id]);
        }

        let clusters = [];
        let cur = [];
        let prevGroup = "";
        for (let i = 0; i < visibleMods.length; i++) {
            let id = visibleMods[i];
            let grp = root.moduleGroupMap[id] ?? id;
            if (cur.length > 0 && grp !== prevGroup) {
                clusters.push(cur);
                cur = [id];
            } else {
                cur.push(id);
            }
            prevGroup = grp;
        }
        if (cur.length > 0) clusters.push(cur);
        return clusters;
    }

    readonly property var leftClusters:   buildClusters(Settings.barModulesLeft ?? [])
    readonly property var centerClusters: buildClusters(Settings.barModulesCenter ?? ["clock"])
    readonly property var rightClusters:  buildClusters(Settings.barModulesRight ?? [])

    readonly property bool isFloating: (Settings?.barFloating ?? false) || Theme.isIslands
    readonly property bool isIslandMode: Theme.isIslands || (root.isFloating && (Settings?.barIslandMode ?? true))
    readonly property int barMargin: Settings?.barMargin ?? 0
    readonly property int effectiveBarMargin: root.isFloating ? (root.barMargin > 0 ? root.barMargin : 8) : 0
    readonly property int barRadius: Settings?.barRadius ?? 0
    readonly property int effectiveBarRadius: root.isFloating ? (root.barRadius > 0 ? root.barRadius : Theme.screenCornerRadius) : 0

    readonly property string cornerStyle: Theme.effectiveCornerStyle
    readonly property bool isSharpCorner: cornerStyle === "sharp" || !Theme.cornerFillets
    readonly property int scoopRadius: root.isSharpCorner ? 0 : Math.round(Settings?.scoopRadius ?? Settings?.screenCornerRadius ?? Theme.scoopRadius)
    readonly property string cornerMode: Settings?.screenCornerMode ?? Theme.screenCornerMode

    readonly property bool scoopAllowedLeft: {
        if (cornerMode === "none" || cornerMode === "opposite") return false;
        if (cornerMode === "monitor") {
            let c = isBottom ? "bottomLeft" : "topLeft";
            return !hasAdjacentMonitorAt("left", c) && !hasAdjacentMonitorAt(isBottom ? "bottom" : "top", c);
        }
        if (cornerMode === "all" || cornerMode === "left") return true;
        if (isTop && cornerMode === "top") return true;
        if (isBottom && cornerMode === "bottom") return true;
        return false;
    }
    readonly property bool scoopAllowedRight: {
        if (cornerMode === "none" || cornerMode === "opposite") return false;
        if (cornerMode === "monitor") {
            let c = isBottom ? "bottomRight" : "topRight";
            return !hasAdjacentMonitorAt("right", c) && !hasAdjacentMonitorAt(isBottom ? "bottom" : "top", c);
        }
        if (cornerMode === "all" || cornerMode === "right") return true;
        if (isTop && cornerMode === "top") return true;
        if (isBottom && cornerMode === "bottom") return true;
        return false;
    }
    readonly property bool scoopAllowedTop: {
        if (cornerMode === "none" || cornerMode === "opposite") return false;
        if (cornerMode === "monitor") {
            let c = isRight ? "topRight" : "topLeft";
            return !hasAdjacentMonitorAt("top", c) && !hasAdjacentMonitorAt(isRight ? "right" : "left", c);
        }
        if (cornerMode === "all" || cornerMode === "top") return true;
        if (isLeft && cornerMode === "left") return true;
        if (isRight && cornerMode === "right") return true;
        return false;
    }
    readonly property bool scoopAllowedBottom: {
        if (cornerMode === "none" || cornerMode === "opposite") return false;
        if (cornerMode === "monitor") {
            let c = isRight ? "bottomRight" : "bottomLeft";
            return !hasAdjacentMonitorAt("bottom", c) && !hasAdjacentMonitorAt(isRight ? "right" : "left", c);
        }
        if (cornerMode === "all" || cornerMode === "bottom") return true;
        if (isLeft && cornerMode === "left") return true;
        if (isRight && cornerMode === "right") return true;
        return false;
    }

    readonly property bool borderLeftAllowed: cornerMode === "all" || cornerMode === "left" || (cornerMode === "monitor" && !hasAdjacentMonitor("left")) || (cornerMode === "opposite" && isRight)
    readonly property bool borderRightAllowed: cornerMode === "all" || cornerMode === "right" || (cornerMode === "monitor" && !hasAdjacentMonitor("right")) || (cornerMode === "opposite" && isLeft)
    readonly property bool borderTopAllowed: cornerMode === "all" || cornerMode === "top" || (cornerMode === "monitor" && !hasAdjacentMonitor("top")) || (cornerMode === "opposite" && isBottom)
    readonly property bool borderBottomAllowed: cornerMode === "all" || cornerMode === "bottom" || (cornerMode === "monitor" && !hasAdjacentMonitor("bottom")) || (cornerMode === "opposite" && isTop)

    readonly property int borderWidth: Math.round(Theme.screenFrameDocked ? Theme.screenBorderWidth : 0)
    readonly property bool hasBarScoops: !root.isFloating && !root.isIslandMode && Theme.screenFrameDocked && root.scoopRadius > 0 && (
        root.isVertical ? (scoopAllowedTop || scoopAllowedBottom) : (scoopAllowedLeft || scoopAllowedRight)
    )

    readonly property real scoopTension: Curves.resolveTension(root.cornerStyle, Theme.scoopTension, Theme.cornerSmoothing)

    readonly property bool outlineActive: Theme.scoopBorderEnabled
    readonly property real outlineStrokeWidth: {
        if (!outlineActive) return 0;
        if (Theme.scoopBorderWidth > 0) return Theme.scoopBorderWidth;
        return (Theme.isOutlined || Theme.isTinted) ? 2 : 1;
    }
    readonly property color outlineStrokeColor: {
        if (!outlineActive) return "transparent";
        let scMode = Settings?.scoopBorderColor ?? "auto";
        if (scMode !== "auto" && scMode !== "") return Theme.scoopBorderColor;
        if (Theme.isOutlined || Theme.isTinted) return Theme.primary;
        if (Theme.isGlass) return Theme.glassHighlight;
        if (Theme.isOled) return Theme.barBorderColor;
        return Theme.scoopBorderColor;
    }

    readonly property bool hasCaptureModuleOnBar: {
        if (!root.isModuleVisible("screenCapture")) return false;
        let left = Settings?.barModulesLeft ?? [];
        let center = Settings?.barModulesCenter ?? ["clock"];
        let right = Settings?.barModulesRight ?? [];
        return left.indexOf("screenCapture") !== -1 || left.indexOf("capture") !== -1
            || center.indexOf("screenCapture") !== -1 || center.indexOf("capture") !== -1
            || right.indexOf("screenCapture") !== -1 || right.indexOf("capture") !== -1;
    }

    readonly property bool hasNotificationsModuleOnBar: {
        if (!root.isModuleVisible("notifications")) return false;
        let left = Settings?.barModulesLeft ?? [];
        let center = Settings?.barModulesCenter ?? ["clock"];
        let right = Settings?.barModulesRight ?? [];
        return left.indexOf("notifications") !== -1
            || center.indexOf("notifications") !== -1
            || right.indexOf("notifications") !== -1;
    }

    // concave scoop curve tracing moved cleanly into theme/concaveCurves.mjs (GPU CurveRenderer)

    anchors {
        top: root.isTop || root.isVertical
        bottom: root.isBottom || root.isVertical
        left: root.isLeft || !root.isVertical
        right: root.isRight || !root.isVertical
    }

    margins {
        top: root.isFloating && (root.isTop || root.isVertical) ? root.effectiveBarMargin : 0
        bottom: root.isFloating && (root.isBottom || root.isVertical) ? root.effectiveBarMargin : 0
        left: root.isFloating && (root.isLeft || !root.isVertical) ? root.effectiveBarMargin : 0
        right: root.isFloating && (root.isRight || !root.isVertical) ? root.effectiveBarMargin : 0
    }

    implicitWidth: root.isVertical ? (Theme.barHeight + (root.hasBarScoops ? root.scoopRadius : 0)) : (root.screen?.width ?? 1920)
    implicitHeight: root.isVertical ? (root.screen?.height ?? 1080) : (Theme.barHeight + (root.hasBarScoops ? root.scoopRadius : 0))
    exclusiveZone: Theme.barHeight + (root.isFloating ? root.effectiveBarMargin : 0)
    exclusionMode: ExclusionMode.Normal

    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "quickshell:bar"

    mask: Region {
        item: root.isIslandMode ? null : barBg
        Region { item: root.isIslandMode ? (root.isVertical ? leftZoneV : leftZoneH) : null }
        Region { item: root.isIslandMode ? (root.isVertical ? centerZoneV : centerZoneH) : null }
        Region { item: root.isIslandMode ? (root.isVertical ? rightZoneV : rightZoneH) : null }
    }

    property real _pendingLauncherX: 0
    property real _pendingLauncherY: 0
    property bool _pendingLauncherOpen: false
    property bool _pendingLauncherStudio: false
    readonly property var launcherPopup: launcherLoader.item
    readonly property bool launcherOpen: Boolean(launcherLoader.item?.open)

    function setLauncherOpen(nextOpen, rx, ry, openStudio) {
        let tx = (rx !== undefined) ? rx : 0;
        let ty = (ry !== undefined) ? ry : 0;
        let wantStudio = Boolean(openStudio);
        if (!launcherLoader.item) {
            if (!nextOpen) return;
            root._pendingLauncherX = tx;
            root._pendingLauncherY = ty;
            root._pendingLauncherStudio = wantStudio;
            root._pendingLauncherOpen = true;
            launcherLoader.active = true;
            return;
        }
        launcherLoader.item.targetRelativeX = tx;
        launcherLoader.item.targetRelativeY = ty;
        if (nextOpen && wantStudio) {
            launcherLoader.item._openWithStudio = true;
        }
        launcherLoader.item.open = Boolean(nextOpen);
        if (nextOpen && wantStudio) {
            launcherLoader.item.showLauncherStudio = true;
        }
    }

    function toggleLauncher(rx, ry) {
        if (!launcherLoader.item) {
            setLauncherOpen(true, rx, ry);
            return;
        }
        setLauncherOpen(!launcherLoader.item.open, rx, ry);
    }

    Loader {
        id: launcherLoader
        active: false
        asynchronous: false
        source: "../launcher/AppLauncher.qml"
        onLoaded: {
            item.screen = Qt.binding(() => root.screen);
            if (root._pendingLauncherOpen) {
                item.targetRelativeX = root._pendingLauncherX;
                item.targetRelativeY = root._pendingLauncherY;
                if (root._pendingLauncherStudio) {
                    item._openWithStudio = true;
                }
                item.open = true;
                if (root._pendingLauncherStudio) {
                    item.showLauncherStudio = true;
                }
                root._pendingLauncherOpen = false;
                root._pendingLauncherStudio = false;
            }
        }
    }

    Loader {
        active: !root.hasNotificationsModuleOnBar
        sourceComponent: Notifications {
            barScreen: root.screen
            barMonitor: root.hyprMonitor
            visible: false
            width: 0
            height: 0
        }
    }

    Timer {
        id: wsScrollCooldown
        interval: 120
        repeat: false
    }

    Connections {
        target: Settings
        function onRequestLauncherToggle() {
            if (!root.screen || Quickshell.screens.length <= 1 || (root.hyprMonitor && Hyprland.focusedMonitor && root.hyprMonitor.id === Hyprland.focusedMonitor.id)) {
                root.toggleLauncher(0, 0);
            }
        }
        function onRequestLauncherOpen() {
            if (!root.screen || Quickshell.screens.length <= 1 || (root.hyprMonitor && Hyprland.focusedMonitor && root.hyprMonitor.id === Hyprland.focusedMonitor.id)) {
                root.setLauncherOpen(true, 0, 0, false);
            }
        }
        function onRequestLauncherStudioOpen() {
            if (!root.screen || Quickshell.screens.length <= 1 || (root.hyprMonitor && Hyprland.focusedMonitor && root.hyprMonitor.id === Hyprland.focusedMonitor.id)) {
                root.setLauncherOpen(true, 0, 0, true);
            }
        }
        function onRequestLauncherClose() {
            root.setLauncherOpen(false);
        }
    }

    Component { id: compLauncher; BarPill {
        id: launcherPill
        visible: Settings?.showLauncher ?? true
        active: root.launcherOpen
        hovered: lMouse.containsMouse
        pressed: lMouse.pressed
        implicitWidth: root.isVertical ? pillSize : Math.max(pillSize, launcherText.implicitWidth + 16)
        implicitHeight: root.isVertical ? Math.max(pillSize, launcherText.implicitHeight + 12) : pillSize
        Behavior on implicitWidth { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Text {
            id: launcherText
            anchors.centerIn: parent
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: Theme.iconDistro ?? Theme.iconArch
            font.family: Theme.fontIcon
            font.variableAxes: Theme.iconAxes
            font.pixelSize: Theme.isTextIconSet ? (root.isVertical ? Theme.fontSizeXs : Theme.fontSizeSm) : Theme.fontSizeLg
            color: root.launcherOpen || lMouse.containsMouse ? Theme.primary : Theme.on_surface
            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
        }
        MouseArea {
            id: lMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            cursorShape: Qt.PointingHandCursor
            onClicked: (mouse) => {
                if (mouse.button === Qt.LeftButton) {
                    let rx = 0;
                    let ry = 0;
                    let pt = launcherPill.mapToItem(null, 0, 0);
                    if (pt) {
                        if (root.isVertical) {
                            ry = pt.y + (launcherPill.implicitHeight / 2) + root.effectiveBarMargin;
                        } else {
                            rx = pt.x + (launcherPill.implicitWidth / 2) + root.effectiveBarMargin;
                        }
                    }
                    root.toggleLauncher(rx, ry);
                } else if (mouse.button === Qt.RightButton) {
                    if (typeof Settings !== "undefined" && Settings?.requestPowerMenuToggle) {
                        Settings.requestPowerMenuToggle();
                    }
                } else if (mouse.button === Qt.MiddleButton) {
                    if (typeof Settings !== "undefined" && Settings?.requestWallpaperToggle) {
                        Settings.requestWallpaperToggle();
                    } else if (typeof Settings !== "undefined" && Settings?.requestQuickSettingsToggle) {
                        Settings.requestQuickSettingsToggle();
                    }
                }
            }
        }
    }}

    Component { id: compWallpaper; WallpaperBrowser { barScreen: root.screen; barMonitor: root.hyprMonitor } }
    Component { id: compWorkspaces; Workspaces { barScreen: root.screen; barMonitor: root.hyprMonitor } }
    Component { id: compWindowTitle; WindowTitle { barScreen: root.screen; barMonitor: root.hyprMonitor } }
    Component { id: compClock; Clock { barScreen: root.screen; barMonitor: root.hyprMonitor } }
    Component { id: compMedia; NowPlaying { barScreen: root.screen; barMonitor: root.hyprMonitor } }
    Component { id: compQuickNotes; QuickNotes { barScreen: root.screen; barMonitor: root.hyprMonitor } }
    Component { id: compClipboard; Clipboard { barScreen: root.screen; barMonitor: root.hyprMonitor } }
    Component { id: compIdleInhibitor; IdleInhibitor { barScreen: root.screen; barMonitor: root.hyprMonitor } }
    Component { id: compNotifications; Notifications { barScreen: root.screen; barMonitor: root.hyprMonitor } }
    Component { id: compSystemTray; SystemTray { barScreen: root.screen; barMonitor: root.hyprMonitor } }
    Component { id: compBluetooth; Bluetooth { barScreen: root.screen; barMonitor: root.hyprMonitor } }
    Component { id: compNetwork; NetworkStatus { barScreen: root.screen; barMonitor: root.hyprMonitor } }
    Component { id: compVolume; VolumeControl { barScreen: root.screen; barMonitor: root.hyprMonitor } }
    Component { id: compBattery; Battery { barScreen: root.screen; barMonitor: root.hyprMonitor } }
    Component { id: compQuickSettings; QuickSettings { barScreen: root.screen; barMonitor: root.hyprMonitor } }
    Component { id: compPowerMenu; PowerMenu { barScreen: root.screen; barMonitor: root.hyprMonitor } }
    Component { id: compScreenCapture; ScreenCapture { barScreen: root.screen; barMonitor: root.hyprMonitor } }
    Component { id: compLayout; LayoutSwitcher { barScreen: root.screen; barMonitor: root.hyprMonitor } }

    function getModuleComponent(modId) {
        if (modId === "launcher") return compLauncher;
        if (modId === "wallpaper") return compWallpaper;
        if (modId === "workspaces") return compWorkspaces;
        if (modId === "layout" || modId === "layoutSwitcher") return compLayout;
        if (modId === "windowTitle") return compWindowTitle;
        if (modId === "clock") return compClock;
        if (modId === "media") return compMedia;
        if (modId === "quickNotes") return compQuickNotes;
        if (modId === "clipboard") return compClipboard;
        if (modId === "idleInhibitor") return compIdleInhibitor;
        if (modId === "notifications") return compNotifications;
        if (modId === "systemTray") return compSystemTray;
        if (modId === "bluetooth") return compBluetooth;
        if (modId === "network") return compNetwork;
        if (modId === "volume") return compVolume;
        if (modId === "battery") return compBattery;
        if (modId === "quickSettings") return compQuickSettings;
        if (modId === "powerMenu") return compPowerMenu;
        if (modId === "screenCapture" || modId === "capture") return compScreenCapture;
        return null;
    }

    function isModuleVisible(modId) {
        if (modId === "launcher") return Settings?.showLauncher ?? true;
        if (modId === "wallpaper") return Settings?.showWallpaper ?? true;
        if (modId === "workspaces") return Settings?.showWorkspaces ?? true;
        if (modId === "layout" || modId === "layoutSwitcher") return Settings?.showLayoutSwitcher ?? true;
        if (modId === "windowTitle") return (Settings?.showWindowTitle ?? true) && !root.isVertical;
        if (modId === "clock") return Settings?.showClock ?? true;
        if (modId === "media") return Settings?.showMedia ?? true;
        if (modId === "quickNotes") return Settings?.showQuickNotes ?? true;
        if (modId === "clipboard") return Settings?.showClipboard ?? true;
        if (modId === "idleInhibitor") return Settings?.showIdleInhibitor ?? true;
        if (modId === "notifications") return Settings?.showNotifications ?? true;
        if (modId === "systemTray") return Settings?.showSystemTray ?? true;
        if (modId === "bluetooth") return Settings?.showBluetooth ?? true;
        if (modId === "network") return Settings?.showNetwork ?? true;
        if (modId === "volume") return Settings?.showVolume ?? true;
        if (modId === "battery") return (Settings?.showBattery ?? true) && (UPower.displayDevice?.isPresent ?? false);
        if (modId === "quickSettings") return Settings?.showQuickSettings ?? true;
        if (modId === "powerMenu") return Settings?.showPowerMenu ?? true;
        if (modId === "screenCapture" || modId === "capture") return Settings?.showScreenCapture ?? true;
        return true;
    }

    component BarClusterZone: Item {
        id: zoneRoot
        property var clusters: []
        property bool vertical: false
        property bool showRecFallback: false
        property real maxSpan: 0

        readonly property int clusterGap: (Theme.isBarGroupedSurface || root.isIslandMode)
            ? Math.max(4, Settings?.bentoGap ?? 8)
            : root.effectiveSpacing
        readonly property bool recVisible: showRecFallback && (typeof ScreenRecService !== "undefined" && ScreenRecService.isRecording) && !root.hasCaptureModuleOnBar

        implicitWidth: zoneRoot.maxSpan > 0 ? Math.min(zoneGrid.implicitWidth, zoneRoot.maxSpan) : zoneGrid.implicitWidth
        implicitHeight: zoneRoot.vertical && zoneRoot.maxSpan > 0 ? Math.min(zoneGrid.implicitHeight, zoneRoot.maxSpan) : zoneGrid.implicitHeight
        width: Math.round(implicitWidth)
        height: Math.round(implicitHeight)
        clip: zoneRoot.maxSpan > 0 && ((zoneRoot.vertical ? zoneGrid.implicitHeight : zoneGrid.implicitWidth) > zoneRoot.maxSpan)

        Behavior on width { NumberAnimation { duration: Theme.spatialDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialDefault } }

        GridLayout {
            id: zoneGrid
            columns: zoneRoot.vertical ? 1 : 64
            columnSpacing: zoneRoot.clusterGap
            rowSpacing: zoneRoot.clusterGap

            // fallback live screen recording badge when ScreenCapture isn't on the bar
            Rectangle {
                visible: zoneRoot.recVisible
                Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
                implicitWidth: zoneRoot.vertical ? (Theme.barHeight - 8) : (recRowC.implicitWidth + 18)
                implicitHeight: Theme.barHeight - 8
                radius: Theme.barWidgetRadius === 0 ? 0 : Math.min(Theme.barWidgetRadius, Math.round(implicitHeight / 2))
                color: recMouseC.pressed ? Theme.error : (recMouseC.containsMouse ? Theme.alpha(Theme.error, 0.28) : Theme.error_container)
                border.color: (recMouseC.containsMouse || Theme.isOutlined) ? Theme.error : "transparent"
                border.width: (recMouseC.containsMouse || Theme.isOutlined) ? 1 : 0

                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                RowLayout {
                    id: recRowC
                    anchors.centerIn: parent
                    spacing: 6

                    Rectangle {
                        Layout.preferredWidth: zoneRoot.vertical ? 10 : 8
                        Layout.preferredHeight: zoneRoot.vertical ? 10 : 8
                        radius: Layout.preferredWidth / 2
                        color: recMouseC.pressed ? Theme.on_error : Theme.on_error_container

                        SequentialAnimation on opacity {
                            loops: Animation.Infinite
                            running: typeof ScreenRecService !== "undefined" && ScreenRecService.isRecording
                            NumberAnimation { from: 1.0; to: 0.20; duration: 650; easing.type: Easing.InOutQuad }
                            NumberAnimation { from: 0.20; to: 1.0; duration: 650; easing.type: Easing.InOutQuad }
                        }
                    }

                    Text {
                        visible: !zoneRoot.vertical
                        text: "REC " + (ScreenRecService?.elapsedTimeString ?? "00:00")
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Theme.monoWeightBold
                        color: recMouseC.pressed ? Theme.on_error : Theme.on_error_container
                    }
                }

                MouseArea {
                    id: recMouseC
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: (mouse) => {
                        if (mouse.button === Qt.RightButton) {
                            ScreenRecService?.discardRecording();
                        } else {
                            ScreenRecService?.stopRecording();
                        }
                    }
                }
            }

            Repeater {
                model: zoneRoot.clusters

                delegate: Rectangle {
                    id: clusterTray
                    required property var modelData
                    readonly property bool showTray: (root.isIslandMode || (Theme.isBarGroupedSurface && Theme.barWidgetChrome !== "ghost" && !Theme.isBarPills)) && modelData.length > 0
                    readonly property int trayPad: showTray ? 5 : 0
                    readonly property int trayH: showTray ? (Theme.barHeight - 4) : (Theme.barHeight - 8)
                    readonly property int trayRadius: {
                        if (!showTray) return 0;
                        if (Theme.barWidgetRadius === 0) return 0;
                        if ((Settings?.barRadius ?? 0) > 0) return Math.min(Settings.barRadius, Math.floor(trayH / 2));
                        if (Theme.barWidgetRadius >= 999) return Math.floor(trayH / 2);
                        return Math.min(Theme.radiusLg, Theme.barWidgetRadius + 2, Math.floor(trayH / 2));
                    }

                    Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
                    implicitWidth: zoneRoot.vertical ? Math.max(Theme.barHeight - 6, clusterFlow.implicitWidth + trayPad * 2) : (clusterFlow.implicitWidth + trayPad * 2)
                    implicitHeight: zoneRoot.vertical ? (clusterFlow.implicitHeight + trayPad * 2) : Math.max(trayH, clusterFlow.implicitHeight)
                    radius: trayRadius
                    color: showTray
                        ? ((Theme.isFloatingOrIsland || Theme.isGlass || Theme.isOled || Theme.isMonochrome) ? Theme.barClusterBg : Theme.tonalSurface(2))
                        : "transparent"
                    border.color: {
                        if (!showTray) return "transparent";
                        if (Theme.isOutlined) return Theme.primary;
                        if (Theme.isGlass) return Theme.glassHighlight;
                        if (Theme.isOled) return Theme.barBorderColor;
                        return trayHover.hovered ? Theme.alpha(Theme.outline_variant, 0.55) : "transparent";
                    }
                    border.width: (showTray && border.color !== "transparent" && border.color.a > 0) ? 1 : 0

                    scale: showTray && (Settings?.bentoHoverLift ?? true) && trayHover.hovered ? 1.015 : 1.0
                    HoverHandler { id: trayHover }
                    Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                    Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                    Rectangle {
                        visible: clusterTray.showTray && Theme.isTinted
                        anchors.fill: parent
                        anchors.margins: -3
                        radius: clusterTray.radius > 0 ? clusterTray.radius + 3 : 3
                        color: Theme.alpha(Theme.primary, 0.18)
                        z: -1
                    }

                    Rectangle {
                        visible: clusterTray.showTray && Theme.isGlass
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: Math.min(8, clusterTray.radius)
                        anchors.rightMargin: Math.min(8, clusterTray.radius)
                        height: 1
                        color: Theme.glassHighlight
                    }

                    GridLayout {
                        id: clusterFlow
                        anchors.centerIn: parent
                        columns: zoneRoot.vertical ? 1 : 64
                        columnSpacing: (Theme.isBarPills || !clusterTray.showTray) ? root.effectiveSpacing : Math.max(2, Math.round(root.effectiveSpacing * 0.75))
                        rowSpacing: columnSpacing

                        Repeater {
                            model: clusterTray.modelData

                            delegate: GridLayout {
                                id: modSlot
                                required property string modelData
                                required property int index
                                readonly property string modId: modelData
                                readonly property bool showDiv: index > 0 && Theme.barDividers !== "none" && (clusterTray.showTray || !Theme.isBarPills)

                                columns: zoneRoot.vertical ? 1 : 2
                                columnSpacing: clusterFlow.columnSpacing
                                rowSpacing: clusterFlow.rowSpacing
                                Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter

                                Rectangle {
                                    visible: modSlot.showDiv
                                    Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
                                    width: Theme.barDividers === "dot" ? 3 : (zoneRoot.vertical ? Math.max(10, Theme.barHeight - 20) : 1)
                                    height: Theme.barDividers === "dot" ? 3 : (zoneRoot.vertical ? 1 : Math.max(10, Theme.barHeight - 20))
                                    radius: Theme.barDividers === "dot" ? 2 : 0
                                    color: Theme.barDividerColor
                                }

                                Item {
                                    id: modBox
                                    Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
                                    readonly property real targetW: {
                                        if (!modLoader.item) return (Theme.barHeight - 8);
                                        if (zoneRoot.vertical) return modLoader.item.implicitWidth;
                                        if (modSlot.modId === "windowTitle") {
                                            let mode = Settings?.windowTitleMode ?? "auto";
                                            if (mode === "fill") return Math.max(80, root.maxWindowTitleWidth);
                                            if (mode === "compact") return Math.max(40, Math.min(modLoader.item.implicitWidth, 260));
                                            let maxAllowed = Math.min(Settings?.windowTitleMaxWidth ?? 760, root.maxWindowTitleWidth);
                                            return Math.max(40, Math.min(modLoader.item.implicitWidth, maxAllowed));
                                        }
                                        return modLoader.item.implicitWidth;
                                    }
                                    readonly property real targetH: modLoader.item ? modLoader.item.implicitHeight : (Theme.barHeight - 8)

                                    implicitWidth: Math.round(targetW)
                                    implicitHeight: Math.round(targetH)
                                    width: implicitWidth
                                    height: implicitHeight
                                    clip: modSlot.modId === "windowTitle"

                                    HoverHandler { id: modHover }

                                    Loader {
                                        id: modLoader
                                        sourceComponent: root.getModuleComponent(modSlot.modId)
                                        width: modBox.width
                                        height: modBox.height

                                        Binding {
                                            target: modLoader.item
                                            property: "width"
                                            value: modBox.width
                                            when: modLoader.item !== null
                                        }
                                    }

                                    // clean underline indicator when barWidgetChrome === "underline"
                                    Rectangle {
                                        visible: Theme.isBarUnderline
                                        z: 5
                                        anchors.bottom: (!root.isBottom && !zoneRoot.vertical) ? parent.bottom : undefined
                                        anchors.top: (root.isBottom && !zoneRoot.vertical) ? parent.top : undefined
                                        anchors.horizontalCenter: !zoneRoot.vertical ? parent.horizontalCenter : undefined
                                        anchors.left: (root.isRight && zoneRoot.vertical) ? parent.left : undefined
                                        anchors.right: (!root.isRight && zoneRoot.vertical) ? parent.right : undefined
                                        anchors.verticalCenter: zoneRoot.vertical ? parent.verticalCenter : undefined
                                        width: zoneRoot.vertical ? 2 : Math.max(8, modHover.hovered ? parent.width - 4 : Math.round(parent.width * 0.42))
                                        height: zoneRoot.vertical ? Math.max(8, modHover.hovered ? parent.height - 4 : Math.round(parent.height * 0.42)) : 2
                                        radius: 1
                                        color: modHover.hovered ? Theme.primary : Theme.alpha(Theme.outline_variant, 0.45)

                                        Behavior on width { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                        Behavior on height { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Item {
        id: barRootItem
        anchors.fill: parent

        Rectangle {
            visible: Theme.isTinted && !root.isIslandMode
            anchors.fill: barBg
            anchors.margins: -4
            radius: root.effectiveBarRadius + 4
            color: Theme.alpha(Theme.primary, 0.28)
            z: -2
        }

        // single unified GPU vector shape for docked bar + concave corners + continuous outline
        Shape {
            id: unifiedBarShape
            anchors.fill: parent
            visible: !root.isFloating && !root.isIslandMode
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true
            smooth: true

            property color fillColor: Theme.cornerFill
            Behavior on fillColor { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
            property real glowOpacity: Theme.isOutlined ? 1.0 : 0.85

            SequentialAnimation on glowOpacity {
                loops: Animation.Infinite
                running: Theme.isOutlined && root.outlineActive && !root.isIslandMode && !root.isFloating
                NumberAnimation { from: 0.55; to: 1.0; duration: 1200; easing.type: Easing.InOutQuad }
                NumberAnimation { from: 1.0; to: 0.55; duration: 1200; easing.type: Easing.InOutQuad }
            }

            readonly property bool alreadyInsetH: root.screen ? (width < root.screen.width) : false
            readonly property bool alreadyInsetV: root.screen ? (height < root.screen.height) : false
            readonly property int rEff: root.hasBarScoops ? root.scoopRadius : 0
            readonly property int bwL: (!alreadyInsetH && root.borderLeftAllowed) ? root.borderWidth : 0
            readonly property int bwR: (!alreadyInsetH && root.borderRightAllowed) ? root.borderWidth : 0
            readonly property int bwT: (!alreadyInsetV && root.borderTopAllowed) ? root.borderWidth : 0
            readonly property int bwB: (!alreadyInsetV && root.borderBottomAllowed) ? root.borderWidth : 0
            readonly property bool sL: root.hasBarScoops && !root.isVertical && rEff > 0 && root.scoopAllowedLeft
            readonly property bool sR: root.hasBarScoops && !root.isVertical && rEff > 0 && root.scoopAllowedRight
            readonly property bool sT: root.hasBarScoops && root.isVertical && rEff > 0 && root.scoopAllowedTop
            readonly property bool sB: root.hasBarScoops && root.isVertical && rEff > 0 && root.scoopAllowedBottom

            readonly property var paths: (visible && width > 0 && height > 0) ? Curves.buildDockedBarPaths({
                W: width, H: height, barH: Theme.barHeight, r: rEff,
                bwL: bwL, bwR: bwR, bwT: bwT, bwB: bwB,
                sL: sL, sR: sR, sT: sT, sB: sB,
                isTop: root.isTop, isBottom: root.isBottom, isLeft: root.isLeft, isRight: root.isRight,
                style: root.cornerStyle, tension: root.scoopTension, smoothing: Theme.cornerSmoothing,
                strokeW: root.outlineActive ? root.outlineStrokeWidth : 0
            }) : ({ fillPath: "", strokePath: "" })

            readonly property bool useGlowAlpha: (Theme.isOutlined || Theme.isTinted) && (Settings?.scoopBorderColor ?? "auto") === "auto"
            readonly property color strokePaintColor: useGlowAlpha
                ? Qt.rgba(root.outlineStrokeColor.r, root.outlineStrokeColor.g, root.outlineStrokeColor.b, unifiedBarShape.glowOpacity)
                : root.outlineStrokeColor

            ShapePath {
                fillColor: unifiedBarShape.fillColor
                strokeColor: "transparent"
                strokeWidth: 0
                PathSvg { path: unifiedBarShape.paths.fillPath }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: (root.outlineActive && root.outlineStrokeWidth > 0 && unifiedBarShape.paths.strokePath !== "")
                    ? unifiedBarShape.strokePaintColor
                    : "transparent"
                strokeWidth: root.outlineActive ? root.outlineStrokeWidth : 0
                capStyle: ShapePath.FlatCap
                joinStyle: ShapePath.RoundJoin
                PathSvg { path: unifiedBarShape.paths.strokePath }
            }
        }

        // layout box and background for floating mode
        Rectangle {
            id: barBg
            x: root.isRight && root.hasBarScoops && root.scoopRadius > 0 ? root.scoopRadius : 0
            y: root.isBottom && root.hasBarScoops && root.scoopRadius > 0 ? root.scoopRadius : 0
            width: root.isVertical ? Theme.barHeight : parent.width
            height: root.isVertical ? parent.height : Theme.barHeight
            radius: root.effectiveBarRadius
            clip: root.isFloating && root.effectiveBarRadius > 0 && !root.isIslandMode
            color: (root.isIslandMode || !root.isFloating) ? "transparent" : Theme.barBg
            border.color: (root.isIslandMode || !root.isFloating)
                ? "transparent"
                : ((Theme.isOutlined || Theme.isOled || Theme.isGlass) ? Theme.barBorderColor : "transparent")
            border.width: (root.isIslandMode || !root.isFloating || border.color === "transparent" || border.color.a === 0) ? 0 : 1

            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
            Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

            // scroll on empty bar space to cycle workspaces via Settings' Lua-aware dispatcher
            WheelHandler {
                enabled: (Settings?.barScrollWorkspaces ?? true) && !root.isIslandMode
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: (event) => {
                    if (wsScrollCooldown.running) return;
                    let dy = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
                    if (Math.abs(dy) < 15) return;
                    wsScrollCooldown.restart();
                    let target = dy > 0 ? "e-1" : "e+1";
                    if (typeof Settings !== "undefined" && Settings?.dispatchWorkspace) {
                        Settings.dispatchWorkspace(target);
                    } else {
                        Hyprland.dispatch(`hl.dsp.focus({ workspace = "${target}" })`);
                    }
                }
            }
        }

        Item {
            anchors.fill: barBg
            visible: !root.isVertical

            BarClusterZone {
                id: leftZoneH
                anchors.left: parent.left
                anchors.leftMargin: root.effectivePaddingH
                anchors.verticalCenter: parent.verticalCenter
                clusters: !root.isVertical ? root.leftClusters : []
                vertical: false
            }

            BarClusterZone {
                id: centerZoneH
                anchors.centerIn: parent
                clusters: !root.isVertical ? root.centerClusters : []
                vertical: false
                showRecFallback: !root.isVertical
                z: 10
            }

            BarClusterZone {
                id: rightZoneH
                anchors.right: parent.right
                anchors.rightMargin: root.effectivePaddingH
                anchors.verticalCenter: parent.verticalCenter
                clusters: !root.isVertical ? root.rightClusters : []
                vertical: false
                maxSpan: root.maxRightRowWidth
            }
        }

        Item {
            anchors.fill: barBg
            visible: root.isVertical

            BarClusterZone {
                id: leftZoneV
                anchors.top: parent.top
                anchors.topMargin: root.effectivePaddingH
                anchors.horizontalCenter: parent.horizontalCenter
                clusters: root.isVertical ? root.leftClusters : []
                vertical: true
            }

            BarClusterZone {
                id: centerZoneV
                anchors.centerIn: parent
                clusters: root.isVertical ? root.centerClusters : []
                vertical: true
                showRecFallback: root.isVertical
                z: 10
            }

            BarClusterZone {
                id: rightZoneV
                anchors.bottom: parent.bottom
                anchors.bottomMargin: root.effectivePaddingH
                anchors.horizontalCenter: parent.horizontalCenter
                clusters: root.isVertical ? root.rightClusters : []
                vertical: true
            }
        }
    }
}
