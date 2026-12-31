// TagColorRow.qml — preset swatches + optional #hex color picker for custom tags
import QtQuick
import QtQuick.Layouts
import ".."
import "../theme/confFormat.mjs" as ConfFmt

RowLayout {
    id: root

    property string selectedColor: ""
    readonly property bool isSharp: Theme.widgetRadius <= 0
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
            width: modelData === "" ? 36 : 18
            height: 18
            radius: root.isSharp ? 0 : Math.round(height / 2)
            color: modelData === ""
                ? ((Theme.isGlass || Theme.isOled) ? Theme.widgetBg : Theme.tonalSurface(2))
                : modelData
            border.color: isCurrent
                ? Theme.on_surface
                : (swatchMa.containsMouse ? Theme.primary : (Theme.isOutlined ? Theme.outline_variant : "transparent"))
            border.width: isCurrent ? 2 : ((swatchMa.containsMouse || Theme.isOutlined) ? 1 : 0)
            scale: swatchMa.pressed ? 0.90 : (isCurrent ? 1.08 : 1.0)

            Behavior on scale {
                NumberAnimation {
                    duration: Theme.spatialFastDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.motionSpatialFast
                }
            }
            Behavior on border.color {
                ColorAnimation {
                    duration: Theme.effectsFastDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.motionEffectsFast
                }
            }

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
        radius: root.isSharp ? 0 : Math.round(height / 2)
        color: (Theme.isGlass || Theme.isOled) ? Theme.widgetBg : Theme.tonalSurface(2)
        border.color: hexInput.activeFocus ? Theme.primary : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
        border.width: (hexInput.activeFocus || Theme.isOutlined) ? 1 : 0

        Behavior on border.color {
            ColorAnimation {
                duration: Theme.effectsFastDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.motionEffectsFast
            }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 6
            spacing: 4

            Rectangle {
                Layout.preferredWidth: 9
                Layout.preferredHeight: 9
                radius: root.isSharp ? 0 : Math.round(height / 2)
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
                clip: true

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
