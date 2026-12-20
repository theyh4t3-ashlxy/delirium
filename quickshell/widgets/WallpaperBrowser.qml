// WallpaperBrowser.qml
import QtQuick
import QtQuick.Layouts
import ".."
import "../controls"
import "../services"
import "../theme/confFormat.mjs" as ConfFmt
import "../theme/barHelpers.mjs" as BarHelpers
import "wallpaperHelpers.mjs" as WpHelpers
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

BarPill {
    id: root

    readonly property bool isFloatingBar: (Settings?.barFloating ?? false) || Theme.isIslands
    readonly property int effectiveBarMargin: isFloatingBar ? ((Settings?.barMargin > 0) ? Settings.barMargin : 8) : 0

    active: popup.open
    hovered: wpMouse.containsMouse
    pressed: wpMouse.pressed
    activeBorder: Theme.alpha(Theme.primary, 0.55)
    clip: true

    implicitWidth: {
        if (Theme.isVertical) return root.pillSize;
        if (Theme.isTextIconSet) return Math.max(root.pillSize, wpRow.implicitWidth + 20);
        return Math.max(root.pillSize, wpRow.implicitWidth + 16);
    }
    visible: Settings?.showWallpaper ?? true

    Behavior on implicitWidth { NumberAnimation { duration: Theme.animFast; easing.type: Theme.animEasing } }

    property string activeTab: "local"
    property string localCategoryFilter: "all"
    property string localSubCategoryFilter: "all"
    property string localTagFilter: "all"
    property string localMediaFilter: "all" // "all" | "images" | "gif" | "video"
    property string localSortMode: "name"   // "name" | "category"
    property string localSearchQuery: ""
    property string onlineTagFilter: "all"
    property string onlineQuery: ""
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
    property int onlineTotalCount: 0
    property string onlineErrorText: ""
    property bool onlineShowSavedOnly: false
    property bool showApiKeyRow: false

    property bool showWpTagStudio: false
    property var tagAssignTarget: null

    readonly property string wallhavenConfPath: (Quickshell.env("XDG_STATE_HOME") || ((Quickshell.env("HOME") || "") + "/.local/state")) + "/quickshell/wallhaven.conf"
    readonly property string wallhavenFavsPath: (Quickshell.env("XDG_DATA_HOME") || ((Quickshell.env("HOME") || "") + "/.local/share")) + "/quickshell/wallpaper_favs.conf"
    property var wallhavenFavs: []
    property var selectedDetailItem: null
    property var detailMeta: WpHelpers.emptyDetailMeta()

    readonly property var displayedOnlineWallpapers: {
        if (!root.onlineShowSavedOnly) return root.onlineWallpapers;
        if (root.onlineTagFilter === "all") return root.wallhavenFavs;
        return (root.wallhavenFavs || []).filter(item =>
            WpHelpers.wpMatchesCustomTag(WpHelpers.getWpKey(item), root.onlineTagFilter, Settings?.wallpaperCustomTags ?? [])
        );
    }

    readonly property string nativeRes: {
        if (root.barScreen?.width && root.barScreen?.height) {
            return root.barScreen.width + "x" + root.barScreen.height;
        }
        if (root.barMonitor?.width && root.barMonitor?.height) {
            return root.barMonitor.width + "x" + root.barMonitor.height;
        }
        if (Quickshell?.screens && Quickshell.screens.length > 0) {
            return Quickshell.screens[0].width + "x" + Quickshell.screens[0].height;
        }
        return "1920x1080";
    }

    property string onlineResolution: nativeRes
    property bool isOnlineLoading: false
    property bool isBatchDownloading: false
    property string batchStatusText: ""

    // bound directly to WallpaperService.wallpaperList (parsed from saved_wp, zero JSON)
    readonly property var allLocalWallpapers: WallpaperService?.wallpaperList ?? []
    property var onlineWallpapers: []

    readonly property var localLiveWallpapers: WpHelpers.filterLocalLiveWallpapers(root.allLocalWallpapers)
    readonly property var localFilenameSet: WpHelpers.buildLocalFilenameSet(root.allLocalWallpapers)

    function openTagAssign(item, isOnline) {
        let target = WpHelpers.buildTagAssignTarget(item, isOnline);
        if (target) root.tagAssignTarget = target;
    }

    function saveAwwSetting(fn) {
        if (Settings) {
            fn();
            if (Settings.save) Settings.save();
        }
    }

    Timer {
        id: batchStatusResetTimer
        interval: 4000
        onTriggered: root.batchStatusText = ""
    }

    Connections {
        target: WallpaperService
        function onCommandFinished(ok) {
            if (root.isBatchDownloading) {
                root.isBatchDownloading = false;
                root.batchStatusText = ok ? "saved wallpapers to library" : "download failed";
                batchStatusResetTimer.restart();
            }
        }
    }

    function focusActiveInput() {
        if (!popup.open) return;
        Qt.callLater(() => {
            if (root.activeTab === "local") localView.focusInput();
            else if (root.activeTab === "online") onlineView.focusInput();
            else if (root.activeTab === "live") liveView.focusInput();
        });
    }

    Connections {
        target: popup
        function onOpenChanged() {
            if (popup.open) {
                root.reloadLocalWallpapers();
                if (WallpaperService?.queryAwwwState) WallpaperService.queryAwwwState();
                root.focusActiveInput();
            } else {
                root.selectedDetailItem = null;
            }
        }
    }

    onActiveTabChanged: root.focusActiveInput()

    function syncAnchor() {
        BarHelpers.syncPopupAnchor(root, popup, Theme.isVertical, root.effectiveBarMargin);
    }

    function isTargetMonitorActive() {
        return BarHelpers.isTargetMonitorActive(root.barScreen, root.barMonitor, Quickshell.screens.length, Hyprland.focusedMonitor);
    }

    function rollRandomWallpaper() {
        let cat = "all";
        if (root.localCategoryFilter !== "all") {
            cat = root.localCategoryFilter;
            if (root.localSubCategoryFilter !== "all") {
                cat = root.localCategoryFilter + "/" + root.localSubCategoryFilter;
            }
        }
        if (WallpaperService?.applyRandomWallpaper) {
            WallpaperService.applyRandomWallpaper(cat);
        }
    }

    function reloadLocalWallpapers() {
        if (WallpaperService?.updateWallpaperList) {
            WallpaperService.updateWallpaperList();
        }
        if (WallpaperService?.scanLocalWallpapers) {
            WallpaperService.scanLocalWallpapers();
        }
    }

    Timer {
        id: wallhavenConfSaveTimer
        interval: 250
        onTriggered: {
            wallhavenConfFile.setText(WpHelpers.buildWallhavenConfText({
                sorting: root.onlineSorting,
                order: root.onlineOrder,
                topRange: root.onlineTopRange,
                categories: root.onlineCategories,
                purity: root.onlinePurity,
                ratios: root.onlineRatios,
                atleast: root.onlineAtleast,
                color: root.onlineColor,
                resolution: root.onlineResolution,
                apiKey: root.onlineApiKey
            }, ConfFmt.escapeField));
        }
    }

    FileView {
        id: wallhavenConfFile
        path: root.wallhavenConfPath
        blockLoading: true
        printErrors: false
        onLoaded: {
            let d = ConfFmt.parseFlatConf(text());
            if (d.sorting) root.onlineSorting = ConfFmt.unescapeField(d.sorting);
            if (d.order) root.onlineOrder = ConfFmt.unescapeField(d.order);
            if (d.topRange) root.onlineTopRange = ConfFmt.unescapeField(d.topRange);
            if (d.categories) root.onlineCategories = ConfFmt.unescapeField(d.categories);
            if (d.purity) root.onlinePurity = ConfFmt.unescapeField(d.purity);
            if (d.ratios !== undefined) root.onlineRatios = ConfFmt.unescapeField(d.ratios);
            if (d.atleast !== undefined) root.onlineAtleast = ConfFmt.unescapeField(d.atleast);
            if (d.color !== undefined) root.onlineColor = ConfFmt.unescapeField(d.color);
            if (d.resolution !== undefined && d.resolution !== "") root.onlineResolution = ConfFmt.unescapeField(d.resolution);
            if (d.apiKey !== undefined) root.onlineApiKey = ConfFmt.unescapeField(d.apiKey);
        }
    }

    FileView {
        id: wallhavenFavsFile
        path: root.wallhavenFavsPath
        blockLoading: true
        watchChanges: true
        printErrors: false
        onLoaded: {
            root.wallhavenFavs = WpHelpers.parseFavRecords(ConfFmt.parseRecords(text(), "fav"));
        }
    }

    function saveWallhavenConf() {
        wallhavenConfSaveTimer.restart();
    }

    function saveWallhavenFavs() {
        wallhavenFavsFile.setText(ConfFmt.serializeRecords(
            WpHelpers.serializeFavRows(root.wallhavenFavs),
            "fav",
            ["id", "fullUrl", "thumbUrl", "resolution", "fileType", "colors"]
        ));
    }

    function toggleFavWallhaven(item) {
        if (!item || !item.id) return;
        root.wallhavenFavs = WpHelpers.toggleFavWallhavenList(root.wallhavenFavs, item);
        root.saveWallhavenFavs();
    }

    function copyTextValue(val, label) {
        if (!val) return;
        if (Quickshell) Quickshell.clipboardText = String(val);
        root.batchStatusText = "copied " + (label || String(val).toLowerCase());
        batchStatusResetTimer.restart();
    }

    function copyColorHex(hexStr) {
        copyTextValue(hexStr, String(hexStr || "").toLowerCase());
    }

    function openLocalDetails(item) {
        let state = WpHelpers.buildLocalDetailState(item);
        if (!state) return;
        root.selectedDetailItem = state.selectedDetailItem;
        root.detailMeta = state.detailMeta;
    }

    function openWallpaperDetails(item) {
        if (!item || !item.id) return;
        root.selectedDetailItem = item;
        root.detailMeta = WpHelpers.buildInitialOnlineDetailMeta(item);
        let req = new XMLHttpRequest();
        let url = "https://wallhaven.cc/api/v1/w/" + encodeURIComponent(item.id);
        req.open("GET", url);
        if (root.onlineApiKey.trim() !== "") {
            req.setRequestHeader("X-API-Key", root.onlineApiKey.trim());
        }
        req.timeout = 10000;
        req.ontimeout = () => {
            root.detailMeta = Object.assign({}, root.detailMeta, { loading: false, error: "timed out loading metadata" });
        };
        req.onerror = () => {
            root.detailMeta = Object.assign({}, root.detailMeta, { loading: false, error: "network error" });
        };
        req.onreadystatechange = () => {
            if (req.readyState === XMLHttpRequest.DONE) {
                if (req.status === 200) {
                    let parsed = WpHelpers.parseWallhavenDetail(req.responseText);
                    if (parsed) root.detailMeta = parsed;
                    else root.detailMeta = Object.assign({}, root.detailMeta, { loading: false, error: "failed to parse metadata" });
                } else {
                    root.detailMeta = Object.assign({}, root.detailMeta, {
                        loading: false,
                        error: req.status === 401 ? "api key required for nsfw details" : ("api status " + req.status)
                    });
                }
            }
        };
        req.send();
    }

    function fetchWallhaven(query, sort, page, resolution) {
        root.onlineShowSavedOnly = false;
        root.isOnlineLoading = true;
        root.onlineErrorText = "";
        let req = new XMLHttpRequest();
        let q = (query !== undefined && query !== null) ? query.trim() : root.onlineQuery;
        let s = sort || root.onlineSorting || "date_added";
        let p = page || 1;
        let r = WpHelpers.normalizeResolution((resolution !== undefined && resolution !== null) ? resolution : root.onlineResolution);

        root.onlineQuery = q;
        root.onlineSorting = s;
        root.onlinePage = p;
        root.onlineResolution = r;

        let url = WpHelpers.buildWallhavenSearchUrl({
            query: q,
            sorting: s,
            order: root.onlineOrder,
            topRange: root.onlineTopRange,
            page: p,
            categories: root.onlineCategories,
            purity: root.onlinePurity,
            resolution: r,
            atleast: root.onlineAtleast,
            ratios: root.onlineRatios,
            color: root.onlineColor
        });

        root.saveWallhavenConf();

        req.open("GET", url);
        if (root.onlineApiKey.trim() !== "") {
            req.setRequestHeader("X-API-Key", root.onlineApiKey.trim());
        }
        req.timeout = 12000;
        req.ontimeout = () => {
            root.isOnlineLoading = false;
            root.onlineErrorText = "wallhaven request timed out";
        };
        req.onerror = () => {
            root.isOnlineLoading = false;
            root.onlineErrorText = "network error contacting wallhaven";
        };
        req.onreadystatechange = () => {
            if (req.readyState === XMLHttpRequest.DONE) {
                root.isOnlineLoading = false;
                if (req.status === 200) {
                    let parsed = WpHelpers.parseWallhavenResponse(req.responseText);
                    root.onlineWallpapers = parsed.items;
                    root.onlineTotalPages = parsed.lastPage;
                    root.onlineTotalCount = parsed.total;
                } else if (req.status === 401) {
                    root.onlineErrorText = "nsfw purity requires a valid wallhaven api key (click shield icon)";
                } else if (req.status === 429) {
                    root.onlineErrorText = "wallhaven rate limit hit (45 req/min) — wait a few seconds";
                } else {
                    root.onlineErrorText = "wallhaven api returned status " + req.status;
                }
            }
        };
        req.send();
    }

    function downloadUrls(urls) {
        if (root.isBatchDownloading || !urls || urls.length === 0) return;
        root.isBatchDownloading = true;
        root.batchStatusText = urls.length === 1
            ? "downloading wallpaper..."
            : ("downloading " + urls.length + " wallpapers...");

        if (WallpaperService?.batchDownload) {
            WallpaperService.batchDownload(urls);
        } else {
            root.isBatchDownloading = false;
            batchStatusResetTimer.restart();
        }
    }

    function downloadCurrentSection() {
        let urls = [];
        if (root.activeTab === "online") {
            for (let i = 0; i < root.onlineWallpapers.length; i++) {
                let u = root.onlineWallpapers[i]?.fullUrl;
                if (u) urls.push(u);
            }
        }
        downloadUrls(urls);
    }

    // bar pill content
    Row {
        id: wpRow
        anchors.centerIn: parent
        spacing: 6

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Theme.iconWallpaper
            font.family: Theme.fontIcon
            font.variableAxes: Theme.iconAxes
            font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
            color: popup.open || wpMouse.containsMouse ? Theme.primary : Theme.on_surface

            Behavior on color { ColorAnimation { duration: Theme.animFast; easing.type: Theme.animColorEasing } }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: !Theme.isVertical && Theme.isTextIconSet
            text: "wall"
            font.family: Theme.fontFamily
            font.variableAxes: Theme.sansAxes
            font.pixelSize: Theme.fontSizeXs
            font.weight: Theme.fontWeightMedium
            color: Theme.on_surface
        }
    }

    Rectangle {
        visible: (WallpaperService?.mpvActive ?? false) || (WallpaperService?.awwwPaused ?? false)
        width: 5
        height: 5
        radius: 3
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 4
        color: (WallpaperService?.awwwPaused ?? false) ? Theme.warn : Theme.primary
    }

    HoverFlyoutHandler {
        id: wpHoverHandler
        popup: popup
        mouseArea: wpMouse
        updatePos: () => root.syncAnchor()
    }

    // left click opens browser, right click rolls random wallpaper, middle click toggles dark/light mode
    MouseArea {
        id: wpMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                root.rollRandomWallpaper();
                return;
            }
            if (mouse.button === Qt.MiddleButton) {
                if (WallpaperService?.setMode) {
                    WallpaperService.setMode(WallpaperService.currentMode === "dark" ? "light" : "dark");
                }
                return;
            }
            wpHoverHandler.handlePillClick();
        }
    }

    Connections {
        target: Settings
        function onRequestWallpaperToggle() {
            if (root.isTargetMonitorActive()) {
                root.syncAnchor();
                popup.open = !popup.open;
                if (popup.open) reloadLocalWallpapers();
            }
        }
        function onRequestWallpaperOpen() {
            if (root.isTargetMonitorActive()) {
                root.syncAnchor();
                popup.open = true;
                reloadLocalWallpapers();
            }
        }
        function onRequestWallpaperClose() {
            popup.open = false;
        }
    }

    PopupPanel {
        id: popup
        screen: root.barScreen
        wantsFocus: true
        keyboardFocusMode: WlrKeyboardFocus.OnDemand
        cardWidth: 760
        cardHeight: Math.min(640, (popup.screen?.height ?? 800) - 80)
        targetRelativeX: 0
        targetRelativeY: 0

        content: Item {
            id: wpContentWrap
            anchors.fill: parent

            Keys.onEscapePressed: (ev) => {
                if (root.tagAssignTarget) {
                    root.tagAssignTarget = null;
                    ev.accepted = true;
                } else if (root.showWpTagStudio) {
                    wpTagStudioOverlay.editingWpTagId = "";
                    root.showWpTagStudio = false;
                    ev.accepted = true;
                } else if (root.selectedDetailItem && root.selectedDetailItem.id) {
                    root.selectedDetailItem = null;
                    ev.accepted = true;
                }
            }

            ColumnLayout {
                anchors.fill: parent
                spacing: Theme.popupSpacing

                // top header
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Rectangle {
                        Layout.preferredWidth: 34
                        Layout.preferredHeight: 34
                        radius: Theme.radiusMd
                        color: Theme.primary_overlay
                        border.color: Theme.alpha(Theme.primary, 0.35)
                        border.width: 1

                        Text {
                            anchors.centerIn: parent
                            text: Theme.iconWallpaper
                            font.family: Theme.fontIcon
                            font.variableAxes: Theme.iconAxes
                            font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeSm : Theme.fontSizeLg
                            color: Theme.primary
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            text: "wallpapers & aesthetics"
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.pixelSize: Theme.fontSizeMd
                            font.weight: Theme.fontWeightBold
                            color: Theme.on_surface
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        Text {
                            text: {
                                if (root.batchStatusText !== "") return root.batchStatusText;
                                if (root.activeTab === "local") return localView.filteredCount + " wallpapers in local gallery";
                                if (root.activeTab === "online") {
                                    if (root.onlineShowSavedOnly) return root.wallhavenFavs.length + " bookmarked wallhaven picks";
                                    return root.onlineWallpapers.length > 0
                                        ? (root.onlineWallpapers.length + " results • page " + root.onlinePage + " / " + root.onlineTotalPages + (root.onlineTotalCount > 0 ? (" (" + root.onlineTotalCount + " total)") : ""))
                                        : "explore wallhaven community gallery";
                                }
                                if (root.activeTab === "live") return root.localLiveWallpapers.length + " local animated & video wallpapers";
                                return "matugen palette, awww transitions & mpvpaper";
                            }
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.weight: Theme.fontWeightRegular
                            font.pixelSize: Theme.fontSizeXs
                            color: root.batchStatusText !== "" ? Theme.primary : Theme.on_surface_variant
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    Item { Layout.fillWidth: true }

                    RowLayout {
                        spacing: 4
                        visible: root.activeTab !== "theme" && (Quickshell?.screens?.length ?? 0) > 1

                        WallpaperChip {
                            icon: Theme.iconWorkspaces
                            label: "all"
                            selected: (WallpaperService?.targetMonitor ?? "all") === "all"
                            chipHeight: 26
                            onClicked: if (WallpaperService) WallpaperService.targetMonitor = "all"
                        }

                        Repeater {
                            model: Quickshell?.screens ?? []
                            delegate: WallpaperChip {
                                required property var modelData
                                label: (modelData?.name ?? "screen").toLowerCase()
                                selected: WallpaperService?.targetMonitor === modelData.name
                                chipHeight: 26
                                onClicked: if (WallpaperService) WallpaperService.targetMonitor = modelData.name
                            }
                        }
                    }

                    WallpaperChip {
                        visible: WallpaperService?.mpvActive ?? false
                        icon: Theme.iconClose
                        label: "stop video"
                        chipHeight: 28
                        inactiveBg: Theme.error_overlay
                        inactiveFg: Theme.error
                        onClicked: if (WallpaperService?.stopLiveWallpaper) WallpaperService.stopLiveWallpaper()
                    }

                    WallpaperChip {
                        visible: root.activeTab === "online" && root.onlineWallpapers.length > 0
                        icon: root.isBatchDownloading ? Theme.iconRefresh : Theme.iconDownload
                        label: root.isBatchDownloading ? "saving..." : ("save page (" + root.onlineWallpapers.length + ")")
                        chipHeight: 28
                        selected: root.isBatchDownloading
                        onClicked: root.downloadCurrentSection()
                    }

                    IconButton {
                        icon: Theme.iconShuffle
                        iconSize: Theme.fontSizeSm
                        tooltip: "roll random wallpaper"
                        onClicked: root.rollRandomWallpaper()
                    }

                    IconButton {
                        icon: Theme.iconRefresh
                        iconSize: Theme.fontSizeSm
                        tooltip: "rescan / refresh current tab"
                        onClicked: {
                            if (root.activeTab === "local" || root.activeTab === "live") reloadLocalWallpapers();
                            else if (root.activeTab === "online") fetchWallhaven(onlineView.searchText, root.onlineSorting, 1, onlineView.resText);
                            else if (WallpaperService?.reapplyTheme) WallpaperService.reapplyTheme();
                        }
                    }

                    IconButton {
                        icon: Theme.iconClose
                        iconSize: Theme.fontSizeSm
                        tooltip: "close panel"
                        onClicked: popup.open = false
                    }
                }

                // segmented tab bar
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 38
                    radius: Theme.radiusMd
                    color: Theme.cardBg
                    border.color: Theme.cardBorder
                    border.width: 1

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 4
                        spacing: 4

                        Repeater {
                            model: [
                                { id: "local", label: "local gallery", icon: Theme.iconFolder },
                                { id: "online", label: "wallhaven", icon: Theme.iconGlobe },
                                { id: "live", label: "live / video", icon: Theme.iconFlame },
                                { id: "theme", label: "effects & theme", icon: Theme.iconPalette }
                            ]

                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: Theme.radiusPill

                                readonly property bool isSelected: root.activeTab === modelData.id

                                color: isSelected
                                    ? Theme.primary_overlay
                                    : (tabMouse.containsMouse ? Theme.widgetHover : "transparent")
                                border.color: isSelected ? Theme.primary : "transparent"
                                border.width: isSelected ? 1 : 0

                                Behavior on color { ColorAnimation { duration: Theme.animFast; easing.type: Theme.animColorEasing } }

                                RowLayout {
                                    anchors.centerIn: parent
                                    spacing: 6

                                    Text {
                                        visible: !Theme.isTextIconSet
                                        text: modelData.icon
                                        font.family: Theme.fontIcon
                                        font.variableAxes: Theme.iconAxes
                                        font.pixelSize: Theme.fontSizeSm
                                        color: isSelected ? Theme.primary : Theme.on_surface_variant
                                    }

                                    Text {
                                        text: modelData.label
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeSm
                                        font.weight: isSelected ? Theme.fontWeightBold : Theme.fontWeightMedium
                                        color: isSelected ? Theme.primary : Theme.on_surface_variant
                                    }
                                }

                                MouseArea {
                                    id: tabMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.activeTab = modelData.id;
                                        if (modelData.id === "local" && (root.allLocalWallpapers || []).length === 0) reloadLocalWallpapers();
                                        else if (modelData.id === "online" && root.onlineWallpapers.length === 0) fetchWallhaven(root.onlineQuery, root.onlineSorting, root.onlinePage, root.onlineResolution);
                                    }
                                }
                            }
                        }
                    }
                }

                WallpaperLocalTab {
                    id: localView
                    visible: root.activeTab === "local"
                    allLocalWallpapers: root.allLocalWallpapers
                    localCategoryFilter: root.localCategoryFilter
                    localSubCategoryFilter: root.localSubCategoryFilter
                    localTagFilter: root.localTagFilter
                    localMediaFilter: root.localMediaFilter
                    localSortMode: root.localSortMode
                    localSearchQuery: root.localSearchQuery
                    onCategoryFilterSelected: (cat) => {
                        root.localCategoryFilter = cat;
                        root.localSubCategoryFilter = "all";
                    }
                    onSubCategoryFilterSelected: (sub) => root.localSubCategoryFilter = sub
                    onTagFilterToggled: (tagId) => root.localTagFilter = (root.localTagFilter === tagId ? "all" : tagId)
                    onMediaFilterSelected: (media) => root.localMediaFilter = media
                    onSortModeToggled: root.localSortMode = (root.localSortMode === "name" ? "category" : "name")
                    onSearchQueryChangedByUser: (q) => root.localSearchQuery = q
                    onRollRandomRequested: root.rollRandomWallpaper()
                    onOpenTagStudioRequested: {
                        wpTagStudioOverlay.editingWpTagId = "";
                        root.showWpTagStudio = true;
                    }
                    onDetailsRequested: (item) => root.openLocalDetails(item)
                    onTagAssignRequested: (item) => root.openTagAssign(item, false)
                }

                WallpaperOnlineTab {
                    id: onlineView
                    visible: root.activeTab === "online"
                    onlineQuery: root.onlineQuery
                    onlineResolution: root.onlineResolution
                    nativeRes: root.nativeRes
                    onlineSorting: root.onlineSorting
                    onlineOrder: root.onlineOrder
                    onlineTopRange: root.onlineTopRange
                    onlineCategories: root.onlineCategories
                    onlinePurity: root.onlinePurity
                    onlineRatios: root.onlineRatios
                    onlineAtleast: root.onlineAtleast
                    onlineColor: root.onlineColor
                    onlineApiKey: root.onlineApiKey
                    onlinePage: root.onlinePage
                    onlineTotalPages: root.onlineTotalPages
                    onlineShowSavedOnly: root.onlineShowSavedOnly
                    showApiKeyRow: root.showApiKeyRow
                    isOnlineLoading: root.isOnlineLoading
                    onlineErrorText: root.onlineErrorText
                    displayedOnlineWallpapers: root.displayedOnlineWallpapers
                    onlineWallpapers: root.onlineWallpapers
                    wallhavenFavs: root.wallhavenFavs
                    localFilenameSet: root.localFilenameSet
                    onFetchRequested: (q, s, p, r) => root.fetchWallhaven(q, s, p, r)
                    onApiKeySaved: (key, refetch) => {
                        root.onlineApiKey = key;
                        root.saveWallhavenConf();
                        root.showApiKeyRow = false;
                        if (refetch && root.activeTab === "online") {
                            root.fetchWallhaven(onlineView.searchText, root.onlineSorting, 1, onlineView.resText);
                        }
                    }
                    onApiKeyCleared: {
                        root.onlineApiKey = "";
                        if (root.onlinePurity === "111" || root.onlinePurity === "001" || root.onlinePurity === "101") {
                            root.onlinePurity = "100";
                        }
                        root.saveWallhavenConf();
                        root.showApiKeyRow = false;
                    }
                    onToggleApiKeyRowRequested: root.showApiKeyRow = !root.showApiKeyRow
                    onToggleSavedOnlyRequested: {
                        root.onlineShowSavedOnly = !root.onlineShowSavedOnly;
                        if (!root.onlineShowSavedOnly && root.onlineWallpapers.length === 0) {
                            root.fetchWallhaven(onlineView.searchText, root.onlineSorting, 1, onlineView.resText);
                        }
                    }
                    onOrderToggled: {
                        root.onlineOrder = root.onlineOrder === "desc" ? "asc" : "desc";
                        root.fetchWallhaven(onlineView.searchText, root.onlineSorting, 1, onlineView.resText);
                    }
                    onTopRangeChangedByUser: (val) => {
                        root.onlineTopRange = val;
                        root.fetchWallhaven(onlineView.searchText, root.onlineSorting, 1, onlineView.resText);
                    }
                    onCategoriesChangedByUser: (val) => {
                        root.onlineCategories = val;
                        root.fetchWallhaven(onlineView.searchText, root.onlineSorting, 1, onlineView.resText);
                    }
                    onPurityChangedByUser: (val) => {
                        root.onlinePurity = val;
                        if ((val === "111" || val === "001") && root.onlineApiKey.trim() === "") {
                            root.showApiKeyRow = true;
                        }
                        root.fetchWallhaven(onlineView.searchText, root.onlineSorting, 1, onlineView.resText);
                    }
                    onRatiosChangedByUser: (val) => {
                        root.onlineRatios = val;
                        root.fetchWallhaven(onlineView.searchText, root.onlineSorting, 1, onlineView.resText);
                    }
                    onAtleastChangedByUser: (val) => {
                        root.onlineAtleast = val;
                        root.fetchWallhaven(onlineView.searchText, root.onlineSorting, 1, onlineView.resText);
                    }
                    onColorChangedByUser: (val) => {
                        root.onlineColor = val;
                        root.fetchWallhaven(onlineView.searchText, root.onlineSorting, 1, onlineView.resText);
                    }
                    onDownloadRequested: (urls) => root.downloadUrls(urls)
                    onDetailsRequested: (item) => root.openWallpaperDetails(item)
                    onFavoriteToggled: (item) => root.toggleFavWallhaven(item)
                    onTagAssignRequested: (item) => root.openTagAssign(item, true)
                }

                WallpaperLiveTab {
                    id: liveView
                    visible: root.activeTab === "live"
                    localLiveWallpapers: root.localLiveWallpapers
                    onDetailsRequested: (item) => root.openLocalDetails(item)
                    onTagAssignRequested: (item) => root.openTagAssign(item, false)
                }

                WallpaperThemeTab {
                    visible: root.activeTab === "theme"
                    onCopyColorHexRequested: (hexStr) => root.copyColorHex(hexStr)
                    onSaveAwwSettingRequested: (fn) => root.saveAwwSetting(fn)
                }
            }

            WallpaperDetailDrawer {
                selectedDetailItem: root.selectedDetailItem
                detailMeta: root.detailMeta
                isFavorite: WpHelpers.isFavWallhaven(root.wallhavenFavs, root.selectedDetailItem?.id)
                isSavedLocal: WpHelpers.hasLocalWallpaper(root.localFilenameSet, root.selectedDetailItem?.fullUrl || root.selectedDetailItem?.id)
                onCloseRequested: root.selectedDetailItem = null
                onFavoriteToggled: (item) => root.toggleFavWallhaven(item)
                onCopyColorHexRequested: (hexStr) => root.copyColorHex(hexStr)
                onCopyTextRequested: (val, lbl) => root.copyTextValue(val, lbl)
                onStatusMessage: (msg) => {
                    root.batchStatusText = msg;
                    batchStatusResetTimer.restart();
                }
                onSearchTagRequested: (tag) => {
                    onlineView.searchText = tag;
                    root.selectedDetailItem = null;
                    root.fetchWallhaven(tag, "relevance", 1, onlineView.resText);
                }
                onFindSimilarRequested: (simQuery) => {
                    onlineView.searchText = simQuery;
                    onlineView.resText = "";
                    root.selectedDetailItem = null;
                    root.fetchWallhaven(simQuery, "relevance", 1, "");
                }
                onTagAssignRequested: (item, isOnline) => root.openTagAssign(item, isOnline)
                onDownloadRequested: (urls) => root.downloadUrls(urls)
            }

            WallpaperTagStudio {
                id: wpTagStudioOverlay
                showOverlay: root.showWpTagStudio
                onCloseRequested: {
                    wpTagStudioOverlay.editingWpTagId = "";
                    root.showWpTagStudio = false;
                }
                onTagDeleted: (tagId) => {
                    if (root.localTagFilter === tagId) root.localTagFilter = "all";
                    if (root.onlineTagFilter === tagId) root.onlineTagFilter = "all";
                }
            }

            WallpaperTagAssign {
                target: root.tagAssignTarget
                onCloseRequested: root.tagAssignTarget = null
                onManageRequested: {
                    root.tagAssignTarget = null;
                    root.showWpTagStudio = true;
                }
            }
        }
    }
}
