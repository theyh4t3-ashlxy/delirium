// LoadingIndicator.qml — M3 Expressive-inspired morphing rounded-polygon spinner
import QtQuick
import ".."

Item {
    id: root

    property bool running: true
    property bool contained: false
    property real size: 32
    property color color: Theme.primary
    property color containerColor: Theme.primary_container
    property color containedColor: Theme.on_primary_container
    property color onContainerColor: containedColor
    property bool sharpRespect: true

    readonly property bool isSharp: root.sharpRespect && (Theme.widgetRadius <= 0)
    readonly property real shapeRatio: root.contained ? 0.62 : 0.86

    property real morphPhase: 0.0
    property real spinAngle: 0.0

    implicitWidth: root.size
    implicitHeight: root.size
    width: root.size
    height: root.size

    onMorphPhaseChanged: shapeCanvas.requestPaint()
    onSpinAngleChanged: shapeCanvas.requestPaint()
    onColorChanged: shapeCanvas.requestPaint()
    onContainedColorChanged: shapeCanvas.requestPaint()
    onContainedChanged: shapeCanvas.requestPaint()
    onWidthChanged: shapeCanvas.requestPaint()
    onHeightChanged: shapeCanvas.requestPaint()
    onVisibleChanged: {
        if (visible && root.running) shapeCanvas.requestPaint();
    }

    ParallelAnimation {
        running: root.running && root.visible
        loops: Animation.Infinite

        SequentialAnimation {
            NumberAnimation {
                target: root
                property: "morphPhase"
                from: 0.0
                to: 1.0
                duration: Math.max(280, Theme.spatialDefaultDuration)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.motionEffectsSlow
            }
            PauseAnimation { duration: Math.max(60, Math.round(Theme.effectsFastDuration * 0.6)) }
            NumberAnimation {
                target: root
                property: "morphPhase"
                from: 1.0
                to: 2.0
                duration: Math.max(280, Theme.spatialDefaultDuration)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.motionEffectsSlow
            }
            PauseAnimation { duration: Math.max(60, Math.round(Theme.effectsFastDuration * 0.6)) }
            NumberAnimation {
                target: root
                property: "morphPhase"
                from: 2.0
                to: 3.0
                duration: Math.max(280, Theme.spatialDefaultDuration)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.motionEffectsSlow
            }
            PauseAnimation { duration: Math.max(60, Math.round(Theme.effectsFastDuration * 0.6)) }
            NumberAnimation {
                target: root
                property: "morphPhase"
                from: 3.0
                to: 4.0
                duration: Math.max(280, Theme.spatialDefaultDuration)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.motionEffectsSlow
            }
            PauseAnimation { duration: Math.max(60, Math.round(Theme.effectsFastDuration * 0.6)) }
        }

        NumberAnimation {
            target: root
            property: "spinAngle"
            from: 0.0
            to: Math.PI * 2.0
            duration: Math.max(1200, Theme.spatialSlowDuration * 4)
            easing.type: Easing.Linear
        }
    }

    Rectangle {
        id: backdrop
        anchors.fill: parent
        visible: root.contained
        radius: root.isSharp ? 0 : Math.round(Math.min(width, height) / 2)
        color: root.containerColor
        border.width: (Theme.isOutlined && root.contained) ? 1 : 0
        border.color: Theme.alpha(root.color, 0.45)

        Behavior on color {
            ColorAnimation {
                duration: Theme.effectsFastDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.motionEffectsFast
            }
        }
    }

    Canvas {
        id: shapeCanvas
        anchors.fill: parent
        antialiasing: true

        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            if (width <= 0 || height <= 0) return;

            const cx = width * 0.5;
            const cy = height * 0.5;
            const maxR = Math.min(width, height) * 0.5 * root.shapeRatio;

            // 4 expressive rounded-polygon presets (lobes, modulation depth, secondary harmonic)
            const shapes = [
                { n: 7, a1: 0.13, a2: 0.00 },
                { n: 4, a1: 0.18, a2: 0.02 },
                { n: 5, a1: 0.15, a2: -0.02 },
                { n: 3, a1: 0.12, a2: 0.03 }
            ];

            const p = ((root.morphPhase % 4) + 4) % 4;
            const idxA = Math.floor(p);
            const idxB = (idxA + 1) % shapes.length;
            const t = p - idxA;
            const sA = shapes[idxA];
            const sB = shapes[idxB];

            const steps = 80;
            const baseR = maxR * 0.84;
            const invT = 1.0 - t;
            const rot = root.spinAngle + (p * Math.PI * 0.25);

            const fgCol = root.contained ? root.containedColor : root.color;
            ctx.fillStyle = (fgCol && fgCol.a !== undefined)
                ? ("rgba(" + Math.round(fgCol.r * 255) + "," + Math.round(fgCol.g * 255) + "," + Math.round(fgCol.b * 255) + "," + fgCol.a + ")")
                : String(fgCol);
            ctx.beginPath();
            for (let i = 0; i <= steps; i++) {
                const theta = (i / steps) * Math.PI * 2.0;
                const rA = 1.0 + sA.a1 * Math.cos(sA.n * theta) + sA.a2 * Math.cos(sA.n * 2 * theta);
                const rB = 1.0 + sB.a1 * Math.cos(sB.n * theta) + sB.a2 * Math.cos(sB.n * 2 * theta);
                const r = baseR * (rA * invT + rB * t);
                const x = cx + r * Math.cos(theta + rot);
                const y = cy + r * Math.sin(theta + rot);
                if (i === 0) ctx.moveTo(x, y);
                else ctx.lineTo(x, y);
            }
            ctx.closePath();
            ctx.fill();
        }
    }
}
