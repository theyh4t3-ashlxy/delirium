import QtQuick
import QtQuick.Layouts
import ".."

Item {
    id: root

    property real from: 0.0
    property real to: 100.0
    property real stepSize: 1.0
    property real value: 0.0
    property string label: ""
    property string unit: ""
    property string icon: ""
    property bool showValue: true
    property color accentColor: Theme.primary
    property bool liveUpdate: true

    signal moved(real val)

    readonly property bool isSharp: Theme.widgetRadius <= 0
    implicitWidth: 240
    implicitHeight: (root.label !== "" || root.showValue) ? 46 : 26

    readonly property real span: Math.max(0.0001, root.to - root.from)
    readonly property real clampedValue: Math.max(root.from, Math.min(root.to, root.value))
    readonly property real fraction: Math.max(0.0, Math.min(1.0, (clampedValue - root.from) / span))
    readonly property color trackBg: (Theme.isGlass || Theme.isOled) ? Theme.widgetBg : Theme.tonalSurface(3)
    readonly property int innerSeamR: isSharp ? 0 : 2

    function setValueFromX(mouseX) {
        const usableW = Math.max(1, trackArea.width - handle.width);
        const relX = Math.max(0, Math.min(usableW, mouseX - (handle.width / 2)));
        let rawVal = root.from + (relX / usableW) * root.span;

        if (root.stepSize > 0) {
            rawVal = Math.round((rawVal - root.from) / root.stepSize) * root.stepSize + root.from;
        }
        rawVal = Math.max(root.from, Math.min(root.to, rawVal));
        if (Math.abs(root.value - rawVal) > 0.0001) {
            root.value = rawVal;
            root.moved(rawVal);
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 4

        RowLayout {
            Layout.fillWidth: true
            visible: root.label !== "" || root.showValue
            spacing: 6

            Text {
                visible: root.icon !== ""
                text: root.icon
                font.family: Theme.fontIcon
                font.variableAxes: Theme.iconAxes
                font.pixelSize: Theme.fontSizeSm
                color: mouseArea.pressed ? root.accentColor : Theme.on_surface_variant

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.effectsFastDuration
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.motionEffectsFast
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                visible: root.label !== ""
                text: root.label
                font.family: Theme.fontSans
                font.variableAxes: Theme.sansAxes
                font.pixelSize: Theme.fontSizeSm
                font.weight: Theme.fontWeightMedium
                color: Theme.on_surface
                elide: Text.ElideRight
            }

            Rectangle {
                visible: root.showValue
                implicitWidth: valText.implicitWidth + 12
                implicitHeight: 20
                radius: root.isSharp ? 0 : Math.round(height / 2)
                color: mouseArea.pressed
                    ? Theme.alpha(root.accentColor, 0.22)
                    : ((Theme.isGlass || Theme.isOled) ? Theme.pillBg : Theme.tonalSurface(2))
                border.color: (mouseArea.pressed || Theme.isOutlined)
                    ? Theme.alpha(root.accentColor, mouseArea.pressed ? 0.65 : 0.45)
                    : "transparent"
                border.width: (mouseArea.pressed || Theme.isOutlined) ? 1 : 0

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.effectsFastDuration
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.motionEffectsFast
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
                    id: valText
                    anchors.centerIn: parent
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: {
                        let v = root.value;
                        if (root.stepSize >= 1) {
                            return Math.round(v) + root.unit;
                        }
                        if (root.stepSize > 0 && root.stepSize < 0.1) {
                            return v.toFixed(2) + root.unit;
                        }
                        return v.toFixed(1) + root.unit;
                    }
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Theme.monoWeightBold
                    color: mouseArea.pressed ? root.accentColor : Theme.on_surface

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.effectsFastDuration
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Theme.motionEffectsFast
                        }
                    }
                }
            }
        }

        Item {
            id: trackArea
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: 24

            readonly property real trackH: mouseArea.pressed ? 14 : (mouseArea.containsMouse ? 12 : 10)
            readonly property real trackOuterR: root.isSharp ? 0 : Math.round(trackH / 2)
            readonly property real trackInnerR: root.isSharp ? 0 : Math.min(trackOuterR, root.innerSeamR)
            readonly property real gap: 5
            readonly property real handleCenter: handle.x + (handle.width * 0.5)

            // active pill segment ending cleanly before the vertical handle bar
            Rectangle {
                id: activeTrack
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                height: trackArea.trackH
                width: Math.max(0, Math.min(trackArea.width, trackArea.handleCenter - (handle.width * 0.5) - trackArea.gap))
                visible: width > 0.5
                topLeftRadius: trackArea.trackOuterR
                bottomLeftRadius: trackArea.trackOuterR
                topRightRadius: Math.min(width / 2, trackArea.trackInnerR)
                bottomRightRadius: Math.min(width / 2, trackArea.trackInnerR)
                color: mouseArea.pressed
                    ? Theme.statePress(root.accentColor, Theme.on_primary)
                    : (mouseArea.containsMouse ? Theme.stateHover(root.accentColor, Theme.on_primary) : root.accentColor)
                border.width: Theme.isOutlined ? 1 : 0
                border.color: root.accentColor

                Behavior on height {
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

            // inactive pill segment starting cleanly after the vertical handle bar
            Rectangle {
                id: inactiveTrack
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: trackArea.trackH
                width: Math.max(0, Math.min(trackArea.width, trackArea.width - (trackArea.handleCenter + (handle.width * 0.5) + trackArea.gap)))
                visible: width > 0.5
                topLeftRadius: Math.min(width / 2, trackArea.trackInnerR)
                bottomLeftRadius: Math.min(width / 2, trackArea.trackInnerR)
                topRightRadius: trackArea.trackOuterR
                bottomRightRadius: trackArea.trackOuterR
                color: root.trackBg
                border.width: Theme.isOutlined ? 1 : 0
                border.color: Theme.widgetBorder

                Behavior on height {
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

                // subtle end stop dot
                Rectangle {
                    anchors.right: parent.right
                    anchors.rightMargin: 3
                    anchors.verticalCenter: parent.verticalCenter
                    width: 4
                    height: 4
                    radius: root.isSharp ? 0 : 2
                    visible: parent.width >= parent.height + 4 && root.fraction < 0.96
                    color: Theme.alpha(root.accentColor, 0.55)
                }
            }

            // subtle pressed halo centered on the vertical handle bar
            Rectangle {
                anchors.centerIn: handle
                width: mouseArea.pressed ? 14 : 0
                height: mouseArea.pressed ? Math.min(22, trackArea.height) : 0
                radius: root.isSharp ? 0 : Math.round(Math.min(width, height) / 2)
                color: Theme.alpha(root.accentColor, 0.16)
                opacity: mouseArea.pressed ? 1.0 : 0.0
                visible: opacity > 0.01

                Behavior on width {
                    NumberAnimation {
                        duration: Theme.spatialFastDuration
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.motionSpatialFast
                    }
                }
                Behavior on height {
                    NumberAnimation {
                        duration: Theme.spatialFastDuration
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.motionSpatialFast
                    }
                }
                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.effectsFastDuration
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.motionEffectsFast
                    }
                }
            }

            // crisp vertical pill handle bar
            Rectangle {
                id: handle
                width: mouseArea.pressed ? 3 : 4
                height: mouseArea.pressed ? 20 : (mouseArea.containsMouse ? 18 : 16)
                radius: root.isSharp ? 0 : Math.round(width / 2)
                x: Math.max(0, Math.min(trackArea.width - width, root.fraction * (trackArea.width - width)))
                anchors.verticalCenter: parent.verticalCenter
                color: root.accentColor

                Behavior on width {
                    NumberAnimation {
                        duration: Theme.spatialFastDuration
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.motionSpatialFast
                    }
                }
                Behavior on height {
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
                Behavior on x {
                    enabled: !mouseArea.pressed
                    NumberAnimation {
                        duration: Theme.effectsDefaultDuration
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.motionEffectsDefault
                    }
                }
            }

            MouseArea {
                id: mouseArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                preventStealing: true

                onPressed: (mouse) => root.setValueFromX(mouse.x)
                onPositionChanged: (mouse) => {
                    if (pressed) root.setValueFromX(mouse.x);
                }
                onWheel: (wheel) => {
                    const step = root.stepSize > 0 ? root.stepSize : 1.0;
                    const delta = wheel.angleDelta.y > 0 ? step : -step;
                    const nextVal = Math.max(root.from, Math.min(root.to, root.value + delta));
                    if (Math.abs(root.value - nextVal) > 0.0001) {
                        root.value = nextVal;
                        root.moved(nextVal);
                    }
                }
            }
        }
    }
}
