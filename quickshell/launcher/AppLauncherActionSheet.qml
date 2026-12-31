// AppLauncherActionSheet.qml — right-click / Alt+Enter app actions and category sheet
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import ".."
import "../controls"
import "../services"
import "../theme/confFormat.mjs" as ConfFmt
import "launcherHelpers.mjs" as LHelpers

Rectangle {
    id: sheetRoot

    property var targetApp: null
    property string iconSource: ""
    property bool isPinned: false
    property string textCase: "lower"
    property var availableIcons: []

    signal closeRequested()
    signal launchRequested(var app, bool forceTerminal, bool useDgpu)
    signal copyCmdRequested(string cmdStr)
    signal pinToggleRequested(var app)
    signal desktopActionExecuted()

    function resolveCategoryIcon(iconKey) {
        if (!iconKey) return Theme?.iconFolder ?? "dir";
        for (let i = 0; i < sheetRoot.availableIcons.length; i++) {
            if (sheetRoot.availableIcons[i].key === iconKey) return sheetRoot.availableIcons[i].icon;
        }
        return iconKey;
    }

    readonly property bool isSharp: Theme.widgetRadius <= 0
    readonly property int sheetR: Theme.popupRadius <= 0 ? 0 : Theme.radiusLg
    readonly property int sheetIconR: isSharp ? 0 : Math.max(Theme.radiusSm, Theme.innerRadius(sheetR, 14))
    readonly property int actionOuterR: isSharp ? 0 : Math.min(14, Theme.connectedOuterRadius)
    readonly property int actionInnerR: isSharp ? 0 : Theme.connectedInnerRadius

    anchors.fill: parent
    anchors.margins: -Theme.popupPadding
    color: Theme.alpha(Theme.scrim, 0.65)
    visible: sheetRoot.targetApp !== null
    opacity: visible ? 1.0 : 0.0
    radius: Theme.popupRadius <= 0 ? 0 : Theme.popupRadius
    z: 100

    Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

    onVisibleChanged: {
        if (visible) sheetCardEnter.restart();
    }

    MouseArea {
        anchors.fill: parent
        onClicked: sheetRoot.closeRequested()
    }

    Rectangle {
        id: sheetCard
        anchors.centerIn: parent
        width: Math.min(396, parent.width - 28)
        height: Math.min(448, parent.height - 28)
        radius: sheetRoot.sheetR
        color: Theme.popupBg
        border.color: Theme.isOutlined ? Theme.alpha(Theme.primary, 0.65) : "transparent"
        border.width: Theme.isOutlined ? 1 : 0

        NumberAnimation on scale {
            id: sheetCardEnter
            from: 0.94
            to: 1.0
            duration: Theme.spatialFastDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.motionSpatialFast
        }

        MouseArea {
            anchors.fill: parent
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    id: assignIconBox
                    Layout.preferredWidth: 38
                    Layout.preferredHeight: 38
                    radius: sheetRoot.sheetIconR
                    color: Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(2)

                    Loader {
                        anchors.centerIn: parent
                        active: sheetRoot.iconSource !== ""
                        sourceComponent: IconImage {
                            width: 24; height: 24
                            source: sheetRoot.iconSource
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: LHelpers.fmtText(sheetRoot.targetApp?.name ?? "", sheetRoot.textCase)
                        textFormat: Text.PlainText
                        font.family: Theme.fontDisplay
                        font.variableAxes: Theme.displayAxes
                        font.pixelSize: Theme.fontSizeMd
                        font.weight: Theme.fontWeightBold
                        color: Theme.textPrimary
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Text {
                        text: (sheetRoot.targetApp?.id ?? "")
                        textFormat: Text.PlainText
                        font.family: Theme.fontMono
                        font.variableAxes: Theme.monoAxes
                        font.weight: Theme.monoWeightRegular
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.textSecondary
                        elide: Text.ElideMiddle
                        Layout.fillWidth: true
                    }
                }

                IconButton {
                    icon: Theme.iconClose
                    iconSize: Theme.fontSizeXs
                    tooltip: "close"
                    onClicked: sheetRoot.closeRequested()
                }
            }

            // connected quick launch options row (Terminal, dGPU, Copy Exec, Pin)
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.connectedGap

                Repeater {
                    model: [
                        { id: "term", lbl: "tty",      icon: Theme.iconTerminal },
                        { id: "dgpu", lbl: "dgpu",     icon: Theme.iconFlame },
                        { id: "copy", lbl: "copy cmd", icon: Theme.iconCopy },
                        { id: "pin",  lbl: sheetRoot.isPinned ? "unpin" : "pin", icon: Theme.iconHeart }
                    ]
                    delegate: Rectangle {
                        id: qActSeg
                        required property var modelData
                        required property int index
                        readonly property bool isFirst: index === 0
                        readonly property bool isLast: index === 3
                        readonly property bool isActivePin: modelData.id === "pin" && sheetRoot.isPinned
                        readonly property real leftCap: (isFirst || qActMouse.containsMouse || isActivePin) ? sheetRoot.actionOuterR : sheetRoot.actionInnerR
                        readonly property real rightCap: (isLast || qActMouse.containsMouse || isActivePin) ? sheetRoot.actionOuterR : sheetRoot.actionInnerR

                        Layout.fillWidth: true
                        height: 30
                        topLeftRadius: leftCap
                        bottomLeftRadius: leftCap
                        topRightRadius: rightCap
                        bottomRightRadius: rightCap
                        color: qActMouse.pressed
                            ? Theme.primary
                            : (isActivePin || qActMouse.containsMouse
                                ? Theme.primary_overlay
                                : (Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(2)))
                        border.color: qActMouse.containsMouse || isActivePin
                            ? Theme.alpha(Theme.primary, 0.55)
                            : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                        border.width: (qActMouse.containsMouse || isActivePin || Theme.isOutlined) ? 1 : 0

                        Behavior on topLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on topRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on bottomRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 4
                            Text {
                                text: modelData.icon
                                font.family: Theme.fontIcon
                                font.variableAxes: Theme.iconAxes
                                font.pixelSize: Theme.fontSizeXs
                                color: qActMouse.pressed ? Theme.on_primary : Theme.primary
                            }
                            Text {
                                text: LHelpers.fmtText(modelData.lbl, sheetRoot.textCase)
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Theme.fontWeightDemiBold
                                color: qActMouse.pressed ? Theme.on_primary : (qActSeg.isActivePin ? Theme.primary : Theme.textPrimary)
                            }
                        }

                        MouseArea {
                            id: qActMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                let app = sheetRoot.targetApp;
                                if (!app) return;
                                if (modelData.id === "term") {
                                    sheetRoot.launchRequested(app, true, false);
                                } else if (modelData.id === "dgpu") {
                                    sheetRoot.launchRequested(app, false, true);
                                } else if (modelData.id === "copy") {
                                    sheetRoot.copyCmdRequested(app.execString || app.id || app.name);
                                } else if (modelData.id === "pin") {
                                    sheetRoot.pinToggleRequested(app);
                                }
                            }
                        }
                    }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Flickable {
                    id: sheetBodyFlick
                    anchors.fill: parent
                    anchors.rightMargin: contentHeight > height ? 8 : 0
                    contentWidth: width
                    contentHeight: sheetBodyCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: sheetBodyCol
                        width: sheetBodyFlick.width
                        spacing: 10

                        // native .desktop quick actions (New Private Window, New Window, etc.)
                        ColumnLayout {
                            visible: (sheetRoot.targetApp?.actions?.length ?? 0) > 0
                            Layout.fillWidth: true
                            spacing: 4

                            Text {
                                text: LHelpers.fmtText("app actions", sheetRoot.textCase)
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Theme.fontWeightBold
                                color: Theme.textSecondary
                            }

                            Repeater {
                                model: sheetRoot.targetApp?.actions ?? []
                                delegate: Rectangle {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    height: 32
                                    radius: sheetRoot.isSharp ? 0 : Theme.radiusMd
                                    color: dActMouse.containsMouse
                                        ? (Theme.isGlass ? Theme.widgetHover : Theme.tonalSurface(3))
                                        : (Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(2))
                                    border.color: dActMouse.containsMouse
                                        ? Theme.alpha(Theme.primary, 0.45)
                                        : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                                    border.width: (dActMouse.containsMouse || Theme.isOutlined) ? 1 : 0

                                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: 8

                                        Text {
                                            text: Theme.iconChevronRight
                                            font.family: Theme.fontIcon
                                            font.variableAxes: Theme.iconAxes
                                            font.pixelSize: Theme.fontSizeXs
                                            color: Theme.primary
                                        }

                                        Text {
                                            text: LHelpers.fmtText(modelData.name || modelData.id || "action", sheetRoot.textCase)
                                            textFormat: Text.PlainText
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.pixelSize: Theme.fontSizeXs
                                            font.weight: Theme.fontWeightMedium
                                            color: Theme.textPrimary
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                        }
                                    }

                                    MouseArea {
                                        id: dActMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (modelData.execute) modelData.execute();
                                            sheetRoot.desktopActionExecuted();
                                        }
                                    }
                                }
                            }
                        }

                        Rectangle {
                            visible: (sheetRoot.targetApp?.actions?.length ?? 0) > 0
                            Layout.fillWidth: true
                            Layout.preferredHeight: Theme.popupDividerHeight
                            color: Theme.alpha(Theme.outline_variant, 0.22)
                        }

                        Text {
                            text: LHelpers.fmtText("custom categories", sheetRoot.textCase)
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Theme.fontWeightBold
                            color: Theme.textSecondary
                        }

                        Text {
                            visible: (Settings?.launcherCustomCategories ?? []).length === 0
                            text: LHelpers.fmtText("no custom categories created yet. click + on the category bar to create one.", sheetRoot.textCase)
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.weight: Theme.fontWeightRegular
                            font.pixelSize: Theme.fontSizeXs
                            color: Theme.textSecondary
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }

                        ColumnLayout {
                            visible: (Settings?.launcherCustomCategories ?? []).length > 0
                            Layout.fillWidth: true
                            spacing: 5

                            Repeater {
                                model: Settings?.launcherCustomCategories ?? []

                                delegate: Rectangle {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    height: 38
                                    radius: sheetRoot.isSharp ? 0 : (isAssigned ? Theme.radiusMd : Theme.radiusSm + 2)
                                    readonly property string normCol: ConfFmt.normalizeTagColor(modelData?.color)
                                    readonly property color tagCol: normCol !== "" ? normCol : Theme.primary
                                    readonly property color onTagCol: ((0.2126 * tagCol.r) + (0.7152 * tagCol.g) + (0.0722 * tagCol.b)) > 0.5 ? "#101214" : "#f5f5f7"
                                    readonly property bool isAssigned: LHelpers.isAppInCategory(sheetRoot.targetApp, [modelData], modelData?.id)
                                    color: isAssigned
                                        ? Theme.alpha(tagCol, 0.16)
                                        : (modalCatHover.containsMouse
                                            ? (Theme.isGlass ? Theme.widgetHover : Theme.tonalSurface(3))
                                            : (Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(2)))
                                    border.color: isAssigned
                                        ? Theme.alpha(tagCol, 0.55)
                                        : (modalCatHover.containsMouse ? Theme.alpha(tagCol, 0.35) : (Theme.isOutlined ? Theme.widgetBorder : "transparent"))
                                    border.width: (isAssigned || modalCatHover.containsMouse || Theme.isOutlined) ? 1 : 0

                                    Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        spacing: 8

                                        Rectangle {
                                            visible: normCol !== ""
                                            Layout.preferredWidth: 8
                                            Layout.preferredHeight: 8
                                            radius: sheetRoot.isSharp ? 0 : 4
                                            color: tagCol
                                        }

                                        Text {
                                            text: sheetRoot.resolveCategoryIcon(modelData.icon)
                                            font.family: Theme.fontIcon
                                            font.variableAxes: Theme.iconAxes
                                            font.pixelSize: Theme.fontSizeSm
                                            color: tagCol
                                        }

                                        Text {
                                            text: LHelpers.fmtText(modelData.name || "", sheetRoot.textCase)
                                            textFormat: Text.PlainText
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.pixelSize: Theme.fontSizeXs
                                            font.weight: isAssigned ? Theme.fontWeightBold : Theme.fontWeightMedium
                                            color: isAssigned ? tagCol : Theme.textPrimary
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                        }

                                        Rectangle {
                                            Layout.preferredWidth: 20
                                            Layout.preferredHeight: 20
                                            radius: sheetRoot.isSharp ? 0 : (isAssigned ? 10 : 6)
                                            color: isAssigned ? tagCol : Theme.tonalSurface(3)
                                            border.color: isAssigned ? tagCol : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                                            border.width: (isAssigned || Theme.isOutlined) ? 1 : 0

                                            Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                            Text {
                                                anchors.centerIn: parent
                                                visible: isAssigned
                                                text: Theme.iconCheck
                                                font.family: Theme.fontIcon
                                                font.variableAxes: Theme.iconAxes
                                                font.pixelSize: Theme.fontSizeXs
                                                font.weight: Theme.fontWeightBold
                                                color: onTagCol
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: modalCatHover
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (sheetRoot.targetApp && Settings?.toggleAppInLauncherCategory) {
                                                Settings.toggleAppInLauncherCategory(modelData.id, sheetRoot.targetApp.id || sheetRoot.targetApp.name);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                TabScrollTrack {
                    target: sheetBodyFlick
                    anchors.right: parent.right
                    rightInset: 0
                    verticalInset: 2
                }
            }
        }
    }
}
