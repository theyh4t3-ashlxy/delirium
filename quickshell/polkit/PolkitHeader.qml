import QtQuick
import QtQuick.Layouts
import ".."
import "../services"

Item {
    id: headerRoot

    property bool isError: false
    property string resolvedActionIcon: ""
    property string actionId: ""
    property bool showDetails: false
    property string activeIdentityName: ""
    property int identityCount: 0
    property bool peekBehind: false
    property bool showSettings: false

    signal dragDelta(real dx, real dy)
    signal dragReset()
    signal toggleDetailsRequested()
    signal cycleIdentityRequested()
    signal togglePeekRequested()
    signal toggleSettingsRequested()

    implicitHeight: headerRow.implicitHeight

    MouseArea {
        id: dragHeaderMouse
        anchors.fill: parent
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        property point startPt: Qt.point(0, 0)

        onPressed: (mouse) => {
            startPt = Qt.point(mouse.x, mouse.y);
        }
        onPositionChanged: (mouse) => {
            if (!pressed) return;
            headerRoot.dragDelta(mouse.x - startPt.x, mouse.y - startPt.y);
        }
        onDoubleClicked: headerRoot.dragReset()
    }

    RowLayout {
        id: headerRow
        anchors.fill: parent
        spacing: 12

        // shield / app icon squircle
        Rectangle {
            Layout.preferredWidth: 42
            Layout.preferredHeight: 42
            radius: Theme.radiusMd
            color: headerRoot.isError ? Theme.error_overlay : Theme.primary_overlay
            border.color: headerRoot.isError
                ? Theme.alpha(Theme.error, 0.55)
                : Theme.alpha(Theme.primary, 0.45)
            border.width: 1
            Layout.alignment: Qt.AlignTop

            Image {
                anchors.centerIn: parent
                width: 24
                height: 24
                source: headerRoot.resolvedActionIcon
                sourceSize: Qt.size(24, 24)
                visible: status === Image.Ready && headerRoot.resolvedActionIcon !== ""
            }

            Text {
                anchors.centerIn: parent
                visible: headerRoot.resolvedActionIcon === ""
                text: headerRoot.isError ? Theme.iconFlame : Theme.iconShield
                font.family: Theme.fontIcon
                font.variableAxes: Theme.iconAxes
                font.pixelSize: Theme.fontSizeLg
                color: headerRoot.isError ? Theme.error : Theme.primary
            }
        }

        // title + hugging actionId chip
        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 4

            Text {
                text: (Settings?.polkitTitleText ?? "").trim() !== ""
                    ? Settings.polkitTitleText.trim()
                    : "authentication required"
                font.family: Theme.fontDisplay
                font.variableAxes: Theme.displayAxes
                font.pixelSize: Theme.fontSizeMd
                font.weight: Theme.fontWeightBold
                color: Theme.textPrimary
                Layout.fillWidth: true
                elide: Text.ElideRight
            }

            // compact actionId + chevron chip that hugs its text width
            Rectangle {
                Layout.preferredWidth: Math.min(260, actChipRow.implicitWidth + 12)
                Layout.preferredHeight: 20
                radius: Theme.radiusSm
                color: actSubMouse.containsMouse || headerRoot.showDetails
                    ? Theme.widgetHover
                    : "transparent"

                RowLayout {
                    id: actChipRow
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 4
                    spacing: 5

                    Text {
                        text: headerRoot.actionId || "org.freedesktop.policykit.exec"
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.weight: Theme.monoWeightRegular
                        font.pixelSize: Theme.fontSizeXs
                        color: (actSubMouse.containsMouse || headerRoot.showDetails)
                            ? Theme.primary
                            : Theme.textSecondary
                        elide: Text.ElideMiddle
                        Layout.maximumWidth: 225
                    }

                    Text {
                        text: headerRoot.showDetails ? Theme.iconChevronUp : Theme.iconChevronDown
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.fontSizeXs
                        color: (actSubMouse.containsMouse || headerRoot.showDetails)
                            ? Theme.primary
                            : Theme.textSecondary
                    }
                }

                MouseArea {
                    id: actSubMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: headerRoot.toggleDetailsRequested()
                }
            }
        }

        // top-right pills: user identity + peek + studio settings toggle
        RowLayout {
            Layout.alignment: Qt.AlignTop
            spacing: 6

            // authenticating user badge
            Rectangle {
                height: 26
                implicitWidth: idRow.implicitWidth + 14
                radius: Theme.radiusPill
                color: idMouse.containsMouse ? Theme.widgetHover : Theme.pillBg
                border.color: Theme.pillBorder
                border.width: 1

                RowLayout {
                    id: idRow
                    anchors.centerIn: parent
                    spacing: 5

                    Text {
                        text: Theme.iconUser
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.primary
                    }

                    Text {
                        text: headerRoot.activeIdentityName
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Theme.monoWeightBold
                        color: Theme.textPrimary
                    }
                }

                MouseArea {
                    id: idMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: headerRoot.identityCount > 1
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: headerRoot.cycleIdentityRequested()
                }
            }

            // distinct peek button so it doesn't look like a duplicate password eye
            Rectangle {
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                radius: Theme.radiusPill
                color: headerRoot.peekBehind
                    ? Theme.primary_overlay
                    : (peekMouse.containsMouse ? Theme.widgetHover : Theme.pillBg)
                border.color: headerRoot.peekBehind
                    ? Theme.alpha(Theme.primary, 0.55)
                    : Theme.pillBorder
                border.width: 1

                Text {
                    anchors.centerIn: parent
                    text: Theme.iconExpand
                    font.family: Theme.fontIcon
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: Theme.fontSizeXs
                    color: headerRoot.peekBehind ? Theme.primary : Theme.textSecondary
                }

                MouseArea {
                    id: peekMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: headerRoot.togglePeekRequested()
                }
            }

            // inline settings toggle button (expands popup dynamically)
            Rectangle {
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                radius: Theme.radiusPill
                color: headerRoot.showSettings
                    ? Theme.primary_overlay
                    : (settingsBtnMouse.containsMouse ? Theme.widgetHover : Theme.pillBg)
                border.color: headerRoot.showSettings
                    ? Theme.alpha(Theme.primary, 0.55)
                    : Theme.pillBorder
                border.width: 1

                Text {
                    anchors.centerIn: parent
                    text: Theme.iconSettings
                    font.family: Theme.fontIcon
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: Theme.fontSizeXs
                    color: headerRoot.showSettings ? Theme.primary : Theme.textSecondary
                }

                MouseArea {
                    id: settingsBtnMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: headerRoot.toggleSettingsRequested()
                }
            }
        }
    }
}
