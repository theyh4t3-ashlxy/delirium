import QtQuick
import QtQuick.Layouts
import ".."

Rectangle {
    id: root

    property string title: ""
    property string subtitle: ""
    property string icon: ""
    property string badge: ""
    property bool collapsed: false
    property color accentColor: Theme.primary

    default property alias content: contentCol.data

    implicitWidth: 320
    implicitHeight: headerRow.height + (root.collapsed ? 0 : (bodyContainer.implicitHeight + 8))

    radius: Theme.radiusMd
    color: Theme.cardBg
    border.width: Theme.popupBorderWidth
    border.color: Theme.cardBorder
    clip: true

    Rectangle {
        visible: Theme.isGlass
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        color: Theme.glassHighlight
        z: 2
    }

    Behavior on implicitHeight {
        NumberAnimation { duration: Theme.animNormal; easing.type: Theme.animEasing }
    }

    Column {
        anchors.fill: parent
        anchors.margins: 1

        // Clickable Section Header
        Rectangle {
            id: headerRow
            width: parent.width
            height: 38
            radius: root.collapsed ? Theme.radiusMd : (Theme.radiusMd > 0 ? Theme.radiusMd - 1 : 0)
            color: headerMouse.pressed
                ? Theme.widgetActive
                : (headerMouse.containsMouse ? Theme.widgetHover : "transparent")

            Behavior on color { ColorAnimation { duration: Theme.animFast; easing.type: Theme.animColorEasing } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 8

                Text {
                    visible: root.icon !== ""
                    text: root.icon
                    font.family: Theme.fontIcon
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: Theme.fontSizeMd
                    color: root.collapsed ? Theme.on_surface_variant : root.accentColor

                    Behavior on color { ColorAnimation { duration: Theme.animFast; easing.type: Theme.animColorEasing } }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        text: root.title
                        font.family: Theme.fontDisplay
                        font.variableAxes: Theme.displayAxes
                        font.pixelSize: Theme.fontSizeSm
                        font.weight: Theme.fontWeightBold
                        color: Theme.on_surface
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: root.subtitle !== ""
                        text: root.subtitle
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.weight: Theme.fontWeightRegular
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.on_surface_variant
                        elide: Text.ElideRight
                    }
                }

                Rectangle {
                    visible: root.badge !== ""
                    implicitWidth: badgeText.implicitWidth + 10
                    implicitHeight: 18
                    radius: Theme.radiusPill
                    color: Theme.primary_overlay
                    border.color: Theme.alpha(Theme.primary, 0.35)
                    border.width: 1

                    Text {
                        id: badgeText
                        anchors.centerIn: parent
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: root.badge
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Theme.monoWeightBold
                        color: Theme.primary
                    }
                }

                Text {
                    text: Theme.iconChevronDown
                    font.family: Theme.fontIcon
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: Theme.fontSizeSm
                    color: headerMouse.containsMouse ? Theme.primary : Theme.on_surface_variant
                    rotation: root.collapsed ? -90 : 0

                    Behavior on rotation {
                        NumberAnimation { duration: Theme.animNormal; easing.type: Theme.animEasing }
                    }
                    Behavior on color { ColorAnimation { duration: Theme.animFast; easing.type: Theme.animColorEasing } }
                }
            }

            MouseArea {
                id: headerMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.collapsed = !root.collapsed
            }
        }

        // Expandable Body Container
        Item {
            id: bodyContainer
            width: parent.width
            implicitHeight: contentCol.implicitHeight + 8
            height: root.collapsed ? 0 : implicitHeight
            clip: true
            opacity: root.collapsed ? 0 : 1
            visible: height > 0

            Behavior on height {
                NumberAnimation { duration: Theme.animNormal; easing.type: Theme.animEasing }
            }
            Behavior on opacity {
                NumberAnimation { duration: Theme.animNormal; easing.type: Theme.animEasing }
            }

            Column {
                id: contentCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 8
                spacing: 8
            }
        }
    }
}
