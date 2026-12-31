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

    readonly property bool isSharp: Theme.widgetRadius === 0
    readonly property int cardRadius: isSharp ? 0 : Math.max(Theme.radiusLg, 20)

    anchors.fill: parent
    anchors.margins: -Theme.popupPadding
    z: 65
    visible: opacity > 0.01
    opacity: studioRoot.showOverlay ? 1.0 : 0.0
    radius: Theme.popupRadius <= 0 ? 0 : Theme.popupRadius
    color: Theme.alpha(Theme.scrim, Theme.isLightMode ? 0.36 : 0.68)

    Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

    MouseArea {
        anchors.fill: parent
        enabled: studioRoot.showOverlay
        onClicked: studioRoot.closeRequested()
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - 28, 490)
        height: Math.min(parent.height - 28, 440)
        radius: studioRoot.cardRadius
        color: Theme.tonalSurface(1)
        border.color: Theme.isOutlined ? Theme.primary : "transparent"
        border.width: Theme.isOutlined ? 1 : 0
        scale: studioRoot.showOverlay ? 1.0 : 0.94

        transform: Translate {
            y: studioRoot.showOverlay ? 0 : 12
            Behavior on y { NumberAnimation { duration: Theme.spatialDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialDefault } }
        }

        Behavior on scale { NumberAnimation { duration: Theme.spatialDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialDefault } }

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
                implicitHeight: createWpTagCol.implicitHeight + 20
                radius: studioRoot.isSharp ? 0 : Math.max(6, Theme.innerRadius(studioRoot.cardRadius, 10))
                color: Theme.tonalSurface(2)
                border.color: Theme.isOutlined ? Theme.cardBorder : "transparent"
                border.width: Theme.isOutlined ? 1 : 0

                ColumnLayout {
                    id: createWpTagCol
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 34
                            radius: studioRoot.isSharp ? 0 : 17
                            color: newWpTagInput.activeFocus ? Theme.tonalSurface(4) : Theme.tonalSurface(3)
                            border.color: newWpTagInput.activeFocus ? Theme.primary : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                            border.width: newWpTagInput.activeFocus ? 2 : (Theme.isOutlined ? 1 : 0)

                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                            Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                            TextInput {
                                id: newWpTagInput
                                anchors.fill: parent
                                anchors.leftMargin: studioRoot.isSharp ? 10 : 14
                                anchors.rightMargin: studioRoot.isSharp ? 10 : 14
                                verticalAlignment: TextInput.AlignVCenter
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.textPrimary
                                selectByMouse: true
                                clip: true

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

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ListView {
                    id: wpTagList
                    anchors.fill: parent
                    anchors.rightMargin: contentHeight > height ? 8 : 0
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
                        width: wpTagList.width
                    implicitHeight: isEditing ? (wpEditCol.implicitHeight + 18) : 46
                    radius: studioRoot.isSharp ? 0 : Math.max(6, Theme.innerRadius(studioRoot.cardRadius, 10))
                    color: isEditing ? Theme.tonalSurface(3) : Theme.tonalSurface(2)
                    border.color: isEditing ? tagAccent : (normCol !== "" ? Theme.alpha(tagAccent, 0.42) : (Theme.isOutlined ? Theme.cardBorder : "transparent"))
                    border.width: (isEditing || normCol !== "" || Theme.isOutlined) ? 1 : 0

                    Behavior on implicitHeight { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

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
                                radius: studioRoot.isSharp ? 0 : 6
                                color: wpTagRowCard.tagAccent
                            }

                            Text {
                                visible: !wpTagRowCard.isEditing
                                text: "#" + String(modelData.name || "").toLowerCase()
                                textFormat: Text.PlainText
                                font.family: Theme.fontDisplay
                                font.variableAxes: Theme.displayAxes
                                font.pixelSize: Theme.fontSizeSm
                                font.weight: Theme.fontWeightBold
                                color: wpTagRowCard.normCol !== "" ? wpTagRowCard.tagAccent : Theme.textPrimary
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            Rectangle {
                                visible: wpTagRowCard.isEditing
                                Layout.fillWidth: true
                                height: 28
                                radius: studioRoot.isSharp ? 0 : 14
                                color: Theme.tonalSurface(4)
                                border.color: Theme.primary
                                border.width: 1

                                TextInput {
                                    anchors.fill: parent
                                    anchors.leftMargin: studioRoot.isSharp ? 8 : 12
                                    anchors.rightMargin: studioRoot.isSharp ? 8 : 12
                                    verticalAlignment: TextInput.AlignVCenter
                                    font.family: Theme.fontDisplay
                                    font.variableAxes: Theme.displayAxes
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.textPrimary
                                    clip: true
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

                TabScrollTrack {
                    target: wpTagList
                    anchors.right: parent.right
                    rightInset: 0
                    verticalInset: 2
                }
            }
        }
    }
}
