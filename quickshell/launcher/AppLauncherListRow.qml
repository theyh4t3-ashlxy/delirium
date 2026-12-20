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

    implicitHeight: appDelegate.rowHeightPx
    radius: appDelegate.isSelected ? Theme.radiusLg : Theme.radiusMd
    color: appDelegate.isSelected
        ? Theme.blend(Theme.cardBg, Theme.primary, 0.15)
        : (appDelegate.isHovered ? Theme.widgetHover : "transparent")
    border.color: appDelegate.isSelected
        ? Theme.alpha(Theme.primary, 0.55)
        : (appDelegate.isHovered ? Theme.widgetBorder : "transparent")
    border.width: 1

    Behavior on radius { NumberAnimation { duration: Theme.animFast; easing.type: Theme.animEasing } }
    Behavior on color { ColorAnimation { duration: Theme.animFast; easing.type: Theme.animColorEasing } }
    Behavior on border.color { ColorAnimation { duration: Theme.animFast; easing.type: Theme.animColorEasing } }

    Rectangle {
        anchors.left: parent.left
        anchors.leftMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        width: 3
        height: appDelegate.isSelected ? 22 : 0
        radius: Theme.radiusPill
        color: Theme.primary

        Behavior on height { NumberAnimation { duration: Theme.expressiveFast; easing.type: Theme.animExpressiveEasing } }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: appDelegate.isSelected ? 14 : 10
        anchors.rightMargin: 10
        spacing: 12

        Behavior on anchors.leftMargin { NumberAnimation { duration: Theme.animFast; easing.type: Theme.animEasing } }

        Rectangle {
            Layout.preferredWidth: appDelegate.rowDensity === "compact" ? 32 : 38
            Layout.preferredHeight: appDelegate.rowDensity === "compact" ? 32 : 38
            radius: Theme.radiusMd
            color: appDelegate.isSelected ? Theme.primary_overlay : Theme.widgetBg
            border.color: appDelegate.isSelected
                ? Theme.alpha(Theme.primary, 0.4)
                : (Theme.isGlass ? Theme.glassHighlight : Theme.cardBorder)
            border.width: 1

            IconImage {
                anchors.centerIn: parent
                width: appDelegate.rowDensity === "compact" ? 20 : 24
                height: appDelegate.rowDensity === "compact" ? 20 : 24
                source: appDelegate.iconSource
                scale: (appDelegate.isSelected || appDelegate.isHovered) ? 1.08 : 1.0

                Behavior on scale { NumberAnimation { duration: Theme.expressiveFast; easing.type: Theme.animExpressiveEasing } }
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
                    font.family: Theme.fontDisplay
                    font.variableAxes: Theme.displayAxes
                    font.pixelSize: Theme.fontSizeSm
                    font.weight: appDelegate.isSelected ? Theme.fontWeightBold : Theme.fontWeightDemiBold
                    color: appDelegate.isSelected ? Theme.primary : Theme.textPrimary
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                // terminal indicator badge if app.runInTerminal is true
                Rectangle {
                    visible: Boolean(appDelegate.app?.runInTerminal)
                    height: 16
                    implicitWidth: termBadgeTxt.implicitWidth + 8
                    radius: Theme.radiusPill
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
                            radius: Theme.radiusPill
                            color: hasColor ? Theme.alpha(tagCol, 0.16) : Theme.pillBg
                            border.color: hasColor ? Theme.alpha(tagCol, 0.55) : Theme.pillBorder
                            border.width: 1

                            Row {
                                id: tagRowInner
                                anchors.centerIn: parent
                                spacing: 4

                                Rectangle {
                                    visible: hasColor
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 6
                                    height: 6
                                    radius: 3
                                    color: tagCol
                                }

                                Text {
                                    id: tagText
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.name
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
                font.family: appDelegate.subtitleMode === "exec" ? Theme.fontMono : Theme.fontFamily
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
            radius: Theme.radiusPill
            color: pinMouse.containsMouse ? Theme.primary_overlay : "transparent"

            Text {
                anchors.centerIn: parent
                text: Theme.iconHeart
                font.family: Theme.fontIcon
                font.variableAxes: Theme.iconAxes
                font.pixelSize: Theme.fontSizeXs
                color: appDelegate.isPinned ? Theme.primary : Theme.textSecondary
                opacity: appDelegate.isPinned ? 1.0 : 0.55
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
            radius: Theme.radiusPill
            color: actMenuMouse.containsMouse ? Theme.widgetActive : Theme.widgetBg
            border.color: appDelegate.hasActions ? Theme.alpha(Theme.primary, 0.4) : Theme.widgetBorder
            border.width: 1

            Text {
                anchors.centerIn: parent
                text: "•••"
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.pixelSize: 9
                font.weight: Theme.monoWeightBold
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
            radius: Theme.radiusPill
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

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        anchors.rightMargin: (appDelegate.isPinned || appDelegate.isHovered || appDelegate.isSelected) ? 72 : 0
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
}
