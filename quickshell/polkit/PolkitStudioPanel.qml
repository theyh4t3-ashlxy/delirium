import QtQuick
import QtQuick.Layouts
import ".."
import "../controls"
import "../services"

Rectangle {
    id: studioRoot

    property bool open: false
    readonly property bool heightAnimating: settingsHeightAnim.running
    readonly property bool isSharp: Theme.widgetRadius <= 0

    signal closeRequested()
    signal defaultDetailsChanged(bool value)

    implicitHeight: studioRoot.open ? (settingsCol.implicitHeight + 22) : 0
    opacity: studioRoot.open ? 1.0 : 0.0
    visible: implicitHeight > 0.5
    clip: true
    radius: studioRoot.isSharp ? 0 : Theme.radiusLg
    color: Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(1)
    border.color: Theme.isOutlined ? Theme.alpha(Theme.primary, 0.45) : "transparent"
    border.width: Theme.isOutlined ? 1 : 0

    Behavior on implicitHeight {
        NumberAnimation {
            id: settingsHeightAnim
            duration: studioRoot.open ? Theme.spatialFastDuration : Theme.effectsDefaultDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: studioRoot.open ? Theme.motionSpatialFast : Theme.motionEffectsDefault
        }
    }
    Behavior on opacity {
        NumberAnimation {
            duration: Theme.effectsFastDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.motionEffectsFast
        }
    }

    ColumnLayout {
        id: settingsCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 11
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: Theme.iconSettings
                font.family: Theme.fontIcon
                font.variableAxes: Theme.iconAxes
                font.pixelSize: Theme.fontSizeSm
                color: Theme.primary
            }

            Text {
                text: "polkit settings"
                font.family: Theme.fontDisplay
                font.variableAxes: Theme.displayAxes
                font.pixelSize: Theme.fontSizeXs
                font.weight: Theme.fontWeightBold
                color: Theme.textPrimary
                Layout.fillWidth: true
            }

            Rectangle {
                height: 24
                implicitWidth: resetRow.implicitWidth + 14
                radius: studioRoot.isSharp ? 0 : 12
                color: resetMouse.pressed
                    ? Theme.widgetActive
                    : (resetMouse.containsMouse ? Theme.tonalSurface(3) : (Theme.isGlass ? Theme.pillBg : Theme.tonalSurface(2)))
                border.color: resetMouse.containsMouse ? Theme.alpha(Theme.primary, 0.4) : (Theme.isOutlined ? Theme.pillBorder : "transparent")
                border.width: (resetMouse.containsMouse || Theme.isOutlined) ? 1 : 0

                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                RowLayout {
                    id: resetRow
                    anchors.centerIn: parent
                    spacing: 4

                    Text {
                        text: Theme.iconRefresh
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.fontSizeXs
                        color: resetMouse.containsMouse ? Theme.primary : Theme.textSecondary
                    }
                    Text {
                        text: "reset"
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeXs
                        color: resetMouse.containsMouse ? Theme.primary : Theme.textSecondary
                    }
                }

                MouseArea {
                    id: resetMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Settings.polkitTitleText = "";
                        Settings.polkitWrongPasswordText = "";
                        Settings.polkitPromptPlaceholder = "";
                        Settings.polkitButtonText = "";
                        Settings.polkitDefaultDetails = false;
                        Settings.polkitShowCommand = true;
                        Settings.polkitShowAttempts = true;
                        Settings.polkitCompactMode = false;
                        if (Settings?.save) Settings.save();
                    }
                }
            }
        }

        // connected wrong-password quick presets
        ConnectedButtonGroup {
            fillWidth: true
            buttonHeight: 26
            currentValue: Settings?.polkitWrongPasswordText ?? ""
            model: [
                { value: "", label: "default" },
                { value: "???", label: "???" },
                { value: "nice try", label: "nice try" },
                { value: "access denied", label: "access denied" },
                { value: "nope", label: "nope" }
            ]
            onSelected: (val) => {
                Settings.polkitWrongPasswordText = String(val);
                if (Settings?.save) Settings.save();
            }
        }

        // live editable text fields (2x2 grid)
        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 8
            rowSpacing: 8

            Repeater {
                model: [
                    { key: "polkitWrongPasswordText", label: "wrong password error", placeholder: "authentication failed" },
                    { key: "polkitTitleText", label: "dialog title", placeholder: "authentication required" },
                    { key: "polkitPromptPlaceholder", label: "password placeholder", placeholder: "enter password..." },
                    { key: "polkitButtonText", label: "button label", placeholder: "authenticate" }
                ]
                delegate: Column {
                    id: fieldDelegate
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 3

                    Text {
                        width: parent.width
                        text: fieldDelegate.modelData.label
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.textSecondary
                    }

                    Rectangle {
                        width: parent.width
                        height: 30
                        radius: studioRoot.isSharp ? 0 : Theme.radiusSm
                        color: fieldEditInput.activeFocus
                            ? Theme.tonalSurface(3)
                            : (Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(2))
                        border.color: fieldEditInput.activeFocus ? Theme.primary : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                        border.width: (fieldEditInput.activeFocus || Theme.isOutlined) ? 1 : 0

                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        TextInput {
                            id: fieldEditInput
                            anchors.fill: parent
                            anchors.leftMargin: 9
                            anchors.rightMargin: 9
                            verticalAlignment: TextInput.AlignVCenter
                            text: Settings[fieldDelegate.modelData.key] ?? ""
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.pixelSize: Theme.fontSizeXs
                            color: Theme.textPrimary
                            selectByMouse: true
                            clip: true
                            onTextEdited: {
                                Settings[fieldDelegate.modelData.key] = text;
                                if (Settings?.save) Settings.save();
                            }
                            onAccepted: studioRoot.closeRequested()
                            Keys.onEscapePressed: studioRoot.closeRequested()

                            Text {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                text: fieldDelegate.modelData.placeholder
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.on_surface_disabled
                                visible: fieldEditInput.text.length === 0
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }

        // behavior toggles (2x2 grid)
        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 8
            rowSpacing: 6

            Repeater {
                model: [
                    { key: "polkitShowCommand", label: "command preview box", def: true },
                    { key: "polkitShowAttempts", label: "attempt counter", def: true },
                    { key: "polkitDefaultDetails", label: "expand action id on open", def: false },
                    { key: "polkitCompactMode", label: "compact card padding", def: false }
                ]
                delegate: Rectangle {
                    id: togPill
                    required property var modelData
                    readonly property bool active: Settings ? (Settings[togPill.modelData.key] ?? togPill.modelData.def) : togPill.modelData.def
                    Layout.fillWidth: true
                    height: 30
                    radius: studioRoot.isSharp ? 0 : (togPill.active ? Math.min(15, Theme.radiusSm + 3) : 15)
                    color: togPill.active
                        ? Theme.primary_overlay
                        : (togMouse.containsMouse ? Theme.tonalSurface(3) : (Theme.isGlass ? Theme.pillBg : Theme.tonalSurface(2)))
                    border.color: togPill.active ? Theme.alpha(Theme.primary, 0.55) : (Theme.isOutlined ? Theme.pillBorder : "transparent")
                    border.width: (togPill.active || Theme.isOutlined) ? 1 : 0

                    Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 6

                        Text {
                            text: togPill.active ? Theme.iconCheck : Theme.iconCircle
                            font.family: Theme.fontIcon
                            font.variableAxes: Theme.iconAxes
                            font.pixelSize: Theme.fontSizeXs
                            color: togPill.active ? Theme.primary : Theme.on_surface_disabled
                        }

                        Text {
                            text: togPill.modelData.label
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: togPill.active ? Theme.fontWeightDemiBold : Theme.fontWeightRegular
                            color: togPill.active ? Theme.textPrimary : Theme.textSecondary
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        id: togMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!Settings) return;
                            let next = !(Settings[togPill.modelData.key] ?? togPill.modelData.def);
                            Settings[togPill.modelData.key] = next;
                            if (togPill.modelData.key === "polkitDefaultDetails") {
                                studioRoot.defaultDetailsChanged(next);
                            }
                            if (Settings.save) Settings.save();
                        }
                    }
                }
            }
        }
    }
}
