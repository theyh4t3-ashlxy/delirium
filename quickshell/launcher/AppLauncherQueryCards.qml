// AppLauncherQueryCards.qml — inline calculator, path opener, web search, and shell command cards
import QtQuick
import QtQuick.Layouts
import ".."
import "launcherHelpers.mjs" as LHelpers

ColumnLayout {
    id: cardsRoot

    property string textCase: "lower"
    property var calcResult: null
    property bool isPathQuery: false
    property string expandedPath: ""
    property bool isWebSearch: false
    property bool isCommand: false
    property string cleanQuery: ""
    property string cleanCommand: ""
    property string cleanWebQuery: ""
    property string userShell: "zsh"

    readonly property bool cmdCardVisible: cmdCard.visible
    readonly property bool hasAnyCard: calcCard.visible || pathCard.visible || cmdCard.visible

    signal copyCalcRequested()
    signal openPathRequested(string targetPath)
    signal copyPathRequested(string targetPath)
    signal openPathInTerminalRequested(string targetPath)
    signal runWebSearchRequested(string query)
    signal runCommandRequested(string command)

    Layout.fillWidth: true
    Layout.preferredHeight: hasAnyCard ? implicitHeight : 0
    spacing: Theme.popupSpacing

    // inline calculator hero card
    Rectangle {
        id: calcCard
        visible: cardsRoot.calcResult !== null
        Layout.fillWidth: true
        Layout.preferredHeight: 54
        radius: Theme.radiusLg
        color: Theme.blend(Theme.cardBg, Theme.primary, 0.14)
        border.color: Theme.alpha(Theme.primary, 0.5)
        border.width: 1

        RowLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 12

            Rectangle {
                Layout.preferredWidth: 34
                Layout.preferredHeight: 34
                radius: Theme.radiusMd
                color: Theme.primary

                Text {
                    text: "="
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.pixelSize: Theme.fontSizeLg
                    font.weight: Theme.monoWeightBold
                    color: Theme.on_primary
                    anchors.centerIn: parent
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    text: cardsRoot.calcResult ?? ""
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.pixelSize: Theme.fontSizeLg
                    font.weight: Theme.monoWeightBold
                    color: Theme.textPrimary
                }

                Text {
                    text: LHelpers.fmtText("press enter or click to copy to clipboard", cardsRoot.textCase)
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.weight: Theme.fontWeightRegular
                    font.pixelSize: Theme.fontSizeXs
                    color: Theme.primary
                }
            }

            Rectangle {
                height: 26
                implicitWidth: copyBadgeTxt.implicitWidth + 16
                radius: Theme.radiusPill
                color: Theme.primary

                Text {
                    id: copyBadgeTxt
                    anchors.centerIn: parent
                    text: LHelpers.fmtText("copy ↵", cardsRoot.textCase)
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Theme.monoWeightBold
                    color: Theme.on_primary
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: cardsRoot.copyCalcRequested()
        }
    }

    // inline path opener / terminal card for ~/ or / queries
    Rectangle {
        id: pathCard
        visible: cardsRoot.isPathQuery && cardsRoot.expandedPath.length > 0
        Layout.fillWidth: true
        Layout.preferredHeight: 54
        radius: Theme.radiusLg
        color: Theme.blend(Theme.cardBg, Theme.primary, 0.12)
        border.color: Theme.alpha(Theme.primary, 0.5)
        border.width: 1

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: cardsRoot.openPathRequested(cardsRoot.expandedPath)
        }

        RowLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 34
                Layout.preferredHeight: 34
                radius: Theme.radiusMd
                color: Theme.primary_overlay
                border.color: Theme.alpha(Theme.primary, 0.45)
                border.width: 1

                Text {
                    text: Theme.iconFolder
                    font.family: Theme.fontIcon
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: Theme.fontSizeMd
                    color: Theme.primary
                    anchors.centerIn: parent
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    text: cardsRoot.expandedPath
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.pixelSize: Theme.fontSizeSm
                    font.weight: Theme.monoWeightBold
                    color: Theme.textPrimary
                    elide: Text.ElideMiddle
                    Layout.fillWidth: true
                }

                Text {
                    text: LHelpers.fmtText("enter to open • shift+enter for terminal", cardsRoot.textCase)
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.weight: Theme.fontWeightRegular
                    font.pixelSize: Theme.fontSizeXs
                    color: Theme.primary
                }
            }

            Row {
                spacing: 6

                Rectangle {
                    height: 26
                    implicitWidth: pathCopyTxt.implicitWidth + 14
                    radius: Theme.radiusPill
                    color: pathCopyMouse.containsMouse ? Theme.surface_container_highest : Theme.surface_container_high
                    border.color: Theme.outline_variant
                    border.width: 1

                    Text {
                        id: pathCopyTxt
                        anchors.centerIn: parent
                        text: LHelpers.fmtText("copy", cardsRoot.textCase)
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.weight: Theme.monoWeightRegular
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.textPrimary
                    }

                    MouseArea {
                        id: pathCopyMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: cardsRoot.copyPathRequested(cardsRoot.expandedPath)
                    }
                }

                Rectangle {
                    height: 26
                    implicitWidth: pathTermTxt.implicitWidth + 14
                    radius: Theme.radiusPill
                    color: pathTermMouse.containsMouse ? Theme.secondary_container : Theme.surface_container_high
                    border.color: Theme.outline_variant
                    border.width: 1

                    Text {
                        id: pathTermTxt
                        anchors.centerIn: parent
                        text: LHelpers.fmtText("term ⇧↵", cardsRoot.textCase)
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.weight: Theme.monoWeightRegular
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.textPrimary
                    }

                    MouseArea {
                        id: pathTermMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: cardsRoot.openPathInTerminalRequested(cardsRoot.expandedPath)
                    }
                }

                Rectangle {
                    height: 26
                    implicitWidth: pathOpenTxt.implicitWidth + 16
                    radius: Theme.radiusPill
                    color: Theme.primary

                    Text {
                        id: pathOpenTxt
                        anchors.centerIn: parent
                        text: LHelpers.fmtText("open ↵", cardsRoot.textCase)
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

    // inline zsh command runner / web search card
    Rectangle {
        id: cmdCard
        visible: !cardsRoot.isPathQuery && (
            cardsRoot.isWebSearch ||
            (cardsRoot.isCommand && cardsRoot.cleanCommand.length > 0)
        )
        Layout.fillWidth: true
        Layout.preferredHeight: 54
        radius: Theme.radiusLg
        color: Theme.blend(Theme.cardBg, cardsRoot.isWebSearch ? Theme.primary : Theme.tertiary, 0.12)
        border.color: Theme.alpha(cardsRoot.isWebSearch ? Theme.primary : Theme.tertiary, 0.5)
        border.width: 1

        RowLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 12

            Rectangle {
                Layout.preferredWidth: 34
                Layout.preferredHeight: 34
                radius: Theme.radiusMd
                color: cardsRoot.isWebSearch ? Theme.primary_overlay : Theme.tertiary_overlay
                border.color: Theme.alpha(cardsRoot.isWebSearch ? Theme.primary : Theme.tertiary, 0.45)
                border.width: 1

                Text {
                    text: cardsRoot.isWebSearch ? Theme.iconGlobe : ">_"
                    font.family: cardsRoot.isWebSearch ? Theme.fontIcon : Theme.fontMono
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: Theme.fontSizeSm
                    font.weight: Theme.fontWeightBold
                    color: cardsRoot.isWebSearch ? Theme.primary : Theme.tertiary
                    anchors.centerIn: parent
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    text: cardsRoot.isWebSearch ? cardsRoot.cleanWebQuery : (cardsRoot.isCommand ? cardsRoot.cleanCommand : cardsRoot.cleanQuery)
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.pixelSize: Theme.fontSizeSm
                    font.weight: Theme.monoWeightBold
                    color: Theme.textPrimary
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                Text {
                    text: LHelpers.fmtText(cardsRoot.isWebSearch ? "search the web in default browser" : ("run detached in " + cardsRoot.userShell.replace(/^.*\//, "")), cardsRoot.textCase)
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.weight: Theme.fontWeightRegular
                    font.pixelSize: Theme.fontSizeXs
                    color: cardsRoot.isWebSearch ? Theme.primary : Theme.tertiary
                }
            }

            Rectangle {
                height: 26
                implicitWidth: runBadgeTxt.implicitWidth + 16
                radius: Theme.radiusPill
                color: cardsRoot.isWebSearch ? Theme.primary : Theme.tertiary

                Text {
                    id: runBadgeTxt
                    anchors.centerIn: parent
                    text: LHelpers.fmtText(cardsRoot.isWebSearch ? "web ↵" : "exec ↵", cardsRoot.textCase)
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Theme.monoWeightBold
                    color: cardsRoot.isWebSearch ? Theme.on_primary : Theme.on_tertiary
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (cardsRoot.isWebSearch) {
                    cardsRoot.runWebSearchRequested(cardsRoot.cleanWebQuery);
                } else if (cardsRoot.isCommand && cardsRoot.cleanCommand.length > 0) {
                    cardsRoot.runCommandRequested(cardsRoot.cleanCommand);
                }
            }
        }
    }
}
