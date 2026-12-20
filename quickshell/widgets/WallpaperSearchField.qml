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
    signal submitted(string value)
    signal cleared()

    function focusInput() {
        inputItem.forceActiveFocus();
    }

    Layout.fillWidth: true
    Layout.preferredHeight: 36
    color: Theme.cardBg
    radius: Theme.radiusMd
    border.color: inputItem.activeFocus ? Theme.primary : Theme.cardBorder
    border.width: 1

    Behavior on border.color { ColorAnimation { duration: Theme.animFast; easing.type: Theme.animColorEasing } }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 8
        spacing: 8

        Text {
            text: fieldRoot.icon
            font.family: Theme.fontIcon
            font.variableAxes: Theme.iconAxes
            font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
            color: inputItem.activeFocus ? Theme.primary : Theme.on_surface_variant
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
            selectByMouse: true
            activeFocusOnTab: true
            clip: true

            Text {
                text: fieldRoot.placeholder
                font.family: Theme.fontFamily
                font.variableAxes: Theme.sansAxes
                font.weight: Theme.fontWeightRegular
                font.pixelSize: Theme.fontSizeSm
                color: Theme.on_surface_disabled
                visible: inputItem.text.length === 0 && !inputItem.activeFocus
                anchors.verticalCenter: parent.verticalCenter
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
            height: 20
            implicitWidth: badgeLbl.implicitWidth + 12
            radius: Theme.radiusPill
            color: Theme.widgetBg
            border.color: Theme.widgetBorder
            border.width: 1

            Text {
                id: badgeLbl
                anchors.centerIn: parent
                text: fieldRoot.badgeText
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.weight: Theme.monoWeightRegular
                font.pixelSize: Theme.fontSizeXs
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
