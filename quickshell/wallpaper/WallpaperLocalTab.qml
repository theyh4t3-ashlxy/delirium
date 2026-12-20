// WallpaperLocalTab.qml — local wallpaper gallery tab with filters, tags, and grid
import QtQuick
import QtQuick.Layouts
import ".."
import "../services"
import "../theme/confFormat.mjs" as ConfFmt
import "wallpaperHelpers.mjs" as WpHelpers

ColumnLayout {
    id: localTab

    property var allLocalWallpapers: []
    property string localCategoryFilter: "all"
    property string localSubCategoryFilter: "all"
    property string localTagFilter: "all"
    property string localMediaFilter: "all"
    property string localSortMode: "name"
    property string localSearchQuery: ""

    readonly property var uniqueParentCategories: WpHelpers.getUniqueParentCategories(localTab.allLocalWallpapers)
    readonly property var uniqueSubCategories: WpHelpers.getUniqueSubCategories(localTab.allLocalWallpapers, localTab.localCategoryFilter)
    readonly property var filteredLocalWps: WpHelpers.filterAndSortLocalWallpapers(localTab.allLocalWallpapers, {
        parentCategory: localTab.localCategoryFilter,
        subCategory: localTab.localSubCategoryFilter,
        mediaFilter: localTab.localMediaFilter,
        tagFilter: localTab.localTagFilter,
        searchQuery: localTab.localSearchQuery,
        sortMode: localTab.localSortMode,
        customTags: Settings?.wallpaperCustomTags ?? []
    })
    readonly property int filteredCount: filteredLocalWps.length

    signal categoryFilterSelected(string cat)
    signal subCategoryFilterSelected(string sub)
    signal tagFilterToggled(string tagId)
    signal mediaFilterSelected(string media)
    signal sortModeToggled()
    signal searchQueryChangedByUser(string query)
    signal rollRandomRequested()
    signal openTagStudioRequested()
    signal detailsRequested(var item)
    signal tagAssignRequested(var item)

    function focusInput() {
        localSearchField.focusInput();
    }

    Layout.fillWidth: true
    Layout.fillHeight: true
    spacing: 8

    // compact active wallpaper summary strip
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 42
        visible: (WallpaperService?.currentWallpaperPath ?? "") !== ""
        radius: Theme.radiusMd
        color: Theme.cardBg
        border.color: Theme.cardBorder
        border.width: 1

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            spacing: 8

            Rectangle {
                Layout.preferredWidth: 44
                Layout.preferredHeight: 28
                radius: Theme.radiusSm
                color: Theme.surface_container_high
                clip: true
                border.color: Theme.widgetBorder
                border.width: 1

                Image {
                    anchors.fill: parent
                    source: {
                        let p = WallpaperService?.currentWallpaperPath ?? "";
                        return p ? ("file://" + p) : "";
                    }
                    sourceSize: Qt.size(88, 56)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                Text {
                    Layout.fillWidth: true
                    text: WpHelpers.getBasename(WallpaperService?.currentWallpaperPath ?? "")
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Theme.fontWeightBold
                    color: Theme.on_surface
                    elide: Text.ElideMiddle
                }

                Text {
                    Layout.fillWidth: true
                    text: {
                        let parts = [
                            WallpaperService?.currentMode ?? "dark",
                            (WallpaperService?.currentSchemeType ?? "scheme-tonal-spot").replace("scheme-", "")
                        ];
                        if (WallpaperService?.mpvActive) parts.push("mpvpaper live");
                        else parts.push((Settings?.awwwTransitionType ?? "wipe") + (WallpaperService?.awwwPaused ? " (paused)" : ""));
                        return parts.join(" • ");
                    }
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.weight: Theme.monoWeightRegular
                    font.pixelSize: Math.max(9, Theme.fontSizeXs - 1)
                    color: Theme.on_surface_variant
                    elide: Text.ElideRight
                }
            }

            WallpaperChip {
                icon: (WallpaperService?.awwwPaused ?? false) ? Theme.iconPlay : Theme.iconPause
                label: (WallpaperService?.awwwPaused ?? false) ? "resume" : "pause"
                chipHeight: 26
                visible: !(WallpaperService?.mpvActive ?? false)
                selected: WallpaperService?.awwwPaused ?? false
                onClicked: if (WallpaperService?.toggleAwwwPause) WallpaperService.toggleAwwwPause()
            }

            WallpaperChip {
                icon: Theme.iconRefresh
                label: "reapply"
                chipHeight: 26
                onClicked: if (WallpaperService?.reapplyTheme) WallpaperService.reapplyTheme()
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        WallpaperSearchField {
            id: localSearchField
            placeholder: "search local wallpapers by name or folder..."
            badgeText: localTab.filteredLocalWps.length + " matched"
            onTextChanged: localTab.searchQueryChangedByUser(text.toLowerCase())
            onCleared: localTab.searchQueryChangedByUser("")
        }

        Repeater {
            model: [
                { id: "all", label: "all" },
                { id: "images", label: "img" },
                { id: "gif", label: "gif" },
                { id: "video", label: "vid" }
            ]
            delegate: WallpaperChip {
                required property var modelData
                label: modelData.label
                chipHeight: 36
                selected: localTab.localMediaFilter === modelData.id
                inactiveBg: Theme.cardBg
                onClicked: localTab.mediaFilterSelected(modelData.id)
            }
        }

        WallpaperChip {
            icon: Theme.iconFilter
            label: localTab.localSortMode === "name" ? "a-z" : "dir"
            chipHeight: 36
            inactiveBg: Theme.cardBg
            onClicked: localTab.sortModeToggled()
        }

        WallpaperChip {
            icon: Theme.iconShuffle
            label: "random"
            chipHeight: 36
            inactiveBg: Theme.cardBg
            onClicked: localTab.rollRandomRequested()
        }
    }

    Flickable {
        id: catFlick
        Layout.fillWidth: true
        Layout.preferredHeight: 28
        contentWidth: unifiedCatRow.implicitWidth
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        WheelHandler {
            onWheel: (wheel) => {
                let dx = (wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : wheel.angleDelta.x) * 0.6;
                let maxX = Math.max(0, catFlick.contentWidth - catFlick.width);
                catFlick.contentX = Math.max(0, Math.min(maxX, catFlick.contentX - dx));
                wheel.accepted = true;
            }
        }

        RowLayout {
            id: unifiedCatRow
            spacing: 6

            Repeater {
                model: localTab.uniqueParentCategories
                delegate: WallpaperChip {
                    required property string modelData
                    label: modelData.toLowerCase()
                    selected: localTab.localCategoryFilter === modelData
                    chipHeight: 26
                    onClicked: localTab.categoryFilterSelected(modelData)
                }
            }

            Rectangle {
                visible: localTab.uniqueSubCategories.length > 0
                Layout.preferredWidth: 1
                Layout.preferredHeight: 16
                Layout.leftMargin: 4
                Layout.rightMargin: 4
                color: Theme.widgetBorder
            }

            Text {
                visible: localTab.uniqueSubCategories.length > 0 && !Theme.isTextIconSet
                text: Theme.iconFolder
                font.family: Theme.fontIcon
                font.variableAxes: Theme.iconAxes
                font.pixelSize: Theme.fontSizeXs
                color: Theme.primary
            }

            Repeater {
                model: localTab.uniqueSubCategories
                delegate: WallpaperChip {
                    required property string modelData
                    label: modelData.toLowerCase()
                    selected: localTab.localSubCategoryFilter === modelData
                    chipHeight: 26
                    onClicked: localTab.subCategoryFilterSelected(modelData)
                }
            }

            Rectangle {
                Layout.preferredWidth: 1
                Layout.preferredHeight: 16
                Layout.leftMargin: 4
                Layout.rightMargin: 4
                color: Theme.widgetBorder
            }

            Repeater {
                model: Settings?.wallpaperCustomTags ?? []
                delegate: WallpaperChip {
                    required property var modelData
                    label: "#" + String(modelData?.name || "").toLowerCase()
                    swatchColor: ConfFmt.normalizeTagColor(modelData?.color)
                    selected: localTab.localTagFilter === modelData?.id
                    chipHeight: 26
                    onClicked: localTab.tagFilterToggled(modelData.id)
                }
            }

            WallpaperChip {
                icon: Theme.iconTag
                label: "+ tag"
                chipHeight: 26
                inactiveBg: Theme.cardBg
                onClicked: localTab.openTagStudioRequested()
            }
        }
    }

    GridView {
        id: localGrid
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        cacheBuffer: 360
        cellWidth: width / 3
        cellHeight: cellWidth * 0.65
        model: localTab.filteredLocalWps
        visible: localTab.filteredLocalWps.length > 0

        WheelHandler {
            orientation: Qt.Vertical
            target: parent
        }

        delegate: WallpaperCard {
            required property var modelData
            width: localGrid.cellWidth
            height: localGrid.cellHeight
            thumbUrl: modelData?.thumb || modelData?.path || ""
            titleText: modelData?.name ?? ""
            badgeText: modelData?.category === "root" ? "" : (modelData?.category ?? "")
            tagText: modelData?.isVideo ? "live" : (modelData?.isGif ? "gif" : (modelData?.ext ?? ""))
            tagAccent: Boolean(modelData?.isLive || modelData?.isVideo)
            isSelected: modelData?.path === WallpaperService?.currentWallpaperPath
            allowDetails: true
            allowTag: true
            customTags: WpHelpers.getWallpaperTags(WpHelpers.getWpKey(modelData), Settings?.wallpaperCustomTags ?? [], ConfFmt.normalizeTagColor)
            onApplyRequested: if (WallpaperService?.applyLocalWallpaper) WallpaperService.applyLocalWallpaper(modelData?.path)
            onDetailsRequested: localTab.detailsRequested(modelData)
            onTagRequested: localTab.tagAssignRequested(modelData)
        }
    }

    WallpaperEmptyState {
        visible: localTab.filteredLocalWps.length === 0
        icon: Theme.iconFolder
        message: "no wallpapers found\ntry adjusting your category or search filter"
    }
}
