// WallpaperThemeTab.qml — matugen palette, awww transition/scaling, and mpvpaper settings
import QtQuick
import QtQuick.Layouts
import ".."
import "../controls"
import "../services"

Item {
    id: themeTab

    Layout.fillWidth: true
    Layout.fillHeight: true

    signal copyColorHexRequested(string hexStr)
    signal saveAwwSettingRequested(var fn)

    component GroupLabel: Text {
        font.family: Theme.fontFamily
        font.variableAxes: Theme.sansAxes
        font.pixelSize: Theme.fontSizeXs
        font.weight: Theme.fontWeightDemiBold
        color: Theme.on_surface_variant
    }

    component WpSettingCard: Rectangle {
        id: sCard
        readonly property bool isSharp: Theme.widgetRadius === 0
        readonly property int cardRadius: isSharp ? 0 : Math.max(Theme.radiusMd, 14)
        property string title: ""
        property string icon: ""
        property string badge: ""
        property string actionLabel: ""
        property string actionIcon: ""
        signal actionClicked()
        default property alias body: cardCol.data

        Layout.fillWidth: true
        implicitHeight: cardCol.implicitHeight + 24
        radius: cardRadius
        color: Theme.tonalSurface(1)
        border.color: Theme.isOutlined ? Theme.cardBorder : "transparent"
        border.width: Theme.isOutlined ? 1 : 0
        clip: true

        Rectangle {
            visible: Theme.isGlass && (sCard.width > sCard.cardRadius * 2)
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: sCard.cardRadius
            anchors.rightMargin: sCard.cardRadius
            height: 1
            color: Theme.glassHighlight
        }

        ColumnLayout {
            id: cardCol
            anchors.fill: parent
            anchors.margins: 12
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                visible: sCard.title !== ""

                Text {
                    visible: sCard.icon !== "" && !Theme.isTextIconSet
                    text: sCard.icon
                    font.family: Theme.fontIcon
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: Theme.fontSizeSm
                    color: Theme.primary
                }

                Text {
                    text: sCard.title
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.pixelSize: Theme.fontSizeSm
                    font.weight: Theme.fontWeightBold
                    color: Theme.on_surface
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    visible: sCard.badge !== ""
                    height: 22
                    implicitWidth: cardBadgeText.implicitWidth + 14
                    radius: sCard.isSharp ? 0 : 11
                    color: Theme.primary_overlay
                    border.color: Theme.isOutlined ? Theme.alpha(Theme.primary, 0.35) : "transparent"
                    border.width: Theme.isOutlined ? 1 : 0

                    Text {
                        id: cardBadgeText
                        anchors.centerIn: parent
                        text: sCard.badge
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Theme.monoWeightBold
                        font.features: ({ "tnum": 1 })
                        color: Theme.primary
                    }
                }

                Rectangle {
                    visible: sCard.actionLabel !== ""
                    height: 24
                    implicitWidth: actionRow.implicitWidth + 14
                    radius: sCard.isSharp ? 0 : (sActionMouse.pressed ? 8 : 12)
                    scale: sActionMouse.pressed ? 0.95 : 1.0
                    color: sActionMouse.containsMouse ? Theme.primary : Theme.tonalSurface(3)
                    border.color: sActionMouse.containsMouse ? Theme.primary : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                    border.width: (sActionMouse.containsMouse || Theme.isOutlined) ? 1 : 0

                    Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                    RowLayout {
                        id: actionRow
                        anchors.centerIn: parent
                        spacing: 4

                        Text {
                            visible: sCard.actionIcon !== "" && !Theme.isTextIconSet
                            text: sCard.actionIcon
                            font.family: Theme.fontIcon
                            font.variableAxes: Theme.iconAxes
                            font.pixelSize: Theme.fontSizeXs
                            color: sActionMouse.containsMouse ? Theme.on_primary : Theme.primary
                        }

                        Text {
                            text: sCard.actionLabel
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Theme.fontWeightBold
                            color: sActionMouse.containsMouse ? Theme.on_primary : Theme.on_surface
                        }
                    }

                    MouseArea {
                        id: sActionMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: sCard.actionClicked()
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Theme.alpha(Theme.outline_variant, 0.28)
                visible: sCard.title !== ""
            }
        }
    }

    Flickable {
        id: themeFlick
        anchors.fill: parent
        anchors.rightMargin: contentHeight > height ? 8 : 0
        clip: true
        contentWidth: width
        contentHeight: themeCol.implicitHeight
        boundsBehavior: Flickable.StopAtBounds

        WheelHandler {
            orientation: Qt.Vertical
            target: parent
        }

        ColumnLayout {
            id: themeCol
            width: themeFlick.width
            spacing: Theme.popupSpacing

        WpSettingCard {
            title: "matugen color palette"
            icon: Theme.iconPalette
            badge: (WallpaperService?.currentMode ?? "dark") + " • " + (WallpaperService?.currentSchemeType ?? "scheme-tonal-spot").replace("scheme-", "")

            ConnectedButtonGroup {
                Layout.fillWidth: true
                buttonHeight: 32
                fillWidth: true
                accentSelected: false
                currentValue: WallpaperService?.currentMode ?? "dark"
                model: [
                    { value: "dark", label: "dark mode", icon: Theme.isTextIconSet ? "" : Theme.iconMoon },
                    { value: "light", label: "light mode", icon: Theme.isTextIconSet ? "" : Theme.iconSun }
                ]
                onSelected: (val) => {
                    if (WallpaperService?.setMode) WallpaperService.setMode(val);
                }
            }

            GroupLabel { text: "scheme algorithm" }

            GridLayout {
                Layout.fillWidth: true
                columns: 5
                rowSpacing: 6
                columnSpacing: 6

                Repeater {
                    model: [
                        { label: "tonal spot", val: "scheme-tonal-spot" },
                        { label: "smart", val: "scheme-smart" },
                        { label: "vibrant", val: "scheme-vibrant" },
                        { label: "expressive", val: "scheme-expressive" },
                        { label: "content", val: "scheme-content" },
                        { label: "fruit salad", val: "scheme-fruit-salad" },
                        { label: "rainbow", val: "scheme-rainbow" },
                        { label: "fidelity", val: "scheme-fidelity" },
                        { label: "monochrome", val: "scheme-monochrome" },
                        { label: "neutral", val: "scheme-neutral" }
                    ]

                    delegate: WallpaperChip {
                        required property var modelData
                        label: modelData.label
                        selected: WallpaperService?.currentSchemeType === modelData.val
                        fillWidth: true
                        chipHeight: 26
                        onClicked: if (WallpaperService?.setScheme) WallpaperService.setScheme(modelData.val)
                    }
                }
            }

            GroupLabel { text: "seed color override" }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: Theme.widgetRadius === 0 ? 0 : 16
                    color: {
                        let h = hexField.text.trim();
                        return (h.startsWith("#") && (h.length === 7 || h.length === 9)) ? h : Theme.primary;
                    }
                    border.color: Theme.alpha(Theme.on_surface, Theme.isOutlined ? 0.85 : 0.25)
                    border.width: 1
                }

                WallpaperSearchField {
                    id: hexField
                    Layout.preferredWidth: 150
                    Layout.fillWidth: false
                    Layout.preferredHeight: 32
                    icon: Theme.iconSparkles
                    text: String(Theme.source_color || "#a8c8ff")
                    placeholder: "#rrggbb"
                    monoFont: true
                    onSubmitted: (val) => {
                        let h = val.trim();
                        if (h.startsWith("#") && (h.length === 7 || h.length === 9) && WallpaperService?.applyColor) {
                            WallpaperService.applyColor(h);
                        }
                    }

                    Connections {
                        target: Theme
                        function onPaletteColorsChanged() {
                            if (Theme.source_color && !hexField.inputActiveFocus) {
                                hexField.text = String(Theme.source_color);
                            }
                        }
                    }
                }

                WallpaperChip {
                    label: "apply hex"
                    chipHeight: 32
                    selected: true
                    onClicked: {
                        let h = hexField.text.trim();
                        if (h.startsWith("#") && (h.length === 7 || h.length === 9) && WallpaperService?.applyColor) {
                            WallpaperService.applyColor(h);
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 5

                    Repeater {
                        model: [
                            "#a8c8ff", "#ffb4ab", "#c8bfff", "#8bf0ba",
                            "#ffd700", "#ff7597", "#70d6ff", "#ff9e00",
                            "#50fa7b", "#bd93f9", "#ff79c6"
                        ]

                        delegate: Rectangle {
                            required property string modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 24
                            radius: Theme.widgetRadius === 0 ? 0 : 12
                            color: modelData
                            scale: seedDotMa.pressed ? 0.90 : (seedDotMa.containsMouse ? 1.08 : 1.0)
                            border.color: hexField.text === modelData ? Theme.on_surface : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                            border.width: hexField.text === modelData ? 2 : (Theme.isOutlined ? 1 : 0)

                            Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }

                            MouseArea {
                                id: seedDotMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    hexField.text = modelData;
                                    if (WallpaperService?.applyColor) WallpaperService.applyColor(modelData);
                                }
                            }
                        }
                    }
                }
            }

            GroupLabel { text: "active matugen palette (click to copy hex)" }

            GridLayout {
                Layout.fillWidth: true
                columns: 4
                columnSpacing: 6
                rowSpacing: 6

                Repeater {
                    model: [
                        { name: "primary", col: String(Theme.primary), fg: Theme.on_primary },
                        { name: "secondary", col: String(Theme.secondary), fg: Theme.on_secondary },
                        { name: "tertiary", col: String(Theme.tertiary), fg: Theme.on_surface },
                        { name: "source", col: String(Theme.source_color || Theme.primary), fg: Theme.on_primary },
                        { name: "surface", col: String(Theme.surface), fg: Theme.on_surface },
                        { name: "container", col: String(Theme.surface_container_high), fg: Theme.on_surface },
                        { name: "outline", col: String(Theme.outline), fg: Theme.background },
                        { name: "error", col: String(Theme.error), fg: Theme.on_primary }
                    ]

                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        radius: Theme.widgetRadius === 0 ? 0 : Math.min(16, Math.max(6, Theme.innerRadius(Theme.radiusMd, 2)))
                        color: swatchMa.containsMouse ? Theme.tonalSurface(3) : Theme.tonalSurface(2)
                        border.color: swatchMa.containsMouse ? modelData.col : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                        border.width: (swatchMa.containsMouse || Theme.isOutlined) ? 1 : 0

                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 6
                            spacing: 6

                            Rectangle {
                                Layout.preferredWidth: 18
                                Layout.preferredHeight: 18
                                radius: Theme.widgetRadius === 0 ? 0 : 9
                                color: modelData.col
                                border.color: Theme.alpha(Theme.on_surface, 0.20)
                                border.width: 1
                            }

                            Text {
                                Layout.fillWidth: true
                                text: modelData.name
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.weight: Theme.fontWeightRegular
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.on_surface
                                elide: Text.ElideRight
                            }

                            Text {
                                text: String(modelData.col).toLowerCase()
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.weight: Theme.monoWeightRegular
                                font.pixelSize: Theme.fontSizeXs - 1
                                color: Theme.on_surface_variant
                            }
                        }

                        MouseArea {
                            id: swatchMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: themeTab.copyColorHexRequested(modelData.col)
                        }

                        CustomTooltip {
                            anchorItem: parent
                            active: swatchMa.containsMouse
                            text: modelData.name + ": " + String(modelData.col).toLowerCase()
                            subtext: "click to copy hex"
                        }
                    }
                }
            }
        }

        WpSettingCard {
            title: "awww transition & scaling engine"
            icon: Theme.iconFlame
            badge: (Settings?.awwwTransitionType ?? "wipe") + " • " + (Settings?.awwwTransitionDuration ?? 3) + "s • " + (Settings?.awwwTransitionFps ?? 60) + " fps"
            actionLabel: "preview effect"
            actionIcon: Theme.iconPlay
            onActionClicked: if (WallpaperService?.reapplyTheme) WallpaperService.reapplyTheme()

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                GroupLabel { text: "resize mode" }

                ConnectedButtonGroup {
                    Layout.fillWidth: true
                    buttonHeight: 28
                    fillWidth: true
                    accentSelected: false
                    currentValue: Settings?.awwwResize ?? "crop"
                    model: [
                        { label: "crop", value: "crop" },
                        { label: "fit", value: "fit" },
                        { label: "stretch", value: "stretch" },
                        { label: "center", value: "no" }
                    ]
                    onSelected: (val) => {
                        themeTab.saveAwwSettingRequested(() => Settings.awwwResize = val);
                        if (WallpaperService?.reapplyTheme) WallpaperService.reapplyTheme();
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                GroupLabel { text: "scaling filter" }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: ["Lanczos3", "Mitchell", "CatmullRom", "Bilinear", "Nearest"]

                        delegate: WallpaperChip {
                            required property string modelData
                            label: modelData.toLowerCase()
                            selected: (Settings?.awwwFilter ?? "Lanczos3") === modelData
                            fillWidth: true
                            chipHeight: 26
                            onClicked: themeTab.saveAwwSettingRequested(() => Settings.awwwFilter = modelData)
                        }
                    }
                }
            }

            // --crop-gravity (awww 0.12.1 requires --resize crop)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                visible: (Settings?.awwwResize ?? "crop") === "crop"

                GroupLabel { text: "crop gravity anchor" }

                GridLayout {
                    Layout.fillWidth: true
                    columns: 3
                    rowSpacing: 5
                    columnSpacing: 6

                    Repeater {
                        model: [
                            "top-left", "top", "top-right",
                            "left", "center", "right",
                            "bottom-left", "bottom", "bottom-right"
                        ]

                        delegate: WallpaperChip {
                            required property string modelData
                            label: modelData
                            selected: (Settings?.awwwCropGravity ?? "center") === modelData
                            fillWidth: true
                            chipHeight: 24
                            onClicked: {
                                themeTab.saveAwwSettingRequested(() => Settings.awwwCropGravity = modelData);
                                if (WallpaperService?.reapplyTheme) WallpaperService.reapplyTheme();
                            }
                        }
                    }
                }
            }

            // --fill-color (for fit / center padding)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                visible: {
                    let r = Settings?.awwwResize ?? "crop";
                    return r === "fit" || r === "no";
                }

                GroupLabel { text: "padding fill color" }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: [
                            { label: "auto (theme bg)", val: "auto" },
                            { label: "pitch black", val: "000000" },
                            { label: "dark slate", val: "181a20" },
                            { label: "white", val: "ffffff" }
                        ]

                        delegate: WallpaperChip {
                            required property var modelData
                            label: modelData.label
                            selected: (Settings?.awwwFillColor ?? "auto").toLowerCase() === modelData.val
                            fillWidth: true
                            chipHeight: 26
                            onClicked: {
                                themeTab.saveAwwSettingRequested(() => Settings.awwwFillColor = modelData.val);
                                if (WallpaperService?.reapplyTheme) WallpaperService.reapplyTheme();
                            }
                        }
                    }

                    WallpaperSearchField {
                        id: fillHexField
                        Layout.fillWidth: false
                        Layout.preferredWidth: 115
                        Layout.preferredHeight: 26
                        icon: Theme.iconPalette
                        text: Settings?.awwwFillColor ?? "auto"
                        placeholder: "rrggbb"
                        monoFont: true
                        onSubmitted: (val) => {
                            let v = val.trim().replace(/^#/, "");
                            if (v !== "") {
                                themeTab.saveAwwSettingRequested(() => Settings.awwwFillColor = v);
                                if (WallpaperService?.reapplyTheme) WallpaperService.reapplyTheme();
                            }
                        }
                    }
                }
            }

            GroupLabel { text: "transition animation" }

            GridLayout {
                Layout.fillWidth: true
                columns: 7
                rowSpacing: 6
                columnSpacing: 6

                Repeater {
                    model: ["wipe", "wave", "fade", "simple", "grow", "outer", "center", "any", "random", "left", "right", "top", "bottom", "none"]

                    delegate: WallpaperChip {
                        required property string modelData
                        label: modelData
                        selected: (Settings?.awwwTransitionType ?? "wipe") === modelData
                        fillWidth: true
                        chipHeight: 26
                        onClicked: themeTab.saveAwwSettingRequested(() => Settings.awwwTransitionType = modelData)
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                visible: {
                    let t = Settings?.awwwTransitionType ?? "wipe";
                    return t !== "simple" && t !== "none";
                }

                GroupLabel { text: "duration (seconds)" }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: [
                            { label: "0.4s", val: 0.4 },
                            { label: "0.8s", val: 0.8 },
                            { label: "1.2s", val: 1.2 },
                            { label: "2s", val: 2.0 },
                            { label: "3s", val: 3.0 },
                            { label: "5s", val: 5.0 }
                        ]

                        delegate: WallpaperChip {
                            required property var modelData
                            label: modelData.label
                            selected: Math.abs((Settings?.awwwTransitionDuration ?? 3) - modelData.val) < 0.05
                            fillWidth: true
                            chipHeight: 26
                            onClicked: themeTab.saveAwwSettingRequested(() => Settings.awwwTransitionDuration = modelData.val)
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                visible: (Settings?.awwwTransitionType ?? "wipe") !== "none"

                GroupLabel { text: "blend step" }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: [
                            { label: "silk", val: 25 },
                            { label: "smooth", val: 60 },
                            { label: "90", val: 90 },
                            { label: "fast", val: 150 },
                            { label: "instant", val: 255 }
                        ]

                        delegate: WallpaperChip {
                            required property var modelData
                            label: modelData.label
                            selected: (Settings?.awwwTransitionStep ?? 90) === modelData.val
                            fillWidth: true
                            chipHeight: 26
                            onClicked: themeTab.saveAwwSettingRequested(() => Settings.awwwTransitionStep = modelData.val)
                        }
                    }
                }
            }

            // --transition-bezier
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                visible: {
                    let t = Settings?.awwwTransitionType ?? "wipe";
                    return t !== "simple" && t !== "none";
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    GroupLabel { text: "easing bezier curve" }
                    Item { Layout.fillWidth: true }
                    WallpaperSearchField {
                        id: bezierField
                        Layout.fillWidth: false
                        Layout.preferredWidth: 150
                        Layout.preferredHeight: 26
                        icon: Theme.iconSliders
                        text: Settings?.awwwTransitionBezier ?? ".54,0,.34,.99"
                        placeholder: "x1,y1,x2,y2"
                        monoFont: true
                        onSubmitted: (val) => {
                            let v = val.trim().replace(/\s+/g, "");
                            if (v !== "") themeTab.saveAwwSettingRequested(() => Settings.awwwTransitionBezier = v);
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: [
                            { label: "default", val: ".54,0,.34,.99" },
                            { label: "linear", val: "0,0,1,1" },
                            { label: "smooth out", val: "0.22,1,0.36,1" },
                            { label: "material", val: "0.4,0,0.2,1" },
                            { label: "snappy", val: "0.16,1,0.3,1" },
                            { label: "overshoot", val: "0.34,1.56,0.64,1" }
                        ]

                        delegate: WallpaperChip {
                            required property var modelData
                            label: modelData.label
                            selected: (Settings?.awwwTransitionBezier ?? ".54,0,.34,.99") === modelData.val
                            fillWidth: true
                            chipHeight: 26
                            onClicked: themeTab.saveAwwSettingRequested(() => Settings.awwwTransitionBezier = modelData.val)
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                visible: {
                    let t = Settings?.awwwTransitionType ?? "wipe";
                    return t === "wipe" || t === "wave";
                }

                GroupLabel {
                    text: "angle:"
                    Layout.rightMargin: 4
                }

                Repeater {
                    model: [
                        { label: "0°", val: 0 },
                        { label: "30°", val: 30 },
                        { label: "45°", val: 45 },
                        { label: "90°", val: 90 },
                        { label: "135°", val: 135 },
                        { label: "180°", val: 180 },
                        { label: "270°", val: 270 }
                    ]

                    delegate: WallpaperChip {
                        required property var modelData
                        label: modelData.label
                        selected: (Settings?.awwwTransitionAngle ?? 30) === modelData.val
                        fillWidth: true
                        chipHeight: 26
                        onClicked: themeTab.saveAwwSettingRequested(() => Settings.awwwTransitionAngle = modelData.val)
                    }
                }
            }

            // --transition-wave
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                visible: (Settings?.awwwTransitionType ?? "wipe") === "wave"

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    GroupLabel { text: "wave geometry (width, height)" }
                    Item { Layout.fillWidth: true }
                    WallpaperSearchField {
                        id: waveField
                        Layout.fillWidth: false
                        Layout.preferredWidth: 100
                        Layout.preferredHeight: 26
                        icon: Theme.iconSliders
                        text: Settings?.awwwTransitionWave ?? "20,20"
                        placeholder: "20,20"
                        monoFont: true
                        onSubmitted: (val) => {
                            let v = val.trim().replace(/\s+/g, "");
                            if (/^\d+,\d+$/.test(v)) themeTab.saveAwwSettingRequested(() => Settings.awwwTransitionWave = v);
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: [
                            { label: "fine (10x10)", val: "10,10" },
                            { label: "classic (20x20)", val: "20,20" },
                            { label: "broad (40x20)", val: "40,20" },
                            { label: "swell (65x35)", val: "65,35" },
                            { label: "tall (20x55)", val: "20,55" }
                        ]

                        delegate: WallpaperChip {
                            required property var modelData
                            label: modelData.label
                            selected: (Settings?.awwwTransitionWave ?? "20,20") === modelData.val
                            fillWidth: true
                            chipHeight: 26
                            onClicked: themeTab.saveAwwSettingRequested(() => Settings.awwwTransitionWave = modelData.val)
                        }
                    }
                }
            }

            // --transition-pos + --invert-y
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                visible: {
                    let t = Settings?.awwwTransitionType ?? "wipe";
                    return t === "grow" || t === "outer";
                }

                RowLayout {
                    Layout.fillWidth: true
                    GroupLabel { text: "circle origin point" }
                    Item { Layout.fillWidth: true }
                    WallpaperChip {
                        icon: Theme.iconRefresh
                        label: "invert y axis"
                        selected: Settings?.awwwInvertY ?? false
                        chipHeight: 24
                        onClicked: themeTab.saveAwwSettingRequested(() => Settings.awwwInvertY = !(Settings.awwwInvertY ?? false))
                    }
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: 3
                    rowSpacing: 5
                    columnSpacing: 6

                    Repeater {
                        model: [
                            "top-left", "top", "top-right",
                            "left", "center", "right",
                            "bottom-left", "bottom", "bottom-right"
                        ]

                        delegate: WallpaperChip {
                            required property string modelData
                            label: modelData
                            selected: (Settings?.awwwTransitionPos ?? "center") === modelData
                            fillWidth: true
                            chipHeight: 24
                            onClicked: themeTab.saveAwwSettingRequested(() => Settings.awwwTransitionPos = modelData)
                        }
                    }
                }
            }

            GroupLabel { text: "transition frame rate" }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: [
                        { label: "30 fps", val: 30 },
                        { label: "60 fps", val: 60 },
                        { label: "90 fps", val: 90 },
                        { label: "120 fps", val: 120 },
                        { label: "144 fps", val: 144 },
                        { label: "165 fps", val: 165 },
                        { label: "240 fps", val: 240 }
                    ]

                    delegate: WallpaperChip {
                        required property var modelData
                        label: modelData.label
                        selected: (Settings?.awwwTransitionFps ?? 60) === modelData.val
                        fillWidth: true
                        chipHeight: 26
                        onClicked: themeTab.saveAwwSettingRequested(() => Settings.awwwTransitionFps = modelData.val)
                    }
                }
            }
        }

        WpSettingCard {
            title: "mpvpaper live video engine"
            icon: Theme.iconPlay
            badge: (Settings?.mpvAudio ?? false) ? "audio on" : "muted"

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    GroupLabel { text: "video aspect & panscan" }

                    ConnectedButtonGroup {
                        Layout.fillWidth: true
                        buttonHeight: 28
                        fillWidth: true
                        accentSelected: false
                        currentValue: Math.abs((Settings?.mpvPanscan ?? 1.0) - 0.5) < 0.05 ? 0.5 : ((Settings?.mpvPanscan ?? 1.0) < 0.25 ? 0.0 : 1.0)
                        model: [
                            { label: "crop (fill)", value: 1.0 },
                            { label: "balanced", value: 0.5 },
                            { label: "letterbox", value: 0.0 }
                        ]
                        onSelected: (val) => {
                            if (Settings) {
                                Settings.mpvPanscan = val;
                                if (Settings.save) Settings.save();
                            }
                            if (WallpaperService?.reapplyTheme) WallpaperService.reapplyTheme();
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    GroupLabel { text: "video audio" }

                    ConnectedButtonGroup {
                        Layout.fillWidth: true
                        buttonHeight: 28
                        fillWidth: true
                        accentSelected: false
                        currentValue: Boolean(Settings?.mpvAudio ?? false)
                        model: [
                            { icon: Theme.isTextIconSet ? "" : Theme.iconVolMute, label: "mute", value: false },
                            { icon: Theme.isTextIconSet ? "" : Theme.iconVolHigh, label: "ambient sound", value: true }
                        ]
                        onSelected: (val) => {
                            if (Settings) {
                                Settings.mpvAudio = val;
                                if (Settings.save) Settings.save();
                            }
                            if (WallpaperService?.reapplyTheme) WallpaperService.reapplyTheme();
                        }
                    }
                }
            }
        }
    }
    }

    TabScrollTrack {
        target: themeFlick
        anchors.right: parent.right
        rightInset: 0
        verticalInset: 4
    }
}
