// ConcaveCurves.qml — GPU CurveRenderer tab/badge concave fillet driven by theme/concaveCurves.mjs
import QtQuick
import QtQuick.Shapes
import ".."
import "../theme/concaveCurves.mjs" as Curves

Shape {
    id: root

    property real radius: 16
    property real radiusX: radius
    property real radiusY: radius
    property color color: Theme?.cornerFill ?? Theme?.barBg ?? "#1e1e2d"
    property alias fillColor: root.color

    property bool isTop: true
    property bool mirrored: false
    property bool flipX: mirrored
    property bool flipY: !isTop
    property string cornerStyle: (typeof Settings !== "undefined" ? Settings?.cornerStyle : null) ?? "cubic"
    property real cornerSmoothing: (typeof Theme !== "undefined" ? Theme?.cornerSmoothing : null) ?? (typeof Settings !== "undefined" ? Settings?.cornerSmoothing : null) ?? 0.7
    property real customTension: (typeof Theme !== "undefined" ? Theme?.scoopTension : null) ?? (typeof Settings !== "undefined" ? Settings?.scoopTension : null) ?? 0.55228475

    readonly property string normStyle: Curves.normalizeCornerStyle(cornerStyle)
    readonly property bool isSharp: normStyle === "sharp"

    visible: !isSharp && width > 0 && height > 0
    implicitWidth: isSharp ? 0 : Math.max(0, radiusX)
    implicitHeight: isSharp ? 0 : Math.max(0, radiusY)
    width: implicitWidth
    height: implicitHeight

    preferredRendererType: Shape.CurveRenderer
    antialiasing: true
    smooth: true

    readonly property real w: width
    readonly property real h: height
    readonly property real tension: Curves.resolveTension(normStyle, customTension, cornerSmoothing)

    Behavior on color {
        ColorAnimation {
            duration: (typeof Theme !== "undefined" ? Theme?.animFast : null) ?? 150
        }
    }

    ShapePath {
        fillColor: root.isSharp ? "transparent" : root.color
        strokeColor: "transparent"
        strokeWidth: 0
        PathSvg {
            path: (root.w > 0 && root.h > 0 && !root.isSharp)
                ? Curves.buildCornerFillPath(root.w, root.h, root.flipX, root.flipY, root.normStyle, root.tension, root.cornerSmoothing)
                : ""
        }
    }
}
