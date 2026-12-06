// LockStudioField.qml — reusable themed text input for lock studio & auth message settings
import QtQuick
import QtQuick.Layouts
import ".."

Rectangle {
    id: fieldRoot

    property var lockRoot: null
    property var lockSurface: null
    property alias text: fieldInput.text
    property string placeholder: ""
    property alias inputActiveFocus: fieldInput.activeFocus
    signal edited(string newText)

    Layout.fillWidth: true
    Layout.preferredHeight: 32
    radius: lockRoot?.uiRadiusMd ?? Theme.radiusMd
    enabled: !(lockRoot?.studioLocked ?? false)
    opacity: (lockRoot?.studioLocked ?? false) ? 0.55 : 1.0
    color: lockRoot?.uiWidgetBg ?? Theme.widgetBg
    border.color: fieldInput.activeFocus
        ? (lockRoot?.uiAccent ?? Theme.primary)
        : (lockRoot?.uiWidgetBorder ?? Theme.widgetBorder)
    border.width: 1

    TextInput {
        id: fieldInput
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        verticalAlignment: TextInput.AlignVCenter
        font.family: Theme.fontFamily
        font.variableAxes: Theme.sansAxes
        font.weight: Theme.fontWeightRegular
        font.pixelSize: Theme.fontSizeXs
        color: fieldRoot.lockRoot?.uiTextPrimary ?? Theme.on_surface
        selectByMouse: true
        clip: true
        onTextEdited: fieldRoot.edited(text)
        onAccepted: if (fieldRoot.lockSurface?.claimSurfaceFocus) fieldRoot.lockSurface.claimSurfaceFocus()
        Keys.onEscapePressed: {
            if (fieldRoot.lockSurface) fieldRoot.lockSurface.optionsOpen = false;
            if (fieldRoot.lockSurface?.claimSurfaceFocus) fieldRoot.lockSurface.claimSurfaceFocus();
        }

        Text {
            anchors.fill: parent
            verticalAlignment: Text.AlignVCenter
            text: fieldRoot.placeholder
            font.family: Theme.fontFamily
            font.variableAxes: Theme.sansAxes
            font.pixelSize: Theme.fontSizeXs
            color: fieldRoot.lockRoot?.uiTextSecondary ?? Theme.on_surface_variant
            opacity: 0.6
            visible: fieldInput.text.length === 0 && fieldRoot.placeholder !== ""
            elide: Text.ElideRight
        }
    }
}
