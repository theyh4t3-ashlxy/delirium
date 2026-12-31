// AppLauncherListRow.qml — expressive app row delegate for AppLauncher list view
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import ".."
import "launcherHelpers.mjs" as LHelpers

Rectangle {
    id: appDelegate

    required property var modelData
    required property int index

    property bool isSelected: false
    property bool isPinned: false
    property int useCount: 0
    property int rowHeightPx: 54
    property string rowDensity: "cozy"
    property string subtitleMode: "desc"
    property string textCase: "lower"
    property string iconSource: ""
    property var appCategories: []

    readonly property var app: modelData
    readonly property bool isHovered: mouseArea.containsMouse
    readonly property bool hasActions: (appDelegate.app?.actions?.length ?? 0) > 0

    signal hoveredIndex(int idx)
    signal launchRequested(int idx, var app, bool forceTerminal)
    signal actionsRequested(var app)
    signal pinToggleRequested(var app)
    signal refocusSearchRequested()

    readonly property bool isSharp: Theme.widgetRadius <= 0
    readonly property int iconBoxSize: appDelegate.rowDensity === "compact" ? 32 : 38
    readonly property real rowPad: Math.max(4, Math.round((appDelegate.rowHeightPx - iconBoxSize) / 2))
    readonly property real outerR: isSharp
        ? 0
        : Math.min(Math.round(height / 2), appDelegate.isSelected ? Theme.radiusLg : Theme.radiusMd)

    implicitHeight: appDelegate.rowHeightPx
    radius: appDelegate.outerR
    color: appDelegate.isSelected
        ? Theme.blend(Theme.tonalSurface(2), Theme.primary, 0.16)
        : (appDelegate.isHovered
            ? (Theme.isGlass ? Theme.widgetHover : Theme.tonalSurface(2))
            : "transparent")
    border.color: appDelegate.isSelected
        ? Theme.alpha(Theme.primary, 0.55)
        : (appDelegate.isHovered ? Theme.alpha(Theme.primary, 0.25) : (Theme.isOutlined ? Theme.widgetBorder : "transparent"))
    border.width: (appDelegate.isSelected || appDelegate.isHovered || Theme.isOutlined) ? 1 : 0

    Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
    Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

    Rectangle {
        anchors.left: parent.left
        anchors.leftMargin: 5
        anchors.verticalCenter: parent.verticalCenter
        width: 3
        height: appDelegate.isSelected ? Math.min(24, Math.max(14, appDelegate.height * 0.42)) : 0
        radius: appDelegate.isSharp ? 0 : 2
        color: Theme.primary

        Behavior on height { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        z: 0
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onEntered: appDelegate.hoveredIndex(appDelegate.index)
        onClicked: (mouse) => {
            if (mouse.button === Qt.LeftButton) {
                appDelegate.launchRequested(appDelegate.index, appDelegate.app, Boolean(mouse.modifiers & Qt.ShiftModifier));
            } else if (mouse.button === Qt.RightButton) {
                appDelegate.actionsRequested(appDelegate.app);
            } else if (mouse.button === Qt.MiddleButton) {
                appDelegate.pinToggleRequested(appDelegate.app);
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: appDelegate.isSelected ? 15 : 10
        anchors.rightMargin: 10
        spacing: 12
        z: 1

        Behavior on anchors.leftMargin { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }

        Rectangle {
            Layout.preferredWidth: appDelegate.iconBoxSize
            Layout.preferredHeight: appDelegate.iconBoxSize
            radius: appDelegate.isSharp ? 0 : Math.min(Math.round(appDelegate.iconBoxSize / 2), Math.max(Theme.radiusSm, Theme.innerRadius(appDelegate.outerR, appDelegate.rowPad)))
            color: appDelegate.isSelected
                ? Theme.primary_overlay
                : (Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(2))
            border.color: appDelegate.isSelected
                ? Theme.alpha(Theme.primary, 0.35)
                : (Theme.isGlass ? Theme.glassHighlight : (Theme.isOutlined ? Theme.cardBorder : "transparent"))
            border.width: (appDelegate.isSelected || Theme.isGlass || Theme.isOutlined) ? 1 : 0

            Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

            IconImage {
                anchors.centerIn: parent
                width: appDelegate.rowDensity === "compact" ? 20 : 24
                height: appDelegate.rowDensity === "compact" ? 20 : 24
                source: appDelegate.iconSource
                scale: (appDelegate.isSelected || appDelegate.isHovered) ? 1.08 : 1.0

                Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 2

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: LHelpers.fmtText(appDelegate.app?.name ?? "", appDelegate.textCase)
                    textFormat: Text.PlainText
                    font.family: Theme.fontDisplay
                    font.variableAxes: Theme.displayAxes
                    font.pixelSize: appDelegate.isSelected ? Math.round(Theme.fontSizeSm + 0.5) : Theme.fontSizeSm
                    font.weight: appDelegate.isSelected ? Theme.fontWeightBold : Theme.fontWeightDemiBold
                    color: appDelegate.isSelected ? Theme.primary : Theme.textPrimary
                    elide: Text.ElideRight
                    Layout.fillWidth: true

                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                }

                // terminal indicator badge if app.runInTerminal is true
                Rectangle {
                    visible: Boolean(appDelegate.app?.runInTerminal)
                    height: 16
                    implicitWidth: termBadgeTxt.implicitWidth + 8
                    radius: appDelegate.isSharp ? 0 : Math.round(height / 2)
                    color: Theme.tertiary_overlay

                    Text {
                        id: termBadgeTxt
                        anchors.centerIn: parent
                        text: "tty"
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: 9
                        font.weight: Theme.monoWeightBold
                        color: Theme.tertiary
                    }
                }

                // custom category tags
                Row {
                    spacing: 4
                    Repeater {
                        model: appDelegate.appCategories
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool hasColor: Boolean(modelData.color && modelData.color !== "")
                            readonly property color tagCol: hasColor ? modelData.color : Theme.textSecondary
                            height: 18
                            width: tagRowInner.implicitWidth + 10
                            radius: appDelegate.isSharp ? 0 : Math.round(height / 2)
                            color: hasColor ? Theme.alpha(tagCol, 0.16) : (Theme.isGlass ? Theme.pillBg : Theme.tonalSurface(3))
                            border.color: hasColor ? Theme.alpha(tagCol, 0.45) : (Theme.isOutlined ? Theme.pillBorder : "transparent")
                            border.width: (hasColor || Theme.isOutlined) ? 1 : 0

                            Row {
                                id: tagRowInner
                                anchors.centerIn: parent
                                spacing: 4

                                Rectangle {
                                    visible: hasColor
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 6
                                    height: 6
                                    radius: appDelegate.isSharp ? 0 : 3
                                    color: tagCol
                                }

                                Text {
                                    id: tagText
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.name
                                    textFormat: Text.PlainText
                                    font.family: Theme.fontMono
                                    font.variableAxes: Theme.monoAxes
                                    font.weight: Theme.monoWeightRegular
                                    font.pixelSize: Theme.fontSizeXs
                                    color: hasColor ? tagCol : Theme.textSecondary
                                }
                            }
                        }
                    }
                }
            }

            Text {
                visible: appDelegate.subtitleMode !== "hide" && text !== ""
                text: {
                    if (appDelegate.subtitleMode === "exec") {
                        return LHelpers.stripExecFieldCodes(appDelegate.app?.execString || "");
                    }
                    return LHelpers.fmtText(appDelegate.app?.genericName || appDelegate.app?.comment || "", appDelegate.textCase);
                }
                textFormat: Text.PlainText
                font.family: appDelegate.subtitleMode === "exec" ? Theme.fontMono : Theme.fontFamily
                font.variableAxes: appDelegate.subtitleMode === "exec" ? Theme.monoAxes : Theme.sansAxes
                font.pixelSize: Theme.fontSizeXs
                color: Theme.textSecondary
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }

        // pin / favorite button
        Rectangle {
            visible: appDelegate.isPinned || appDelegate.isHovered || appDelegate.isSelected
            Layout.preferredWidth: 26
            Layout.preferredHeight: 26
            radius: appDelegate.isSharp ? 0 : Math.round(height / 2)
            color: pinMouse.pressed
                ? Theme.statePress(Theme.primary_overlay, Theme.primary)
                : (pinMouse.containsMouse ? Theme.primary_overlay : "transparent")

            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

            Text {
                anchors.centerIn: parent
                text: Theme.iconHeart
                font.family: Theme.fontIcon
                font.variableAxes: Theme.iconAxes
                font.pixelSize: Theme.fontSizeXs
                color: appDelegate.isPinned ? Theme.primary : Theme.textSecondary
                opacity: appDelegate.isPinned ? 1.0 : 0.6
            }

            MouseArea {
                id: pinMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    appDelegate.pinToggleRequested(appDelegate.app);
                    appDelegate.refocusSearchRequested();
                }
            }
        }

        // actions & context menu button ("•••")
        Rectangle {
            visible: appDelegate.isHovered || appDelegate.isSelected
            Layout.preferredWidth: 26
            Layout.preferredHeight: 26
            radius: appDelegate.isSharp ? 0 : Math.round(height / 2)
            color: actMenuMouse.pressed
                ? Theme.widgetActive
                : (actMenuMouse.containsMouse ? Theme.primary_overlay : (Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(3)))
            border.color: appDelegate.hasActions
                ? Theme.alpha(Theme.primary, 0.4)
                : (actMenuMouse.containsMouse ? Theme.alpha(Theme.primary, 0.35) : (Theme.isOutlined ? Theme.widgetBorder : "transparent"))
            border.width: (appDelegate.hasActions || actMenuMouse.containsMouse || Theme.isOutlined) ? 1 : 0

            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

            Text {
                anchors.centerIn: parent
                text: Theme.iconMore
                font.family: Theme.fontIcon
                font.variableAxes: Theme.iconAxes
                font.pixelSize: Theme.isTextIconSet ? 9 : Theme.fontSizeSm
                color: actMenuMouse.containsMouse ? Theme.primary : Theme.textSecondary
            }

            MouseArea {
                id: actMenuMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    appDelegate.actionsRequested(appDelegate.app);
                    appDelegate.refocusSearchRequested();
                }
            }
        }

        // squishy launch pill on selected row
        Rectangle {
            visible: appDelegate.isSelected
            implicitWidth: launchRow.implicitWidth + 14
            implicitHeight: 24
            radius: appDelegate.isSharp ? 0 : Math.round(implicitHeight / 2)
            color: Theme.primary

            RowLayout {
                id: launchRow
                anchors.centerIn: parent
                spacing: 4

                Text {
                    text: LHelpers.fmtText("open", appDelegate.textCase)
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Theme.fontWeightBold
                    color: Theme.on_primary
                }

                Text {
                    text: "↵"
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Theme.monoWeightBold
                    color: Theme.on_primary
                }
            }
        }
    }
}
