// controls/PresetStrip.qml — reusable preset chip flow with inline save prompt & delete badge
import QtQuick
import QtQuick.Layouts
import ".."

ColumnLayout {
    id: root

    property var presets: []
    property string activeId: "custom"
    property string title: ""
    property string emptyHint: "no presets available"
    property string placeholder: "type preset name..."
    property string saveLabel: "save preset"
    property bool disabled: false
    property bool compact: false
    property bool showHeader: true
    property var formatFn: null

    // themeable tokens (LockStudioDrawer passes adaptive lock palette; shell widgets use Theme defaults)
    property color accentColor: Theme.primary
    property color onAccentColor: Theme.on_primary
    property color accentOverlay: Theme.primary_overlay
    property color chipBg: Theme.pillBg
    property color chipHover: Theme.pillHover
    property color chipBorder: Theme.pillBorder
    property color textPrimary: Theme.textPrimary
    property color textSecondary: Theme.textSecondary
    property int pillRadius: Theme.radiusPill
    property int inputRadius: Theme.radiusSm

    property bool showSaveInput: false
    property string hoveredDesc: ""
    readonly property bool inputFocused: nameInput.activeFocus

    signal saveRequested(string name)
    signal applyRequested(string id)
    signal deleteRequested(string id)
    signal interactionDone()

    function fmt(txt: string): string {
        return typeof root.formatFn === "function" ? root.formatFn(txt) : txt;
    }

    function submitSave() {
        const clean = nameInput.text.trim();
        if (!clean) return;
        root.saveRequested(clean);
        nameInput.text = "";
        root.showSaveInput = false;
        root.interactionDone();
    }

    spacing: 8

    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        visible: root.showHeader

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1

            Text {
                visible: root.title !== ""
                text: root.fmt(root.title)
                font.family: Theme.fontDisplay
                font.variableAxes: Theme.displayAxes
                font.pixelSize: Theme.fontSizeXs
                font.weight: Theme.fontWeightBold
                color: root.textPrimary
            }

            Text {
                Layout.fillWidth: true
                readonly property var activeItem: (root.presets || []).find(p => p && p.id === root.activeId) ?? null
                text: root.hoveredDesc !== ""
                    ? root.fmt(root.hoveredDesc)
                    : root.fmt(activeItem ? (activeItem.name + ": " + (activeItem.desc || "")) : ("active: " + root.activeId))
                font.family: Theme.fontFamily
                font.variableAxes: Theme.sansAxes
                font.weight: Theme.fontWeightRegular
                font.pixelSize: Theme.fontSizeXs
                color: root.textSecondary
                elide: Text.ElideRight
            }
        }

        // inline name box when saving
        RowLayout {
            visible: root.showSaveInput
            spacing: 4

            Rectangle {
                Layout.preferredWidth: root.compact ? 132 : 164
                Layout.preferredHeight: 24
                radius: root.inputRadius
                color: root.chipBg
                border.color: nameInput.activeFocus ? root.accentColor : root.chipBorder
                border.width: 1

                Text {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    verticalAlignment: Text.AlignVCenter
                    visible: nameInput.text === "" && !nameInput.activeFocus
                    text: root.fmt(root.placeholder)
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.weight: Theme.fontWeightRegular
                    font.pixelSize: Theme.fontSizeXs
                    color: root.textSecondary
                    elide: Text.ElideRight
                }

                TextInput {
                    id: nameInput
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.weight: Theme.fontWeightRegular
                    font.pixelSize: Theme.fontSizeXs
                    color: root.textPrimary
                    clip: true
                    Keys.onReturnPressed: root.submitSave()
                    Keys.onEscapePressed: {
                        nameInput.text = "";
                        root.showSaveInput = false;
                        root.interactionDone();
                    }
                }
            }

            Rectangle {
                height: 24
                implicitWidth: saveConfirmTxt.implicitWidth + 12
                radius: root.pillRadius
                readonly property bool canSave: nameInput.text.trim().length > 0
                color: canSave ? root.accentColor : root.chipBg
                opacity: canSave ? 1.0 : 0.55

                Text {
                    id: saveConfirmTxt
                    anchors.centerIn: parent
                    text: root.fmt("save")
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Theme.fontWeightBold
                    color: parent.canSave ? root.onAccentColor : root.textSecondary
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: !root.disabled && parent.canSave
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.submitSave()
                }
            }

            Rectangle {
                Layout.preferredWidth: 24
                Layout.preferredHeight: 24
                radius: root.pillRadius
                color: cancelMouse.containsMouse ? Theme.error_overlay : root.chipBg
                border.color: cancelMouse.containsMouse ? Theme.error : root.chipBorder
                border.width: 1

                Text {
                    anchors.centerIn: parent
                    text: Theme.iconClose
                    font.family: Theme.fontIcon
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: 10
                    color: cancelMouse.containsMouse ? Theme.error : root.textSecondary
                }

                MouseArea {
                    id: cancelMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        nameInput.text = "";
                        root.showSaveInput = false;
                        root.interactionDone();
                    }
                }
            }
        }

        // compact "+ save preset" trigger pill
        Rectangle {
            visible: !root.showSaveInput
            height: 24
            implicitWidth: saveBtnRow.implicitWidth + 12
            radius: root.pillRadius
            opacity: root.disabled ? 0.45 : 1.0
            color: saveBtnMouse.containsMouse ? root.accentOverlay : "transparent"
            border.color: saveBtnMouse.containsMouse ? root.accentColor : root.chipBorder
            border.width: 1

            Behavior on color { ColorAnimation { duration: Theme.animFast; easing.type: Theme.animColorEasing } }

            Row {
                id: saveBtnRow
                anchors.centerIn: parent
                spacing: 4

                Text {
                    visible: !Theme.isTextIconSet
                    text: Theme.iconSave
                    font.family: Theme.fontIcon
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: Theme.fontSizeXs
                    color: root.accentColor
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    text: root.fmt(root.saveLabel)
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Theme.fontWeightDemiBold
                    color: root.accentColor
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            MouseArea {
                id: saveBtnMouse
                anchors.fill: parent
                hoverEnabled: true
                enabled: !root.disabled
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                onClicked: {
                    root.showSaveInput = true;
                    nameInput.forceActiveFocus();
                }
            }
        }
    }

    Flow {
        Layout.fillWidth: true
        spacing: 5

        Repeater {
            model: root.presets ?? []
            delegate: Rectangle {
                required property var modelData
                readonly property bool isCurrent: root.activeId === modelData.id
                readonly property bool isUserPreset: !modelData.isBuiltin
                height: 24
                implicitWidth: chipRow.implicitWidth + 14
                radius: root.pillRadius
                opacity: root.disabled ? 0.55 : 1.0
                color: isCurrent ? root.accentColor : (chipMouse.containsMouse ? root.chipHover : root.chipBg)
                border.color: isCurrent ? root.accentColor : (isUserPreset ? Theme.alpha(root.accentColor, 0.48) : root.chipBorder)
                border.width: (border.color === "transparent" || border.color.a === 0) ? 0 : 1

                Behavior on color { ColorAnimation { duration: Theme.animFast; easing.type: Theme.animColorEasing } }

                MouseArea {
                    id: chipMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: !root.disabled
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                    onEntered: root.hoveredDesc = modelData.name + ": " + (modelData.desc || "")
                    onExited: root.hoveredDesc = ""
                    onClicked: {
                        root.applyRequested(modelData.id);
                        root.interactionDone();
                    }
                }

                Row {
                    id: chipRow
                    anchors.centerIn: parent
                    spacing: 5

                    Rectangle {
                        visible: isUserPreset
                        width: 5
                        height: 5
                        radius: 2.5
                        anchors.verticalCenter: parent.verticalCenter
                        color: isCurrent ? root.onAccentColor : root.accentColor
                    }

                    Text {
                        text: root.fmt(modelData.name || modelData.id)
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: isCurrent ? Theme.fontWeightBold : Theme.fontWeightRegular
                        color: isCurrent ? root.onAccentColor : root.textPrimary
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Rectangle {
                        visible: isUserPreset && !root.disabled
                        width: 14
                        height: 14
                        radius: 7
                        anchors.verticalCenter: parent.verticalCenter
                        color: delBtnMouse.containsMouse
                            ? (isCurrent ? Theme.alpha(root.onAccentColor, 0.25) : Theme.error_overlay)
                            : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: "×"
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.pixelSize: 10
                            font.weight: Theme.fontWeightBold
                            color: delBtnMouse.containsMouse
                                ? (isCurrent ? root.onAccentColor : Theme.error)
                                : (isCurrent ? root.onAccentColor : root.textSecondary)
                        }

                        MouseArea {
                            id: delBtnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (mouse) => {
                                mouse.accepted = true;
                                root.deleteRequested(modelData.id);
                                root.interactionDone();
                            }
                        }
                    }
                }
            }
        }
    }
}
