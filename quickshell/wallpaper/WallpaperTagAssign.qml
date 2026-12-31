// WallpaperTagAssign.qml — per-wallpaper tag assignment overlay
import QtQuick
import QtQuick.Layouts
import ".."
import "../controls"
import "../services"
import "../theme/confFormat.mjs" as ConfFmt

Rectangle {
    id: assignRoot

    property var target: null

    signal closeRequested()
    signal manageRequested()

    readonly property bool isOpen: assignRoot.target !== null && Boolean(assignRoot.target?.key)
    readonly property bool isSharp: Theme.widgetRadius === 0
    readonly property int cardRadius: isSharp ? 0 : Math.max(Theme.radiusLg, 20)

    anchors.fill: parent
    anchors.margins: -Theme.popupPadding
    z: 70
    visible: opacity > 0.01
    opacity: isOpen ? 1.0 : 0.0
    radius: Theme.popupRadius <= 0 ? 0 : Theme.popupRadius
    color: Theme.alpha(Theme.scrim, Theme.isLightMode ? 0.36 : 0.68)

    Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

    MouseArea {
        anchors.fill: parent
        enabled: assignRoot.isOpen
        onClicked: assignRoot.closeRequested()
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - 40, 390)
        height: Math.min(parent.height - 40, 360)
        radius: assignRoot.cardRadius
        color: Theme.tonalSurface(1)
        border.color: Theme.isOutlined ? Theme.primary : "transparent"
        border.width: Theme.isOutlined ? 1 : 0
        scale: assignRoot.isOpen ? 1.0 : 0.94

        transform: Translate {
            y: assignRoot.isOpen ? 0 : 12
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
                        textFormat: Text.PlainText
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

            Item {
                visible: (Settings?.wallpaperCustomTags ?? []).length > 0
                Layout.fillWidth: true
                Layout.fillHeight: true

                ListView {
                    id: assignTagList
                    anchors.fill: parent
                    anchors.rightMargin: contentHeight > height ? 8 : 0
                    clip: true
                    spacing: 6
                    boundsBehavior: Flickable.StopAtBounds
                    model: Settings?.wallpaperCustomTags ?? []

                    delegate: Rectangle {
                        required property var modelData
                        readonly property string wpKey: assignRoot.target?.key || ""
                        readonly property bool isAssigned: wpKey !== "" && Array.isArray(modelData?.wallpapers) && modelData.wallpapers.indexOf(wpKey) !== -1
                        readonly property string normCol: ConfFmt.normalizeTagColor(modelData?.color)
                        readonly property color tagCol: normCol !== "" ? normCol : Theme.primary
                        readonly property color onTagCol: ((0.2126 * tagCol.r) + (0.7152 * tagCol.g) + (0.0722 * tagCol.b)) > 0.5 ? "#101214" : "#f5f5f7"
                        width: assignTagList.width
                        height: 38
                        radius: assignRoot.isSharp ? 0 : Math.min(19, Math.max(6, Theme.innerRadius(assignRoot.cardRadius, 12)))
                        color: isAssigned ? Theme.alpha(tagCol, 0.16) : (rowMa.containsMouse ? Theme.tonalSurface(3) : Theme.tonalSurface(2))
                        border.color: isAssigned ? Theme.alpha(tagCol, 0.65) : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                        border.width: (isAssigned || Theme.isOutlined) ? 1 : 0

                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 8

                            Rectangle {
                                Layout.preferredWidth: 10
                                Layout.preferredHeight: 10
                                radius: assignRoot.isSharp ? 0 : 5
                                color: tagCol
                            }

                            Text {
                                text: "#" + String(modelData?.name || "").toLowerCase()
                                textFormat: Text.PlainText
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: isAssigned ? Theme.fontWeightBold : Theme.fontWeightMedium
                                color: isAssigned ? tagCol : Theme.on_surface
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            Rectangle {
                                Layout.preferredWidth: 18
                                Layout.preferredHeight: 18
                                radius: assignRoot.isSharp ? 0 : (isAssigned ? 9 : 5)
                                color: isAssigned ? tagCol : Theme.tonalSurface(4)
                                border.color: isAssigned ? tagCol : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                                border.width: (isAssigned || Theme.isOutlined) ? 1 : 0

                                Text {
                                    anchors.centerIn: parent
                                    visible: isAssigned
                                    text: Theme.iconCheck
                                    font.family: Theme.fontIcon
                                    font.variableAxes: Theme.iconAxes
                                    font.pixelSize: Theme.fontSizeXs
                                    color: onTagCol
                                }
                            }
                        }

                        MouseArea {
                            id: rowMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (Settings?.toggleWallpaperInTag && wpKey !== "") {
                                    Settings.toggleWallpaperInTag(modelData.id, wpKey);
                                }
                            }
                        }
                    }
                }

                TabScrollTrack {
                    target: assignTagList
                    anchors.right: parent.right
                    rightInset: 0
                    verticalInset: 2
                }
            }
        }
    }
}
