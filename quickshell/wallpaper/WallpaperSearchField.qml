// WallpaperSearchField.qml — compact search/hex/url field for WallpaperBrowser
import QtQuick
import QtQuick.Layouts
import ".."
import "../controls"

Rectangle {
    id: fieldRoot
    property alias text: inputItem.text
    readonly property bool inputActiveFocus: inputItem.activeFocus
    property string placeholder: ""
    property string icon: Theme.iconSearch
    property string badgeText: ""
    property bool monoFont: false
    property int echoMode: TextInput.Normal
    signal submitted(string value)
    signal cleared()

    function focusInput() {
        inputItem.forceActiveFocus();
    }

    readonly property bool isSharp: Theme.widgetRadius === 0
    readonly property int maxCap: isSharp ? 0 : Math.round(height / 2)

    Layout.fillWidth: true
    Layout.preferredHeight: 38
    color: inputItem.activeFocus ? Theme.tonalSurface(3) : (fieldHover.hovered ? Theme.tonalSurface(3) : Theme.tonalSurface(2))
    radius: isSharp ? 0 : Math.min(Theme.radiusPill, Math.round(height / 2))
    border.color: inputItem.activeFocus ? Theme.primary : (fieldHover.hovered ? Theme.alpha(Theme.primary, 0.35) : (Theme.isOutlined ? Theme.cardBorder : "transparent"))
    border.width: inputItem.activeFocus ? 2 : ((Theme.isOutlined || fieldHover.hovered) ? 1 : 0)

    HoverHandler { id: fieldHover }

    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
    Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: fieldRoot.isSharp ? 10 : 14
        anchors.rightMargin: fieldRoot.isSharp ? 8 : 10
        spacing: 8

        Text {
            text: fieldRoot.icon
            font.family: Theme.fontIcon
            font.variableAxes: Theme.iconAxes
            font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
            color: inputItem.activeFocus ? Theme.primary : Theme.on_surface_variant
            scale: inputItem.activeFocus ? 1.08 : 1.0

            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
            Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        }

        TextInput {
            id: inputItem
            Layout.fillWidth: true
            Layout.fillHeight: true
            verticalAlignment: TextInput.AlignVCenter
            font.family: fieldRoot.monoFont ? Theme.fontMono : Theme.fontFamily
            font.variableAxes: fieldRoot.monoFont ? Theme.monoAxes : Theme.sansAxes
            font.weight: fieldRoot.monoFont ? Theme.monoWeightRegular : Theme.fontWeightRegular
            font.pixelSize: Theme.fontSizeSm
            color: Theme.on_surface
            selectionColor: Theme.primary_overlay
            selectedTextColor: Theme.on_surface
            selectByMouse: true
            activeFocusOnTab: true
            echoMode: fieldRoot.echoMode
            clip: true

            Text {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: fieldRoot.placeholder
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.variableAxes: Theme.sansAxes
                font.weight: Theme.fontWeightRegular
                font.pixelSize: Theme.fontSizeSm
                color: Theme.on_surface_disabled
                visible: inputItem.text.length === 0 && !inputItem.activeFocus
            }

            Keys.onPressed: (event) => {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    fieldRoot.submitted(inputItem.text);
                    event.accepted = true;
                }
            }
        }

        Rectangle {
            visible: fieldRoot.badgeText !== ""
            height: 22
            implicitWidth: badgeLbl.implicitWidth + 12
            radius: fieldRoot.isSharp ? 0 : Math.min(Math.round(height / 2), Theme.innerRadius(fieldRoot.radius, 8))
            color: Theme.tonalSurface(4)
            border.color: Theme.isOutlined ? Theme.widgetBorder : "transparent"
            border.width: Theme.isOutlined ? 1 : 0

            Text {
                id: badgeLbl
                anchors.centerIn: parent
                text: fieldRoot.badgeText
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.weight: Theme.monoWeightMedium
                font.pixelSize: Theme.fontSizeXs
                font.features: ({ "tnum": 1 })
                color: Theme.on_surface_variant
            }
        }

        IconButton {
            icon: Theme.iconClose
            iconSize: Theme.fontSizeXs
            tooltip: "clear"
            visible: inputItem.text.length > 0
            onClicked: {
                inputItem.text = "";
                fieldRoot.cleared();
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.IBeamCursor
        propagateComposedEvents: true
        onPressed: (mouse) => {
            inputItem.forceActiveFocus();
            mouse.accepted = false;
        }
    }
}
