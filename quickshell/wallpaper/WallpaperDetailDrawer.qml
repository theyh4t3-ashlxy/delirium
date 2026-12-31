// WallpaperDetailDrawer.qml — local & Wallhaven wallpaper details, palette, tags, and similar overlay
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import ".."
import "../controls"
import "../services"

Rectangle {
    id: drawerRoot

    property var selectedDetailItem: null
    property var detailMeta: ({})
    property bool isFavorite: false
    property bool isSavedLocal: false

    signal closeRequested()
    signal favoriteToggled(var item)
    signal copyColorHexRequested(string hexStr)
    signal copyTextRequested(string value, string label)
    signal statusMessage(string msg)
    signal searchTagRequested(string tag)
    signal findSimilarRequested(string simQuery)
    signal tagAssignRequested(var item, bool isOnline)
    signal downloadRequested(var urls)

    readonly property bool isOpen: drawerRoot.selectedDetailItem !== null && Boolean(drawerRoot.selectedDetailItem?.id)
    readonly property bool isSharp: Theme.widgetRadius === 0
    readonly property int cardRadius: isSharp ? 0 : Math.max(Theme.radiusLg, 20)

    anchors.fill: parent
    anchors.margins: -Theme.popupPadding
    z: 60
    visible: opacity > 0.01
    opacity: isOpen ? 1.0 : 0.0
    radius: Theme.popupRadius <= 0 ? 0 : Theme.popupRadius
    color: Theme.alpha(Theme.scrim, Theme.isLightMode ? 0.36 : 0.68)

    Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

    MouseArea {
        anchors.fill: parent
        enabled: drawerRoot.isOpen
        onClicked: drawerRoot.closeRequested()
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - 28, 610)
        height: Math.min(parent.height - 28, 495)
        radius: drawerRoot.cardRadius
        color: Theme.tonalSurface(1)
        border.color: Theme.isOutlined ? Theme.primary : Theme.alpha(Theme.primary, 0.22)
        border.width: Theme.isOutlined ? 1 : 0
        scale: drawerRoot.isOpen ? 1.0 : 0.94

        transform: Translate {
            y: drawerRoot.isOpen ? 0 : 14
            Behavior on y { NumberAnimation { duration: Theme.spatialDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialDefault } }
        }

        Behavior on scale { NumberAnimation { duration: Theme.spatialDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialDefault } }

        MouseArea {
            anchors.fill: parent
            // catch clicks inside card so scrim doesn't dismiss
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: drawerRoot.isSharp ? 0 : 16
                    color: Theme.primary_overlay

                    Text {
                        anchors.centerIn: parent
                        text: drawerRoot.selectedDetailItem?.isLocal ? Theme.iconWallpaper : Theme.iconGlobe
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.fontSizeSm
                        color: Theme.primary
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: drawerRoot.selectedDetailItem?.isLocal
                            ? String(drawerRoot.selectedDetailItem?.id ?? "wallpaper").toLowerCase()
                            : ("wallhaven #" + (drawerRoot.selectedDetailItem?.id ?? ""))
                        textFormat: Text.PlainText
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeMd
                        font.weight: Theme.monoWeightBold
                        color: Theme.on_surface
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Text {
                        text: {
                            if (drawerRoot.selectedDetailItem?.isLocal) {
                                return (drawerRoot.detailMeta?.category || "local") + " • " + (drawerRoot.selectedDetailItem?.resolution || "img") + " • " + (drawerRoot.selectedDetailItem?.path || "");
                            }
                            if (drawerRoot.detailMeta?.loading) return "fetching full metadata, palette & tags...";
                            if (drawerRoot.detailMeta?.error) return drawerRoot.detailMeta.error;
                            let parts = [];
                            if (drawerRoot.selectedDetailItem?.resolution) parts.push(drawerRoot.selectedDetailItem.resolution);
                            if (drawerRoot.detailMeta?.fileSize) parts.push(drawerRoot.detailMeta.fileSize);
                            if (drawerRoot.detailMeta?.category) parts.push(drawerRoot.detailMeta.category);
                            if (drawerRoot.detailMeta?.purity) parts.push(drawerRoot.detailMeta.purity);
                            if (drawerRoot.detailMeta?.uploader) parts.push("by @" + drawerRoot.detailMeta.uploader);
                            return parts.join(" • ");
                        }
                        textFormat: Text.PlainText
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.weight: Theme.fontWeightRegular
                        font.pixelSize: Theme.fontSizeXs
                        color: drawerRoot.detailMeta?.error ? Theme.error : Theme.on_surface_variant
                        elide: Text.ElideMiddle
                        Layout.fillWidth: true
                    }
                }

                IconButton {
                    visible: !(drawerRoot.selectedDetailItem?.isLocal ?? false)
                    icon: Theme.iconHeart
                    iconSize: Theme.fontSizeSm
                    highlighted: drawerRoot.isFavorite
                    tooltip: drawerRoot.isFavorite ? "remove bookmark" : "bookmark pick"
                    onClicked: drawerRoot.favoriteToggled(drawerRoot.selectedDetailItem)
                }

                IconButton {
                    icon: Theme.iconClose
                    iconSize: Theme.fontSizeSm
                    tooltip: "close details"
                    onClicked: drawerRoot.closeRequested()
                }
            }

            // hero preview image + overlay stats
            ClippingRectangle {
                Layout.fillWidth: true
                Layout.fillHeight: drawerRoot.selectedDetailItem?.isLocal ?? false
                Layout.preferredHeight: 205
                radius: drawerRoot.isSharp ? 0 : Math.max(6, Theme.innerRadius(drawerRoot.cardRadius, 14))
                color: Theme.tonalSurface(2)
                border.color: Theme.isOutlined ? Theme.cardBorder : "transparent"
                border.width: Theme.isOutlined ? 1 : 0

                Image {
                    anchors.fill: parent
                    source: drawerRoot.selectedDetailItem?.thumbUrl || drawerRoot.selectedDetailItem?.fullUrl || ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }

                Row {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.margins: 10
                    spacing: 6
                    visible: !(drawerRoot.selectedDetailItem?.isLocal ?? false) && (drawerRoot.detailMeta?.loaded ?? false)

                    Rectangle {
                        height: 22
                        width: viewsLbl.implicitWidth + 14
                        radius: drawerRoot.isSharp ? 0 : 11
                        color: Theme.alpha(Theme.surface_container_lowest, 0.84)
                        border.color: Theme.isOutlined ? Theme.widgetBorder : "transparent"
                        border.width: Theme.isOutlined ? 1 : 0

                        Text {
                            id: viewsLbl
                            anchors.centerIn: parent
                            text: (drawerRoot.detailMeta?.views ?? 0) + " views"
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.weight: Theme.monoWeightMedium
                            font.pixelSize: Theme.fontSizeXs
                            font.features: ({ "tnum": 1 })
                            color: Theme.on_surface
                        }
                    }

                    Rectangle {
                        height: 22
                        width: favsLbl.implicitWidth + 14
                        radius: drawerRoot.isSharp ? 0 : 11
                        color: Theme.alpha(Theme.surface_container_lowest, 0.84)
                        border.color: Theme.isOutlined ? Theme.widgetBorder : "transparent"
                        border.width: Theme.isOutlined ? 1 : 0

                        Text {
                            id: favsLbl
                            anchors.centerIn: parent
                            text: (drawerRoot.detailMeta?.favorites ?? 0) + " likes"
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.weight: Theme.monoWeightMedium
                            font.pixelSize: Theme.fontSizeXs
                            font.features: ({ "tnum": 1 })
                            color: Theme.on_surface
                        }
                    }
                }
            }

            // extracted wallhaven palette (click copies hex, right-click sets matugen seed)
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                visible: Array.isArray(drawerRoot.detailMeta?.colors) && drawerRoot.detailMeta.colors.length > 0

                Text {
                    text: "palette:"
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.weight: Theme.monoWeightRegular
                    font.pixelSize: Theme.fontSizeXs
                    color: Theme.on_surface_variant
                }

                Repeater {
                    model: Array.isArray(drawerRoot.detailMeta?.colors) ? drawerRoot.detailMeta.colors : []
                    delegate: Rectangle {
                        required property string modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 28
                        radius: drawerRoot.isSharp ? 0 : Math.min(14, Math.max(6, Theme.radiusSm))
                        color: modelData
                        scale: detColMa.pressed ? 0.94 : (detColMa.containsMouse ? 1.05 : 1.0)
                        border.color: detColMa.containsMouse ? Theme.on_surface : (Theme.isOutlined ? Theme.alpha(Theme.on_surface, 0.35) : "transparent")
                        border.width: detColMa.containsMouse ? 2 : (Theme.isOutlined ? 1 : 0)

                        Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        MouseArea {
                            id: detColMa
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (m) => {
                                if (m.button === Qt.RightButton) {
                                    if (WallpaperService?.applyColor) WallpaperService.applyColor(modelData);
                                    drawerRoot.statusMessage("matugen seed set to " + modelData);
                                } else {
                                    drawerRoot.copyColorHexRequested(modelData);
                                }
                            }
                        }

                        CustomTooltip {
                            anchorItem: parent
                            active: detColMa.containsMouse
                            text: modelData
                            subtext: "left-click copy • right-click matugen seed"
                        }
                    }
                }
            }

            // clickable tags (hidden for local details which show full path & quick actions)
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: !(drawerRoot.selectedDetailItem?.isLocal ?? false)

                Flickable {
                    id: tagsFlick
                    anchors.fill: parent
                    anchors.rightMargin: contentHeight > height ? 8 : 0
                    clip: true
                    contentWidth: width
                    contentHeight: tagsFlow.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds

                    Flow {
                        id: tagsFlow
                        width: parent.width
                        spacing: 6

                        Repeater {
                            model: Array.isArray(drawerRoot.detailMeta?.tags) ? drawerRoot.detailMeta.tags : []
                            delegate: WallpaperChip {
                                required property string modelData
                                label: "#" + modelData
                                chipHeight: 26
                                inactiveBg: Theme.widgetBg
                                onClicked: drawerRoot.searchTagRequested(modelData)
                            }
                        }

                        Text {
                            visible: !drawerRoot.detailMeta?.loading && (!drawerRoot.detailMeta?.tags || drawerRoot.detailMeta.tags.length === 0)
                            text: "no public tags returned for this wallpaper"
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.weight: Theme.fontWeightRegular
                            font.pixelSize: Theme.fontSizeXs
                            color: Theme.on_surface_variant
                        }
                    }
                }

                TabScrollTrack {
                    target: tagsFlick
                    anchors.right: parent.right
                    rightInset: 0
                    verticalInset: 2
                }
            }

            // bottom action bar
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                WallpaperChip {
                    visible: !(drawerRoot.selectedDetailItem?.isLocal ?? false)
                    icon: Theme.iconSearch
                    label: "find similar (like:" + (drawerRoot.selectedDetailItem?.id ?? "") + ")"
                    chipHeight: 34
                    inactiveBg: Theme.widgetBg
                    onClicked: drawerRoot.findSimilarRequested("like:" + drawerRoot.selectedDetailItem.id)
                }

                WallpaperChip {
                    visible: drawerRoot.selectedDetailItem?.isLocal ?? false
                    icon: Theme.iconCopy
                    label: "copy path"
                    chipHeight: 34
                    inactiveBg: Theme.widgetBg
                    onClicked: {
                        if (drawerRoot.selectedDetailItem?.path) drawerRoot.copyTextRequested(drawerRoot.selectedDetailItem.path, "path");
                    }
                }

                WallpaperChip {
                    icon: Theme.iconTag
                    label: "tag"
                    chipHeight: 34
                    inactiveBg: Theme.widgetBg
                    onClicked: {
                        if (drawerRoot.selectedDetailItem?.isLocal) drawerRoot.tagAssignRequested(drawerRoot.selectedDetailItem.rawItem, false);
                        else drawerRoot.tagAssignRequested(drawerRoot.selectedDetailItem, true);
                    }
                }

                Item { Layout.fillWidth: true }

                WallpaperChip {
                    visible: !(drawerRoot.selectedDetailItem?.isLocal ?? false)
                    icon: Theme.iconDownload
                    label: drawerRoot.isSavedLocal ? "saved" : "save local"
                    chipHeight: 34
                    inactiveBg: Theme.widgetBg
                    onClicked: {
                        if (drawerRoot.selectedDetailItem?.fullUrl) drawerRoot.downloadRequested([drawerRoot.selectedDetailItem.fullUrl]);
                    }
                }

                WallpaperChip {
                    icon: Theme.iconCheck
                    label: "apply wallpaper"
                    chipHeight: 34
                    selected: true
                    onClicked: {
                        if (drawerRoot.selectedDetailItem?.isLocal && WallpaperService?.applyLocalWallpaper) {
                            WallpaperService.applyLocalWallpaper(drawerRoot.selectedDetailItem.path);
                            drawerRoot.closeRequested();
                        } else if (drawerRoot.selectedDetailItem?.fullUrl && WallpaperService?.setWallpaper) {
                            WallpaperService.setWallpaper(drawerRoot.selectedDetailItem.fullUrl);
                            drawerRoot.closeRequested();
                        }
                    }
                }
            }
        }
    }
}
