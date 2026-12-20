import QtQuick
import QtQuick.Layouts
import ".."
import "../services"

Rectangle {
    id: studioRoot

    property bool open: false
    readonly property bool heightAnimating: settingsHeightAnim.running

    signal closeRequested()
    signal defaultDetailsChanged(bool value)

    implicitHeight: studioRoot.open ? (settingsCol.implicitHeight + 22) : 0
    opacity: studioRoot.open ? 1.0 : 0.0
    visible: implicitHeight > 0.5
    clip: true
    radius: Theme.radiusMd
    color: Theme.widgetBg
    border.color: Theme.alpha(Theme.primary, 0.35)
    border.width: 1

    Behavior on implicitHeight {
        NumberAnimation {
            id: settingsHeightAnim
            duration: Theme.animCurve === "hyprland" ? (studioRoot.open ? 260 : 190) : Theme.expressiveFast
            easing.type: Theme.animCurve === "hyprland" ? Easing.BezierSpline : Theme.animEasing
            easing.bezierCurve: studioRoot.open ? Theme.motionHyprlandIn : Theme.motionHyprlandOut
        }
    }
    Behavior on opacity {
        NumberAnimation {
            duration: Theme.animCurve === "hyprland" ? (studioRoot.open ? 220 : 150) : Theme.animFast
            easing.type: Theme.animCurve === "hyprland" ? Easing.BezierSpline : Theme.animEasing
            easing.bezierCurve: studioRoot.open ? Theme.motionHyprlandIn : Theme.motionHyprlandOut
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
                height: 22
                implicitWidth: resetRow.implicitWidth + 12
                radius: Theme.radiusPill
                color: resetMouse.pressed
                    ? Theme.widgetActive
                    : (resetMouse.containsMouse ? Theme.widgetHover : Theme.pillBg)
                border.color: Theme.pillBorder
                border.width: 1

                RowLayout {
                    id: resetRow
                    anchors.centerIn: parent
                    spacing: 4

                    Text {
                        text: Theme.iconRefresh
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.textSecondary
                    }
                    Text {
                        text: "reset"
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.textSecondary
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

        // wrong-password quick presets
        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: [
                    { lbl: "default", val: "" },
                    { lbl: "???", val: "???" },
                    { lbl: "nice try", val: "nice try" },
                    { lbl: "access denied", val: "access denied" },
                    { lbl: "nope", val: "nope" }
                ]
                delegate: Rectangle {
                    id: presetChip
                    required property var modelData
                    readonly property bool selected: (Settings?.polkitWrongPasswordText ?? "") === presetChip.modelData.val
                    Layout.fillWidth: true
                    height: 24
                    radius: presetChip.selected ? Theme.radiusMd : Theme.radiusPill
                    color: presetChip.selected
                        ? Theme.primary_overlay
                        : (presetChipMouse.containsMouse ? Theme.widgetHover : Theme.pillBg)
                    border.color: presetChip.selected ? Theme.alpha(Theme.primary, 0.65) : Theme.pillBorder
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        text: presetChip.modelData.lbl
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: presetChip.selected ? Theme.monoWeightBold : Theme.monoWeightRegular
                        color: presetChip.selected ? Theme.primary : Theme.textSecondary
                    }

                    MouseArea {
                        id: presetChipMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Settings.polkitWrongPasswordText = presetChip.modelData.val;
                            if (Settings?.save) Settings.save();
                        }
                    }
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
                        radius: Theme.radiusSm
                        color: Theme.alpha(Theme.surface_container_highest, 0.72)
                        border.color: fieldEditInput.activeFocus ? Theme.primary : Theme.widgetBorder
                        border.width: 1

                        TextInput {
                            id: fieldEditInput
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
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
                    height: 28
                    radius: Theme.radiusSm
                    color: togPill.active
                        ? Theme.primary_overlay
                        : (togMouse.containsMouse ? Theme.widgetHover : Theme.pillBg)
                    border.color: togPill.active ? Theme.alpha(Theme.primary, 0.55) : Theme.pillBorder
                    border.width: 1

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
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
