// WallpaperCard.qml — thumbnail tile used by local, online, and live WallpaperBrowser grids
import QtQuick
import QtQuick.Layouts
import ".."
import "../controls"
import "wallpaperHelpers.mjs" as WpHelpers

Rectangle {
    id: cardRoot
    property string thumbUrl: ""
    property string titleText: ""
    property string badgeText: ""
    property string tagText: ""
    property bool tagAccent: false
    property bool isSelected: false
    property bool isSavedLocal: false
    property bool allowDownload: false
    property bool allowDetails: false
    property bool allowFavorite: false
    property bool allowTag: false
    property bool isFavorite: false
    property var colorsPreview: []
    property var customTags: []
    signal applyRequested()
    signal downloadRequested()
    signal detailsRequested()
    signal favoriteRequested()
    signal tagRequested()

    color: "transparent"

    Rectangle {
        id: innerCard
        anchors.fill: parent
        anchors.margins: 4
        color: Theme.cardBg
        radius: Theme.radiusMd
        clip: true
        border.color: cardRoot.isSelected ? Theme.primary : (cardHovered ? Theme.primary : Theme.cardBorder)
        border.width: cardRoot.isSelected ? 2 : 1

        readonly property bool cardHovered: cardHover.hovered

        // HoverHandler tracks pointer across child action buttons too so hover never flickers
        HoverHandler {
            id: cardHover
        }

        Behavior on border.color { ColorAnimation { duration: Theme.animFast; easing.type: Theme.animColorEasing } }

        Image {
            id: cardImg
            anchors.fill: parent
            source: WpHelpers.toMediaUrl(cardRoot.thumbUrl)
            sourceSize: Qt.size(280, 180)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            opacity: status === Image.Ready ? 1.0 : 0.0
            scale: innerCard.cardHovered ? 1.04 : 1.0

            Behavior on opacity { NumberAnimation { duration: Theme.animFast; easing.type: Theme.animEasing } }
            Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Theme.animEasing } }
        }

        Rectangle {
            anchors.fill: parent
            visible: cardImg.status !== Image.Ready
            color: Theme.surface_container_high

            Text {
                anchors.centerIn: parent
                text: cardImg.status === Image.Error ? Theme.iconClose : Theme.iconWallpaper
                font.family: Theme.fontIcon
                font.variableAxes: Theme.iconAxes
                font.pixelSize: Theme.fontSizeLg
                color: Theme.on_surface_disabled
            }
        }

        Rectangle {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 40
            z: 1
            gradient: Gradient {
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 1.0; color: Theme.alpha(Theme.surface, 0.90) }
            }
        }

        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.margins: 8
            height: 20
            width: bText.implicitWidth + 12
            radius: Theme.radiusPill
            color: Theme.alpha(Theme.surface, 0.82)
            border.color: Theme.widgetBorder
            border.width: 1
            visible: cardRoot.badgeText !== ""
            z: 2

            Text {
                id: bText
                anchors.centerIn: parent
                text: cardRoot.badgeText.toLowerCase()
                font.family: Theme.fontFamily
                font.variableAxes: Theme.sansAxes
                font.pixelSize: Theme.fontSizeXs
                font.weight: Theme.fontWeightMedium
                color: Theme.on_surface
            }
        }

        Row {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 8
            spacing: 6
            z: 2

            Rectangle {
                height: 20
                width: tText.implicitWidth + 12
                radius: Theme.radiusPill
                color: cardRoot.tagAccent ? Theme.primary : Theme.alpha(Theme.surface, 0.82)
                border.color: cardRoot.tagAccent ? "transparent" : Theme.widgetBorder
                border.width: 1
                visible: cardRoot.tagText !== ""

                Text {
                    id: tText
                    anchors.centerIn: parent
                    text: cardRoot.tagText.toLowerCase()
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Theme.monoWeightBold
                    color: cardRoot.tagAccent ? Theme.on_primary : Theme.on_surface_variant
                }
            }

            Rectangle {
                height: 20
                width: 20
                radius: Theme.radiusPill
                color: cardRoot.isSelected ? Theme.primary : Theme.secondary
                visible: cardRoot.isSelected || cardRoot.isSavedLocal

                Text {
                    anchors.centerIn: parent
                    text: Theme.iconCheck
                    font.family: Theme.fontIcon
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: Theme.fontSizeXs
                    color: cardRoot.isSelected ? Theme.on_primary : Theme.on_secondary
                }
            }
        }

        MouseArea {
            id: cardMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: (mouse) => {
                if (mouse.button === Qt.RightButton && cardRoot.allowDetails) {
                    cardRoot.detailsRequested();
                } else if (mouse.button === Qt.RightButton && cardRoot.allowTag) {
                    cardRoot.tagRequested();
                } else {
                    cardRoot.applyRequested();
                }
            }
        }

        Row {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.topMargin: (cardRoot.badgeText !== "" ? 32 : 8)
            anchors.leftMargin: 8
            spacing: 4
            z: 2
            visible: Array.isArray(cardRoot.customTags) && cardRoot.customTags.length > 0

            Repeater {
                model: Array.isArray(cardRoot.customTags) ? cardRoot.customTags.slice(0, 2) : []
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool hasColor: Boolean(modelData?.color && modelData.color !== "")
                    readonly property color tCol: hasColor ? modelData.color : Theme.primary
                    height: 18
                    width: wpTagBadgeRow.implicitWidth + 10
                    radius: Theme.radiusPill
                    color: hasColor ? Theme.alpha(tCol, 0.85) : Theme.alpha(Theme.surface, 0.86)
                    border.color: tCol
                    border.width: 1

                    Row {
                        id: wpTagBadgeRow
                        anchors.centerIn: parent
                        spacing: 3
                        Text {
                            text: String(modelData?.name || "").toLowerCase()
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.pixelSize: 9
                            font.weight: Theme.monoWeightBold
                            color: hasColor ? "#101214" : Theme.on_surface
                        }
                    }
                }
            }
        }

        RowLayout {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 8
            spacing: 4
            z: 3

            Text {
                Layout.fillWidth: true
                text: (cardRoot.titleText !== "" ? cardRoot.titleText : "click to set").toLowerCase()
                font.family: Theme.fontFamily
                font.variableAxes: Theme.sansAxes
                font.pixelSize: Theme.fontSizeXs
                font.weight: Theme.fontWeightMedium
                color: Theme.on_surface
                elide: Text.ElideRight
            }

            // subtle wallhaven palette preview dots
            Row {
                spacing: 2
                visible: Array.isArray(cardRoot.colorsPreview) && cardRoot.colorsPreview.length > 0 && !innerCard.cardHovered

                Repeater {
                    model: Array.isArray(cardRoot.colorsPreview) ? cardRoot.colorsPreview.slice(0, 4) : []
                    delegate: Rectangle {
                        required property string modelData
                        width: 7
                        height: 7
                        radius: Theme.radiusPill
                        color: modelData
                        border.color: Theme.alpha("#000000", 0.35)
                        border.width: 1
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 22
                Layout.preferredHeight: 22
                radius: Theme.radiusPill
                color: favMouse.containsMouse || cardRoot.isFavorite ? Theme.alpha(Theme.error, 0.85) : Theme.alpha(Theme.surface, 0.82)
                border.color: cardRoot.isFavorite ? Theme.error : Theme.widgetBorder
                border.width: 1
                visible: cardRoot.allowFavorite && (innerCard.cardHovered || cardRoot.isFavorite)

                Text {
                    anchors.centerIn: parent
                    text: Theme.iconHeart
                    font.family: Theme.fontIcon
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: Theme.fontSizeXs
                    color: favMouse.containsMouse || cardRoot.isFavorite ? Theme.on_primary : Theme.on_surface
                }

                MouseArea {
                    id: favMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: cardRoot.favoriteRequested()
                }

                CustomTooltip {
                    anchorItem: parent
                    active: favMouse.containsMouse
                    text: cardRoot.isFavorite ? "remove bookmark" : "bookmark wallpaper"
                }
            }

            Rectangle {
                Layout.preferredWidth: 22
                Layout.preferredHeight: 22
                radius: Theme.radiusPill
                readonly property bool hasTags: Array.isArray(cardRoot.customTags) && cardRoot.customTags.length > 0
                color: wpTagBtnMouse.containsMouse ? Theme.primary : (hasTags ? Theme.alpha(cardRoot.customTags[0].color || Theme.primary, 0.85) : Theme.alpha(Theme.surface, 0.82))
                border.color: hasTags ? (cardRoot.customTags[0].color || Theme.primary) : Theme.widgetBorder
                border.width: 1
                visible: cardRoot.allowTag && (innerCard.cardHovered || hasTags)

                Text {
                    anchors.centerIn: parent
                    text: "#"
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Theme.monoWeightBold
                    color: (wpTagBtnMouse.containsMouse || parent.hasTags) ? Theme.on_primary : Theme.on_surface
                }

                MouseArea {
                    id: wpTagBtnMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: cardRoot.tagRequested()
                }

                CustomTooltip {
                    anchorItem: parent
                    active: wpTagBtnMouse.containsMouse
                    text: "assign custom tags"
                }
            }

            Rectangle {
                Layout.preferredWidth: 22
                Layout.preferredHeight: 22
                radius: Theme.radiusPill
                color: infoMouse.containsMouse ? Theme.primary : Theme.alpha(Theme.surface, 0.82)
                border.color: Theme.widgetBorder
                border.width: 1
                visible: cardRoot.allowDetails && innerCard.cardHovered

                Text {
                    anchors.centerIn: parent
                    text: Theme.iconEye
                    font.family: Theme.fontIcon
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: Theme.fontSizeXs
                    color: infoMouse.containsMouse ? Theme.on_primary : Theme.on_surface
                }

                MouseArea {
                    id: infoMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: cardRoot.detailsRequested()
                }

                CustomTooltip {
                    anchorItem: parent
                    active: infoMouse.containsMouse
                    text: "details, palette & similar"
                }
            }

            Rectangle {
                Layout.preferredWidth: 22
                Layout.preferredHeight: 22
                radius: Theme.radiusPill
                color: dlMouse.containsMouse ? Theme.primary : Theme.alpha(Theme.surface, 0.82)
                border.color: Theme.widgetBorder
                border.width: 1
                visible: cardRoot.allowDownload

                Text {
                    anchors.centerIn: parent
                    text: Theme.iconDownload
                    font.family: Theme.fontIcon
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: Theme.fontSizeXs
                    color: dlMouse.containsMouse ? Theme.on_primary : Theme.on_surface
                }

                MouseArea {
                    id: dlMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: cardRoot.downloadRequested()
                }

                CustomTooltip {
                    anchorItem: parent
                    active: dlMouse.containsMouse
                    text: "download to library"
                }
            }
        }
    }
}
