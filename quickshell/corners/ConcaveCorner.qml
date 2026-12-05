// ConcaveCorner.qml — GPU CurveRenderer vector concave corner fillet with continuous scoop outline support
import QtQuick
import QtQuick.Shapes
import ".."
import "../theme/concaveCurves.mjs" as Curves

Item {
    id: root

    property real radius: (typeof Theme !== "undefined" ? (Theme?.effectiveScoopRadius ?? Theme?.scoopRadius ?? Settings?.scoopRadius ?? Settings?.screenCornerRadius ?? 16) : 16)
    property real radiusX: radius
    property real radiusY: radius
    property color fillColor: (typeof Theme !== "undefined" ? (Theme?.cornerFill ?? Theme?.barBg) : null) ?? "#14140c"
    property bool flipX: false
    property bool flipY: false
    property string cornerStyle: (typeof Settings !== "undefined" ? Settings?.cornerStyle : null) ?? "cubic"
    property real cornerSmoothing: (typeof Theme !== "undefined" ? Theme?.cornerSmoothing : null) ?? (typeof Settings !== "undefined" ? Settings?.cornerSmoothing : null) ?? 0.7
    property real customTension: (typeof Theme !== "undefined" ? Theme?.scoopTension : null) ?? (typeof Settings !== "undefined" ? Settings?.scoopTension : null) ?? 0.55228475

    // optional inward rail offsets (typically borderWidth * 0.5) when flush against ScreenCorners frame strips
    property real insetX: 0
    property real insetY: 0

    readonly property bool hasThemeStroke: (typeof Theme !== "undefined") && (
        (Theme?.isOutlined ?? false) || (Theme?.isTinted ?? false) || (Theme?.isGlass ?? false) || (Theme?.isOled ?? false)
    )
    property bool showBorder: (typeof Theme !== "undefined" ? (Theme?.scoopBorderEnabled ?? false) : false)
    property real borderWidth: {
        if (typeof Theme !== "undefined" && (Theme?.scoopBorderWidth ?? 0) > 0) return Theme.scoopBorderWidth;
        if (typeof Theme !== "undefined" && ((Theme?.isOutlined ?? false) || (Theme?.isTinted ?? false))) return 2;
        if (hasThemeStroke) return 1;
        return 0;
    }
    property color borderColor: {
        if (typeof Theme !== "undefined" && (Theme?.scoopBorderEnabled ?? false)) {
            let mode = (typeof Settings !== "undefined" ? (Settings?.scoopBorderColor ?? "auto") : "auto");
            if (mode !== "auto" && mode !== "") return Theme.scoopBorderColor;
            if ((Theme?.isOutlined ?? false) || (Theme?.isTinted ?? false)) return Theme.primary;
            if (Theme?.isGlass ?? false) return Theme.glassHighlight;
            if (Theme?.isOled ?? false) return Theme.barBorderColor;
            if (Theme?.scoopBorderColor && Theme.scoopBorderColor !== "transparent") return Theme.scoopBorderColor;
        }
        return "transparent";
    }
    property real strokeOpacity: 1.0

    property alias color: root.fillColor
    property alias mirrored: root.flipX
    readonly property bool isTop: !flipY
    readonly property string normStyle: Curves.normalizeCornerStyle(cornerStyle)
    readonly property bool isSharp: normStyle === "sharp"

    implicitWidth: isSharp ? 0 : Math.max(0, radiusX)
    implicitHeight: isSharp ? 0 : Math.max(0, radiusY)
    width: implicitWidth
    height: implicitHeight
    visible: !isSharp && width > 0 && height > 0

    readonly property real w: width
    readonly property real h: height
    readonly property real tension: Curves.resolveTension(normStyle, customTension, cornerSmoothing)

    Behavior on fillColor { ColorAnimation { duration: (typeof Theme !== "undefined" ? Theme?.animFast : null) ?? 150 } }
    Behavior on borderColor { ColorAnimation { duration: (typeof Theme !== "undefined" ? Theme?.animFast : null) ?? 150 } }

    readonly property string _fillSvg: (w > 0 && h > 0 && !isSharp)
        ? Curves.buildCornerFillPath(w, h, flipX, flipY, normStyle, tension, cornerSmoothing)
        : ""
    readonly property bool _drawBorder: showBorder && borderWidth > 0 && borderColor !== "transparent" && borderColor.a > 0.01 && !isSharp
    readonly property string _strokeSvg: (_drawBorder && w > 0 && h > 0)
        ? Curves.buildCornerStrokePath(w, h, flipX, flipY, normStyle, tension, cornerSmoothing, insetX, insetY)
        : ""
    readonly property bool _drawGlassRim: !_drawBorder && !isSharp && w > 0 && h > 0
        && (typeof Theme !== "undefined") && (Theme?.isGlass ?? false) && (Theme?.popupGlassHighlight ?? true)
    readonly property string _glassRimSvg: _drawGlassRim
        ? Curves.buildCornerStrokePath(w, h, flipX, flipY, normStyle, tension, cornerSmoothing, 0.5, 0.5)
        : ""

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true
        smooth: true

        ShapePath {
            fillColor: root.fillColor
            strokeColor: "transparent"
            strokeWidth: 0
            PathSvg { path: root._fillSvg }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: root._drawGlassRim ? ((typeof Theme !== "undefined" ? Theme?.glassHighlight : null) ?? Qt.rgba(1, 1, 1, 0.16)) : "transparent"
            strokeWidth: root._drawGlassRim ? 1 : 0
            capStyle: ShapePath.FlatCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: root._glassRimSvg }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: root._drawBorder ? Qt.rgba(root.borderColor.r, root.borderColor.g, root.borderColor.b, root.borderColor.a * root.strokeOpacity) : "transparent"
            strokeWidth: root._drawBorder ? root.borderWidth : 0
            capStyle: ShapePath.FlatCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: root._strokeSvg }
        }
    }
}
