// AppLauncherStudioPanel.qml — collapsible launcher preferences panel
import QtQuick
import QtQuick.Layouts
import ".."
import "launcherHelpers.mjs" as LHelpers

Rectangle {
    id: studioRoot

    property string sortMode: "smart"
    property string textCase: "lower"
    property string subtitleMode: "desc"
    property int gridColumns: 4
    property bool autoDesktopCats: true
    property bool launcherWide: false

    signal sortModeSelected(string mode)
    signal textCaseSelected(string mode)
    signal subtitleModeSelected(string mode)
    signal gridColumnsSelected(int cols)
    signal autoDesktopCatsToggled()
    signal launcherWideToggled()
    signal resetStatsRequested()

    Layout.fillWidth: true
    implicitHeight: studioCol.implicitHeight + 20
    radius: Theme.radiusLg
    color: Theme.cardBg
    border.color: Theme.alpha(Theme.primary, 0.45)
    border.width: 1

    ColumnLayout {
        id: studioCol
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: LHelpers.fmtText("sort:", studioRoot.textCase)
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.weight: Theme.monoWeightRegular
                font.pixelSize: Theme.fontSizeXs
                color: Theme.textSecondary
            }

            Repeater {
                model: [
                    { id: "smart",  lbl: "smart" },
                    { id: "recent", lbl: "recent" },
                    { id: "alpha",  lbl: "a-z" }
                ]
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool sel: studioRoot.sortMode === modelData.id
                    Layout.fillWidth: true
                    height: 24
                    radius: sel ? Theme.radiusSm : Theme.radiusPill
                    color: sel ? Theme.primary_overlay : Theme.widgetBg
                    border.color: sel ? Theme.primary : Theme.widgetBorder
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        text: LHelpers.fmtText(modelData.lbl, studioRoot.textCase)
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: sel ? Theme.fontWeightBold : Theme.fontWeightMedium
                        color: sel ? Theme.primary : Theme.textSecondary
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: studioRoot.sortModeSelected(modelData.id)
                    }
                }
            }

            Text {
                text: LHelpers.fmtText("case:", studioRoot.textCase)
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.weight: Theme.monoWeightRegular
                font.pixelSize: Theme.fontSizeXs
                color: Theme.textSecondary
            }

            Repeater {
                model: [
                    { id: "lower",  lbl: "abc" },
                    { id: "normal", lbl: "Abc" },
                    { id: "upper",  lbl: "ABC" }
                ]
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool sel: studioRoot.textCase === modelData.id
                    width: 38
                    height: 24
                    radius: sel ? Theme.radiusSm : Theme.radiusPill
                    color: sel ? Theme.primary_overlay : Theme.widgetBg
                    border.color: sel ? Theme.primary : Theme.widgetBorder
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        text: modelData.lbl
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: sel ? Theme.monoWeightBold : Theme.monoWeightMedium
                        color: sel ? Theme.primary : Theme.textSecondary
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: studioRoot.textCaseSelected(modelData.id)
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: LHelpers.fmtText("sub:", studioRoot.textCase)
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.weight: Theme.monoWeightRegular
                font.pixelSize: Theme.fontSizeXs
                color: Theme.textSecondary
            }

            Repeater {
                model: [
                    { id: "desc", lbl: "desc" },
                    { id: "exec", lbl: "binary" },
                    { id: "hide", lbl: "none" }
                ]
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool sel: studioRoot.subtitleMode === modelData.id
                    Layout.fillWidth: true
                    height: 24
                    radius: sel ? Theme.radiusSm : Theme.radiusPill
                    color: sel ? Theme.primary_overlay : Theme.widgetBg
                    border.color: sel ? Theme.primary : Theme.widgetBorder
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        text: LHelpers.fmtText(modelData.lbl, studioRoot.textCase)
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: sel ? Theme.fontWeightBold : Theme.fontWeightMedium
                        color: sel ? Theme.primary : Theme.textSecondary
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: studioRoot.subtitleModeSelected(modelData.id)
                    }
                }
            }

            Text {
                text: LHelpers.fmtText("grid:", studioRoot.textCase)
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.weight: Theme.monoWeightRegular
                font.pixelSize: Theme.fontSizeXs
                color: Theme.textSecondary
            }

            Repeater {
                model: [3, 4, 5]
                delegate: Rectangle {
                    required property int modelData
                    readonly property bool sel: studioRoot.gridColumns === modelData
                    width: 28
                    height: 24
                    radius: sel ? Theme.radiusSm : Theme.radiusPill
                    color: sel ? Theme.primary_overlay : Theme.widgetBg
                    border.color: sel ? Theme.primary : Theme.widgetBorder
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        text: modelData + "c"
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: sel ? Theme.monoWeightBold : Theme.monoWeightMedium
                        color: sel ? Theme.primary : Theme.textSecondary
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: studioRoot.gridColumnsSelected(modelData)
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                height: 24
                radius: Theme.radiusPill
                color: studioRoot.autoDesktopCats ? Theme.primary_overlay : Theme.widgetBg
                border.color: studioRoot.autoDesktopCats ? Theme.primary : Theme.widgetBorder
                border.width: 1

                Text {
                    anchors.centerIn: parent
                    text: LHelpers.fmtText("auto categories: " + (studioRoot.autoDesktopCats ? "on" : "off"), studioRoot.textCase)
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Theme.fontWeightDemiBold
                    color: studioRoot.autoDesktopCats ? Theme.primary : Theme.textSecondary
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: studioRoot.autoDesktopCatsToggled()
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 24
                radius: Theme.radiusPill
                color: studioRoot.launcherWide ? Theme.primary_overlay : Theme.widgetBg
                border.color: studioRoot.launcherWide ? Theme.primary : Theme.widgetBorder
                border.width: 1

                Text {
                    anchors.centerIn: parent
                    text: LHelpers.fmtText("wide card: " + (studioRoot.launcherWide ? "on" : "off"), studioRoot.textCase)
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Theme.fontWeightDemiBold
                    color: studioRoot.launcherWide ? Theme.primary : Theme.textSecondary
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: studioRoot.launcherWideToggled()
                }
            }

            Rectangle {
                implicitWidth: clearHistTxt.implicitWidth + 16
                height: 24
                radius: Theme.radiusPill
                color: Theme.widgetBg
                border.color: Theme.widgetBorder
                border.width: 1

                Text {
                    id: clearHistTxt
                    anchors.centerIn: parent
                    text: LHelpers.fmtText("reset stats", studioRoot.textCase)
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.weight: Theme.monoWeightRegular
                    font.pixelSize: Theme.fontSizeXs
                    color: Theme.textSecondary
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: studioRoot.resetStatsRequested()
                }
            }
        }
    }
}
