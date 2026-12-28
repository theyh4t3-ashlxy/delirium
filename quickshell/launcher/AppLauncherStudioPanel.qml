// AppLauncherStudioPanel.qml — collapsible launcher preferences panel
import QtQuick
import QtQuick.Layouts
import ".."
import "../controls"
import "launcherHelpers.mjs" as LHelpers

Rectangle {
    id: studioRoot

    property string sortMode: "smart"
    property string textCase: "lower"
    property string subtitleMode: "desc"
    property int gridColumns: 4
    property bool autoDesktopCats: true
    property bool launcherWide: false

    readonly property bool isSharp: Theme.widgetRadius <= 0

    signal sortModeSelected(string mode)
    signal textCaseSelected(string mode)
    signal subtitleModeSelected(string mode)
    signal gridColumnsSelected(int cols)
    signal autoDesktopCatsToggled()
    signal launcherWideToggled()
    signal resetStatsRequested()

    Layout.fillWidth: true
    implicitHeight: studioCol.implicitHeight + 20
    radius: studioRoot.isSharp ? 0 : Theme.radiusLg
    color: Theme.isGlass ? Theme.cardBg : Theme.tonalSurface(1)
    border.color: Theme.isOutlined ? Theme.cardBorder : "transparent"
    border.width: Theme.isOutlined ? 1 : 0

    ColumnLayout {
        id: studioCol
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: LHelpers.fmtText("sort", studioRoot.textCase)
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.weight: Theme.monoWeightRegular
                font.pixelSize: Theme.fontSizeXs
                color: Theme.textSecondary
            }

            ConnectedButtonGroup {
                fillWidth: true
                buttonHeight: 26
                currentValue: studioRoot.sortMode
                model: [
                    { value: "smart",  label: LHelpers.fmtText("smart", studioRoot.textCase) },
                    { value: "recent", label: LHelpers.fmtText("recent", studioRoot.textCase) },
                    { value: "alpha",  label: LHelpers.fmtText("a-z", studioRoot.textCase) }
                ]
                onSelected: (val) => studioRoot.sortModeSelected(String(val))
            }

            Text {
                text: LHelpers.fmtText("case", studioRoot.textCase)
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.weight: Theme.monoWeightRegular
                font.pixelSize: Theme.fontSizeXs
                color: Theme.textSecondary
            }

            ConnectedButtonGroup {
                buttonHeight: 26
                currentValue: studioRoot.textCase
                model: [
                    { value: "lower",  label: "abc" },
                    { value: "normal", label: "Abc" },
                    { value: "upper",  label: "ABC" }
                ]
                onSelected: (val) => studioRoot.textCaseSelected(String(val))
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: LHelpers.fmtText("sub", studioRoot.textCase)
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.weight: Theme.monoWeightRegular
                font.pixelSize: Theme.fontSizeXs
                color: Theme.textSecondary
            }

            ConnectedButtonGroup {
                fillWidth: true
                buttonHeight: 26
                currentValue: studioRoot.subtitleMode
                model: [
                    { value: "desc", label: LHelpers.fmtText("desc", studioRoot.textCase) },
                    { value: "exec", label: LHelpers.fmtText("binary", studioRoot.textCase) },
                    { value: "hide", label: LHelpers.fmtText("none", studioRoot.textCase) }
                ]
                onSelected: (val) => studioRoot.subtitleModeSelected(String(val))
            }

            Text {
                text: LHelpers.fmtText("grid", studioRoot.textCase)
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.weight: Theme.monoWeightRegular
                font.pixelSize: Theme.fontSizeXs
                color: Theme.textSecondary
            }

            ConnectedButtonGroup {
                buttonHeight: 26
                currentValue: studioRoot.gridColumns
                model: [
                    { value: 3, label: "3c" },
                    { value: 4, label: "4c" },
                    { value: 5, label: "5c" }
                ]
                onSelected: (val) => studioRoot.gridColumnsSelected(Number(val))
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                height: 26
                radius: studioRoot.isSharp ? 0 : (studioRoot.autoDesktopCats ? Math.min(13, Theme.radiusSm + 2) : 13)
                color: studioRoot.autoDesktopCats
                    ? Theme.primary_overlay
                    : (autoCatMouse.containsMouse ? Theme.tonalSurface(3) : (Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(2)))
                border.color: studioRoot.autoDesktopCats ? Theme.alpha(Theme.primary, 0.55) : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                border.width: (studioRoot.autoDesktopCats || Theme.isOutlined) ? 1 : 0

                Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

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
                    id: autoCatMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: studioRoot.autoDesktopCatsToggled()
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 26
                radius: studioRoot.isSharp ? 0 : (studioRoot.launcherWide ? Math.min(13, Theme.radiusSm + 2) : 13)
                color: studioRoot.launcherWide
                    ? Theme.primary_overlay
                    : (wideMouse.containsMouse ? Theme.tonalSurface(3) : (Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(2)))
                border.color: studioRoot.launcherWide ? Theme.alpha(Theme.primary, 0.55) : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                border.width: (studioRoot.launcherWide || Theme.isOutlined) ? 1 : 0

                Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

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
                    id: wideMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: studioRoot.launcherWideToggled()
                }
            }

            Rectangle {
                implicitWidth: clearHistTxt.implicitWidth + 18
                height: 26
                radius: studioRoot.isSharp ? 0 : 13
                color: resetMouse.pressed
                    ? Theme.error_overlay
                    : (resetMouse.containsMouse ? Theme.tonalSurface(3) : (Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(2)))
                border.color: resetMouse.containsMouse ? Theme.alpha(Theme.error, 0.45) : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                border.width: (resetMouse.containsMouse || Theme.isOutlined) ? 1 : 0

                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                Text {
                    id: clearHistTxt
                    anchors.centerIn: parent
                    text: LHelpers.fmtText("reset stats", studioRoot.textCase)
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.weight: Theme.monoWeightRegular
                    font.pixelSize: Theme.fontSizeXs
                    color: resetMouse.containsMouse ? Theme.error : Theme.textSecondary
                }

                MouseArea {
                    id: resetMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: studioRoot.resetStatsRequested()
                }
            }
        }
    }
}
