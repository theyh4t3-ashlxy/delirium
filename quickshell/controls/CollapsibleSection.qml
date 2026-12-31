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

    readonly property bool isSharp: Theme.widgetRadius <= 0
    readonly property int cardRadius: isSharp ? 0 : Theme.radiusLg

    implicitWidth: 320
    implicitHeight: headerRow.height + (root.collapsed ? 0 : (bodyContainer.implicitHeight + 4))

    radius: cardRadius
    color: (Theme.isGlass || Theme.isOled) ? Theme.cardBg : Theme.tonalSurface(1)
    border.width: (Theme.isOutlined || Theme.isGlass) ? Math.max(1, Theme.popupBorderWidth) : 0
    border.color: Theme.isOutlined ? Theme.cardBorder : (Theme.isGlass ? Theme.glassBorder : "transparent")
    clip: true

    Rectangle {
        visible: Theme.isGlass && (root.width > root.cardRadius * 2)
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: root.cardRadius
        anchors.rightMargin: root.cardRadius
        height: 1
        color: Theme.glassHighlight
        z: 2
    }

    Behavior on implicitHeight {
        NumberAnimation {
            duration: Theme.spatialDefaultDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.motionSpatialDefault
        }
    }
    Behavior on color {
        ColorAnimation {
            duration: Theme.effectsFastDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.motionEffectsFast
        }
    }

    Column {
        anchors.fill: parent
        anchors.margins: (Theme.isOutlined || Theme.isGlass) ? 1 : 0

        Rectangle {
            id: headerRow
            width: parent.width
            height: 40
            readonly property int padR: root.isSharp ? 0 : Theme.innerRadius(root.cardRadius, (Theme.isOutlined || Theme.isGlass) ? 1 : 0)
            topLeftRadius: padR
            topRightRadius: padR
            bottomLeftRadius: root.collapsed ? padR : 0
            bottomRightRadius: root.collapsed ? padR : 0
            color: {
                if (headerMouse.pressed) return Theme.alpha(Theme.on_surface, 0.12);
                if (headerMouse.containsMouse) return Theme.alpha(Theme.on_surface, 0.08);
                return "transparent";
            }

            Behavior on bottomLeftRadius {
                NumberAnimation {
                    duration: Theme.spatialFastDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.motionSpatialFast
                }
            }
            Behavior on bottomRightRadius {
                NumberAnimation {
                    duration: Theme.spatialFastDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.motionSpatialFast
                }
            }
            Behavior on color {
                ColorAnimation {
                    duration: Theme.effectsFastDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.motionEffectsFast
                }
            }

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
                    font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeMd
                    color: root.collapsed ? Theme.on_surface_variant : root.accentColor

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.effectsFastDuration
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Theme.motionEffectsFast
                        }
                    }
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
                    radius: root.isSharp ? 0 : Math.round(height / 2)
                    color: Theme.primary_overlay
                    border.color: Theme.isOutlined ? Theme.alpha(Theme.primary, 0.45) : "transparent"
                    border.width: Theme.isOutlined ? 1 : 0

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
                    color: headerMouse.containsMouse ? root.accentColor : Theme.on_surface_variant
                    rotation: root.collapsed ? -90 : 0

                    Behavior on rotation {
                        NumberAnimation {
                            duration: Theme.spatialFastDuration
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Theme.motionSpatialFast
                        }
                    }
                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.effectsFastDuration
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Theme.motionEffectsFast
                        }
                    }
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

        Item {
            id: bodyContainer
            width: parent.width
            implicitHeight: contentCol.implicitHeight + 16
            height: root.collapsed ? 0 : implicitHeight
            clip: true
            opacity: root.collapsed ? 0 : 1
            visible: height > 0.5

            Behavior on height {
                NumberAnimation {
                    duration: Theme.spatialDefaultDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.motionSpatialDefault
                }
            }
            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.effectsFastDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.motionEffectsFast
                }
            }

            Column {
                id: contentCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                anchors.topMargin: 4
                anchors.bottomMargin: 10
                spacing: 8
            }
        }
    }
}
