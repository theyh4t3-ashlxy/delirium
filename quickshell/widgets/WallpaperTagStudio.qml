// WallpaperTagStudio.qml — custom wallpaper tag manager overlay
import QtQuick
import QtQuick.Layouts
import ".."
import "../controls"
import "../services"
import "../theme/confFormat.mjs" as ConfFmt

Rectangle {
    id: studioRoot

    property bool showOverlay: false
    property string editingWpTagId: ""
    property string newWpTagColor: ""
    property string editWpTagName: ""
    property string editWpTagColor: ""

    signal closeRequested()
    signal tagDeleted(string tagId)

    anchors.fill: parent
    z: 65
    visible: studioRoot.showOverlay
    radius: Theme.radiusMd
    color: Theme.alpha(Theme.background, 0.86)

    MouseArea {
        anchors.fill: parent
        onClicked: studioRoot.closeRequested()
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - 28, 490)
        height: Math.min(parent.height - 28, 440)
        radius: Theme.radiusLg
        color: Theme.surface
        border.color: Theme.primary
        border.width: 1

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "wallpaper custom tags"
                    font.family: Theme.fontDisplay
                    font.variableAxes: Theme.displayAxes
                    font.pixelSize: Theme.fontSizeMd
                    font.weight: Theme.fontWeightBold
                    color: Theme.on_surface
                    Layout.fillWidth: true
                }

                WallpaperChip {
                    label: "done"
                    chipHeight: 28
                    selected: true
                    onClicked: studioRoot.closeRequested()
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: createWpTagCol.implicitHeight + 18
                radius: Theme.radiusMd
                color: Theme.cardBg
                border.color: Theme.cardBorder
                border.width: 1

                ColumnLayout {
                    id: createWpTagCol
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            radius: Theme.radiusMd
                            color: Theme.widgetBg
                            border.color: newWpTagInput.activeFocus ? Theme.primary : Theme.widgetBorder
                            border.width: 1

                            TextInput {
                                id: newWpTagInput
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                verticalAlignment: TextInput.AlignVCenter
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.textPrimary
                                selectByMouse: true

                                Text {
                                    text: "new wallpaper tag (e.g. night, minimal, dual)..."
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.on_surface_disabled
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: !newWpTagInput.text && !newWpTagInput.inputMethodComposing
                                }

                                onAccepted: {
                                    if (newWpTagInput.text.trim() !== "" && Settings?.addWallpaperTag) {
                                        Settings.addWallpaperTag(newWpTagInput.text.trim(), studioRoot.newWpTagColor);
                                        newWpTagInput.text = "";
                                    }
                                }
                            }
                        }

                        WallpaperChip {
                            label: "+ add"
                            chipHeight: 32
                            selected: newWpTagInput.text.trim() !== ""
                            onClicked: {
                                if (newWpTagInput.text.trim() !== "" && Settings?.addWallpaperTag) {
                                    Settings.addWallpaperTag(newWpTagInput.text.trim(), studioRoot.newWpTagColor);
                                    newWpTagInput.text = "";
                                }
                            }
                        }
                    }

                    TagColorRow {
                        Layout.fillWidth: true
                        selectedColor: studioRoot.newWpTagColor
                        onColorPicked: (c) => studioRoot.newWpTagColor = c
                    }
                }
            }

            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 6
                boundsBehavior: Flickable.StopAtBounds
                model: Settings?.wallpaperCustomTags ?? []

                delegate: Rectangle {
                    id: wpTagRowCard
                    required property var modelData
                    readonly property bool isEditing: studioRoot.editingWpTagId === modelData.id
                    readonly property string normCol: ConfFmt.normalizeTagColor(modelData.color)
                    readonly property color tagAccent: normCol !== "" ? normCol : Theme.primary
                    width: parent ? parent.width : 440
                    implicitHeight: isEditing ? (wpEditCol.implicitHeight + 18) : 46
                    radius: Theme.radiusMd
                    color: Theme.cardBg
                    border.color: isEditing ? tagAccent : (normCol !== "" ? Theme.alpha(tagAccent, 0.45) : Theme.cardBorder)
                    border.width: 1

                    ColumnLayout {
                        id: wpEditCol
                        anchors.fill: parent
                        anchors.margins: 9
                        spacing: 7

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Rectangle {
                                Layout.preferredWidth: 12
                                Layout.preferredHeight: 12
                                radius: 6
                                color: wpTagRowCard.tagAccent
                            }

                            Text {
                                visible: !wpTagRowCard.isEditing
                                text: "#" + String(modelData.name || "").toLowerCase()
                                font.family: Theme.fontDisplay
                                font.pixelSize: Theme.fontSizeSm
                                font.weight: Theme.fontWeightBold
                                color: wpTagRowCard.normCol !== "" ? wpTagRowCard.tagAccent : Theme.textPrimary
                                Layout.fillWidth: true
                            }

                            Rectangle {
                                visible: wpTagRowCard.isEditing
                                Layout.fillWidth: true
                                height: 26
                                radius: Theme.radiusSm
                                color: Theme.widgetBg
                                border.color: Theme.primary
                                border.width: 1

                                TextInput {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    verticalAlignment: TextInput.AlignVCenter
                                    font.family: Theme.fontDisplay
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.textPrimary
                                    text: studioRoot.editWpTagName
                                    onTextEdited: studioRoot.editWpTagName = text
                                    onAccepted: {
                                        if (Settings?.updateWallpaperTag) Settings.updateWallpaperTag(modelData.id, studioRoot.editWpTagName, studioRoot.editWpTagColor);
                                        studioRoot.editingWpTagId = "";
                                    }
                                }
                            }

                            Text {
                                visible: !wpTagRowCard.isEditing
                                text: (modelData.wallpapers ? modelData.wallpapers.length : 0) + " items"
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.textSecondary
                            }

                            WallpaperChip {
                                label: wpTagRowCard.isEditing ? "save" : "edit"
                                chipHeight: 24
                                selected: wpTagRowCard.isEditing
                                onClicked: {
                                    if (wpTagRowCard.isEditing) {
                                        if (Settings?.updateWallpaperTag) Settings.updateWallpaperTag(modelData.id, studioRoot.editWpTagName, studioRoot.editWpTagColor);
                                        studioRoot.editingWpTagId = "";
                                    } else {
                                        studioRoot.editingWpTagId = modelData.id;
                                        studioRoot.editWpTagName = modelData.name || "";
                                        studioRoot.editWpTagColor = wpTagRowCard.normCol;
                                    }
                                }
                            }

                            IconButton {
                                icon: Theme.iconTrash
                                iconSize: Theme.fontSizeXs
                                tooltip: "delete tag"
                                onClicked: {
                                    if (studioRoot.editingWpTagId === modelData.id) studioRoot.editingWpTagId = "";
                                    studioRoot.tagDeleted(modelData.id);
                                    if (Settings?.removeWallpaperTag) Settings.removeWallpaperTag(modelData.id);
                                }
                            }
                        }

                        TagColorRow {
                            visible: wpTagRowCard.isEditing
                            Layout.fillWidth: true
                            selectedColor: studioRoot.editWpTagColor
                            onColorPicked: (c) => studioRoot.editWpTagColor = c
                        }
                    }
                }
            }
        }
    }
}
