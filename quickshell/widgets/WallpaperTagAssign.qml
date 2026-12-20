// WallpaperTagAssign.qml — per-wallpaper tag assignment overlay
import QtQuick
import QtQuick.Layouts
import ".."
import "../services"
import "../theme/confFormat.mjs" as ConfFmt

Rectangle {
    id: assignRoot

    property var target: null

    signal closeRequested()
    signal manageRequested()

    anchors.fill: parent
    z: 70
    visible: assignRoot.target !== null && Boolean(assignRoot.target?.key)
    radius: Theme.radiusMd
    color: Theme.alpha(Theme.background, 0.86)

    MouseArea {
        anchors.fill: parent
        onClicked: assignRoot.closeRequested()
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - 40, 390)
        height: Math.min(parent.height - 40, 360)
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

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Text {
                        text: "assign custom tags"
                        font.family: Theme.fontDisplay
                        font.pixelSize: Theme.fontSizeMd
                        font.weight: Theme.fontWeightBold
                        color: Theme.on_surface
                    }
                    Text {
                        text: String(assignRoot.target?.label || "").toLowerCase()
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.on_surface_variant
                        elide: Text.ElideMiddle
                        Layout.fillWidth: true
                    }
                }

                WallpaperChip {
                    label: "manage"
                    chipHeight: 26
                    inactiveBg: Theme.widgetBg
                    onClicked: assignRoot.manageRequested()
                }

                WallpaperChip {
                    label: "done"
                    chipHeight: 26
                    selected: true
                    onClicked: assignRoot.closeRequested()
                }
            }

            Text {
                visible: (Settings?.wallpaperCustomTags ?? []).length === 0
                text: "no custom wallpaper tags yet — click manage to create one"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeXs
                color: Theme.on_surface_variant
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }

            ListView {
                visible: (Settings?.wallpaperCustomTags ?? []).length > 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 6
                model: Settings?.wallpaperCustomTags ?? []

                delegate: Rectangle {
                    required property var modelData
                    readonly property string wpKey: assignRoot.target?.key || ""
                    readonly property bool isAssigned: wpKey !== "" && Array.isArray(modelData?.wallpapers) && modelData.wallpapers.indexOf(wpKey) !== -1
                    readonly property string normCol: ConfFmt.normalizeTagColor(modelData?.color)
                    readonly property color tagCol: normCol !== "" ? normCol : Theme.primary
                    width: parent ? parent.width : 360
                    height: 36
                    radius: Theme.radiusMd
                    color: isAssigned ? Theme.alpha(tagCol, 0.16) : Theme.widgetBg
                    border.color: isAssigned ? Theme.alpha(tagCol, 0.6) : Theme.widgetBorder
                    border.width: 1

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 8

                        Rectangle {
                            Layout.preferredWidth: 10
                            Layout.preferredHeight: 10
                            radius: 5
                            color: tagCol
                        }

                        Text {
                            text: "#" + String(modelData?.name || "").toLowerCase()
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: isAssigned ? Theme.fontWeightBold : Theme.fontWeightMedium
                            color: isAssigned ? tagCol : Theme.on_surface
                            Layout.fillWidth: true
                        }

                        Rectangle {
                            Layout.preferredWidth: 18
                            Layout.preferredHeight: 18
                            radius: Theme.radiusSm
                            color: isAssigned ? tagCol : "transparent"
                            border.color: isAssigned ? tagCol : Theme.widgetBorder
                            border.width: 1

                            Text {
                                anchors.centerIn: parent
                                visible: isAssigned
                                text: Theme.iconCheck
                                font.family: Theme.fontIcon
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.on_primary
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (Settings?.toggleWallpaperInTag && wpKey !== "") {
                                Settings.toggleWallpaperInTag(modelData.id, wpKey);
                            }
                        }
                    }
                }
            }
        }
    }
}
