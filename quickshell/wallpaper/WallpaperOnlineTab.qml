// WallpaperOnlineTab.qml — Wallhaven search, filters, favorites, API key strip, and grid
import QtQuick
import QtQuick.Layouts
import ".."
import "../controls"
import "../services"
import "../theme/confFormat.mjs" as ConfFmt
import "wallpaperHelpers.mjs" as WpHelpers

ColumnLayout {
    id: onlineTab

    property alias searchText: onlineSearchField.text
    property alias resText: resField.text

    property string onlineQuery: ""
    property string onlineResolution: "1920x1080"
    property string nativeRes: "1920x1080"
    property string onlineSorting: "date_added"
    property string onlineOrder: "desc"
    property string onlineTopRange: "1M"
    property string onlineCategories: "111"
    property string onlinePurity: "100"
    property string onlineRatios: ""
    property string onlineAtleast: ""
    property string onlineColor: ""
    property string onlineApiKey: ""
    property int onlinePage: 1
    property int onlineTotalPages: 1
    property bool onlineShowSavedOnly: false
    property bool showApiKeyRow: false
    property bool revealApiKey: false
    property bool isOnlineLoading: false
    property string onlineErrorText: ""
    property var displayedOnlineWallpapers: []
    property var onlineWallpapers: []
    property var wallhavenFavs: []
    property var localFilenameSet: ({})

    signal fetchRequested(string query, string sort, int page, string resolution)
    signal apiKeySaved(string apiKey, bool refetch)
    signal apiKeyCleared()
    signal toggleApiKeyRowRequested()
    signal toggleSavedOnlyRequested()
    signal orderToggled()
    signal topRangeChangedByUser(string val)
    signal categoriesChangedByUser(string val)
    signal purityChangedByUser(string val)
    signal ratiosChangedByUser(string val)
    signal atleastChangedByUser(string val)
    signal colorChangedByUser(string val)
    signal downloadRequested(var urls)
    signal detailsRequested(var item)
    signal favoriteToggled(var item)
    signal tagAssignRequested(var item)

    function focusInput() {
        onlineSearchField.focusInput();
    }

    Layout.fillWidth: true
    Layout.fillHeight: true
    spacing: 8

    // row 1: search query, exact resolution, api key & bookmarks
    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        WallpaperSearchField {
            id: onlineSearchField
            text: onlineTab.onlineQuery
            placeholder: "search tags, @user, like:id, or keywords..."
            onSubmitted: (val) => onlineTab.fetchRequested(val, onlineTab.onlineSorting, 1, resField.text)
            onCleared: onlineTab.fetchRequested("", onlineTab.onlineSorting, 1, resField.text)
        }

        WallpaperSearchField {
            id: resField
            Layout.fillWidth: false
            Layout.preferredWidth: 158
            text: onlineTab.onlineResolution
            icon: Theme.iconWorkspaces
            placeholder: "any (" + onlineTab.nativeRes + ")"
            monoFont: true
            onSubmitted: (val) => onlineTab.fetchRequested(onlineSearchField.text, onlineTab.onlineSorting, 1, val)
            onCleared: onlineTab.fetchRequested(onlineSearchField.text, onlineTab.onlineSorting, 1, "")
        }

        WallpaperChip {
            label: "native"
            chipHeight: 38
            selected: onlineTab.onlineResolution === onlineTab.nativeRes && !onlineTab.onlineShowSavedOnly
            inactiveBg: Theme.tonalSurface(2)
            onClicked: {
                resField.text = onlineTab.nativeRes;
                onlineTab.fetchRequested(onlineSearchField.text, onlineTab.onlineSorting, 1, onlineTab.nativeRes);
            }
        }

        IconButton {
            Layout.preferredWidth: 38
            Layout.preferredHeight: 38
            icon: Theme.iconShield
            iconSize: Theme.fontSizeSm
            highlighted: onlineTab.showApiKeyRow || onlineTab.onlineApiKey.trim() !== ""
            tooltip: onlineTab.onlineApiKey.trim() !== "" ? "wallhaven api key configured (click to edit)" : "add wallhaven api key (needed for nsfw)"
            onClicked: onlineTab.toggleApiKeyRowRequested()
        }

        WallpaperChip {
            icon: Theme.iconHeart
            label: "favs (" + onlineTab.wallhavenFavs.length + ")"
            chipHeight: 38
            selected: onlineTab.onlineShowSavedOnly
            inactiveBg: Theme.tonalSurface(2)
            onClicked: onlineTab.toggleSavedOnlyRequested()
        }
    }

    // optional collapsible api key strip (persisted in wallhaven.conf)
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 46
        visible: onlineTab.showApiKeyRow
        radius: Theme.widgetRadius === 0 ? 0 : Math.max(Theme.radiusMd, 12)
        color: Theme.tonalSurface(1)
        border.color: Theme.isOutlined ? Theme.cardBorder : "transparent"
        border.width: Theme.isOutlined ? 1 : 0

        RowLayout {
            anchors.fill: parent
            anchors.margins: 6
            spacing: 6

            Text {
                text: "api key"
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.pixelSize: Theme.fontSizeXs
                font.weight: Theme.monoWeightBold
                color: Theme.primary
                Layout.leftMargin: 4
            }

            WallpaperSearchField {
                id: apiKeyField
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                icon: Theme.iconShield
                text: onlineTab.onlineApiKey
                echoMode: onlineTab.revealApiKey ? TextInput.Normal : TextInput.Password
                placeholder: "paste personal wallhaven api key (wallhaven.cc/settings/account)..."
                monoFont: true
                onSubmitted: (val) => onlineTab.apiKeySaved(val.trim(), true)
            }

            IconButton {
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                icon: onlineTab.revealApiKey ? Theme.iconEyeOff : Theme.iconEye
                iconSize: Theme.fontSizeXs
                tooltip: onlineTab.revealApiKey ? "hide api key" : "reveal api key"
                onClicked: onlineTab.revealApiKey = !onlineTab.revealApiKey
            }

            WallpaperChip {
                label: "save"
                chipHeight: 28
                selected: true
                onClicked: onlineTab.apiKeySaved(apiKeyField.text.trim(), true)
            }

            WallpaperChip {
                label: "clear"
                chipHeight: 28
                onClicked: {
                    apiKeyField.text = "";
                    onlineTab.apiKeyCleared();
                }
            }
        }
    }

    // row 2: floating Dropdown filters (sorting, order, range, category, purity, ratio, min res, color)
    RowLayout {
        Layout.fillWidth: true
        spacing: 5

        Dropdown {
            id: sortDropdown
            Layout.fillWidth: true
            Layout.minimumWidth: 88
            menuMinWidth: 165
            icon: Theme.iconFilter
            currentValue: onlineTab.onlineSorting
            model: [
                { label: "latest", value: "date_added" },
                { label: "relevance", value: "relevance" },
                { label: "toplist", value: "toplist" },
                { label: "hot", value: "hot" },
                { label: "views", value: "views" },
                { label: "favorites", value: "favorites" },
                { label: "random", value: "random" }
            ]
            onSelected: (val) => {
                if (val !== onlineTab.onlineSorting || onlineTab.onlineShowSavedOnly) {
                    onlineTab.fetchRequested(onlineSearchField.text, val, 1, resField.text);
                }
            }
        }

        IconButton {
            Layout.preferredWidth: 34
            Layout.preferredHeight: 34
            icon: onlineTab.onlineOrder === "asc" ? Theme.iconChevronUp : Theme.iconChevronDown
            iconSize: Theme.fontSizeSm
            tooltip: "order: " + (onlineTab.onlineOrder === "asc" ? "ascending" : "descending")
            onClicked: onlineTab.orderToggled()
        }

        Dropdown {
            id: topRangeDropdown
            visible: onlineTab.onlineSorting === "toplist"
            Layout.fillWidth: true
            Layout.minimumWidth: 68
            menuMinWidth: 128
            currentValue: onlineTab.onlineTopRange
            model: [
                { label: "24h", value: "1d" },
                { label: "3 days", value: "3d" },
                { label: "1 week", value: "1w" },
                { label: "1 month", value: "1M" },
                { label: "3 mo", value: "3M" },
                { label: "6 mo", value: "6M" },
                { label: "1 year", value: "1y" }
            ]
            onSelected: (val) => onlineTab.topRangeChangedByUser(val)
        }

        Dropdown {
            id: catDropdown
            Layout.fillWidth: true
            Layout.minimumWidth: 78
            menuMinWidth: 155
            currentValue: onlineTab.onlineCategories
            model: [
                { label: "all cats", value: "111" },
                { label: "general", value: "100" },
                { label: "anime", value: "010" },
                { label: "people", value: "001" },
                { label: "gen+ani", value: "110" }
            ]
            onSelected: (val) => onlineTab.categoriesChangedByUser(val)
        }

        Dropdown {
            id: purityDropdown
            Layout.fillWidth: true
            Layout.minimumWidth: 78
            menuMinWidth: 155
            accentColor: (onlineTab.onlinePurity === "111" || onlineTab.onlinePurity === "001") ? Theme.error : Theme.primary
            currentValue: onlineTab.onlinePurity
            model: [
                { label: "sfw", value: "100" },
                { label: "sketchy", value: "010" },
                { label: "sfw+skt", value: "110" },
                { label: "all+nsfw", value: "111", badge: onlineTab.onlineApiKey.trim() === "" ? "key" : "" }
            ]
            onSelected: (val) => onlineTab.purityChangedByUser(val)
        }

        Dropdown {
            id: ratioDropdown
            Layout.fillWidth: true
            Layout.minimumWidth: 78
            menuMinWidth: 145
            currentValue: onlineTab.onlineRatios
            model: [
                { label: "ratio: any", value: "" },
                { label: "16:9", value: "16x9" },
                { label: "16:10", value: "16x10" },
                { label: "21:9", value: "21x9" },
                { label: "32:9", value: "32x9" },
                { label: "landscape", value: "landscape" },
                { label: "portrait", value: "portrait" }
            ]
            onSelected: (val) => onlineTab.ratiosChangedByUser(val)
        }

        Dropdown {
            id: atleastDropdown
            Layout.fillWidth: true
            Layout.minimumWidth: 78
            menuMinWidth: 150
            currentValue: onlineTab.onlineAtleast
            model: [
                { label: "min: any", value: "" },
                { label: "native", value: onlineTab.nativeRes },
                { label: "1080p+", value: "1920x1080" },
                { label: "1440p+", value: "2560x1440" },
                { label: "4k+", value: "3840x2160" }
            ]
            onSelected: (val) => {
                if (val !== "" && resField.text === onlineTab.nativeRes) resField.text = "";
                onlineTab.atleastChangedByUser(val);
            }
        }

        Dropdown {
            id: colorDropdown
            Layout.fillWidth: true
            Layout.minimumWidth: 80
            menuMinWidth: 170
            currentValue: onlineTab.onlineColor
            model: [
                { label: "color", value: "" },
                { label: "crimson", value: "cc0000", swatch: "#cc0000" },
                { label: "rose", value: "ea4c88", swatch: "#ea4c88" },
                { label: "purple", value: "663399", swatch: "#663399" },
                { label: "blue", value: "0066cc", swatch: "#0066cc" },
                { label: "cyan", value: "66cccc", swatch: "#66cccc" },
                { label: "green", value: "77cc33", swatch: "#77cc33" },
                { label: "gold", value: "ffcc33", swatch: "#ffcc33" },
                { label: "orange", value: "ff6600", swatch: "#ff6600" },
                { label: "espresso", value: "663300", swatch: "#663300" },
                { label: "black", value: "000000", swatch: "#000000" },
                { label: "slate", value: "666666", swatch: "#666666" },
                { label: "white", value: "ffffff", swatch: "#ffffff" }
            ]
            onSelected: (val) => onlineTab.colorChangedByUser(val)
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: !onlineTab.isOnlineLoading && onlineTab.displayedOnlineWallpapers.length > 0

        GridView {
            id: onlineGrid
            anchors.fill: parent
            anchors.rightMargin: contentHeight > height ? 8 : 0
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            cacheBuffer: 360
            cellWidth: width / 3
            cellHeight: cellWidth * 0.65
            model: onlineTab.displayedOnlineWallpapers

            WheelHandler {
                orientation: Qt.Vertical
                target: parent
            }

            delegate: WallpaperCard {
                required property var modelData
                width: onlineGrid.cellWidth
                height: onlineGrid.cellHeight
                thumbUrl: modelData?.thumbUrl ?? ""
                titleText: modelData?.id ?? ""
                badgeText: modelData?.resolution ?? ""
                tagText: modelData?.fileType ?? ""
                tagAccent: modelData?.fileType === "png"
                isSavedLocal: WpHelpers.hasLocalWallpaper(onlineTab.localFilenameSet, modelData?.fullUrl || modelData?.id)
                allowDownload: true
                allowDetails: true
                allowFavorite: true
                allowTag: true
                isFavorite: WpHelpers.isFavWallhaven(onlineTab.wallhavenFavs, modelData?.id)
                colorsPreview: Array.isArray(modelData?.colors) ? modelData.colors : []
                customTags: WpHelpers.getWallpaperTags(WpHelpers.getWpKey(modelData), Settings?.wallpaperCustomTags ?? [], ConfFmt.normalizeTagColor)
                onApplyRequested: if (WallpaperService?.setWallpaper) WallpaperService.setWallpaper(modelData.fullUrl)
                onDownloadRequested: onlineTab.downloadRequested([modelData.fullUrl])
                onDetailsRequested: onlineTab.detailsRequested(modelData)
                onFavoriteRequested: onlineTab.favoriteToggled(modelData)
                onTagRequested: onlineTab.tagAssignRequested(modelData)
            }
        }

        TabScrollTrack {
            target: onlineGrid
            anchors.right: parent.right
            rightInset: 0
            verticalInset: 4
        }
    }

    WallpaperEmptyState {
        visible: onlineTab.isOnlineLoading || onlineTab.displayedOnlineWallpapers.length === 0
        loading: onlineTab.isOnlineLoading
        icon: onlineTab.onlineErrorText !== "" ? Theme.iconClose : (onlineTab.onlineShowSavedOnly ? Theme.iconHeart : Theme.iconGlobe)
        message: {
            if (onlineTab.isOnlineLoading) {
                return "fetching " + (onlineTab.onlineSorting === "date_added" ? "latest" : onlineTab.onlineSorting)
                    + (onlineTab.onlineResolution ? (" " + onlineTab.onlineResolution) : "") + " wallpapers...";
            }
            if (onlineTab.onlineErrorText !== "") return onlineTab.onlineErrorText;
            if (onlineTab.onlineShowSavedOnly) return "no bookmarked wallhaven picks yet\nhover any card and click the heart icon to save it here";
            return "no wallpapers found\ntry clearing exact resolution or adjusting filters";
        }
    }

    // bottom pagination footer so Row 2 filters never overflow even on toplist / 3-digit pages
    RowLayout {
        Layout.fillWidth: true
        visible: !onlineTab.onlineShowSavedOnly && onlineTab.onlineWallpapers.length > 0 && !onlineTab.isOnlineLoading
        spacing: 8

        Text {
            text: onlineTab.onlineWallpapers.length + " results on page " + onlineTab.onlinePage + " of " + onlineTab.onlineTotalPages
            font.family: Theme.fontMono
            font.variableAxes: Theme.monoAxes
            font.pixelSize: Theme.fontSizeXs
            color: Theme.on_surface_variant
        }

        Item { Layout.fillWidth: true }

        RowLayout {
            spacing: Theme.connectedGap

            readonly property real outerR: Theme.widgetRadius === 0 ? 0 : Math.min(Theme.connectedOuterRadius, 14)
            readonly property real innerR: Theme.widgetRadius === 0 ? 0 : Math.min(outerR, Theme.connectedInnerRadius)

            Rectangle {
                Layout.preferredWidth: 30
                Layout.preferredHeight: 28
                topLeftRadius: parent.outerR
                bottomLeftRadius: parent.outerR
                topRightRadius: parent.innerR
                bottomRightRadius: parent.innerR
                opacity: onlineTab.onlinePage > 1 ? 1.0 : 0.4
                scale: prevPgMa.pressed ? 0.92 : 1.0
                color: prevPgMa.containsMouse && onlineTab.onlinePage > 1 ? Theme.tonalSurface(3) : Theme.tonalSurface(2)
                border.color: Theme.isOutlined ? Theme.widgetBorder : "transparent"
                border.width: Theme.isOutlined ? 1 : 0

                Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                Text {
                    anchors.centerIn: parent
                    text: Theme.iconChevronLeft
                    font.family: Theme.fontIcon
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: Theme.fontSizeXs
                    color: prevPgMa.containsMouse && onlineTab.onlinePage > 1 ? Theme.primary : Theme.on_surface_variant
                }

                MouseArea {
                    id: prevPgMa
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: onlineTab.onlinePage > 1 && !onlineTab.isOnlineLoading
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: onlineTab.fetchRequested(onlineSearchField.text, onlineTab.onlineSorting, onlineTab.onlinePage - 1, resField.text)
                }
            }

            Rectangle {
                Layout.preferredHeight: 28
                Layout.preferredWidth: Math.max(48, pageText.implicitWidth + 16)
                radius: parent.innerR
                color: Theme.tonalSurface(2)
                border.color: Theme.isOutlined ? Theme.widgetBorder : "transparent"
                border.width: Theme.isOutlined ? 1 : 0

                Text {
                    id: pageText
                    anchors.centerIn: parent
                    text: onlineTab.onlinePage + " / " + onlineTab.onlineTotalPages
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Theme.monoWeightBold
                    font.features: ({ "tnum": 1 })
                    color: Theme.primary
                }
            }

            Rectangle {
                Layout.preferredWidth: 30
                Layout.preferredHeight: 28
                topLeftRadius: parent.innerR
                bottomLeftRadius: parent.innerR
                topRightRadius: parent.outerR
                bottomRightRadius: parent.outerR
                opacity: onlineTab.onlinePage < onlineTab.onlineTotalPages ? 1.0 : 0.4
                scale: nextPgMa.pressed ? 0.92 : 1.0
                color: nextPgMa.containsMouse && onlineTab.onlinePage < onlineTab.onlineTotalPages ? Theme.tonalSurface(3) : Theme.tonalSurface(2)
                border.color: Theme.isOutlined ? Theme.widgetBorder : "transparent"
                border.width: Theme.isOutlined ? 1 : 0

                Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                Text {
                    anchors.centerIn: parent
                    text: Theme.iconChevronRight
                    font.family: Theme.fontIcon
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: Theme.fontSizeXs
                    color: nextPgMa.containsMouse && onlineTab.onlinePage < onlineTab.onlineTotalPages ? Theme.primary : Theme.on_surface_variant
                }

                MouseArea {
                    id: nextPgMa
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: !onlineTab.isOnlineLoading && onlineTab.onlinePage < onlineTab.onlineTotalPages
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: onlineTab.fetchRequested(onlineSearchField.text, onlineTab.onlineSorting, onlineTab.onlinePage + 1, resField.text)
                }
            }
        }
    }
}
