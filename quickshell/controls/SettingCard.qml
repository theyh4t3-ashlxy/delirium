import QtQuick
import QtQuick.Layouts
import ".."

Rectangle {
    id: root

    property string title: ""
    property string subtitle: ""
    property string icon: ""
    property int tonalLevel: 1
    default property alias content: cardCol.data

    readonly property bool isSharp: Theme.widgetRadius <= 0
    readonly property int padH: Theme.widgetPaddingH + 4
    readonly property int padV: Theme.widgetPaddingV + 6
    readonly property int cardRadius: isSharp ? 0 : Theme.radiusLg
    readonly property int contentRadius: isSharp ? 0 : Theme.innerRadius(cardRadius, Math.min(padH, padV))

    Layout.fillWidth: true
    width: parent ? parent.width : undefined
    implicitHeight: (headerRow.visible ? (headerRow.implicitHeight + 8) : 0) + cardCol.implicitHeight + (padV * 2)
    radius: cardRadius
    color: (Theme.isGlass || Theme.isOled) ? Theme.cardBg : Theme.tonalSurface(root.tonalLevel)
    border.color: Theme.isOutlined ? Theme.cardBorder : (Theme.isGlass ? Theme.glassBorder : "transparent")
    border.width: (Theme.isOutlined || Theme.isGlass) ? Math.max(1, Theme.popupBorderWidth) : 0
    clip: true

    Behavior on color {
        ColorAnimation {
            duration: Theme.effectsFastDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.motionEffectsFast
        }
    }

    Rectangle {
        visible: Theme.isGlass && (root.width > root.cardRadius * 2)
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: root.cardRadius
        anchors.rightMargin: root.cardRadius
        height: 1
        color: Theme.glassHighlight
    }

    Column {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: root.padH
        anchors.rightMargin: root.padH
        anchors.topMargin: root.padV
        spacing: 8

        RowLayout {
            id: headerRow
            visible: root.title !== "" || root.subtitle !== "" || root.icon !== ""
            width: parent.width
            spacing: 8

            Rectangle {
                visible: root.icon !== ""
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                radius: root.isSharp ? 0 : Math.min(Math.round(height / 2), root.contentRadius)
                color: Theme.primary_overlay

                Text {
                    anchors.centerIn: parent
                    text: root.icon
                    font.family: Theme.fontIcon
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
                    color: Theme.primary
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    visible: root.title !== ""
                    Layout.fillWidth: true
                    text: root.title
                    font.family: Theme.fontDisplay
                    font.variableAxes: Theme.displayAxes
                    font.pixelSize: Theme.fontSizeSm
                    font.weight: Theme.fontWeightBold
                    color: Theme.textPrimary
                    elide: Text.ElideRight
                }

                Text {
                    visible: root.subtitle !== ""
                    Layout.fillWidth: true
                    text: root.subtitle
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Theme.fontWeightRegular
                    color: Theme.textSecondary
                    elide: Text.ElideRight
                }
            }
        }

        Column {
            id: cardCol
            width: parent.width
            spacing: 6
        }
    }
}
