// ScreenCorners.qml — monitor frame borders, GPU concave screen corners, and unbroken inner scoop outline
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."
import "../corners"
import "../theme/concaveCurves.mjs" as Curves

Scope {
    id: root

    required property var modelData

    function hasAdjacentMonitorAt(dir, corner) {
        if (!root.modelData) return false;
        let all = Quickshell.screens;
        if (!all || all.length <= 1) return false;
        let sx = root.modelData.x, sy = root.modelData.y, sw = root.modelData.width, sh = root.modelData.height;
        for (let i = 0; i < all.length; i++) {
            let o = all[i];
            if (o === root.modelData || o.name === root.modelData.name) continue;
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

    readonly property string rawBarPos: Settings?.barPosition ?? "up"
    readonly property string barPos: (rawBarPos === "up" || rawBarPos === "top") ? "top" : ((rawBarPos === "down" || rawBarPos === "bottom") ? "bottom" : rawBarPos)
    readonly property bool isBarFloating: (Settings?.barFloating ?? false) || (Theme?.isIslands ?? false)
    readonly property bool isIslandMode: (Theme?.isIslands ?? false) || (isBarFloating && (Settings?.barIslandMode ?? true))
    readonly property bool framingEnabled: Settings?.screenFrameDocked ?? true
    readonly property bool isDocked: framingEnabled && !isBarFloating

    readonly property string effectiveStyle: Theme?.effectiveCornerStyle ?? Curves.normalizeCornerStyle(Settings?.cornerStyle ?? "cubic")
    readonly property bool filletsActive: (Theme?.cornerFillets ?? true) && effectiveStyle !== "sharp"
    readonly property int cornerRadius: filletsActive ? Math.round(Settings?.screenCornerRadius ?? Settings?.scoopRadius ?? Theme?.scoopRadius ?? 16) : 0
    readonly property int barScoopR: filletsActive ? Math.round(Settings?.scoopRadius ?? Settings?.screenCornerRadius ?? Theme?.scoopRadius ?? 16) : 0
    readonly property int borderWidth: Math.round(Settings?.screenBorderWidth ?? 0)
    property color cornerColor: Theme?.cornerFill ?? Theme?.barBg ?? "#14140c"
    Behavior on cornerColor { ColorAnimation { duration: (typeof Theme !== "undefined" ? Theme?.animFast : null) ?? 150 } }
    readonly property string mode: Settings?.screenCornerMode ?? "all"

    readonly property bool scoopOutlineActive: Theme?.scoopBorderEnabled ?? false
    readonly property real outlineW: {
        if (!scoopOutlineActive) return 0;
        if ((Theme?.scoopBorderWidth ?? 0) > 0) return Theme.scoopBorderWidth;
        return ((Theme?.isOutlined ?? false) || (Theme?.isTinted ?? false)) ? 2 : 1;
    }
    readonly property color outlineColor: {
        if (!scoopOutlineActive) return "transparent";
        let sc = Settings?.scoopBorderColor ?? "auto";
        if (sc !== "auto" && sc !== "") return Theme.scoopBorderColor;
        if ((Theme?.isOutlined ?? false) || (Theme?.isTinted ?? false)) return Theme.primary;
        if (Theme?.isGlass ?? false) return Theme.glassHighlight;
        if (Theme?.isOled ?? false) return Theme.barBorderColor;
        return Theme?.scoopBorderColor ?? "transparent";
    }
    property real glowOpacity: (Theme?.isOutlined ?? false) ? 1.0 : 0.85
    SequentialAnimation on glowOpacity {
        loops: Animation.Infinite
        running: (Theme?.isOutlined ?? false) && root.scoopOutlineActive && (Settings?.scoopBorderColor ?? "auto") === "auto"
        NumberAnimation { from: 0.55; to: 1.0; duration: 1200; easing.type: Easing.InOutQuad }
        NumberAnimation { from: 1.0; to: 0.55; duration: 1200; easing.type: Easing.InOutQuad }
    }
    readonly property color effectiveOutlineColor: ((Theme?.isOutlined ?? false) || (Theme?.isTinted ?? false)) && (Settings?.scoopBorderColor ?? "auto") === "auto"
        ? Qt.rgba(outlineColor.r, outlineColor.g, outlineColor.b, glowOpacity)
        : outlineColor
    readonly property real effectiveOutlineOpacity: ((Theme?.isOutlined ?? false) || (Theme?.isTinted ?? false)) && (Settings?.scoopBorderColor ?? "auto") === "auto" ? glowOpacity : 1.0

    readonly property bool isHorizontalBar: barPos === "top" || barPos === "bottom"
    readonly property bool isVerticalBar: barPos === "left" || barPos === "right"

    readonly property var hyprMonitor: Hyprland.monitorFor ? Hyprland.monitorFor(root.modelData) : null
    readonly property bool isFullscreen: (hyprMonitor?.activeWorkspace?.hasFullscreen) ?? (Hyprland.focusedWorkspace?.hasFullscreen ?? false)

    readonly property bool showTopLeft: {
        if (mode === "none") return false;
        if (mode === "monitor") return !hasAdjacentMonitorAt("top", "topLeft") && !hasAdjacentMonitorAt("left", "topLeft");
        if (mode === "all") return true;
        if (mode === "opposite") return isBarFloating || (barPos !== "top" && barPos !== "left");
        if (mode === "top" || mode === "left") return true;
        return false;
    }
    readonly property bool showTopRight: {
        if (mode === "none") return false;
        if (mode === "monitor") return !hasAdjacentMonitorAt("top", "topRight") && !hasAdjacentMonitorAt("right", "topRight");
        if (mode === "all") return true;
        if (mode === "opposite") return isBarFloating || (barPos !== "top" && barPos !== "right");
        if (mode === "top" || mode === "right") return true;
        return false;
    }
    readonly property bool showBottomLeft: {
        if (mode === "none") return false;
        if (mode === "monitor") return !hasAdjacentMonitorAt("bottom", "bottomLeft") && !hasAdjacentMonitorAt("left", "bottomLeft");
        if (mode === "all") return true;
        if (mode === "opposite") return isBarFloating || (barPos !== "bottom" && barPos !== "left");
        if (mode === "bottom" || mode === "left") return true;
        return false;
    }
    readonly property bool showBottomRight: {
        if (mode === "none") return false;
        if (mode === "monitor") return !hasAdjacentMonitorAt("bottom", "bottomRight") && !hasAdjacentMonitorAt("right", "bottomRight");
        if (mode === "all") return true;
        if (mode === "opposite") return isBarFloating || (barPos !== "bottom" && barPos !== "right");
        if (mode === "bottom" || mode === "right") return true;
        return false;
    }

    readonly property bool borderTopAllowed: {
        if (mode === "none") return false;
        if (mode === "monitor") return !hasAdjacentMonitor("top");
        if (mode === "all" || mode === "top") return true;
        if (mode === "opposite") return barPos === "bottom";
        return false;
    }
    readonly property bool borderBottomAllowed: {
        if (mode === "none") return false;
        if (mode === "monitor") return !hasAdjacentMonitor("bottom");
        if (mode === "all" || mode === "bottom") return true;
        if (mode === "opposite") return barPos === "top";
        return false;
    }
    readonly property bool borderLeftAllowed: {
        if (mode === "none") return false;
        if (mode === "monitor") return !hasAdjacentMonitor("left");
        if (mode === "all" || mode === "left") return true;
        if (mode === "opposite") return barPos === "right";
        return false;
    }
    readonly property bool borderRightAllowed: {
        if (mode === "none") return false;
        if (mode === "monitor") return !hasAdjacentMonitor("right");
        if (mode === "all" || mode === "right") return true;
        if (mode === "opposite") return barPos === "left";
        return false;
    }

    // mirror StatusBar's scoop allowance so side rail inner outlines start cleanly at the bar scoop tangent
    readonly property bool barScoopLeftAllowed: (mode !== "none" && mode !== "opposite") && (
        mode === "all" || mode === "left"
        || (barPos === "top" && mode === "top")
        || (barPos === "bottom" && mode === "bottom")
        || (mode === "monitor" && !hasAdjacentMonitorAt("left", barPos === "bottom" ? "bottomLeft" : "topLeft")
                              && !hasAdjacentMonitorAt(barPos, barPos === "bottom" ? "bottomLeft" : "topLeft"))
    )
    readonly property bool barScoopRightAllowed: (mode !== "none" && mode !== "opposite") && (
        mode === "all" || mode === "right"
        || (barPos === "top" && mode === "top")
        || (barPos === "bottom" && mode === "bottom")
        || (mode === "monitor" && !hasAdjacentMonitorAt("right", barPos === "bottom" ? "bottomRight" : "topRight")
                              && !hasAdjacentMonitorAt(barPos, barPos === "bottom" ? "bottomRight" : "topRight"))
    )
    readonly property bool barScoopTopAllowed: (mode !== "none" && mode !== "opposite") && (
        mode === "all" || mode === "top"
        || (barPos === "left" && mode === "left")
        || (barPos === "right" && mode === "right")
        || (mode === "monitor" && !hasAdjacentMonitorAt("top", barPos === "right" ? "topRight" : "topLeft")
                              && !hasAdjacentMonitorAt(barPos, barPos === "right" ? "topRight" : "topLeft"))
    )
    readonly property bool barScoopBottomAllowed: (mode !== "none" && mode !== "opposite") && (
        mode === "all" || mode === "bottom"
        || (barPos === "left" && mode === "left")
        || (barPos === "right" && mode === "right")
        || (mode === "monitor" && !hasAdjacentMonitorAt("bottom", barPos === "right" ? "bottomRight" : "bottomLeft")
                              && !hasAdjacentMonitorAt(barPos, barPos === "right" ? "bottomRight" : "bottomLeft"))
    )

    readonly property int barEffectiveScoopLeft: (!isBarFloating && !isIslandMode && framingEnabled && barScoopR > 0 && barScoopLeftAllowed) ? barScoopR : 0
    readonly property int barEffectiveScoopRight: (!isBarFloating && !isIslandMode && framingEnabled && barScoopR > 0 && barScoopRightAllowed) ? barScoopR : 0
    readonly property int barEffectiveScoopTop: (!isBarFloating && !isIslandMode && framingEnabled && barScoopR > 0 && barScoopTopAllowed) ? barScoopR : 0
    readonly property int barEffectiveScoopBottom: (!isBarFloating && !isIslandMode && framingEnabled && barScoopR > 0 && barScoopBottomAllowed) ? barScoopR : 0

    PanelWindow {
        id: horizontalOppositeWindow
        screen: root.modelData
        color: "transparent"

        visible: root.framingEnabled && !root.isFullscreen && root.isHorizontalBar && (
            (root.barPos === "top" ? ((root.borderWidth > 0 && root.borderBottomAllowed) || ((root.showBottomLeft || root.showBottomRight) && root.cornerRadius > 0))
                                   : ((root.borderWidth > 0 && root.borderTopAllowed)    || ((root.showTopLeft    || root.showTopRight)    && root.cornerRadius > 0)))
        )

        anchors {
            top: root.barPos === "bottom"
            bottom: root.barPos === "top"
            left: true
            right: true
        }

        implicitWidth: root.modelData?.width ?? 1920
        implicitHeight: Math.max(1, root.borderWidth + (root.cornerRadius > 0 ? root.cornerRadius : 0))
        exclusiveZone: (root.borderWidth > 0 && (root.barPos === "top" ? root.borderBottomAllowed : root.borderTopAllowed)) ? root.borderWidth : 0
        exclusionMode: exclusiveZone > 0 ? ExclusionMode.Normal : ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "quickshell:corners"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        mask: Region {}

        readonly property bool alreadyInsetH: root.modelData ? (width < root.modelData.width) : false

        Item {
            anchors.fill: parent

            Rectangle {
                id: horizontalBorderRect
                x: 0
                y: root.barPos === "bottom" ? 0 : Math.round(parent.height - root.borderWidth)
                width: parent.width
                height: root.borderWidth
                color: root.cornerColor
                visible: root.borderWidth > 0 && (root.barPos === "top" ? root.borderBottomAllowed : root.borderTopAllowed)

                Rectangle {
                    id: horizontalBorderOutline
                    visible: root.scoopOutlineActive && root.outlineW > 0 && width > 0
                    readonly property real leftGap: (!horizontalOppositeWindow.alreadyInsetH && leftBorder.visible ? root.borderWidth : 0)
                        + (cornerL.visible ? root.cornerRadius : (!horizontalOppositeWindow.alreadyInsetH && leftBorder.visible ? -root.outlineW : 0))
                    readonly property real rightGap: (!horizontalOppositeWindow.alreadyInsetH && rightBorder.visible ? root.borderWidth : 0)
                        + (cornerR.visible ? root.cornerRadius : (!horizontalOppositeWindow.alreadyInsetH && rightBorder.visible ? -root.outlineW : 0))
                    x: Math.max(0, leftGap)
                    y: root.barPos === "bottom" ? Math.max(0, parent.height - root.outlineW) : 0
                    width: Math.max(0, parent.width - x - Math.max(0, rightGap))
                    height: Math.min(root.outlineW, parent.height)
                    color: root.effectiveOutlineColor
                }
            }

            ConcaveCorner {
                id: cornerL
                visible: (root.barPos === "top" ? root.showBottomLeft : root.showTopLeft) && root.cornerRadius > 0
                x: (!horizontalOppositeWindow.alreadyInsetH && root.borderWidth > 0 && leftBorder.visible) ? root.borderWidth : 0
                y: root.barPos === "top" ? 0 : (root.borderWidth > 0 && horizontalBorderRect.visible ? root.borderWidth : 0)
                radiusX: root.cornerRadius
                radiusY: root.cornerRadius
                fillColor: root.cornerColor
                flipX: false
                flipY: root.barPos === "top"
                showBorder: root.scoopOutlineActive
                borderWidth: root.outlineW
                borderColor: root.outlineColor
                strokeOpacity: root.effectiveOutlineOpacity
                insetX: (!horizontalOppositeWindow.alreadyInsetH && root.borderWidth > 0 && leftBorder.visible) ? (root.outlineW * 0.5) : 0
                insetY: (root.borderWidth > 0 && horizontalBorderRect.visible) ? (root.outlineW * 0.5) : 0
            }

            ConcaveCorner {
                id: cornerR
                visible: (root.barPos === "top" ? root.showBottomRight : root.showTopRight) && root.cornerRadius > 0
                x: Math.round(parent.width - ((!horizontalOppositeWindow.alreadyInsetH && root.borderWidth > 0 && rightBorder.visible) ? root.borderWidth : 0) - width)
                y: root.barPos === "top" ? 0 : (root.borderWidth > 0 && horizontalBorderRect.visible ? root.borderWidth : 0)
                radiusX: root.cornerRadius
                radiusY: root.cornerRadius
                fillColor: root.cornerColor
                flipX: true
                flipY: root.barPos === "top"
                showBorder: root.scoopOutlineActive
                borderWidth: root.outlineW
                borderColor: root.outlineColor
                strokeOpacity: root.effectiveOutlineOpacity
                insetX: (!horizontalOppositeWindow.alreadyInsetH && root.borderWidth > 0 && rightBorder.visible) ? (root.outlineW * 0.5) : 0
                insetY: (root.borderWidth > 0 && horizontalBorderRect.visible) ? (root.outlineW * 0.5) : 0
            }
        }
    }

    PanelWindow {
        id: horizontalBarSideWindow
        screen: root.modelData
        color: "transparent"
        visible: root.framingEnabled && !root.isFullscreen && root.isHorizontalBar && (root.isBarFloating || root.isIslandMode) && (
            (root.barPos === "top" ? ((root.borderWidth > 0 && root.borderTopAllowed)    || ((root.showTopLeft    || root.showTopRight)    && root.cornerRadius > 0))
                                   : ((root.borderWidth > 0 && root.borderBottomAllowed) || ((root.showBottomLeft || root.showBottomRight) && root.cornerRadius > 0)))
        )

        anchors {
            top: root.barPos === "top"
            bottom: root.barPos === "bottom"
            left: true
            right: true
        }

        implicitWidth: root.modelData?.width ?? 1920
        implicitHeight: Math.max(1, root.borderWidth + (root.cornerRadius > 0 ? root.cornerRadius : 0))
        exclusiveZone: (root.borderWidth > 0 && (root.barPos === "top" ? root.borderTopAllowed : root.borderBottomAllowed)) ? root.borderWidth : 0
        exclusionMode: exclusiveZone > 0 ? ExclusionMode.Normal : ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "quickshell:corners"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        mask: Region {}

        readonly property bool alreadyInsetH: root.modelData ? (width < root.modelData.width) : false

        Item {
            anchors.fill: parent

            Rectangle {
                id: barSideHorizontalBorderRect
                x: 0
                y: root.barPos === "top" ? 0 : Math.round(parent.height - root.borderWidth)
                width: parent.width
                height: root.borderWidth
                color: root.cornerColor
                visible: root.borderWidth > 0 && (root.barPos === "top" ? root.borderTopAllowed : root.borderBottomAllowed)

                Rectangle {
                    visible: root.scoopOutlineActive && root.outlineW > 0 && width > 0
                    readonly property real leftGap: (!horizontalBarSideWindow.alreadyInsetH && leftBorder.visible ? root.borderWidth : 0)
                        + (barSideCornerL.visible ? root.cornerRadius : (!horizontalBarSideWindow.alreadyInsetH && leftBorder.visible ? -root.outlineW : 0))
                    readonly property real rightGap: (!horizontalBarSideWindow.alreadyInsetH && rightBorder.visible ? root.borderWidth : 0)
                        + (barSideCornerR.visible ? root.cornerRadius : (!horizontalBarSideWindow.alreadyInsetH && rightBorder.visible ? -root.outlineW : 0))
                    x: Math.max(0, leftGap)
                    y: root.barPos === "top" ? Math.max(0, parent.height - root.outlineW) : 0
                    width: Math.max(0, parent.width - x - Math.max(0, rightGap))
                    height: Math.min(root.outlineW, parent.height)
                    color: root.effectiveOutlineColor
                }
            }

            ConcaveCorner {
                id: barSideCornerL
                visible: (root.barPos === "top" ? root.showTopLeft : root.showBottomLeft) && root.cornerRadius > 0
                x: (!horizontalBarSideWindow.alreadyInsetH && root.borderWidth > 0 && leftBorder.visible) ? root.borderWidth : 0
                y: root.barPos === "top" ? (root.borderWidth > 0 && barSideHorizontalBorderRect.visible ? root.borderWidth : 0) : 0
                radiusX: root.cornerRadius
                radiusY: root.cornerRadius
                fillColor: root.cornerColor
                flipX: false
                flipY: root.barPos === "bottom"
                showBorder: root.scoopOutlineActive
                borderWidth: root.outlineW
                borderColor: root.outlineColor
                strokeOpacity: root.effectiveOutlineOpacity
                insetX: (!horizontalBarSideWindow.alreadyInsetH && root.borderWidth > 0 && leftBorder.visible) ? (root.outlineW * 0.5) : 0
                insetY: (root.borderWidth > 0 && barSideHorizontalBorderRect.visible) ? (root.outlineW * 0.5) : 0
            }

            ConcaveCorner {
                id: barSideCornerR
                visible: (root.barPos === "top" ? root.showTopRight : root.showBottomRight) && root.cornerRadius > 0
                x: Math.round(parent.width - ((!horizontalBarSideWindow.alreadyInsetH && root.borderWidth > 0 && rightBorder.visible) ? root.borderWidth : 0) - width)
                y: root.barPos === "top" ? (root.borderWidth > 0 && barSideHorizontalBorderRect.visible ? root.borderWidth : 0) : 0
                radiusX: root.cornerRadius
                radiusY: root.cornerRadius
                fillColor: root.cornerColor
                flipX: true
                flipY: root.barPos === "bottom"
                showBorder: root.scoopOutlineActive
                borderWidth: root.outlineW
                borderColor: root.outlineColor
                strokeOpacity: root.effectiveOutlineOpacity
                insetX: (!horizontalBarSideWindow.alreadyInsetH && root.borderWidth > 0 && rightBorder.visible) ? (root.outlineW * 0.5) : 0
                insetY: (root.borderWidth > 0 && barSideHorizontalBorderRect.visible) ? (root.outlineW * 0.5) : 0
            }
        }
    }

    PanelWindow {
        id: leftBorder
        screen: root.modelData
        color: root.cornerColor

        visible: root.framingEnabled && root.borderWidth > 0 && !root.isFullscreen && root.isHorizontalBar && root.borderLeftAllowed

        anchors {
            top: true
            bottom: true
            left: true
        }

        implicitWidth: root.borderWidth
        exclusiveZone: root.borderWidth
        exclusionMode: ExclusionMode.Normal
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "quickshell:border-left"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        mask: Region {}

        Rectangle {
            visible: root.scoopOutlineActive && root.outlineW > 0 && height > 0
            readonly property real topTrim: (root.barPos === "top")
                ? ((!root.isBarFloating && !root.isIslandMode)
                    ? (Theme.barHeight + root.barEffectiveScoopLeft)
                    : ((root.borderTopAllowed ? root.borderWidth : 0) + (root.showTopLeft && root.cornerRadius > 0 ? root.cornerRadius : (root.borderTopAllowed ? -root.outlineW : 0))))
                : ((root.borderTopAllowed ? root.borderWidth : 0) + (root.showTopLeft && root.cornerRadius > 0 ? root.cornerRadius : (root.borderTopAllowed ? -root.outlineW : 0)))
            readonly property real botTrim: (root.barPos === "bottom")
                ? ((!root.isBarFloating && !root.isIslandMode)
                    ? (Theme.barHeight + root.barEffectiveScoopLeft)
                    : ((root.borderBottomAllowed ? root.borderWidth : 0) + (root.showBottomLeft && root.cornerRadius > 0 ? root.cornerRadius : (root.borderBottomAllowed ? -root.outlineW : 0))))
                : ((root.borderBottomAllowed ? root.borderWidth : 0) + (root.showBottomLeft && root.cornerRadius > 0 ? root.cornerRadius : (root.borderBottomAllowed ? -root.outlineW : 0)))
            anchors.right: parent.right
            y: Math.max(0, topTrim)
            width: Math.min(root.outlineW, parent.width)
            height: Math.max(0, parent.height - y - Math.max(0, botTrim))
            color: root.effectiveOutlineColor
        }
    }

    PanelWindow {
        id: rightBorder
        screen: root.modelData
        color: root.cornerColor

        visible: root.framingEnabled && root.borderWidth > 0 && !root.isFullscreen && root.isHorizontalBar && root.borderRightAllowed

        anchors {
            top: true
            bottom: true
            right: true
        }

        implicitWidth: root.borderWidth
        exclusiveZone: root.borderWidth
        exclusionMode: ExclusionMode.Normal
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "quickshell:border-right"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        mask: Region {}

        Rectangle {
            visible: root.scoopOutlineActive && root.outlineW > 0 && height > 0
            readonly property real topTrim: (root.barPos === "top")
                ? ((!root.isBarFloating && !root.isIslandMode)
                    ? (Theme.barHeight + root.barEffectiveScoopRight)
                    : ((root.borderTopAllowed ? root.borderWidth : 0) + (root.showTopRight && root.cornerRadius > 0 ? root.cornerRadius : (root.borderTopAllowed ? -root.outlineW : 0))))
                : ((root.borderTopAllowed ? root.borderWidth : 0) + (root.showTopRight && root.cornerRadius > 0 ? root.cornerRadius : (root.borderTopAllowed ? -root.outlineW : 0)))
            readonly property real botTrim: (root.barPos === "bottom")
                ? ((!root.isBarFloating && !root.isIslandMode)
                    ? (Theme.barHeight + root.barEffectiveScoopRight)
                    : ((root.borderBottomAllowed ? root.borderWidth : 0) + (root.showBottomRight && root.cornerRadius > 0 ? root.cornerRadius : (root.borderBottomAllowed ? -root.outlineW : 0))))
                : ((root.borderBottomAllowed ? root.borderWidth : 0) + (root.showBottomRight && root.cornerRadius > 0 ? root.cornerRadius : (root.borderBottomAllowed ? -root.outlineW : 0)))
            anchors.left: parent.left
            y: Math.max(0, topTrim)
            width: Math.min(root.outlineW, parent.width)
            height: Math.max(0, parent.height - y - Math.max(0, botTrim))
            color: root.effectiveOutlineColor
        }
    }

    PanelWindow {
        id: verticalOppositeWindow
        screen: root.modelData
        color: "transparent"

        visible: root.framingEnabled && !root.isFullscreen && root.isVerticalBar && (
            (root.barPos === "left" ? ((root.borderWidth > 0 && root.borderRightAllowed) || ((root.showTopRight || root.showBottomRight) && root.cornerRadius > 0))
                                    : ((root.borderWidth > 0 && root.borderLeftAllowed)  || ((root.showTopLeft  || root.showBottomLeft)  && root.cornerRadius > 0)))
        )

        anchors {
            top: true
            bottom: true
            left: root.barPos === "right"
            right: root.barPos === "left"
        }

        implicitWidth: Math.max(1, root.borderWidth + (root.cornerRadius > 0 ? root.cornerRadius : 0))
        implicitHeight: root.modelData?.height ?? 1080
        exclusiveZone: (root.borderWidth > 0 && (root.barPos === "left" ? root.borderRightAllowed : root.borderLeftAllowed)) ? root.borderWidth : 0
        exclusionMode: exclusiveZone > 0 ? ExclusionMode.Normal : ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "quickshell:corners-vertical"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        mask: Region {}

        readonly property bool alreadyInsetV: root.modelData ? (height < root.modelData.height) : false

        Item {
            anchors.fill: parent

            Rectangle {
                id: verticalBorderRect
                x: root.barPos === "right" ? 0 : Math.round(parent.width - root.borderWidth)
                y: 0
                width: root.borderWidth
                height: parent.height
                color: root.cornerColor
                visible: root.borderWidth > 0 && (root.barPos === "left" ? root.borderRightAllowed : root.borderLeftAllowed)

                Rectangle {
                    visible: root.scoopOutlineActive && root.outlineW > 0 && height > 0
                    readonly property real topGap: (!verticalOppositeWindow.alreadyInsetV && topBorder.visible ? root.borderWidth : 0)
                        + (cornerT.visible ? root.cornerRadius : (!verticalOppositeWindow.alreadyInsetV && topBorder.visible ? -root.outlineW : 0))
                    readonly property real botGap: (!verticalOppositeWindow.alreadyInsetV && bottomBorder.visible ? root.borderWidth : 0)
                        + (cornerB.visible ? root.cornerRadius : (!verticalOppositeWindow.alreadyInsetV && bottomBorder.visible ? -root.outlineW : 0))
                    x: root.barPos === "right" ? Math.max(0, parent.width - root.outlineW) : 0
                    y: Math.max(0, topGap)
                    width: Math.min(root.outlineW, parent.width)
                    height: Math.max(0, parent.height - y - Math.max(0, botGap))
                    color: root.effectiveOutlineColor
                }
            }

            ConcaveCorner {
                id: cornerT
                visible: (root.barPos === "left" ? root.showTopRight : root.showTopLeft) && root.cornerRadius > 0
                x: root.barPos === "right" ? (root.borderWidth > 0 && verticalBorderRect.visible ? root.borderWidth : 0) : 0
                y: (!verticalOppositeWindow.alreadyInsetV && root.borderWidth > 0 && topBorder.visible) ? root.borderWidth : 0
                radiusX: root.cornerRadius
                radiusY: root.cornerRadius
                fillColor: root.cornerColor
                flipX: root.barPos === "left"
                flipY: false
                showBorder: root.scoopOutlineActive
                borderWidth: root.outlineW
                borderColor: root.outlineColor
                strokeOpacity: root.effectiveOutlineOpacity
                insetX: (root.borderWidth > 0 && verticalBorderRect.visible) ? (root.outlineW * 0.5) : 0
                insetY: (!verticalOppositeWindow.alreadyInsetV && root.borderWidth > 0 && topBorder.visible) ? (root.outlineW * 0.5) : 0
            }

            ConcaveCorner {
                id: cornerB
                visible: (root.barPos === "left" ? root.showBottomRight : root.showBottomLeft) && root.cornerRadius > 0
                x: root.barPos === "right" ? (root.borderWidth > 0 && verticalBorderRect.visible ? root.borderWidth : 0) : 0
                y: Math.round(parent.height - ((!verticalOppositeWindow.alreadyInsetV && root.borderWidth > 0 && bottomBorder.visible) ? root.borderWidth : 0) - height)
                radiusX: root.cornerRadius
                radiusY: root.cornerRadius
                fillColor: root.cornerColor
                flipX: root.barPos === "left"
                flipY: true
                showBorder: root.scoopOutlineActive
                borderWidth: root.outlineW
                borderColor: root.outlineColor
                strokeOpacity: root.effectiveOutlineOpacity
                insetX: (root.borderWidth > 0 && verticalBorderRect.visible) ? (root.outlineW * 0.5) : 0
                insetY: (!verticalOppositeWindow.alreadyInsetV && root.borderWidth > 0 && bottomBorder.visible) ? (root.outlineW * 0.5) : 0
            }
        }
    }

    PanelWindow {
        id: verticalBarSideWindow
        screen: root.modelData
        color: "transparent"

        visible: root.framingEnabled && !root.isFullscreen && root.isVerticalBar && (root.isBarFloating || root.isIslandMode) && (
            (root.barPos === "left" ? ((root.borderWidth > 0 && root.borderLeftAllowed)  || ((root.showTopLeft  || root.showBottomLeft)  && root.cornerRadius > 0))
                                    : ((root.borderWidth > 0 && root.borderRightAllowed) || ((root.showTopRight || root.showBottomRight) && root.cornerRadius > 0)))
        )

        anchors {
            top: true
            bottom: true
            left: root.barPos === "left"
            right: root.barPos === "right"
        }

        implicitWidth: Math.max(1, root.borderWidth + (root.cornerRadius > 0 ? root.cornerRadius : 0))
        implicitHeight: root.modelData?.height ?? 1080
        exclusiveZone: (root.borderWidth > 0 && (root.barPos === "left" ? root.borderLeftAllowed : root.borderRightAllowed)) ? root.borderWidth : 0
        exclusionMode: exclusiveZone > 0 ? ExclusionMode.Normal : ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "quickshell:corners-vertical"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        mask: Region {}

        readonly property bool alreadyInsetV: root.modelData ? (height < root.modelData.height) : false

        Item {
            anchors.fill: parent

            Rectangle {
                id: barSideVerticalBorderRect
                x: root.barPos === "left" ? 0 : Math.round(parent.width - root.borderWidth)
                y: 0
                width: root.borderWidth
                height: parent.height
                color: root.cornerColor
                visible: root.borderWidth > 0 && (root.barPos === "left" ? root.borderLeftAllowed : root.borderRightAllowed)

                Rectangle {
                    visible: root.scoopOutlineActive && root.outlineW > 0 && height > 0
                    readonly property real topGap: (!verticalBarSideWindow.alreadyInsetV && topBorder.visible ? root.borderWidth : 0)
                        + (barSideCornerT.visible ? root.cornerRadius : (!verticalBarSideWindow.alreadyInsetV && topBorder.visible ? -root.outlineW : 0))
                    readonly property real botGap: (!verticalBarSideWindow.alreadyInsetV && bottomBorder.visible ? root.borderWidth : 0)
                        + (barSideCornerB.visible ? root.cornerRadius : (!verticalBarSideWindow.alreadyInsetV && bottomBorder.visible ? -root.outlineW : 0))
                    x: root.barPos === "left" ? Math.max(0, parent.width - root.outlineW) : 0
                    y: Math.max(0, topGap)
                    width: Math.min(root.outlineW, parent.width)
                    height: Math.max(0, parent.height - y - Math.max(0, botGap))
                    color: root.effectiveOutlineColor
                }
            }

            ConcaveCorner {
                id: barSideCornerT
                visible: (root.barPos === "left" ? root.showTopLeft : root.showTopRight) && root.cornerRadius > 0
                x: root.barPos === "left" ? (root.borderWidth > 0 && barSideVerticalBorderRect.visible ? root.borderWidth : 0) : 0
                y: (!verticalBarSideWindow.alreadyInsetV && root.borderWidth > 0 && topBorder.visible) ? root.borderWidth : 0
                radiusX: root.cornerRadius
                radiusY: root.cornerRadius
                fillColor: root.cornerColor
                flipX: root.barPos === "right"
                flipY: false
                showBorder: root.scoopOutlineActive
                borderWidth: root.outlineW
                borderColor: root.outlineColor
                strokeOpacity: root.effectiveOutlineOpacity
                insetX: (root.borderWidth > 0 && barSideVerticalBorderRect.visible) ? (root.outlineW * 0.5) : 0
                insetY: (!verticalBarSideWindow.alreadyInsetV && root.borderWidth > 0 && topBorder.visible) ? (root.outlineW * 0.5) : 0
            }

            ConcaveCorner {
                id: barSideCornerB
                visible: (root.barPos === "left" ? root.showBottomLeft : root.showBottomRight) && root.cornerRadius > 0
                x: root.barPos === "left" ? (root.borderWidth > 0 && barSideVerticalBorderRect.visible ? root.borderWidth : 0) : 0
                y: Math.round(parent.height - ((!verticalBarSideWindow.alreadyInsetV && root.borderWidth > 0 && bottomBorder.visible) ? root.borderWidth : 0) - height)
                radiusX: root.cornerRadius
                radiusY: root.cornerRadius
                fillColor: root.cornerColor
                flipX: root.barPos === "right"
                flipY: true
                showBorder: root.scoopOutlineActive
                borderWidth: root.outlineW
                borderColor: root.outlineColor
                strokeOpacity: root.effectiveOutlineOpacity
                insetX: (root.borderWidth > 0 && barSideVerticalBorderRect.visible) ? (root.outlineW * 0.5) : 0
                insetY: (!verticalBarSideWindow.alreadyInsetV && root.borderWidth > 0 && bottomBorder.visible) ? (root.outlineW * 0.5) : 0
            }
        }
    }

    PanelWindow {
        id: topBorder
        screen: root.modelData
        color: root.cornerColor

        visible: root.framingEnabled && root.borderWidth > 0 && !root.isFullscreen && root.isVerticalBar && root.borderTopAllowed

        anchors {
            top: true
            left: true
            right: true
        }

        implicitHeight: root.borderWidth
        exclusiveZone: root.borderWidth
        exclusionMode: ExclusionMode.Normal
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "quickshell:border-top"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        mask: Region {}

        Rectangle {
            visible: root.scoopOutlineActive && root.outlineW > 0 && width > 0
            readonly property real leftTrim: (root.barPos === "left")
                ? ((!root.isBarFloating && !root.isIslandMode)
                    ? (Theme.barHeight + root.barEffectiveScoopTop)
                    : ((root.borderLeftAllowed ? root.borderWidth : 0) + (root.showTopLeft && root.cornerRadius > 0 ? root.cornerRadius : (root.borderLeftAllowed ? -root.outlineW : 0))))
                : ((root.borderLeftAllowed ? root.borderWidth : 0) + (root.showTopLeft && root.cornerRadius > 0 ? root.cornerRadius : (root.borderLeftAllowed ? -root.outlineW : 0)))
            readonly property real rightTrim: (root.barPos === "right")
                ? ((!root.isBarFloating && !root.isIslandMode)
                    ? (Theme.barHeight + root.barEffectiveScoopTop)
                    : ((root.borderRightAllowed ? root.borderWidth : 0) + (root.showTopRight && root.cornerRadius > 0 ? root.cornerRadius : (root.borderRightAllowed ? -root.outlineW : 0))))
                : ((root.borderRightAllowed ? root.borderWidth : 0) + (root.showTopRight && root.cornerRadius > 0 ? root.cornerRadius : (root.borderRightAllowed ? -root.outlineW : 0)))
            anchors.bottom: parent.bottom
            x: Math.max(0, leftTrim)
            width: Math.max(0, parent.width - x - Math.max(0, rightTrim))
            height: Math.min(root.outlineW, parent.height)
            color: root.effectiveOutlineColor
        }
    }

    PanelWindow {
        id: bottomBorder
        screen: root.modelData
        color: root.cornerColor

        visible: root.framingEnabled && root.borderWidth > 0 && !root.isFullscreen && root.isVerticalBar && root.borderBottomAllowed

        anchors {
            bottom: true
            left: true
            right: true
        }

        implicitHeight: root.borderWidth
        exclusiveZone: root.borderWidth
        exclusionMode: ExclusionMode.Normal
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "quickshell:border-bottom"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        mask: Region {}

        Rectangle {
            visible: root.scoopOutlineActive && root.outlineW > 0 && width > 0
            readonly property real leftTrim: (root.barPos === "left")
                ? ((!root.isBarFloating && !root.isIslandMode)
                    ? (Theme.barHeight + root.barEffectiveScoopBottom)
                    : ((root.borderLeftAllowed ? root.borderWidth : 0) + (root.showBottomLeft && root.cornerRadius > 0 ? root.cornerRadius : (root.borderLeftAllowed ? -root.outlineW : 0))))
                : ((root.borderLeftAllowed ? root.borderWidth : 0) + (root.showBottomLeft && root.cornerRadius > 0 ? root.cornerRadius : (root.borderLeftAllowed ? -root.outlineW : 0)))
            readonly property real rightTrim: (root.barPos === "right")
                ? ((!root.isBarFloating && !root.isIslandMode)
                    ? (Theme.barHeight + root.barEffectiveScoopBottom)
                    : ((root.borderRightAllowed ? root.borderWidth : 0) + (root.showBottomRight && root.cornerRadius > 0 ? root.cornerRadius : (root.borderRightAllowed ? -root.outlineW : 0))))
                : ((root.borderRightAllowed ? root.borderWidth : 0) + (root.showBottomRight && root.cornerRadius > 0 ? root.cornerRadius : (root.borderRightAllowed ? -root.outlineW : 0)))
            anchors.top: parent.top
            x: Math.max(0, leftTrim)
            width: Math.max(0, parent.width - x - Math.max(0, rightTrim))
            height: Math.min(root.outlineW, parent.height)
            color: root.effectiveOutlineColor
        }
    }
}
