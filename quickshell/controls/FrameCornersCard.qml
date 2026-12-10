// FrameCornersCard.qml — unified concave screen corners, frame border thickness & bar scoop controls
import QtQuick
import QtQuick.Layouts
import ".."
import "../services"
import "../theme/concaveCurves.mjs" as Curves

ColumnLayout {
    id: root

    Layout.fillWidth: true
    spacing: 8

    readonly property string normStyle: Curves.normalizeCornerStyle(Settings?.cornerStyle ?? "continuous-bezier")
    readonly property bool isSharp: normStyle === "sharp"
    readonly property bool filletsActive: (Settings?.cornerFillets ?? true) && !isSharp

    CategoryHeader {
        title: "concave corners & screen frame"
        subtitle: "concave screen fillets, frame border thickness, curve math, and bar scoops"
        icon: Theme.iconSparkles
    }

    SettingCard {
        ToggleRow {
            title: "concave corner fillets"
            subtitle: "apply gpu concave cutouts to screen edges, bar scoops & popups"
            checked: Settings?.cornerFillets ?? true
            onToggled: {
                if (!Settings) return;
                Settings.cornerFillets = !(Settings.cornerFillets ?? true);
                Settings.save();
            }
        }

        ToggleRow {
            title: "docked screen frame"
            subtitle: "anchor perimeter border and screen corners to monitor bounds"
            checked: Settings?.screenFrameDocked ?? true
            onToggled: {
                if (!Settings) return;
                Settings.screenFrameDocked = !(Settings.screenFrameDocked ?? true);
                Settings.save();
            }
        }

        RowDivider {}

        SliderRow {
            title: "frame border thickness"
            from: 0
            to: 16
            stepSize: 1
            value: Settings?.screenBorderWidth ?? 0
            formatter: (v) => v === 0 ? "none (corners only)" : (Math.round(v) + "px (full frame)")
            onMoved: (val) => { if (Settings) Settings.screenBorderWidth = val; }
        }

        SliderRow {
            visible: root.filletsActive
            title: "screen corner radius"
            from: 0
            to: 32
            stepSize: 1
            value: Settings?.screenCornerRadius ?? 16
            onMoved: (val) => { if (Settings) Settings.screenCornerRadius = val; }
        }

        SliderRow {
            visible: root.filletsActive
            title: "bar scoop radius"
            from: 0
            to: 32
            stepSize: 1
            value: Settings?.scoopRadius ?? 16
            onMoved: (val) => { if (Settings) Settings.scoopRadius = val; }
        }

        RowDivider {}

        ChoiceRow {
            title: "screen edge fillets"
            model: [
                { label: "all", value: "all" },
                { label: "top only", value: "top" },
                { label: "bottom only", value: "bottom" },
                { label: "monitor", value: "monitor" },
                { label: "opposite", value: "opposite" },
                { label: "off", value: "none" }
            ]
            currentValue: Settings?.screenCornerMode ?? "all"
            onSelected: (val) => { if (Settings) Settings.screenCornerMode = val; }
        }

        ChoiceGrid {
            title: "concave curve shape"
            columns: 2
            buttonHeight: 28
            model: Curves.CORNER_STYLE_OPTIONS
            currentValue: root.normStyle
            onSelected: (val) => { if (Settings) Settings.cornerStyle = val; }
        }

        SliderRow {
            visible: !root.isSharp && root.normStyle !== "chamfer"
            title: "corner smoothing"
            from: 0.0
            to: 1.0
            stepSize: 0.05
            suffix: ""
            value: Settings?.cornerSmoothing ?? 0.7
            formatter: (v) => Math.round(v * 100) + "%"
            onMoved: (val) => { if (Settings) Settings.cornerSmoothing = val; }
        }

        SliderRow {
            visible: root.normStyle === "cubic"
            title: "cubic scoop tension"
            from: 0.15
            to: 0.90
            stepSize: 0.02
            suffix: ""
            value: Settings?.scoopTension ?? 0.55228475
            formatter: (v) => v.toFixed(2)
            onMoved: (val) => { if (Settings) Settings.scoopTension = val; }
        }

        ChoiceRow {
            title: "corner fill color"
            model: [
                { label: "match bar", value: "bar" },
                { label: "theme surface", value: "theme" },
                { label: "accent", value: "accent" },
                { label: "oled", value: "oled" }
            ]
            currentValue: Settings?.cornerColorMode ?? "bar"
            onSelected: (val) => { if (Settings) Settings.cornerColorMode = val; }
        }

        RowDivider {}

        ToggleRow {
            title: "scoop & frame outlines"
            subtitle: "draw continuous stroke along docked bar, frame rails and concave scoops"
            checked: Settings?.scoopBorderEnabled ?? false
            onToggled: {
                if (!Settings) return;
                Settings.scoopBorderEnabled = !(Settings.scoopBorderEnabled ?? false);
                Settings.save();
            }
        }

        SliderRow {
            visible: Settings?.scoopBorderEnabled ?? false
            title: "scoop outline thickness"
            from: 1
            to: 8
            stepSize: 1
            value: Settings?.scoopBorderWidth ?? 2
            onMoved: (val) => { if (Settings) Settings.scoopBorderWidth = val; }
        }

        ChoiceRow {
            visible: Settings?.scoopBorderEnabled ?? false
            title: "scoop outline color"
            model: Curves.SCOOP_OUTLINE_COLOR_OPTIONS
            currentValue: Settings?.scoopBorderColor || "auto"
            onSelected: (val) => { if (Settings) Settings.scoopBorderColor = val; }
        }
    }
}
