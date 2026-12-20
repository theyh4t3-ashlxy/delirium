// AppLauncherActionSheet.qml — right-click / Alt+Enter app actions and category sheet
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import ".."
import "../controls"
import "../services"
import "../theme/confFormat.mjs" as ConfFmt
import "launcherHelpers.mjs" as LHelpers

Rectangle {
    id: sheetRoot

    property var targetApp: null
    property string iconSource: ""
    property bool isPinned: false
    property string textCase: "lower"
    property var availableIcons: []

    signal closeRequested()
    signal launchRequested(var app, bool forceTerminal, bool useDgpu)
    signal copyCmdRequested(string cmdStr)
    signal pinToggleRequested(var app)
    signal desktopActionExecuted()

    function resolveCategoryIcon(iconKey) {
        if (!iconKey) return Theme?.iconFolder ?? "dir";
        for (let i = 0; i < sheetRoot.availableIcons.length; i++) {
            if (sheetRoot.availableIcons[i].key === iconKey) return sheetRoot.availableIcons[i].icon;
        }
        return iconKey;
    }

    anchors.fill: parent
    color: Theme.alpha(Theme.scrim, 0.65)
    visible: sheetRoot.targetApp !== null
    radius: Theme.popupRadius
    z: 100

    MouseArea {
        anchors.fill: parent
        onClicked: sheetRoot.closeRequested()
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(390, parent.width - 28)
        height: Math.min(440, parent.height - 28)
        radius: Theme.radiusLg
        color: Theme.popupBg
        border.color: Theme.alpha(Theme.primary, 0.55)
        border.width: 1

        MouseArea {
            anchors.fill: parent
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    id: assignIconBox
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34
                    radius: Theme.radiusMd
                    color: Theme.widgetBg

                    Loader {
                        anchors.centerIn: parent
                        active: sheetRoot.iconSource !== ""
                        sourceComponent: IconImage {
                            width: 22; height: 22
                            source: sheetRoot.iconSource
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: LHelpers.fmtText(sheetRoot.targetApp?.name ?? "", sheetRoot.textCase)
                        font.family: Theme.fontDisplay
                        font.variableAxes: Theme.displayAxes
                        font.pixelSize: Theme.fontSizeSm
                        font.weight: Theme.fontWeightBold
                        color: Theme.textPrimary
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Text {
                        text: (sheetRoot.targetApp?.id ?? "")
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.weight: Theme.monoWeightRegular
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.textSecondary
                        elide: Text.ElideMiddle
                        Layout.fillWidth: true
                    }
                }

                IconButton {
                    icon: Theme.iconClose
                    iconSize: Theme.fontSizeXs
                    tooltip: "close"
                    onClicked: sheetRoot.closeRequested()
                }
            }

            // quick launch options row (Terminal, dGPU, Copy Exec, Pin)
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: [
                        { id: "term", lbl: "run in tty", icon: Theme.iconTerminal },
                        { id: "dgpu", lbl: "dgpu",       icon: Theme.iconFlame },
                        { id: "copy", lbl: "copy cmd",   icon: Theme.iconCopy },
                        { id: "pin",  lbl: sheetRoot.isPinned ? "unpin" : "pin", icon: Theme.iconHeart }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        height: 28
                        radius: Theme.radiusMd
                        color: qActMouse.containsMouse ? Theme.primary_overlay : Theme.widgetBg
                        border.color: qActMouse.containsMouse ? Theme.primary : Theme.widgetBorder
                        border.width: 1

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 4
                            Text {
                                text: modelData.icon
                                font.family: Theme.fontIcon
                                font.variableAxes: Theme.iconAxes
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.primary
                            }
                            Text {
                                text: LHelpers.fmtText(modelData.lbl, sheetRoot.textCase)
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Theme.fontWeightDemiBold
                                color: Theme.textPrimary
                            }
                        }

                        MouseArea {
                            id: qActMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                let app = sheetRoot.targetApp;
                                if (!app) return;
                                if (modelData.id === "term") {
                                    sheetRoot.launchRequested(app, true, false);
                                } else if (modelData.id === "dgpu") {
                                    sheetRoot.launchRequested(app, false, true);
                                } else if (modelData.id === "copy") {
                                    sheetRoot.copyCmdRequested(app.execString || app.id || app.name);
                                } else if (modelData.id === "pin") {
                                    sheetRoot.pinToggleRequested(app);
                                }
                            }
                        }
                    }
                }
            }

            // native .desktop quick actions (New Private Window, New Window, etc.)
            ColumnLayout {
                visible: (sheetRoot.targetApp?.actions?.length ?? 0) > 0
                Layout.fillWidth: true
                spacing: 4

                Text {
                    text: LHelpers.fmtText("app actions", sheetRoot.textCase)
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Theme.fontWeightBold
                    color: Theme.textSecondary
                }

                Repeater {
                    model: sheetRoot.targetApp?.actions ?? []
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        height: 32
                        radius: Theme.radiusMd
                        color: dActMouse.containsMouse ? Theme.widgetHover : Theme.widgetBg
                        border.color: dActMouse.containsMouse ? Theme.alpha(Theme.primary, 0.45) : Theme.widgetBorder
                        border.width: 1

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8

                            Text {
                                text: Theme.iconChevronRight
                                font.family: Theme.fontIcon
                                font.variableAxes: Theme.iconAxes
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.primary
                            }

                            Text {
                                text: LHelpers.fmtText(modelData.name || modelData.id || "action", sheetRoot.textCase)
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Theme.fontWeightMedium
                                color: Theme.textPrimary
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            id: dActMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (modelData.execute) modelData.execute();
                                sheetRoot.desktopActionExecuted();
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Theme.popupDividerHeight
                color: Theme.widgetBorder
            }

            Text {
                text: LHelpers.fmtText("custom categories", sheetRoot.textCase)
                font.family: Theme.fontFamily
                font.variableAxes: Theme.sansAxes
                font.pixelSize: Theme.fontSizeXs
                font.weight: Theme.fontWeightBold
                color: Theme.textSecondary
            }

            Text {
                visible: (Settings?.launcherCustomCategories ?? []).length === 0
                text: LHelpers.fmtText("no custom categories created yet. click + on the category bar to create one.", sheetRoot.textCase)
                font.family: Theme.fontFamily
                font.variableAxes: Theme.sansAxes
                font.weight: Theme.fontWeightRegular
                font.pixelSize: Theme.fontSizeXs
                color: Theme.textSecondary
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }

            ListView {
                visible: (Settings?.launcherCustomCategories ?? []).length > 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 5
                model: Settings?.launcherCustomCategories ?? []

                delegate: Rectangle {
                    required property var modelData
                    width: parent.width
                    height: 36
                    radius: Theme.radiusMd
                    readonly property string normCol: ConfFmt.normalizeTagColor(modelData?.color)
                    readonly property color tagCol: normCol !== "" ? normCol : Theme.primary
                    color: isAssigned
                        ? Theme.alpha(tagCol, 0.16)
                        : (modalCatHover.containsMouse ? Theme.widgetHover : Theme.widgetBg)
                    border.color: isAssigned ? Theme.alpha(tagCol, 0.55) : Theme.widgetBorder
                    border.width: 1

                    readonly property bool isAssigned: LHelpers.isAppInCategory(sheetRoot.targetApp, [modelData], modelData?.id)

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 8

                        Rectangle {
                            visible: normCol !== ""
                            Layout.preferredWidth: 8
                            Layout.preferredHeight: 8
                            radius: 4
                            color: tagCol
                        }

                        Text {
                            text: sheetRoot.resolveCategoryIcon(modelData.icon)
                            font.family: Theme.fontIcon
                            font.variableAxes: Theme.iconAxes
                            font.pixelSize: Theme.fontSizeSm
                            color: tagCol
                        }

                        Text {
                            text: LHelpers.fmtText(modelData.name || "", sheetRoot.textCase)
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: isAssigned ? Theme.fontWeightBold : Theme.fontWeightMedium
                            color: isAssigned ? tagCol : Theme.textPrimary
                            Layout.fillWidth: true
                        }

                        Rectangle {
                            Layout.preferredWidth: 18
                            Layout.preferredHeight: 18
                            radius: Theme.radiusSm
                            color: isAssigned ? tagCol : "transparent"
                            border.color: isAssigned ? tagCol : Theme.widgetBorder
                            border.width: 1

                            Text {
                                anchors.centerIn: parent
                                visible: isAssigned
                                text: Theme.iconCheck
                                font.family: Theme.fontIcon
                                font.variableAxes: Theme.iconAxes
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Theme.fontWeightBold
                                color: Theme.on_primary
                            }
                        }
                    }

                    MouseArea {
                        id: modalCatHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (sheetRoot.targetApp && Settings?.toggleAppInLauncherCategory) {
                                Settings.toggleAppInLauncherCategory(modelData.id, sheetRoot.targetApp.id || sheetRoot.targetApp.name);
                            }
                        }
                    }
                }
            }
        }
    }
}
