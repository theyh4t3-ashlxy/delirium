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

    readonly property bool isSharp: Theme.widgetRadius <= 0
    readonly property int ctrlOuterR: isSharp ? 0 : 13
    readonly property int ctrlInnerR: isSharp ? 0 : Theme.connectedInnerRadius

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

        // shield / app icon squircle (concentric with dialog card)
        Rectangle {
            Layout.preferredWidth: 44
            Layout.preferredHeight: 44
            radius: headerRoot.isSharp ? 0 : Math.min(22, Math.max(Theme.radiusMd, Theme.innerRadius(Theme.radiusXl, 16)))
            color: headerRoot.isError ? Theme.error_overlay : Theme.primary_overlay
            border.color: headerRoot.isError
                ? Theme.alpha(Theme.error, 0.65)
                : (Theme.isOutlined ? Theme.alpha(Theme.primary, 0.5) : "transparent")
            border.width: (headerRoot.isError || Theme.isOutlined) ? 1 : 0
            Layout.alignment: Qt.AlignTop

            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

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
                textFormat: Text.PlainText
                text: (Settings?.polkitTitleText ?? "").trim() !== ""
                    ? Settings.polkitTitleText.trim()
                    : "authentication required"
                font.family: Theme.fontDisplay
                font.variableAxes: Theme.displayAxes
                font.pixelSize: Theme.fontSizeLg
                font.weight: Theme.fontWeightBold
                color: Theme.textPrimary
                Layout.fillWidth: true
                elide: Text.ElideRight
            }

            // compact actionId + rotating chevron chip that hugs its text width
            Rectangle {
                Layout.preferredWidth: Math.min(264, actChipRow.implicitWidth + 14)
                Layout.preferredHeight: 22
                radius: headerRoot.isSharp ? 0 : 11
                color: actSubMouse.containsMouse || headerRoot.showDetails
                    ? (Theme.isGlass ? Theme.widgetHover : Theme.tonalSurface(2))
                    : "transparent"

                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                RowLayout {
                    id: actChipRow
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 6
                    spacing: 5

                    Text {
                        textFormat: Text.PlainText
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
                        text: Theme.iconChevronDown
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.fontSizeXs
                        color: (actSubMouse.containsMouse || headerRoot.showDetails)
                            ? Theme.primary
                            : Theme.textSecondary
                        rotation: headerRoot.showDetails ? 180 : 0

                        Behavior on rotation { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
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

        // top-right pills: user identity + connected peek/studio buttons
        RowLayout {
            Layout.alignment: Qt.AlignTop
            spacing: 6

            // authenticating user badge
            Rectangle {
                height: 26
                implicitWidth: idRow.implicitWidth + 14
                radius: headerRoot.ctrlOuterR
                color: idMouse.containsMouse
                    ? (Theme.isGlass ? Theme.widgetHover : Theme.tonalSurface(3))
                    : (Theme.isGlass ? Theme.pillBg : Theme.tonalSurface(2))
                border.color: (idMouse.containsMouse && headerRoot.identityCount > 1)
                    ? Theme.alpha(Theme.primary, 0.4)
                    : (Theme.isOutlined ? Theme.pillBorder : "transparent")
                border.width: ((idMouse.containsMouse && headerRoot.identityCount > 1) || Theme.isOutlined) ? 1 : 0

                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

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
                        textFormat: Text.PlainText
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

            // connected peek + studio settings controls
            RowLayout {
                spacing: Theme.connectedGap

                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 26
                    topLeftRadius: headerRoot.ctrlOuterR
                    bottomLeftRadius: headerRoot.ctrlOuterR
                    topRightRadius: headerRoot.peekBehind ? headerRoot.ctrlOuterR : headerRoot.ctrlInnerR
                    bottomRightRadius: headerRoot.peekBehind ? headerRoot.ctrlOuterR : headerRoot.ctrlInnerR
                    color: headerRoot.peekBehind
                        ? Theme.primary_overlay
                        : (peekMouse.containsMouse
                            ? (Theme.isGlass ? Theme.widgetHover : Theme.tonalSurface(3))
                            : (Theme.isGlass ? Theme.pillBg : Theme.tonalSurface(2)))
                    border.color: headerRoot.peekBehind
                        ? Theme.alpha(Theme.primary, 0.55)
                        : (peekMouse.containsMouse ? Theme.alpha(Theme.primary, 0.35) : (Theme.isOutlined ? Theme.pillBorder : "transparent"))
                    border.width: (headerRoot.peekBehind || peekMouse.containsMouse || Theme.isOutlined) ? 1 : 0

                    Behavior on topRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on bottomRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                    Text {
                        anchors.centerIn: parent
                        text: Theme.iconExpand
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.fontSizeXs
                        color: headerRoot.peekBehind || peekMouse.containsMouse ? Theme.primary : Theme.textSecondary
                    }

                    MouseArea {
                        id: peekMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: headerRoot.togglePeekRequested()
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 26
                    topLeftRadius: headerRoot.showSettings ? headerRoot.ctrlOuterR : headerRoot.ctrlInnerR
                    bottomLeftRadius: headerRoot.showSettings ? headerRoot.ctrlOuterR : headerRoot.ctrlInnerR
                    topRightRadius: headerRoot.ctrlOuterR
                    bottomRightRadius: headerRoot.ctrlOuterR
                    color: headerRoot.showSettings
                        ? Theme.primary_overlay
                        : (settingsBtnMouse.containsMouse
                            ? (Theme.isGlass ? Theme.widgetHover : Theme.tonalSurface(3))
                            : (Theme.isGlass ? Theme.pillBg : Theme.tonalSurface(2)))
                    border.color: headerRoot.showSettings
                        ? Theme.alpha(Theme.primary, 0.55)
                        : (settingsBtnMouse.containsMouse ? Theme.alpha(Theme.primary, 0.35) : (Theme.isOutlined ? Theme.pillBorder : "transparent"))
                    border.width: (headerRoot.showSettings || settingsBtnMouse.containsMouse || Theme.isOutlined) ? 1 : 0

                    Behavior on topLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                    Text {
                        anchors.centerIn: parent
                        text: Theme.iconSettings
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.fontSizeXs
                        color: headerRoot.showSettings || settingsBtnMouse.containsMouse ? Theme.primary : Theme.textSecondary
                        rotation: headerRoot.showSettings ? 90 : 0
                        Behavior on rotation { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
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
}
