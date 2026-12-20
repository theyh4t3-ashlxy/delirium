// WallpaperEmptyState.qml — centered loading/empty placeholder for WallpaperBrowser grids
import QtQuick
import QtQuick.Layouts
import ".."

Item {
    id: emptyRoot
    property string icon: Theme.iconFolder
    property string message: "no wallpapers found"
    property bool loading: false

    Layout.fillWidth: true
    Layout.fillHeight: true

    ColumnLayout {
        anchors.centerIn: parent
        spacing: 8

        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 48
            Layout.preferredHeight: 48
            radius: Theme.radiusPill
            color: Theme.widgetBg
            border.color: Theme.widgetBorder
            border.width: 1

            Text {
                anchors.centerIn: parent
                text: emptyRoot.loading ? Theme.iconRefresh : emptyRoot.icon
                font.family: Theme.fontIcon
                font.variableAxes: Theme.iconAxes
                font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeMd : Theme.fontSizeTitle
                color: emptyRoot.loading ? Theme.primary : Theme.on_surface_variant

                RotationAnimator on rotation {
                    running: emptyRoot.loading && !Theme.isTextIconSet
                    loops: Animation.Infinite
                    from: 0
                    to: 360
                    duration: 1000
                }
            }
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            text: emptyRoot.message
            font.family: Theme.fontFamily
            font.variableAxes: Theme.sansAxes
            font.weight: Theme.fontWeightRegular
            font.pixelSize: Theme.fontSizeSm
            color: Theme.on_surface_variant
            horizontalAlignment: Text.AlignHCenter
            lineHeight: 1.4
        }
    }
}
