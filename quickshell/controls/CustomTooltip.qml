// CustomTooltip.qml — native Wayland PopupWindow tooltip with hover delay and edge-aware anchoring
import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Item {
    id: tipRoot

    required property Item anchorItem
    property bool active: false
    property string text: ""
    property string subtext: ""
    property string shortcut: ""
    property int delay: 380
    property int maxWidth: 260
    property string preferredEdge: "auto" // "auto" | "top" | "bottom" | "left" | "right"

    property bool _open: false

    width: 0
    height: 0
    visible: false

    onActiveChanged: {
        if (active && text !== "") {
            showTimer.restart();
        } else {
            showTimer.stop();
            _open = false;
        }
    }

    onTextChanged: {
        if (text === "") _open = false;
        else if (_open) updateAnchor();
    }

    Timer {
        id: showTimer
        interval: Math.max(40, tipRoot.delay)
        repeat: false
        onTriggered: {
            if (tipRoot.active && tipRoot.text !== "") {
                tipRoot.updateAnchor();
                tipRoot._open = true;
            }
        }
    }

    function updateAnchor() {
        let a = tipRoot.anchorItem;
        if (!a || !a.QsWindow || !a.QsWindow.window || !a.QsWindow.contentItem) return;
        let win = a.QsWindow.window;
        let pos = a.QsWindow.contentItem.mapFromItem(a, 0, 0);
        let tipW = tipCard.implicitWidth > 0 ? tipCard.implicitWidth : 120;
        let tipH = tipCard.implicitHeight > 0 ? tipCard.implicitHeight : 28;
        let winW = win.width > 0 ? win.width : 1920;
        let winH = win.height > 0 ? win.height : 1080;

        let edge = tipRoot.preferredEdge;
        if (edge === "auto") {
            let barPos = Settings?.barPosition ?? "top";
            if (Theme?.isVertical ?? false) {
                edge = (barPos === "right") ? "left" : "right";
            } else {
                edge = (barPos === "bottom") ? "top" : "bottom";
            }
        }

        tipWin.anchor.window = win;
        if (edge === "left" || edge === "right") {
            let rx = (edge === "left") ? (pos.x - tipW - 8) : (pos.x + a.width + 8);
            if (edge === "right" && rx + tipW > winW - 6) rx = Math.max(6, pos.x - tipW - 8);
            if (edge === "left" && rx < 6) rx = pos.x + a.width + 8;
            let ry = Math.max(6, Math.min(winH - tipH - 6, Math.round(pos.y + (a.height - tipH) / 2)));
            tipWin.anchor.rect.x = Math.round(rx);
            tipWin.anchor.rect.y = ry;
        } else {
            let rx = Math.max(6, Math.min(winW - tipW - 6, Math.round(pos.x + (a.width - tipW) / 2)));
            let ry = (edge === "top") ? (pos.y - tipH - 8) : (pos.y + a.height + 8);
            if (edge === "bottom" && ry + tipH > winH - 6) ry = Math.max(6, pos.y - tipH - 8);
            if (edge === "top" && ry < 6) ry = pos.y + a.height + 8;
            tipWin.anchor.rect.x = rx;
            tipWin.anchor.rect.y = Math.round(ry);
        }
    }

    PopupWindow {
        id: tipWin
        visible: tipRoot._open && tipRoot.text !== ""
        color: "transparent"
        implicitWidth: tipCard.implicitWidth
        implicitHeight: tipCard.implicitHeight

        onVisibleChanged: {
            if (visible) tipRoot.updateAnchor();
        }
        onImplicitWidthChanged: {
            if (visible) tipRoot.updateAnchor();
        }
        onImplicitHeightChanged: {
            if (visible) tipRoot.updateAnchor();
        }

        Rectangle {
            id: tipCard
            readonly property bool isSharp: Theme.widgetRadius <= 0
            readonly property int padV: 6
            readonly property int cardR: isSharp ? 0 : Math.min(Theme.radiusMd, Math.round(implicitHeight / 2))

            implicitWidth: Math.min(tipRoot.maxWidth, tipCol.implicitWidth + 18)
            implicitHeight: tipCol.implicitHeight + (padV * 2)
            radius: cardR
            color: (Theme.isGlass || Theme.isOled)
                ? Theme.popupBg
                : Theme.alpha(Theme.tonalSurface(3), Theme.popupOpacity)
            border.color: Theme.isOutlined
                ? Theme.popupBorderColor
                : (Theme.isGlass ? Theme.glassBorder : "transparent")
            border.width: (Theme.isOutlined || Theme.isGlass) ? 1 : 0

            opacity: tipWin.visible ? 1.0 : 0.0
            scale: tipWin.visible ? 1.0 : 0.92
            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.effectsFastDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.motionEffectsFast
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: Theme.spatialFastDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.motionSpatialFast
                }
            }

            ColumnLayout {
                id: tipCol
                anchors.centerIn: parent
                spacing: 2

                RowLayout {
                    spacing: 6

                    Text {
                        text: tipRoot.text
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Theme.fontWeightBold
                        color: Theme.on_surface
                        elide: Text.ElideRight
                        Layout.maximumWidth: tipRoot.maxWidth - 28
                    }

                    Rectangle {
                        visible: tipRoot.shortcut !== ""
                        height: 16
                        implicitWidth: scTxt.implicitWidth + 8
                        radius: tipCard.isSharp ? 0 : Math.min(Math.round(height / 2), Theme.innerRadius(tipCard.cardR, tipCard.padV))
                        color: (Theme.isGlass || Theme.isOled) ? Theme.surface_container_highest : Theme.tonalSurface(4)
                        border.color: Theme.isOutlined ? Theme.outline_variant : "transparent"
                        border.width: Theme.isOutlined ? 1 : 0

                        Text {
                            id: scTxt
                            anchors.centerIn: parent
                            text: tipRoot.shortcut
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.weight: Theme.monoWeightRegular
                            font.pixelSize: 9
                            color: Theme.primary
                        }
                    }
                }

                Text {
                    visible: tipRoot.subtext !== "" && tipRoot.subtext !== tipRoot.text
                    text: tipRoot.subtext
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.weight: Theme.fontWeightRegular
                    font.pixelSize: 10
                    color: Theme.on_surface_variant
                    elide: Text.ElideRight
                    Layout.maximumWidth: tipRoot.maxWidth - 20
                }
            }
        }
    }
}
