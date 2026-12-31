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
            Layout.preferredWidth: 52
            Layout.preferredHeight: 52
            radius: Theme.widgetRadius === 0 ? 0 : (emptyRoot.loading ? 16 : 26)
            color: emptyRoot.loading ? Theme.primary_overlay : Theme.tonalSurface(2)
            border.color: Theme.isOutlined ? (emptyRoot.loading ? Theme.primary : Theme.widgetBorder) : "transparent"
            border.width: Theme.isOutlined ? 1 : 0

            Behavior on radius { NumberAnimation { duration: Theme.spatialDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialDefault } }
            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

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
            textFormat: Text.PlainText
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
