// WallpaperLiveTab.qml — live video/gif wallpaper URL input, engine controls, and local grid
import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."
import "../controls"
import "../services"
import "../theme/confFormat.mjs" as ConfFmt
import "wallpaperHelpers.mjs" as WpHelpers

ColumnLayout {
    id: liveTab

    property var localLiveWallpapers: []

    signal detailsRequested(var item)
    signal tagAssignRequested(var item)

    function focusInput() {
        liveUrlField.focusInput();
    }

    Layout.fillWidth: true
    Layout.fillHeight: true
    spacing: 8

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        WallpaperSearchField {
            id: liveUrlField
            icon: Theme.iconFlame
            badgeText: liveTab.localLiveWallpapers.length + " local"
            placeholder: "paste video url or local path (.mp4, .webm, .gif)..."
            onSubmitted: (val) => {
                if (val.trim() !== "" && WallpaperService?.setWallpaper) {
                    WallpaperService.setWallpaper(val.trim());
                }
            }
        }

        IconButton {
            Layout.preferredWidth: 38
            Layout.preferredHeight: 38
            icon: Theme.iconClipboard
            iconSize: Theme.fontSizeSm
            tooltip: "paste from clipboard"
            onClicked: {
                let clip = Quickshell?.clipboardText ? Quickshell.clipboardText.trim() : "";
                if (clip !== "") liveUrlField.text = clip;
            }
        }

        WallpaperChip {
            icon: Theme.iconCheck
            label: "apply"
            chipHeight: 38
            selected: liveUrlField.text.trim() !== ""
            onClicked: {
                if (liveUrlField.text.trim() !== "" && WallpaperService?.setWallpaper) {
                    WallpaperService.setWallpaper(liveUrlField.text.trim());
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        WallpaperChip {
            icon: Theme.iconClose
            label: (WallpaperService?.mpvActive ?? false) ? "stop active video" : "stop video"
            chipHeight: 28
            selected: WallpaperService?.mpvActive ?? false
            activeBg: Theme.error_overlay
            activeFg: Theme.error
            onClicked: if (WallpaperService?.stopLiveWallpaper) WallpaperService.stopLiveWallpaper()
        }

        WallpaperChip {
            icon: (WallpaperService?.awwwPaused ?? false) ? Theme.iconPlay : Theme.iconPause
            label: (WallpaperService?.awwwPaused ?? false) ? "resume gif engine" : "pause gif engine"
            chipHeight: 28
            selected: WallpaperService?.awwwPaused ?? false
            onClicked: if (WallpaperService?.toggleAwwwPause) WallpaperService.toggleAwwwPause()
        }

        WallpaperChip {
            icon: Theme.iconTrash
            label: "clear awww cache"
            chipHeight: 28
            onClicked: if (WallpaperService?.clearAwwwCache) WallpaperService.clearAwwwCache()
        }

        Item { Layout.fillWidth: true }
    }

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: liveTab.localLiveWallpapers.length > 0

        GridView {
            id: liveGrid
            anchors.fill: parent
            anchors.rightMargin: contentHeight > height ? 8 : 0
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            cacheBuffer: 360
            cellWidth: width / 3
            cellHeight: cellWidth * 0.65
            model: liveTab.localLiveWallpapers

        WheelHandler {
            orientation: Qt.Vertical
            target: parent
        }

        delegate: WallpaperCard {
            required property var modelData
            readonly property string targetPath: modelData?.path || modelData?.url || ""
            width: liveGrid.cellWidth
            height: liveGrid.cellHeight
            thumbUrl: modelData?.thumb || targetPath
            titleText: modelData?.name || "live wallpaper"
            badgeText: modelData?.isVideo ? "video" : "gif"
            tagText: modelData?.ext || "live"
            tagAccent: true
            isSelected: targetPath !== "" && targetPath === WallpaperService?.currentWallpaperPath
            allowDetails: true
            allowTag: true
            customTags: WpHelpers.getWallpaperTags(WpHelpers.getWpKey(modelData), Settings?.wallpaperCustomTags ?? [], ConfFmt.normalizeTagColor)
            onApplyRequested: {
                if (WallpaperService?.applyLocalWallpaper) {
                    WallpaperService.applyLocalWallpaper(targetPath);
                }
            }
            onDetailsRequested: liveTab.detailsRequested(modelData)
            onTagRequested: liveTab.tagAssignRequested(modelData)
        }
        }

        TabScrollTrack {
            target: liveGrid
            anchors.right: parent.right
            rightInset: 0
            verticalInset: 4
        }
    }

    WallpaperEmptyState {
        visible: liveTab.localLiveWallpapers.length === 0
        icon: Theme.iconFlame
        message: "no local animated wallpapers found\ndrop .mp4, .webm, or .gif files into ~/.wallpapers"
    }
}
