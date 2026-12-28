import QtQuick
import QtQuick.Layouts
import ".."

ColumnLayout {
    id: catHdr
    property string title: ""
    property string icon: ""
    property string subtitle: ""

    readonly property bool isSharp: Theme.widgetRadius <= 0

    Layout.fillWidth: true
    Layout.topMargin: 10
    Layout.bottomMargin: 2
    spacing: 3

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Rectangle {
            visible: catHdr.icon !== ""
            Layout.preferredWidth: 24
            Layout.preferredHeight: 24
            radius: catHdr.isSharp ? 0 : Theme.innerRadius(Theme.radiusMd, 2)
            color: Theme.primary_overlay
            border.color: Theme.isOutlined ? Theme.alpha(Theme.primary, 0.5) : "transparent"
            border.width: Theme.isOutlined ? 1 : 0

            Text {
                anchors.centerIn: parent
                text: catHdr.icon
                font.family: Theme.fontIcon
                font.variableAxes: Theme.iconAxes
                font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
                color: Theme.primary
            }
        }

        Text {
            text: catHdr.title
            font.family: Theme.fontDisplay
            font.variableAxes: Theme.displayAxes
            font.pixelSize: Theme.fontSizeSm
            font.weight: Theme.fontWeightBold
            color: Theme.textPrimary
            Layout.alignment: Qt.AlignVCenter
        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Theme.isOutlined
                ? Theme.widgetBorder
                : Theme.alpha(Theme.outline_variant, Theme.isLightMode ? 0.30 : 0.22)
            Layout.alignment: Qt.AlignVCenter
        }
    }

    Text {
        visible: catHdr.subtitle !== ""
        text: catHdr.subtitle
        Layout.leftMargin: catHdr.icon !== "" ? 32 : 0
        Layout.fillWidth: true
        font.family: Theme.fontFamily
        font.variableAxes: Theme.sansAxes
        font.weight: Theme.fontWeightRegular
        font.pixelSize: Theme.fontSizeXs
        color: Theme.textSecondary
        wrapMode: Text.Wrap
    }
}
