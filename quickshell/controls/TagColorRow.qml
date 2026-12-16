// TagColorRow.qml — preset swatches + optional #hex color picker for custom tags
import QtQuick
import QtQuick.Layouts
import ".."
import "../theme/confFormat.mjs" as ConfFmt

RowLayout {
    id: root

    property string selectedColor: ""
    readonly property var swatches: [
        "",
        "#ff4d6d",
        "#f97316",
        "#eab308",
        "#22c55e",
        "#14b8a6",
        "#38bdf8",
        "#6366f1",
        "#a855f7",
        "#ec4899"
    ]

    signal colorPicked(string hexColor)

    spacing: 5
    implicitHeight: 26

    onSelectedColorChanged: {
        if (!hexInput.activeFocus && hexInput.text !== root.selectedColor) {
            hexInput.text = root.selectedColor;
        }
    }

    Repeater {
        model: root.swatches
        delegate: Rectangle {
            required property string modelData
            readonly property bool isCurrent: root.selectedColor.toLowerCase() === modelData.toLowerCase()
            width: modelData === "" ? 34 : 18
            height: 18
            radius: Theme.radiusPill
            color: modelData === "" ? Theme.widgetBg : modelData
            border.color: isCurrent ? Theme.on_surface : (swatchMa.containsMouse ? Theme.primary : Theme.outline_variant)
            border.width: isCurrent ? 2 : 1

            Text {
                visible: modelData === ""
                anchors.centerIn: parent
                text: "auto"
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.pixelSize: 9
                font.weight: isCurrent ? Theme.monoWeightBold : Theme.monoWeightRegular
                color: isCurrent ? Theme.primary : Theme.textSecondary
            }

            MouseArea {
                id: swatchMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    hexInput.focus = false;
                    root.selectedColor = modelData;
                    root.colorPicked(modelData);
                }
            }
        }
    }

    Rectangle {
        Layout.preferredWidth: 74
        Layout.preferredHeight: 22
        radius: Theme.radiusPill
        color: Theme.widgetBg
        border.color: hexInput.activeFocus ? Theme.primary : Theme.widgetBorder
        border.width: 1

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 6
            spacing: 4

            Rectangle {
                Layout.preferredWidth: 9
                Layout.preferredHeight: 9
                radius: 5
                color: ConfFmt.normalizeTagColor(root.selectedColor) !== ""
                    ? ConfFmt.normalizeTagColor(root.selectedColor)
                    : Theme.primary
            }

            TextInput {
                id: hexInput
                Layout.fillWidth: true
                verticalAlignment: TextInput.AlignVCenter
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.pixelSize: 9
                color: Theme.textPrimary
                selectByMouse: true
                maximumLength: 7

                Text {
                    text: "#hex"
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.pixelSize: 9
                    color: Theme.on_surface_disabled
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !hexInput.text && !hexInput.inputMethodComposing
                }

                onTextEdited: {
                    let norm = ConfFmt.normalizeTagColor(text);
                    if (norm !== "" || text.trim() === "") {
                        root.selectedColor = norm;
                        root.colorPicked(norm);
                    }
                }
            }
        }
    }
}
