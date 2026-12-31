import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.SystemTray
import ".."
import "../controls"

BarPill {
    id: trayRoot

    readonly property var rawItems: (SystemTray.items && SystemTray.items.values) ? SystemTray.items.values : []
    readonly property int itemCount: rawItems.length
    readonly property int collapseThreshold: 3
    readonly property int collapsedMax: 2
    readonly property bool trayCollapsed: Settings?.trayCollapsed ?? false
    readonly property bool isCollapsedActive: trayCollapsed && itemCount > collapseThreshold
    readonly property var displayedItems: isCollapsedActive ? rawItems.slice(0, collapsedMax) : rawItems

    property var hoveredItem: null
    property Item hoveredAnchor: null

    visible: Settings?.showSystemTray ?? true
    pressScale: false

    readonly property int btnSize: Math.min(24, Math.max(18, pillSize - 8))
    readonly property int itemRadius: {
        if (Theme.barWidgetRadius === 0) return 0;
        let outer = Math.min(Theme.barWidgetRadius, Math.round(pillSize / 2));
        let pad = Math.max(2, Math.round((pillSize - btnSize) / 2));
        return Math.min(Math.round(btnSize / 2), Theme.innerRadius(outer, pad));
    }
    readonly property int activeSlotCount: itemCount === 0
        ? 0
        : (displayedItems.length + (itemCount > collapseThreshold ? 1 : 0))

    readonly property real trayExtent: itemCount > 0
        ? (activeSlotCount * btnSize + Math.max(0, activeSlotCount - 1) * 4 + 12)
        : Math.max(pillSize, emptyTrayIcon.implicitWidth + 16)

    implicitWidth: Theme.isVertical ? pillSize : trayExtent
    implicitHeight: Theme.isVertical ? trayExtent : pillSize

    Behavior on implicitWidth { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
    Behavior on implicitHeight { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }

    function showTooltipFor(itemData, anchorItem) {
        trayRoot.hoveredItem = itemData;
        trayRoot.hoveredAnchor = anchorItem;
    }

    function hideTooltipFor(anchorItem) {
        if (trayRoot.hoveredAnchor === anchorItem) {
            trayRoot.hoveredItem = null;
            trayRoot.hoveredAnchor = null;
        }
    }

    Text {
        id: emptyTrayIcon
        anchors.centerIn: parent
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        visible: trayRoot.itemCount === 0
        text: Theme.iconTray
        font.family: Theme.isTextIconSet ? Theme.fontFamily : Theme.fontIcon
        font.variableAxes: Theme.iconAxes
        font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
        color: Theme.on_surface_variant
        opacity: 0.65
    }

    component TrayItemButton: Rectangle {
        id: btnRoot
        required property var modelData

        readonly property string resolvedIconSource: {
            let ic = (btnRoot.modelData?.icon || "").trim();
            if (!ic) return "";
            if (ic.startsWith("/") || ic.startsWith("file://") || ic.startsWith("image://")) return ic;
            if (Quickshell?.hasThemeIcon && !Quickshell.hasThemeIcon(ic)) return "";
            let p = Quickshell.iconPath(ic);
            return p || "";
        }

        width: trayRoot.btnSize
        height: trayRoot.btnSize
        radius: trayRoot.itemRadius
        color: tMouse.pressed
            ? Theme.widgetActive
            : (menuAnchor.visible
                ? Theme.primary_overlay
                : (tMouse.containsMouse ? Theme.widgetHover : "transparent"))
        border.color: menuAnchor.visible
            ? Theme.primary
            : (tMouse.containsMouse ? Theme.alpha(Theme.outline_variant, 0.5) : (Theme.isOutlined ? Theme.widgetBorder : "transparent"))
        border.width: (menuAnchor.visible || tMouse.containsMouse || Theme.isOutlined) ? 1 : 0
        scale: tMouse.pressed ? 0.9 : 1.0

        Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

        Loader {
            anchors.centerIn: parent
            active: btnRoot.resolvedIconSource !== ""
            sourceComponent: IconImage {
                width: 16
                height: 16
                source: btnRoot.resolvedIconSource
                scale: tMouse.containsMouse ? 1.08 : 1.0
                Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
            }
        }

        Text {
            anchors.centerIn: parent
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            visible: btnRoot.resolvedIconSource === ""
            text: (btnRoot.modelData?.title || btnRoot.modelData?.id || "?").slice(0, 1).toLowerCase()
            textFormat: Text.PlainText
            font.family: Theme.fontMono
            font.variableAxes: Theme.monoAxes
            font.pixelSize: 10
            font.weight: Theme.monoWeightBold
            color: Theme.primary
        }

        QsMenuAnchor {
            id: menuAnchor
            menu: btnRoot.modelData?.menu ?? null
        }

        MouseArea {
            id: tMouse
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor

            onEntered: trayRoot.showTooltipFor(btnRoot.modelData, btnRoot)
            onExited: trayRoot.hideTooltipFor(btnRoot)

            onClicked: (mouse) => {
                if (!btnRoot.modelData) return;
                trayRoot.hideTooltipFor(btnRoot);
                if (mouse.button === Qt.RightButton || btnRoot.modelData.onlyMenu) {
                    menuAnchor.open();
                } else if (mouse.button === Qt.MiddleButton) {
                    btnRoot.modelData.secondaryActivate();
                } else {
                    btnRoot.modelData.activate();
                }
            }

            onWheel: (wheel) => {
                if (!btnRoot.modelData) return;
                if (Math.abs(wheel.angleDelta.y) > 0) {
                    btnRoot.modelData.scroll(Math.round(wheel.angleDelta.y), false);
                } else if (Math.abs(wheel.angleDelta.x) > 0) {
                    btnRoot.modelData.scroll(Math.round(wheel.angleDelta.x), true);
                }
            }
        }
    }

    component TrayCollapseBtn: Rectangle {
        width: trayRoot.btnSize
        height: trayRoot.btnSize
        radius: trayRoot.itemRadius
        visible: trayRoot.itemCount > trayRoot.collapseThreshold
        color: foldMouse.pressed
            ? Theme.widgetActive
            : (foldMouse.containsMouse
                ? Theme.widgetHover
                : (trayRoot.isCollapsedActive ? Theme.primary_container : "transparent"))
        border.color: (trayRoot.isCollapsedActive && Theme.isOutlined)
            ? Theme.primary
            : (foldMouse.containsMouse ? Theme.alpha(Theme.outline_variant, 0.5) : "transparent")
        border.width: ((trayRoot.isCollapsedActive && Theme.isOutlined) || foldMouse.containsMouse) ? 1 : 0
        scale: foldMouse.pressed ? 0.9 : 1.0

        Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

        Text {
            anchors.centerIn: parent
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: trayRoot.isCollapsedActive
                ? ("+" + (trayRoot.itemCount - trayRoot.collapsedMax))
                : (Theme.isVertical ? Theme.iconChevronUp : Theme.iconChevronLeft)
            font.family: trayRoot.isCollapsedActive ? Theme.fontMono : Theme.fontIcon
            font.variableAxes: trayRoot.isCollapsedActive ? Theme.monoAxes : Theme.iconAxes
            font.pixelSize: trayRoot.isCollapsedActive ? 10 : 12
            font.weight: trayRoot.isCollapsedActive ? Theme.monoWeightBold : Theme.fontWeightBold
            color: trayRoot.isCollapsedActive ? Theme.on_primary_container : Theme.on_surface_variant
        }

        MouseArea {
            id: foldMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (Settings) Settings.trayCollapsed = !trayRoot.trayCollapsed;
            }
        }
    }

    Column {
        id: trayCol
        visible: Theme.isVertical && trayRoot.itemCount > 0
        anchors.centerIn: parent
        spacing: 4

        Repeater {
            model: trayRoot.displayedItems
            TrayItemButton {}
        }

        TrayCollapseBtn {}
    }

    Row {
        id: trayRow
        visible: !Theme.isVertical && trayRoot.itemCount > 0
        anchors.centerIn: parent
        spacing: 4

        Repeater {
            model: trayRoot.displayedItems
            TrayItemButton {}
        }

        TrayCollapseBtn {}
    }

    CustomTooltip {
        anchorItem: trayRoot.hoveredAnchor ?? trayRoot
        active: trayRoot.hoveredItem !== null && trayRoot.hoveredAnchor !== null
        delay: 260
        text: (trayRoot.hoveredItem?.tooltipTitle || trayRoot.hoveredItem?.title || trayRoot.hoveredItem?.id || "").trim()
        subtext: (trayRoot.hoveredItem?.tooltipDescription || "").trim()
    }
}
