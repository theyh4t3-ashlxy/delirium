import QtQuick
import ".."

Item {
    id: root

    property real value: 0.0
    property real from: 0.0
    property real to: 1.0

    property bool playing: false
    property bool wavy: true
    property bool interactive: true

    property color primaryColor: Theme.primary
    property color trackColor: Theme.surface_container_highest
    property real lineWidth: 5
    property real waveAmplitude: 4.5
    property real waveFrequency: 5.5
    property real audioPeak: 0.0

    signal seekRequested(real position)
    signal moved(real position)

    implicitWidth: 200
    implicitHeight: Math.max(28, Math.round(lineWidth + (waveAmplitude * 2) + 14))

    readonly property bool isSharp: Theme.widgetRadius <= 0

    property real targetProgress: {
        if (to <= from) return 0.0;
        return Math.max(0.0, Math.min(1.0, (value - from) / (to - from)));
    }
    property real progress: targetProgress
    readonly property real clampedProgress: Math.max(0.0, Math.min(1.0, progress))
    Behavior on progress {
        enabled: !mouseArea.pressed
        NumberAnimation {
            duration: Theme.effectsDefaultDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.motionEffectsDefault
        }
    }

    property real currentAmplitude: (playing && wavy && audioPeak > 0.002) ? (waveAmplitude * (1.0 + (audioPeak * 0.35))) : (playing && wavy ? waveAmplitude * 0.55 : 0.0)
    Behavior on currentAmplitude {
        NumberAnimation {
            duration: Theme.spatialDefaultDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.motionSpatialDefault
        }
    }

    property real phase: 0.0
    NumberAnimation {
        id: waveAnim
        target: root
        property: "phase"
        from: 0.0
        to: Math.PI * 2
        duration: 2200
        loops: Animation.Infinite
        running: root.playing && root.wavy && root.visible && Math.max(0, root.currentAmplitude) > 0.1
    }

    onPhaseChanged: canvas.requestPaint()
    onCurrentAmplitudeChanged: canvas.requestPaint()
    onProgressChanged: canvas.requestPaint()
    onWidthChanged: canvas.requestPaint()
    onPrimaryColorChanged: canvas.requestPaint()
    onTrackColorChanged: canvas.requestPaint()

    readonly property real playedX: {
        let startX = lineWidth / 2;
        let endX = width - (lineWidth / 2);
        return startX + (Math.max(0, endX - startX) * clampedProgress);
    }

    readonly property real playedY: {
        let centerY = height / 2;
        let startX = lineWidth / 2;
        let endX = width - (lineWidth / 2);
        let effectiveTrackWidth = Math.max(1, endX - startX);
        let normX = (playedX - startX) / effectiveTrackWidth;
        if (currentAmplitude > 0.1) {
            return centerY + currentAmplitude * Math.sin((waveFrequency * 2 * Math.PI * normX) + phase);
        }
        return centerY;
    }

    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true

        onPaint: {
            let ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);

            if (root.width <= 0 || root.height <= 0) return;

            let centerY = Math.round(height / 2);
            let startX = root.lineWidth / 2;
            let endX = root.width - (root.lineWidth / 2);
            let effectiveTrackWidth = Math.max(1, endX - startX);
            let curPlayedX = startX + (effectiveTrackWidth * root.clampedProgress);

            let amp = Math.max(0.0, root.currentAmplitude);
            let gap = root.interactive ? 6 : 4;
            let activeEndX = root.interactive ? Math.max(startX, Math.min(endX, curPlayedX - gap)) : Math.min(endX, curPlayedX);

            // 1. Draw played section (wavy or straight depending on clamped amplitude)
            ctx.strokeStyle = root.primaryColor;
            ctx.lineWidth = root.lineWidth;
            ctx.lineCap = root.isSharp ? "butt" : "round";
            ctx.lineJoin = "round";

            if (root.clampedProgress > 0.001 && amp > 0.1 && activeEndX > startX) {
                ctx.beginPath();
                let step = 2;
                for (let x = startX; x <= activeEndX; x += step) {
                    let normX = (x - startX) / effectiveTrackWidth;
                    let waveY = centerY + amp * Math.sin((root.waveFrequency * 2 * Math.PI * normX) + root.phase);
                    if (x === startX) {
                        ctx.moveTo(x, waveY);
                    } else {
                        ctx.lineTo(x, waveY);
                    }
                }
                let finalNorm = (activeEndX - startX) / effectiveTrackWidth;
                let finalY = centerY + amp * Math.sin((root.waveFrequency * 2 * Math.PI * finalNorm) + root.phase);
                ctx.lineTo(activeEndX, finalY);
                ctx.stroke();
            } else if (root.clampedProgress > 0.001 && activeEndX > startX) {
                ctx.beginPath();
                ctx.moveTo(startX, centerY);
                ctx.lineTo(activeEndX, centerY);
                ctx.stroke();
            }

            // 2. Draw unplayed remainder section (flat track line with clean gap)
            let unplayedStart = Math.max(startX, Math.min(endX, curPlayedX + gap));
            if (unplayedStart < endX) {
                ctx.strokeStyle = root.trackColor;
                ctx.lineWidth = Math.max(2, root.lineWidth - 1);
                ctx.lineCap = root.isSharp ? "butt" : "round";
                ctx.beginPath();
                ctx.moveTo(unplayedStart, centerY);
                ctx.lineTo(endX, centerY);
                ctx.stroke();
            }
        }
    }

    // M3 Expressive vertical scrubber handle bar riding cleanly in the track gap
    Item {
        id: thumb
        x: Math.round(root.playedX - width / 2)
        y: Math.round((root.height / 2) - height / 2)
        width: 24
        height: Math.min(28, root.height)
        z: 2
        visible: root.interactive && root.to > root.from

        Rectangle {
            id: thumbGlow
            anchors.centerIn: parent
            width: mouseArea.pressed ? 16 : (mouseArea.containsMouse ? 12 : 0)
            height: mouseArea.pressed ? Math.min(26, root.height) : (mouseArea.containsMouse ? Math.min(22, root.height) : 0)
            radius: root.isSharp ? 0 : Math.round(Math.min(width, height) / 2)
            color: Theme.alpha(root.primaryColor, 0.20)
            opacity: (mouseArea.pressed || mouseArea.containsMouse) ? 1.0 : 0.0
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

        Rectangle {
            id: thumbDot
            anchors.centerIn: parent
            width: mouseArea.pressed ? 3 : 4
            height: mouseArea.pressed ? 20 : (mouseArea.containsMouse ? 18 : 14)
            radius: root.isSharp ? 0 : Math.round(width / 2)
            color: root.primaryColor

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
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: root.interactive
        enabled: root.interactive
        cursorShape: Qt.PointingHandCursor

        function updateSeek(mouse) {
            let startX = root.lineWidth / 2;
            let endX = root.width - (root.lineWidth / 2);
            let effectiveTrackWidth = Math.max(1, endX - startX);
            let frac = Math.max(0.0, Math.min(1.0, (mouse.x - startX) / effectiveTrackWidth));
            let targetVal = root.from + frac * (root.to - root.from);
            root.seekRequested(targetVal);
            root.moved(targetVal);
        }

        onClicked: (mouse) => updateSeek(mouse)
        onPositionChanged: (mouse) => {
            if (pressed) updateSeek(mouse);
        }
    }
}
