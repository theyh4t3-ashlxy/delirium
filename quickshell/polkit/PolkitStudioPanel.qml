import QtQuick
import QtQuick.Layouts
import ".."
import "../controls"
import "../services"

Rectangle {
    id: studioRoot

    property bool open: false
    property bool embedded: false
    readonly property bool heightAnimating: !embedded && settingsHeightAnim.running
    readonly property bool isSharp: Theme.widgetRadius <= 0

    signal closeRequested()
    signal defaultDetailsChanged(bool value)

    implicitHeight: (studioRoot.embedded || studioRoot.open) ? (settingsCol.implicitHeight + 22) : 0
    opacity: (studioRoot.embedded || studioRoot.open) ? 1.0 : 0.0
    visible: studioRoot.embedded || implicitHeight > 0.5
    clip: true
    radius: studioRoot.isSharp ? 0 : Theme.radiusLg
    color: Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(1)
    border.color: Theme.isOutlined ? Theme.alpha(Theme.primary, 0.45) : "transparent"
    border.width: Theme.isOutlined ? 1 : 0

    Behavior on implicitHeight {
        enabled: !studioRoot.embedded
        NumberAnimation {
            id: settingsHeightAnim
            duration: studioRoot.open ? Theme.spatialFastDuration : Theme.effectsDefaultDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: studioRoot.open ? Theme.motionSpatialFast : Theme.motionEffectsDefault
        }
    }
    Behavior on opacity {
        enabled: !studioRoot.embedded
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
            spacing: 8

            Rectangle {
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                radius: studioRoot.isSharp ? 0 : Math.min(13, Math.max(Theme.radiusSm, Theme.innerRadius(Theme.radiusLg, 11)))
                color: Theme.primary_overlay

                Text {
                    anchors.centerIn: parent
                    text: Theme.iconShield
                    font.family: Theme.fontIcon
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: Theme.fontSizeSm
                    color: Theme.primary
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                Text {
                    text: studioRoot.embedded ? "polkit auth dialog" : "polkit settings"
                    font.family: Theme.fontDisplay
                    font.variableAxes: Theme.displayAxes
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Theme.fontWeightBold
                    color: Theme.textPrimary
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }

                Text {
                    text: "live prompt copy, presets & card layout"
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.pixelSize: Math.max(10, Theme.fontSizeXs - 1)
                    color: Theme.textSecondary
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
            }

            Rectangle {
                height: 26
                implicitWidth: resetRow.implicitWidth + 14
                radius: studioRoot.isSharp ? 0 : Math.min(13, height / 2)
                scale: resetMouse.pressed ? 0.95 : 1.0
                color: resetMouse.pressed
                    ? Theme.widgetActive
                    : (resetMouse.containsMouse ? Theme.tonalSurface(3) : (Theme.isGlass ? Theme.pillBg : Theme.tonalSurface(2)))
                border.color: resetMouse.containsMouse ? Theme.alpha(Theme.primary, 0.4) : (Theme.isOutlined ? Theme.pillBorder : "transparent")
                border.width: (resetMouse.containsMouse || Theme.isOutlined) ? 1 : 0

                Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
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
                        if (!Settings) return;
                        Settings.polkitTitleText = "";
                        Settings.polkitWrongPasswordText = "";
                        Settings.polkitPromptPlaceholder = "";
                        Settings.polkitButtonText = "";
                        Settings.polkitDefaultDetails = false;
                        Settings.polkitShowCommand = true;
                        Settings.polkitShowAttempts = true;
                        Settings.polkitCompactMode = false;
                        studioRoot.defaultDetailsChanged(false);
                        if (Settings.save) Settings.save();
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 5

            Text {
                text: "wrong password preset"
                font.family: Theme.fontFamily
                font.variableAxes: Theme.sansAxes
                font.pixelSize: Theme.fontSizeXs
                font.weight: Theme.fontWeightDemiBold
                color: Theme.textSecondary
            }

            // connected wrong-password quick presets
            ConnectedButtonGroup {
                fillWidth: true
                buttonHeight: 28
                currentValue: Settings?.polkitWrongPasswordText ?? ""
                model: [
                    { value: "", label: "default" },
                    { value: "???", label: "???" },
                    { value: "nice try", label: "nice try" },
                    { value: "access denied", label: "access denied" },
                    { value: "nope", label: "nope" }
                ]
                onSelected: (val) => {
                    if (!Settings) return;
                    Settings.polkitWrongPasswordText = String(val);
                    if (Settings.save) Settings.save();
                }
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
                delegate: ColumnLayout {
                    id: fieldDelegate
                    required property var modelData
                    readonly property string fieldVal: Settings ? String(Settings[fieldDelegate.modelData.key] ?? "") : ""
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    spacing: 4

                    Text {
                        Layout.fillWidth: true
                        text: fieldDelegate.modelData.label
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.textSecondary
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        radius: studioRoot.isSharp ? 0 : Math.min(16, Theme.innerRadius(Theme.radiusLg, 6))
                        color: fieldEditInput.activeFocus
                            ? Theme.tonalSurface(3)
                            : (Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(2))
                        border.color: fieldEditInput.activeFocus ? Theme.primary : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                        border.width: fieldEditInput.activeFocus ? 2 : (Theme.isOutlined ? 1 : 0)

                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        TextInput {
                            id: fieldEditInput
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: clearFieldBtn.visible ? 26 : 10
                            verticalAlignment: TextInput.AlignVCenter
                            text: fieldDelegate.fieldVal
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.pixelSize: Theme.fontSizeXs
                            color: Theme.textPrimary
                            selectByMouse: true
                            clip: true
                            onTextEdited: {
                                if (!Settings) return;
                                Settings[fieldDelegate.modelData.key] = text;
                                if (Settings.save) Settings.save();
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

                        Rectangle {
                            id: clearFieldBtn
                            visible: fieldDelegate.fieldVal !== ""
                            width: 18
                            height: 18
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            radius: studioRoot.isSharp ? 0 : 9
                            color: clearFieldMa.containsMouse ? Theme.tonalSurface(4) : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: Theme.iconClose
                                font.family: Theme.fontIcon
                                font.variableAxes: Theme.iconAxes
                                font.pixelSize: 10
                                color: clearFieldMa.containsMouse ? Theme.primary : Theme.textSecondary
                            }

                            MouseArea {
                                id: clearFieldMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (!Settings) return;
                                    Settings[fieldDelegate.modelData.key] = "";
                                    if (Settings.save) Settings.save();
                                }
                            }
                        }
                    }
                }
            }
        }

        // behavior toggles (2x2 grid with expressive switches)
        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 8
            rowSpacing: 6

            Repeater {
                model: [
                    { key: "polkitShowCommand", label: "command preview", def: true },
                    { key: "polkitShowAttempts", label: "attempt counter", def: true },
                    { key: "polkitDefaultDetails", label: "auto-expand action id", def: false },
                    { key: "polkitCompactMode", label: "compact padding", def: false }
                ]
                delegate: Rectangle {
                    id: togPill
                    required property var modelData
                    readonly property bool active: Settings ? Boolean(Settings[togPill.modelData.key] ?? togPill.modelData.def) : togPill.modelData.def
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 36
                    radius: studioRoot.isSharp ? 0 : Math.min(18, Theme.innerRadius(Theme.radiusLg, 6))
                    color: togMouse.containsMouse
                        ? Theme.tonalSurface(3)
                        : (Theme.isGlass ? Theme.pillBg : Theme.tonalSurface(2))
                    border.color: togPill.active
                        ? Theme.alpha(Theme.primary, Theme.isOutlined ? 0.55 : 0.24)
                        : (Theme.isOutlined ? Theme.pillBorder : "transparent")
                    border.width: (Theme.isOutlined || togPill.active) ? 1 : 0

                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                    Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        spacing: 8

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

                        ToggleSwitch {
                            enabled: false
                            checked: togPill.active
                            hoveredHint: togMouse.containsMouse
                            pressedHint: togMouse.pressed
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
