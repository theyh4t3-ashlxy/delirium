// WallpaperCard.qml — thumbnail tile used by local, online, and live WallpaperBrowser grids
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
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

    ClippingRectangle {
        id: innerCard
        readonly property bool cardHovered: cardHover.hovered
        readonly property bool isSharp: Theme.widgetRadius === 0
        readonly property int cardRadius: isSharp ? 0 : Math.max(Theme.radiusMd, 12)

        anchors.fill: parent
        anchors.margins: 5
        color: Theme.tonalSurface(2)
        radius: cardRadius
        scale: cardMouse.pressed ? 0.975 : (cardHovered ? 1.015 : 1.0)
        border.color: cardRoot.isSelected ? Theme.primary : (cardHovered ? Theme.alpha(Theme.primary, 0.72) : (Theme.isOutlined ? Theme.cardBorder : "transparent"))
        border.width: cardRoot.isSelected ? 2 : ((cardHovered || Theme.isOutlined) ? 1 : 0)

        transform: Translate {
            y: innerCard.cardHovered && !cardMouse.pressed ? -2 : 0
            Behavior on y { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        }

        // HoverHandler tracks pointer across child action buttons too so hover never flickers
        HoverHandler {
            id: cardHover
        }

        Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

        Image {
            id: cardImg
            anchors.fill: parent
            source: WpHelpers.toMediaUrl(cardRoot.thumbUrl)
            sourceSize: Qt.size(280, 180)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            opacity: status === Image.Ready ? 1.0 : 0.0
            scale: innerCard.cardHovered ? 1.05 : 1.0

            Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
            Behavior on scale { NumberAnimation { duration: Theme.spatialDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialDefault } }
        }

        Rectangle {
            anchors.fill: parent
            visible: cardImg.status !== Image.Ready
            color: Theme.tonalSurface(2)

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
            height: 48
            z: 1
            gradient: Gradient {
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 1.0; color: Theme.alpha(Theme.surface_container_lowest, 0.90) }
            }
        }

        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.margins: 8
            height: 20
            width: bText.implicitWidth + 12
            radius: innerCard.isSharp ? 0 : Math.min(10, Math.max(4, Theme.innerRadius(innerCard.cardRadius, 6)))
            color: Theme.alpha(Theme.surface_container_lowest, 0.80)
            border.color: Theme.isOutlined ? Theme.widgetBorder : "transparent"
            border.width: Theme.isOutlined ? 1 : 0
            visible: cardRoot.badgeText !== ""
            z: 2

            Text {
                id: bText
                anchors.centerIn: parent
                text: cardRoot.badgeText.toLowerCase()
                textFormat: Text.PlainText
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
                radius: innerCard.isSharp ? 0 : 10
                color: cardRoot.tagAccent ? Theme.primary : Theme.alpha(Theme.surface_container_lowest, 0.80)
                border.color: (!cardRoot.tagAccent && Theme.isOutlined) ? Theme.widgetBorder : "transparent"
                border.width: (!cardRoot.tagAccent && Theme.isOutlined) ? 1 : 0
                visible: cardRoot.tagText !== ""

                Text {
                    id: tText
                    anchors.centerIn: parent
                    text: cardRoot.tagText.toLowerCase()
                    textFormat: Text.PlainText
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
                radius: innerCard.isSharp ? 0 : 10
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
                    readonly property color onTCol: ((0.2126 * tCol.r) + (0.7152 * tCol.g) + (0.0722 * tCol.b)) > 0.5 ? "#101214" : "#f5f5f7"
                    height: 18
                    width: wpTagBadgeRow.implicitWidth + 10
                    radius: innerCard.isSharp ? 0 : 9
                    color: hasColor ? Theme.alpha(tCol, 0.86) : Theme.alpha(Theme.surface_container_lowest, 0.84)
                    border.color: Theme.isOutlined ? tCol : "transparent"
                    border.width: Theme.isOutlined ? 1 : 0

                    Row {
                        id: wpTagBadgeRow
                        anchors.centerIn: parent
                        spacing: 3
                        Text {
                            text: String(modelData?.name || "").toLowerCase()
                            textFormat: Text.PlainText
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.pixelSize: 9
                            font.weight: Theme.monoWeightBold
                            color: hasColor ? onTCol : Theme.on_surface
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
                textFormat: Text.PlainText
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
                Layout.preferredWidth: 24
                Layout.preferredHeight: 24
                radius: innerCard.isSharp ? 0 : 12
                scale: favMouse.pressed ? 0.90 : (favMouse.containsMouse ? 1.08 : 1.0)
                color: favMouse.containsMouse || cardRoot.isFavorite ? Theme.alpha(Theme.error, 0.90) : Theme.alpha(Theme.surface_container_lowest, 0.82)
                border.color: (cardRoot.isFavorite || favMouse.containsMouse) ? Theme.error : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                border.width: (cardRoot.isFavorite || favMouse.containsMouse || Theme.isOutlined) ? 1 : 0
                visible: cardRoot.allowFavorite && (innerCard.cardHovered || cardRoot.isFavorite)

                Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                Text {
                    anchors.centerIn: parent
                    text: Theme.iconHeart
                    font.family: Theme.fontIcon
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: Theme.fontSizeXs
                    color: favMouse.containsMouse || cardRoot.isFavorite ? Theme.on_error : Theme.on_surface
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
                Layout.preferredWidth: 24
                Layout.preferredHeight: 24
                radius: innerCard.isSharp ? 0 : 12
                readonly property bool hasTags: Array.isArray(cardRoot.customTags) && cardRoot.customTags.length > 0
                readonly property color firstTagCol: hasTags ? (cardRoot.customTags[0].color || Theme.primary) : Theme.primary
                readonly property color onFirstTagCol: ((0.2126 * firstTagCol.r) + (0.7152 * firstTagCol.g) + (0.0722 * firstTagCol.b)) > 0.5 ? "#101214" : "#f5f5f7"
                scale: wpTagBtnMouse.pressed ? 0.90 : (wpTagBtnMouse.containsMouse ? 1.08 : 1.0)
                color: wpTagBtnMouse.containsMouse ? Theme.primary : (hasTags ? Theme.alpha(firstTagCol, 0.88) : Theme.alpha(Theme.surface_container_lowest, 0.82))
                border.color: hasTags ? firstTagCol : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                border.width: (hasTags || Theme.isOutlined) ? 1 : 0
                visible: cardRoot.allowTag && (innerCard.cardHovered || hasTags)

                Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                Text {
                    anchors.centerIn: parent
                    text: "#"
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Theme.monoWeightBold
                    color: wpTagBtnMouse.containsMouse ? Theme.on_primary : (parent.hasTags ? parent.onFirstTagCol : Theme.on_surface)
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
                Layout.preferredWidth: 24
                Layout.preferredHeight: 24
                radius: innerCard.isSharp ? 0 : 12
                scale: infoMouse.pressed ? 0.90 : (infoMouse.containsMouse ? 1.08 : 1.0)
                color: infoMouse.containsMouse ? Theme.primary : Theme.alpha(Theme.surface_container_lowest, 0.82)
                border.color: Theme.isOutlined ? Theme.widgetBorder : "transparent"
                border.width: Theme.isOutlined ? 1 : 0
                visible: cardRoot.allowDetails && innerCard.cardHovered

                Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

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
                Layout.preferredWidth: 24
                Layout.preferredHeight: 24
                radius: innerCard.isSharp ? 0 : 12
                scale: dlMouse.pressed ? 0.90 : (dlMouse.containsMouse ? 1.08 : 1.0)
                color: dlMouse.containsMouse ? Theme.primary : Theme.alpha(Theme.surface_container_lowest, 0.82)
                border.color: Theme.isOutlined ? Theme.widgetBorder : "transparent"
                border.width: Theme.isOutlined ? 1 : 0
                visible: cardRoot.allowDownload

                Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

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
