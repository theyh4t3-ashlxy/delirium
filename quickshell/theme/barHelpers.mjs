// theme/barHelpers.mjs — shared bar widget popup anchor & active monitor checks

export function syncPopupAnchor(item, popup, isVertical, barMargin) {
    const pt = item.mapToItem(null, 0, 0);
    if (pt && item.visible) {
        if (isVertical) {
            popup.targetRelativeX = 0;
            popup.targetRelativeY = pt.y + (item.implicitHeight / 2) + barMargin;
        } else {
            popup.targetRelativeX = pt.x + (item.implicitWidth / 2) + barMargin;
            popup.targetRelativeY = 0;
        }
    } else {
        popup.targetRelativeX = 0;
        popup.targetRelativeY = 0;
    }
}

export function isTargetMonitorActive(barScreen, barMonitor, screenCount, focusedMonitor) {
    return !barScreen
        || screenCount <= 1
        || (!!barMonitor && !!focusedMonitor && barMonitor.id === focusedMonitor.id);
}
