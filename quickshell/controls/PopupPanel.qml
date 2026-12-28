import QtQuick
import QtQuick.Shapes
import ".."
import "../theme/concaveCurves.mjs" as Curves
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

PanelWindow {
    id: root

    property bool open: false
    property bool pinned: false
    property int openOverlayCount: 0
    property bool overlayHovered: false
    property bool cardHovered: open && ((cardHoverArea && cardHoverArea.containsMouse) || (cardHoverHandler && cardHoverHandler.hovered) || overlayHovered)
    property real targetRelativeX: 0
    property real targetRelativeY: 0

    readonly property Item activeContentItem: (contentItem && contentItem.children.length > 0) ? contentItem.children[0] : null
    readonly property real dynamicContentWidth: (activeContentItem && activeContentItem.implicitWidth > 0)
        ? Math.max(Theme?.popupMinWidth ?? 320, Math.min(Theme?.popupMaxWidth ?? 720, Math.round(activeContentItem.implicitWidth + ((Theme.popupPadding ?? 16) * 2))))
        : (Theme?.popupWidth ?? 420)
    readonly property real dynamicContentHeight: (activeContentItem && activeContentItem.implicitHeight > 0)
        ? Math.max(Theme?.popupMinHeight ?? 140, Math.min(Theme?.popupMaxHeight ?? 760, Math.round(activeContentItem.implicitHeight + ((Theme.popupPadding ?? 16) * 2))))
        : (Theme?.popupHeight ?? 500)

    property int panelWidth: dynamicContentWidth
    property int panelHeight: dynamicContentHeight
    property alias cardWidth: root.panelWidth
    property alias cardHeight: root.panelHeight

    readonly property string pos: {
        const p = Settings?.barPosition ?? "top";
        return (p === "bottom" || p === "left" || p === "right") ? p : "top";
    }
    readonly property bool isTop: pos === "top"
    readonly property bool isBottom: pos === "bottom"
    readonly property bool isLeft: pos === "left"
    readonly property bool isRight: pos === "right"
    readonly property bool isVertical: isLeft || isRight

    readonly property bool isFloating: Settings?.barFloating ?? false
    readonly property int barMargin: Settings?.barMargin ?? 0
    readonly property int effectiveBarMargin: isFloating ? (barMargin > 0 ? barMargin : 8) : 0

    readonly property string cornerStyle: Theme?.effectiveCornerStyle ?? Curves.normalizeCornerStyle(Settings?.cornerStyle ?? "cubic")
    readonly property real cornerSmoothing: Theme?.cornerSmoothing ?? (Settings?.cornerSmoothing ?? 0.7)
    readonly property bool isSharpCorner: cornerStyle === "sharp"
    readonly property bool filletsActive: (Theme?.cornerFillets ?? true) && !isSharpCorner

    readonly property real scoopW: (isFloating || !filletsActive) ? 0 : Math.max(8, Theme?.scoopRadiusX ?? Settings?.scoopRadius ?? 16)
    readonly property real scoopH: (isFloating || !filletsActive) ? 0 : Math.max(8, Theme?.scoopRadiusY ?? Settings?.scoopRadius ?? 16)
    readonly property int dockedFrameBorder: (Theme?.screenFrameDocked ?? true) ? Math.max(0, Theme?.screenBorderWidth ?? 0) : 0
    readonly property real screenMargin: 8 + dockedFrameBorder

    readonly property real screenW: root.screen?.width ?? root.width
    readonly property real screenH: root.screen?.height ?? root.height

    readonly property real barSize: Theme.barHeight ?? 32

    readonly property real maxAllowedWidth: Math.max(260, (isVertical ? (screenW - barSize - 16) : (screenW - 32)))
    readonly property real maxAllowedHeight: Math.max(200, (!isVertical ? (screenH - barSize - 16) : (screenH - 32)))
    readonly property real effectiveWidth: Math.min(panelWidth, maxAllowedWidth)
    readonly property real effectiveHeight: Math.min(panelHeight, maxAllowedHeight)

    // clamped dock positioning (reserves margin for outward concave scoops)
    readonly property real desiredBodyX: isVertical
        ? (isLeft ? 0 : (root.width - effectiveWidth))
        : (targetRelativeX > 0 ? (targetRelativeX - (effectiveWidth / 2)) : ((root.width / 2) - (effectiveWidth / 2)))
    readonly property real clampedBodyX: isVertical
        ? desiredBodyX
        : Math.max(scoopW + screenMargin, Math.min(root.width - scoopW - screenMargin - effectiveWidth, desiredBodyX))

    readonly property real desiredBodyY: isVertical
        ? (targetRelativeY > 0 ? (targetRelativeY - (effectiveHeight / 2)) : ((root.height / 2) - (effectiveHeight / 2)))
        : (isTop ? 0 : (root.height - effectiveHeight))
    readonly property real clampedBodyY: isVertical
        ? Math.max(scoopH + screenMargin, Math.min(root.height - scoopH - screenMargin - effectiveHeight, desiredBodyY))
        : desiredBodyY

    // fluid animation & curvature metrics
    readonly property real morphT: Math.max(0.0001, root.morphProgress)
    readonly property real curBodyW: isVertical ? Math.max(1, morphT * effectiveWidth) : effectiveWidth
    readonly property real curBodyH: isVertical ? effectiveHeight : Math.max(1, morphT * effectiveHeight)

    readonly property real curScoopW: isVertical
        ? Math.max(0, Math.min(scoopW * morphT, curBodyW * 0.40))
        : Math.max(0, scoopW * Math.min(1.0, morphT * 1.5))
    readonly property real curScoopH: isVertical
        ? Math.max(0, scoopH * Math.min(1.0, morphT * 1.5))
        : Math.max(0, Math.min(scoopH * morphT, curBodyH * 0.40))
    readonly property real curRadius: isSharpCorner ? 0 : Math.max(0, Math.min((Theme.popupRadius ?? 16), (isVertical ? curBodyW : curBodyH) * 0.40))
    readonly property real tension: Curves.resolveTension(cornerStyle, Settings?.scoopTension, cornerSmoothing)

    readonly property bool _useScoopSeamOutline: !root.isFloating && curScoopW > 0 && curScoopH > 0 && (Theme?.scoopBorderEnabled ?? false) && (Theme?.popupBorderWidth ?? 1) === 0
    readonly property real effectiveBorderWidth: (Theme?.popupBorderWidth ?? 1) > 0
        ? (Theme?.popupBorderWidth ?? 1)
        : (_useScoopSeamOutline ? Math.max(1, Theme?.scoopBorderWidth ?? 1) : 0)
    readonly property color effectiveBorderColor: (Theme?.popupBorderWidth ?? 1) > 0
        ? ((Theme?.isOutlined || Theme?.isGlass || Theme?.isTinted || (Theme?.popupBorderWidth ?? 1) > 1)
            ? (Theme?.popupBorderColor ?? "transparent")
            : Theme.alpha(Theme?.popupBorderColor ?? "transparent", Theme?.isLightMode ? 0.36 : 0.28))
        : (_useScoopSeamOutline ? (Theme?.scoopBorderColor ?? "transparent") : "transparent")

    // coordinate shorthands for the welded vector contour
    readonly property real bx: isVertical ? (isLeft ? 0 : (root.width - curBodyW)) : clampedBodyX
    readonly property real by: isVertical ? clampedBodyY : (isTop ? 0 : (root.height - curBodyH))
    readonly property real bw: curBodyW
    readonly property real bh: curBodyH
    readonly property real sw: curScoopW
    readonly property real sh: curScoopH
    readonly property real br: curRadius
    readonly property real k: tension

    default property alias content: contentItem.data

    implicitWidth: screenW
    implicitHeight: screenH

    visible: open || morphAnim.running
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    // Dock window precisely against the bar edge (with clean spacing when floating)
    margins {
        top: root.isTop ? (root.barSize + (root.isFloating ? (root.effectiveBarMargin + 6) : 0)) : 0
        bottom: root.isBottom ? (root.barSize + (root.isFloating ? (root.effectiveBarMargin + 6) : 0)) : 0
        left: root.isLeft ? (root.barSize + (root.isFloating ? (root.effectiveBarMargin + 6) : 0)) : 0
        right: root.isRight ? (root.barSize + (root.isFloating ? (root.effectiveBarMargin + 6) : 0)) : 0
    }

    property bool wantsFocus: true
    property int keyboardFocusMode: WlrKeyboardFocus.OnDemand
    exclusionMode: ExclusionMode.Ignore
    focusable: wantsFocus

    WlrLayershell.namespace: "quickshell:popup"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: (open && wantsFocus) ? keyboardFocusMode : WlrKeyboardFocus.None

    mask: Region {
        Region { item: dockedHullItem }
        Region { item: root.open ? dismissArea : null }
    }

    property real morphProgress: 0.0
    property real effectsProgress: 0.0

    ParallelAnimation {
        id: morphAnim
        NumberAnimation {
            id: numAnim
            target: root
            property: "morphProgress"
            duration: root.open ? (Theme?.spatialDefaultDuration ?? 420) : (Theme?.spatialFastDuration ?? 260)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme?.animCurve === "hyprland"
                ? (root.open ? (Theme?.motionHyprlandIn ?? [0.18, 0.00, 0.36, 0.99, 1.0, 1.0]) : (Theme?.motionHyprlandOut ?? [0.23, 0.83, 0.70, 0.99, 1.0, 1.0]))
                : (root.open
                    ? (Theme?.motionSpatialDefault ?? [0.38, 1.21, 0.22, 1.0, 1.0, 1.0])
                    : (Theme?.motionEffectsFast ?? [0.31, 0.94, 0.34, 1.0, 1.0, 1.0]))
        }
        NumberAnimation {
            id: effAnim
            target: root
            property: "effectsProgress"
            duration: root.open ? (Theme?.effectsDefaultDuration ?? 200) : (Theme?.effectsFastDuration ?? 150)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.open
                ? (Theme?.motionEffectsDefault ?? [0.34, 0.80, 0.34, 1.0, 1.0, 1.0])
                : (Theme?.motionEffectsFast ?? [0.31, 0.94, 0.34, 1.0, 1.0, 1.0])
        }
    }

    onOpenChanged: {
        if (!open) {
            root.openOverlayCount = 0;
            root.overlayHovered = false;
        }
        let targetProgress = open ? 1.0 : 0.0;
        let distance = Math.abs(targetProgress - root.morphProgress);
        let spatialBase = open ? (Theme?.spatialDefaultDuration ?? 420) : (Theme?.spatialFastDuration ?? 240);
        let effectsBase = open ? (Theme?.effectsDefaultDuration ?? 200) : (Theme?.effectsFastDuration ?? 150);
        numAnim.duration = Math.max(50, Math.round(spatialBase * Math.max(0.25, distance)));
        numAnim.to = targetProgress;
        effAnim.duration = Math.max(40, Math.round(effectsBase * Math.max(0.25, distance)));
        effAnim.to = targetProgress;
        morphAnim.restart();
    }

    // click outside dismiss (active whenever open)
    MouseArea {
        id: dismissArea
        anchors.fill: parent
        cursorShape: Qt.ArrowCursor
        enabled: root.open
        onClicked: {
            root.pinned = false;
            root.open = false;
        }
    }

    Item {
        id: morphContainer
        anchors.fill: parent
        visible: root.visible
        opacity: Math.max(0.0, Math.min(1.0, root.effectsProgress))

        readonly property var _hullPaths: (root.morphProgress > 0.01 && root.bw > 0 && root.bh > 0) ? Curves.buildPopupHullPaths({
            bx: root.bx,
            by: root.by,
            bw: root.bw,
            bh: root.bh,
            sw: root.sw,
            sh: root.sh,
            br: root.br,
            style: root.cornerStyle,
            tension: root.k,
            smoothing: root.cornerSmoothing,
            isFloating: root.isFloating,
            edge: root.pos,
            highlightInset: Math.max(1.0, (root.effectiveBorderWidth * 0.5) + 1.0)
        }) : ({ fillPath: "", borderPath: "", highlightPath: "" })

        // unified ambient elevation drop shadow
        Shape {
            id: shadowShape
            anchors.fill: parent
            visible: root.morphProgress > 0.05 && morphContainer._hullPaths.fillPath !== ""
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true
            smooth: true
            x: (!root.isFloating && root.isLeft) ? 2 : ((!root.isFloating && root.isRight) ? -2 : 0)
            y: root.isFloating ? 3 : ((!root.isFloating && root.isTop) ? 2 : ((!root.isFloating && root.isBottom) ? -2 : 0))
            opacity: root.morphProgress * 0.75
            z: 0

            ShapePath {
                fillColor: Qt.rgba(0, 0, 0, 0.28 * root.morphProgress)
                strokeColor: Theme.isOutlined ? Theme.glassGlow : Qt.rgba(0, 0, 0, 0.20 * root.morphProgress)
                strokeWidth: Theme.isOutlined ? 4 : 3
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathSvg { path: morphContainer._hullPaths.fillPath }
            }
        }

        // welded GPU vector hull + glass specular rim + seamless open/closed perimeter border
        Shape {
            id: hullShape
            anchors.fill: parent
            visible: root.morphProgress > 0.01 && morphContainer._hullPaths.fillPath !== ""
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true
            smooth: true
            z: 1

            ShapePath {
                fillColor: Theme.popupBg
                strokeColor: "transparent"
                strokeWidth: 0
                PathSvg { path: morphContainer._hullPaths.fillPath }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: (Theme.isGlass && (Theme?.popupGlassHighlight ?? true) && morphContainer._hullPaths.highlightPath !== "")
                    ? Theme.glassHighlight
                    : "transparent"
                strokeWidth: (Theme.isGlass && (Theme?.popupGlassHighlight ?? true)) ? 1 : 0
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathSvg { path: morphContainer._hullPaths.highlightPath }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: (root.effectiveBorderWidth > 0 && morphContainer._hullPaths.borderPath !== "")
                    ? root.effectiveBorderColor
                    : "transparent"
                strokeWidth: root.effectiveBorderWidth
                capStyle: root.isFloating ? ShapePath.RoundCap : ShapePath.FlatCap
                joinStyle: ShapePath.RoundJoin
                PathSvg { path: morphContainer._hullPaths.borderPath }
            }
        }

        // Hit-test item covering body and scoops for input masking
        Item {
            id: dockedHullItem
            x: root.isVertical ? root.bx : Math.max(0, root.bx - root.sw)
            y: root.isVertical ? Math.max(0, root.by - root.sh) : root.by
            width: root.isVertical ? root.bw : (root.bw + (root.sw * 2))
            height: root.isVertical ? (root.bh + (root.sh * 2)) : root.bh
        }

        // Interactive content container (clips content smoothly during emergence)
        Item {
            id: popupBody
            x: root.bx
            y: root.by
            width: root.bw
            height: root.bh
            clip: true
            z: 2

            MouseArea {
                id: cardHoverArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.ArrowCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
            }

            HoverHandler {
                id: cardHoverHandler
            }

            Item {
                id: contentWrapper
                width: root.effectiveWidth
                height: root.effectiveHeight
                x: root.isLeft
                    ? (root.morphProgress - 1.0) * 16
                    : (root.isRight ? (root.curBodyW - root.effectiveWidth) + (1.0 - root.morphProgress) * 16 : 0)
                y: root.isTop
                    ? (root.morphProgress - 1.0) * 16
                    : (root.isBottom ? (root.curBodyH - root.effectiveHeight) + (1.0 - root.morphProgress) * 16 : 0)
                opacity: Math.max(0.0, Math.min(1.0, root.open
                    ? (root.effectsProgress - 0.08) / 0.92
                    : root.effectsProgress))

                Item {
                    id: contentItem
                    anchors.fill: parent
                    anchors.margins: Theme.popupPadding ?? 16
                }
            }
        }
    }
}
