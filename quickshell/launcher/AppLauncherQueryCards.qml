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

    readonly property bool isSharp: Theme.widgetRadius <= 0
    readonly property int cardR: isSharp ? 0 : Theme.radiusLg
    readonly property int iconR: isSharp ? 0 : Math.max(Theme.radiusSm, Theme.innerRadius(cardR, 10))
    readonly property int chipCap: isSharp ? 0 : 13
    readonly property int chipInner: isSharp ? 0 : Theme.connectedInnerRadius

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
        radius: cardsRoot.cardR
        color: Theme.blend(Theme.tonalSurface(2), Theme.primary, calcMouse.containsMouse ? 0.20 : 0.14)
        border.color: Theme.alpha(Theme.primary, calcMouse.containsMouse ? 0.72 : 0.42)
        border.width: 1

        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

        RowLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 12

            Rectangle {
                Layout.preferredWidth: 34
                Layout.preferredHeight: 34
                radius: cardsRoot.iconR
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
                radius: cardsRoot.chipCap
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
            id: calcMouse
            anchors.fill: parent
            hoverEnabled: true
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
        radius: cardsRoot.cardR
        color: Theme.blend(Theme.tonalSurface(2), Theme.primary, pathCardMouse.containsMouse ? 0.17 : 0.12)
        border.color: Theme.alpha(Theme.primary, pathCardMouse.containsMouse ? 0.65 : 0.38)
        border.width: 1

        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

        MouseArea {
            id: pathCardMouse
            anchors.fill: parent
            hoverEnabled: true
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
                radius: cardsRoot.iconR
                color: Theme.primary_overlay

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
                    textFormat: Text.PlainText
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
                spacing: Theme.connectedGap

                Rectangle {
                    height: 26
                    implicitWidth: pathCopyTxt.implicitWidth + 14
                    topLeftRadius: cardsRoot.chipCap
                    bottomLeftRadius: cardsRoot.chipCap
                    topRightRadius: cardsRoot.chipInner
                    bottomRightRadius: cardsRoot.chipInner
                    color: pathCopyMouse.containsMouse ? Theme.tonalSurface(4) : Theme.tonalSurface(3)
                    border.color: pathCopyMouse.containsMouse ? Theme.alpha(Theme.primary, 0.45) : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                    border.width: (pathCopyMouse.containsMouse || Theme.isOutlined) ? 1 : 0

                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                    Text {
                        id: pathCopyTxt
                        anchors.centerIn: parent
                        text: LHelpers.fmtText("copy", cardsRoot.textCase)
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.weight: Theme.monoWeightRegular
                        font.pixelSize: Theme.fontSizeXs
                        color: pathCopyMouse.containsMouse ? Theme.primary : Theme.textPrimary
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
                    radius: cardsRoot.chipInner
                    color: pathTermMouse.containsMouse ? Theme.secondary_container : Theme.tonalSurface(3)
                    border.color: pathTermMouse.containsMouse ? Theme.alpha(Theme.primary, 0.45) : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                    border.width: (pathTermMouse.containsMouse || Theme.isOutlined) ? 1 : 0

                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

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
                    topLeftRadius: cardsRoot.chipInner
                    bottomLeftRadius: cardsRoot.chipInner
                    topRightRadius: cardsRoot.chipCap
                    bottomRightRadius: cardsRoot.chipCap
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
        readonly property color accentCol: cardsRoot.isWebSearch ? Theme.primary : Theme.tertiary
        Layout.fillWidth: true
        Layout.preferredHeight: 54
        radius: cardsRoot.cardR
        color: Theme.blend(Theme.tonalSurface(2), accentCol, cmdMouse.containsMouse ? 0.18 : 0.12)
        border.color: Theme.alpha(accentCol, cmdMouse.containsMouse ? 0.72 : 0.42)
        border.width: 1

        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

        RowLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 12

            Rectangle {
                Layout.preferredWidth: 34
                Layout.preferredHeight: 34
                radius: cardsRoot.iconR
                color: cardsRoot.isWebSearch ? Theme.primary_overlay : Theme.tertiary_overlay

                Text {
                    text: cardsRoot.isWebSearch ? Theme.iconGlobe : ">_"
                    font.family: cardsRoot.isWebSearch ? Theme.fontIcon : Theme.fontMono
                    font.variableAxes: cardsRoot.isWebSearch ? Theme.iconAxes : Theme.monoAxes
                    font.pixelSize: Theme.fontSizeSm
                    font.weight: Theme.fontWeightBold
                    color: cmdCard.accentCol
                    anchors.centerIn: parent
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    text: cardsRoot.isWebSearch ? cardsRoot.cleanWebQuery : (cardsRoot.isCommand ? cardsRoot.cleanCommand : cardsRoot.cleanQuery)
                    textFormat: Text.PlainText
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
                    color: cmdCard.accentCol
                }
            }

            Rectangle {
                height: 26
                implicitWidth: runBadgeTxt.implicitWidth + 16
                radius: cardsRoot.chipCap
                color: cmdCard.accentCol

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
            id: cmdMouse
            anchors.fill: parent
            hoverEnabled: true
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
