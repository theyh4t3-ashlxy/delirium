// LockStudioDrawer.qml
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import ".."
import "../controls"
import "../services"

Item {
    id: drawerOverlay

    property var root: null
    property var lockSurface: null
    property var statusBarItem: null
    property var burstAnim: null

    readonly property bool isSharp: (root?.shapePreset === "sharp") || ((root?.shapePreset ?? "theme") === "theme" && Theme.widgetRadius === 0)
    readonly property int restingBorderW: (Theme.isOutlined || (root?.cardBorderWidth ?? 1) > 1) ? Math.max(1, root?.cardBorderWidth ?? 1) : 0

    anchors.fill: parent
    visible: opacity > 0.01 && !(root?.zenMode ?? false)
    opacity: (lockSurface?.optionsOpen ?? false) ? 1.0 : 0.0
    Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

    Keys.onEscapePressed: (event) => {
        if (lockSurface?.optionsOpen) {
            lockSurface.optionsOpen = false;
            if (lockSurface?.claimSurfaceFocus) lockSurface.claimSurfaceFocus();
            event.accepted = true;
        }
    }

    function fmtIdleSecs(sec: int): string {
        let s = Math.max(0, Math.round(sec));
        if (s < 60) return s + "s";
        let m = Math.floor(s / 60);
        let rem = s % 60;
        return rem === 0 ? (m + "m") : (m + "m " + rem + "s");
    }

    property int extFocusCount: 0

    readonly property bool hasInputFocus: extFocusCount > 0
        || customQuoteInput.inputActiveFocus
        || lockPresetStrip.inputFocused
        || customClockFontField.inputActiveFocus
        || customDateFormatField.inputActiveFocus
        || customWallpaperField.inputActiveFocus
        || wrongPwField.inputActiveFocus
        || placeholderField.inputActiveFocus
        || unlockedField.inputActiveFocus
        || checkingField.inputActiveFocus
        || pwMaskField.inputActiveFocus
        || pamServiceField.inputActiveFocus
        || polkitWrongField.inputActiveFocus
        || polkitTitleField.inputActiveFocus
        || polkitPromptField.inputActiveFocus
        || polkitBtnField.inputActiveFocus
        || sddmIdentityField.inputActiveFocus
        || sddmGreetingField.inputActiveFocus

                component OptChip: Rectangle {
                    id: cRoot
                    property string label: ""
                    property string icon: ""
                    property bool selected: false
                    signal clicked()

                    readonly property real maxCap: drawerOverlay.isSharp ? 0 : 14
                    readonly property real selectedR: drawerOverlay.isSharp ? 0 : Math.min(maxCap, Math.max(6, Math.round(28 * 0.34)))

                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    radius: selected ? selectedR : maxCap
                    scale: cMouse.pressed ? 0.96 : 1.0
                    opacity: root.studioLocked ? 0.55 : 1.0
                    color: selected
                        ? root.uiAccentOverlay
                        : (cMouse.pressed ? root.uiWidgetActive : (cMouse.containsMouse ? root.uiWidgetHover : root.uiWidgetBg))
                    border.color: selected
                        ? Theme.alpha(root.uiAccent, 0.65)
                        : (cMouse.containsMouse ? Theme.alpha(root.uiAccent, 0.35) : root.uiWidgetBorder)
                    border.width: (selected || cMouse.containsMouse) ? 1 : drawerOverlay.restingBorderW

                    Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                    Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 4

                        Text {
                            visible: cRoot.icon !== ""
                            text: cRoot.icon
                            font.family: Theme.fontIcon
                            font.variableAxes: Theme.iconAxes
                            font.pixelSize: Theme.fontSizeXs
                            color: cRoot.selected ? root.uiAccent : root.uiTextSecondary
                        }

                        Text {
                            text: root.fmtText(cRoot.label)
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: cRoot.selected ? Theme.fontWeightBold : Theme.fontWeightMedium
                            color: cRoot.selected ? root.uiAccent : root.uiTextSecondary
                        }
                    }

                    MouseArea {
                        id: cMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !root.studioLocked
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                        onClicked: {
                            cRoot.clicked();
                            lockSurface.claimSurfaceFocus();
                        }
                    }
                }

                component SandboxSlider: ColumnLayout {
                    id: sRoot
                    property string label: ""
                    property string icon: ""
                    property real from: 0.0
                    property real to: 1.0
                    property real value: 0.5
                    property real stepSize: 0.02
                    property string displayText: Math.round(value * 100) + "%"
                    signal moved(real newValue)

                    Layout.fillWidth: true
                    spacing: 5
                    opacity: root.studioLocked ? 0.55 : 1.0

                    readonly property real ratio: Math.max(0.0, Math.min(1.0, (value - from) / Math.max(0.0001, to - from)))

                    function setFromRatio(r: real) {
                        if (root.studioLocked) return;
                        let clamped = Math.max(0.0, Math.min(1.0, r));
                        let raw = from + clamped * (to - from);
                        if (stepSize > 0) {
                            raw = Math.round(raw / stepSize) * stepSize;
                        }
                        let finalVal = Math.max(from, Math.min(to, raw));
                        sRoot.moved(finalVal);
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            visible: sRoot.icon !== ""
                            text: sRoot.icon
                            font.family: Theme.fontIcon
                            font.variableAxes: Theme.iconAxes
                            font.pixelSize: Theme.fontSizeXs
                            color: sMouse.pressed || sMouse.containsMouse ? root.uiAccent : root.uiTextSecondary
                        }

                        Text {
                            text: root.fmtText(sRoot.label)
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Theme.fontWeightDemiBold
                            color: root.uiTextSecondary
                            Layout.fillWidth: true
                        }

                        Rectangle {
                            height: 20
                            implicitWidth: valTxt.implicitWidth + 10
                            radius: drawerOverlay.isSharp ? 0 : 10
                            color: sMouse.pressed ? root.uiAccentOverlay : root.uiWidgetBg
                            border.color: sMouse.pressed ? Theme.alpha(root.uiAccent, 0.5) : root.uiWidgetBorder
                            border.width: sMouse.pressed ? 1 : drawerOverlay.restingBorderW

                            Text {
                                id: valTxt
                                anchors.centerIn: parent
                                text: sRoot.displayText
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Theme.monoWeightBold
                                font.features: ({ "tnum": 1 })
                                color: root.uiAccent
                            }
                        }
                    }

                    Item {
                        id: sTrackWrap
                        Layout.fillWidth: true
                        Layout.preferredHeight: 22

                        readonly property real trackGap: 4
                        readonly property real handleW: sMouse.pressed ? 5 : 4
                        readonly property real handleX: Math.max(handleW / 2, Math.min(width - handleW / 2, width * sRoot.ratio))
                        readonly property real trackH: sMouse.pressed ? 12 : (sMouse.containsMouse ? 10 : 8)

                        Rectangle {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            height: parent.trackH
                            width: Math.max(0, parent.handleX - (parent.handleW / 2) - parent.trackGap)
                            radius: drawerOverlay.isSharp ? 0 : Math.round(height / 2)
                            color: sMouse.pressed
                                ? Theme.statePress(root.uiAccent, root.uiOnAccent)
                                : (sMouse.containsMouse ? Theme.stateHover(root.uiAccent, root.uiOnAccent) : root.uiAccent)
                            visible: width > 2

                            Behavior on height { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                        }

                        Rectangle {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            height: parent.trackH
                            width: Math.max(0, parent.width - parent.handleX - (parent.handleW / 2) - parent.trackGap)
                            radius: drawerOverlay.isSharp ? 0 : Math.round(height / 2)
                            color: root.uiWidgetBg
                            border.color: sMouse.containsMouse ? Theme.alpha(root.uiAccent, 0.35) : root.uiWidgetBorder
                            border.width: Theme.isOutlined ? 1 : 0
                            visible: width > 2

                            Behavior on height { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                            Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                        }

                        Rectangle {
                            width: parent.handleW
                            height: sMouse.pressed ? 22 : (sMouse.containsMouse ? 20 : 16)
                            radius: drawerOverlay.isSharp ? 0 : Math.round(width / 2)
                            color: root.uiAccent
                            anchors.verticalCenter: parent.verticalCenter
                            x: parent.handleX - (width / 2)

                            Behavior on width { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                            Behavior on height { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        }

                        MouseArea {
                            id: sMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: !root.studioLocked
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                            onPressed: (mouse) => sRoot.setFromRatio(mouse.x / width)
                            onPositionChanged: (mouse) => {
                                if (pressed) sRoot.setFromRatio(mouse.x / width);
                            }
                            onReleased: lockSurface.claimSurfaceFocus()
                            onWheel: (wheel) => {
                                let dir = wheel.angleDelta.y > 0 ? 1 : -1;
                                let next = Math.max(sRoot.from, Math.min(sRoot.to, sRoot.value + (dir * sRoot.stepSize)));
                                sRoot.moved(next);
                            }
                        }
                    }
                }

                component SandboxToggleRow: Rectangle {
                    id: tRow
                    property string icon: ""
                    property string label: ""
                    property bool checked: false
                    signal toggled()

                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    radius: drawerOverlay.isSharp ? 0 : Math.min(16, root.uiRadiusSm)
                    opacity: root.studioLocked ? 0.55 : 1.0
                    color: rowMouse.containsMouse ? root.uiWidgetHover : "transparent"

                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        spacing: 10

                        Text {
                            text: tRow.icon
                            font.family: Theme.fontIcon
                            font.variableAxes: Theme.iconAxes
                            font.pixelSize: Theme.fontSizeMd
                            color: tRow.checked ? root.uiAccent : root.uiTextSecondary
                            Behavior on color { ColorAnimation { duration: Theme.animFast; easing.type: Theme.animColorEasing } }
                        }

                        Text {
                            text: root.fmtText(tRow.label)
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.weight: Theme.fontWeightRegular
                            font.pixelSize: Theme.fontSizeXs
                            color: root.uiTextPrimary
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }

                        ToggleSwitch {
                            id: sw
                            enabled: false
                            checked: tRow.checked

                            Binding {
                                target: sw
                                property: "checked"
                                value: tRow.checked
                            }
                        }
                    }

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !root.studioLocked
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                        onClicked: {
                            tRow.toggled();
                            lockSurface.claimSurfaceFocus();
                        }
                    }
                }

                component HexColorField: RowLayout {
                    id: hRoot
                    property string label: ""
                    property string hexValue: ""
                    property color fallbackColor: root.uiAccent
                    property bool allowEmpty: false
                    signal edited(string newHex)

                    Layout.fillWidth: true
                    spacing: 6
                    opacity: root.studioLocked ? 0.55 : 1.0

                    onHexValueChanged: {
                        if (!hexIn.activeFocus && hexIn.text !== hexValue) hexIn.text = hexValue;
                    }
                    Component.onCompleted: hexIn.text = hexValue

                    Rectangle {
                        width: 22
                        height: 22
                        radius: drawerOverlay.isSharp ? 0 : Math.min(11, root.uiRadiusSm)
                        color: root.isValidHex(hRoot.hexValue) ? Qt.color(hRoot.hexValue) : hRoot.fallbackColor
                        border.color: Theme.alpha(root.uiTextPrimary, Theme.isOutlined ? 0.45 : 0.20)
                        border.width: 1
                    }

                    Text {
                        text: root.fmtText(hRoot.label)
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.pixelSize: Theme.fontSizeXs
                        color: root.uiTextSecondary
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        readonly property string normCur: {
                            let s = hexIn.text.trim();
                            if (s === "") return "";
                            return s.startsWith("#") ? s : ("#" + s);
                        }
                        readonly property bool isInvalid: !(hRoot.allowEmpty && normCur === "") && !root.isValidHex(normCur)

                        Layout.preferredWidth: 102
                        Layout.preferredHeight: 28
                        radius: drawerOverlay.isSharp ? 0 : Math.min(14, root.uiRadiusSm)
                        color: hexIn.activeFocus ? root.uiWidgetHover : root.uiWidgetBg
                        border.color: isInvalid
                            ? root.uiError
                            : (hexIn.activeFocus ? root.uiAccent : root.uiWidgetBorder)
                        border.width: (hexIn.activeFocus || isInvalid) ? 2 : drawerOverlay.restingBorderW

                        TextInput {
                            id: hexIn
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            verticalAlignment: TextInput.AlignVCenter
                            horizontalAlignment: TextInput.AlignHCenter
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.pixelSize: Theme.fontSizeXs
                            color: root.uiTextPrimary
                            selectedTextColor: root.uiOnAccent
                            selectionColor: root.uiAccent
                            enabled: !root.studioLocked
                            selectByMouse: true
                            maximumLength: 9

                            property bool focusedNow: activeFocus
                            onFocusedNowChanged: {
                                drawerOverlay.extFocusCount = Math.max(0, drawerOverlay.extFocusCount + (focusedNow ? 1 : -1));
                                if (!focusedNow) {
                                    let s = text.trim();
                                    if (hRoot.allowEmpty && s === "") {
                                        hRoot.edited("");
                                    } else {
                                        let cand = s.startsWith("#") ? s : ("#" + s);
                                        if (root.isValidHex(cand)) {
                                            text = cand.toLowerCase();
                                            hRoot.edited(text);
                                        } else {
                                            text = hRoot.hexValue;
                                        }
                                    }
                                }
                            }

                            onTextEdited: {
                                let s = text.trim();
                                if (hRoot.allowEmpty && s === "") {
                                    hRoot.edited("");
                                    return;
                                }
                                let cand = s.startsWith("#") ? s : ("#" + s);
                                if (root.isValidHex(cand)) {
                                    hRoot.edited(cand.toLowerCase());
                                }
                            }

                            Keys.onEscapePressed: {
                                text = hRoot.hexValue;
                                if (lockSurface?.claimSurfaceFocus) lockSurface.claimSurfaceFocus();
                            }

                            Keys.onReturnPressed: {
                                if (lockSurface?.claimSurfaceFocus) lockSurface.claimSurfaceFocus();
                            }
                        }

                        Text {
                            visible: hRoot.allowEmpty && hexIn.text === "" && !hexIn.activeFocus
                            anchors.centerIn: parent
                            text: root.fmtText("auto")
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeXs
                            color: root.uiTextDisabled
                        }
                    }

                    Rectangle {
                        visible: hRoot.allowEmpty && hRoot.hexValue !== ""
                        width: 22
                        height: 22
                        radius: drawerOverlay.isSharp ? 0 : Math.min(11, root.uiRadiusSm)
                        color: clearHexMa.containsMouse ? root.uiWidgetHover : root.uiWidgetBg
                        border.color: root.uiWidgetBorder
                        border.width: drawerOverlay.restingBorderW

                        Text {
                            anchors.centerIn: parent
                            text: Theme.iconClose
                            font.family: Theme.fontIcon
                            font.variableAxes: Theme.iconAxes
                            font.pixelSize: 10
                            color: root.uiTextSecondary
                        }

                        MouseArea {
                            id: clearHexMa
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: !root.studioLocked
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                            onClicked: {
                                hexIn.text = "";
                                hRoot.edited("");
                                if (lockSurface?.claimSurfaceFocus) lockSurface.claimSurfaceFocus();
                            }
                        }
                    }
                }

    Rectangle {
        anchors.fill: parent
        color: Theme.alpha(Theme.scrim, root?.isLight ? 0.08 : 0.22)
    }

    MouseArea {
        anchors.fill: parent
        onClicked: {
            if (drawerOverlay.lockSurface) {
                drawerOverlay.lockSurface.optionsOpen = false;
                if (drawerOverlay.lockSurface.claimSurfaceFocus) drawerOverlay.lockSurface.claimSurfaceFocus();
            }
        }
    }

    Rectangle {
        id: optionsCard
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: Math.round((statusBarItem ? (statusBarItem.y + statusBarItem.height) : 68) + 10)
        anchors.rightMargin: 32
        width: Math.min(438, Math.max(280, parent.width - 48))
        height: Math.max(180, Math.min(parent.height - anchors.topMargin - 24, optionsLayout.implicitHeight + (Theme.popupPadding * 2)))
        radius: drawerOverlay.isSharp ? 0 : root.uiRadiusLg
        color: root.uiPopupBg
        border.color: root.uiPopupBorder
        border.width: Theme.isOutlined ? Math.max(1, Theme.popupBorderWidth) : (Theme.isGlass ? 1 : 0)
        scale: (lockSurface?.optionsOpen ?? false) ? 1.0 : 0.95
        transformOrigin: Item.TopRight
        clip: true

        // frosted top rim highlight
        Rectangle {
            visible: Theme.isGlass
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 1
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            height: 1
            color: Theme.alpha("#ffffff", root.isLight ? 0.45 : 0.16)
            z: 5
        }

        Behavior on scale { NumberAnimation { duration: Theme.spatialDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialDefault } }
        Behavior on height { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                        }

                        Flickable {
                            anchors.fill: parent
                            anchors.margins: Theme.popupPadding
                            contentHeight: optionsLayout.implicitHeight
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            ColumnLayout {
                                id: optionsLayout
                                width: parent.width
                                spacing: Theme.popupSpacing

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Text {
                                        text: Theme.iconSliders
                                        font.family: Theme.fontIcon
                                        font.variableAxes: Theme.iconAxes
                                        font.pixelSize: Theme.fontSizeMd
                                        color: root.uiAccent
                                    }

                                    Text {
                                        text: root.fmtText("lock screen studio")
                                        font.family: Theme.fontDisplay
                                        font.variableAxes: Theme.displayAxes
                                        font.pixelSize: Theme.fontSizeMd
                                        font.weight: Theme.fontWeightBold
                                        color: root.uiTextPrimary
                                        Layout.fillWidth: true
                                    }

                                    IconButton {
                                        icon: root.studioLocked ? Theme.iconLock : Theme.iconShield
                                        iconSize: Theme.fontSizeXs
                                        iconColor: root.uiTextPrimary
                                        highlighted: root.studioLocked
                                        tooltip: root.studioLocked ? "unlock studio controls" : "lock studio controls"
                                        onClicked: {
                                            root.studioLocked = !root.studioLocked;
                                            root.flushStateToDisk();
                                            lockSurface.claimSurfaceFocus();
                                        }
                                    }

                                    IconButton {
                                        icon: Theme.iconRefresh
                                        iconSize: Theme.fontSizeXs
                                        iconColor: root.uiTextPrimary
                                        enabled: !root.studioLocked
                                        tooltip: "reset defaults"
                                        onClicked: {
                                            root.resetDefaults();
                                            lockSurface.claimSurfaceFocus();
                                        }
                                    }

                                    IconButton {
                                        icon: Theme.iconClose
                                        iconSize: Theme.fontSizeXs
                                        iconColor: root.uiTextPrimary
                                        tooltip: "close"
                                        onClicked: {
                                            lockSurface.optionsOpen = false;
                                            if (lockSurface?.claimSurfaceFocus) lockSurface.claimSurfaceFocus();
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 38
                                    opacity: root.studioLocked ? 0.5 : 1.0
                                    scale: surpriseMouse.pressed ? 0.98 : 1.0
                                    radius: drawerOverlay.isSharp
                                        ? 0
                                        : (surpriseMouse.pressed ? 19 : Math.min(19, Math.max(8, root.uiRadiusMd)))
                                    color: surpriseMouse.pressed
                                        ? Theme.statePress(root.uiAccent, root.uiOnAccent)
                                        : (surpriseMouse.containsMouse
                                            ? Theme.stateHover(root.uiAccent, root.uiOnAccent)
                                            : root.uiAccent)

                                    Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                    Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                    RowLayout {
                                        anchors.centerIn: parent
                                        spacing: 8

                                        Text {
                                            text: Theme.iconSparkles
                                            font.family: Theme.fontIcon
                                            font.variableAxes: Theme.iconAxes
                                            font.pixelSize: Theme.fontSizeMd
                                            color: root.uiOnAccent
                                        }

                                        Text {
                                            text: root.fmtText("surprise me! (roll layout & vibe)")
                                            font.family: Theme.fontDisplay
                                            font.variableAxes: Theme.displayAxes
                                            font.pixelSize: Theme.fontSizeXs
                                            font.weight: Theme.fontWeightBold
                                            color: root.uiOnAccent
                                        }
                                    }

                                    MouseArea {
                                        id: surpriseMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        enabled: !root.studioLocked
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                                        onClicked: {
                                            if (burstAnim) burstAnim.restart();
                                            root.surpriseMe();
                                            lockSurface.claimSurfaceFocus();
                                        }
                                    }
                                }

                                GridLayout {
                                    Layout.fillWidth: true
                                    columns: 3
                                    columnSpacing: 4
                                    rowSpacing: 4

                                    Repeater {
                                        model: [
                                            { id: "layout",  label: "layout",  icon: Theme.iconGrid },
                                            { id: "clock",   label: "clock",   icon: Theme.iconClock },
                                            { id: "vibe",    label: "vibe",    icon: Theme.iconPalette },
                                            { id: "widgets", label: "cards",   icon: Theme.iconSettings },
                                            { id: "idle",    label: "auth",    icon: Theme.iconShield },
                                            { id: "sddm",    label: "sddm",    icon: Theme.iconDistro }
                                        ]
                                        delegate: OptChip {
                                            required property var modelData
                                            label: modelData.label
                                            icon: modelData.icon
                                            selected: root.studioTab === modelData.id
                                            onClicked: root.studioTab = modelData.id
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: Theme.popupDividerHeight
                                    color: Theme.alpha(Theme.outline_variant, 0.28)
                                }

                                // tab 1: presets, position, stack order, stage width, corner shape
                                ColumnLayout {
                                    visible: root.studioTab === "layout"
                                    Layout.fillWidth: true
                                    spacing: 8

                                    PresetStrip {
                                        id: lockPresetStrip
                                        Layout.fillWidth: true
                                        compact: true
                                        title: "lockscreen presets"
                                        placeholder: "preset name..."
                                        saveLabel: "save look"
                                        disabled: root.studioLocked
                                        presets: (typeof PresetService !== "undefined" ? PresetService?.lockPresets : null) ?? []
                                        activeId: (typeof PresetService !== "undefined" ? PresetService?.activeLockPresetName : "custom") ?? "custom"
                                        formatFn: (t) => root.fmtText(t)
                                        accentColor: root.uiAccent
                                        onAccentColor: root.uiOnAccent
                                        accentOverlay: root.uiAccentOverlay
                                        chipBg: root.uiWidgetBg
                                        chipHover: root.uiWidgetHover
                                        chipBorder: root.uiWidgetBorder
                                        textPrimary: root.uiTextPrimary
                                        textSecondary: root.uiTextSecondary
                                        pillRadius: root.uiRadiusPill
                                        inputRadius: root.uiRadiusMd
                                        onApplyRequested: (pid) => {
                                            if (burstAnim) burstAnim.restart();
                                            PresetService?.applyLockPresetById(pid);
                                        }
                                        onSaveRequested: (name) => {
                                            if (burstAnim) burstAnim.restart();
                                            PresetService?.saveLockPreset(name, "");
                                        }
                                        onDeleteRequested: (pid) => PresetService?.deleteLockPreset(pid)
                                        onInteractionDone: {
                                            if (lockSurface?.claimSurfaceFocus) lockSurface.claimSurfaceFocus();
                                        }
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text {
                                            text: root.fmtText("screen position")
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.pixelSize: Theme.fontSizeXs
                                            font.weight: Theme.fontWeightDemiBold
                                            color: root.uiTextSecondary
                                            Layout.fillWidth: true
                                        }
                                        Text {
                                            visible: root.layoutPosition === "custom"
                                            text: Math.round(root.customNormX * 100) + "% , " + Math.round(root.customNormY * 100) + "%"
                                            font.family: Theme.fontMono
                                            font.variableAxes: Theme.monoAxes
                                            font.weight: Theme.monoWeightRegular
                                            font.pixelSize: Theme.fontSizeXs
                                            color: root.uiAccent
                                        }
                                    }

                                    GridLayout {
                                        Layout.fillWidth: true
                                        columns: 3
                                        columnSpacing: 4
                                        rowSpacing: 4

                                        Repeater {
                                            model: ["left", "top", "center", "bottom", "right", "custom"]
                                            delegate: OptChip {
                                                required property string modelData
                                                label: modelData
                                                selected: root.layoutPosition === modelData
                                                onClicked: {
                                                    root.layoutPosition = modelData;
                                                    root.saveSandbox();
                                                }
                                            }
                                        }
                                    }

                                    SandboxSlider {
                                        label: "horizontal anchor (x)"
                                        icon: Theme.iconExpand
                                        from: 0.05
                                        to: 0.95
                                        stepSize: 0.01
                                        value: root.customNormX
                                        displayText: Math.round(root.customNormX * 100) + "%"
                                        onMoved: (v) => {
                                            root.customNormX = Number(v.toFixed(2));
                                            root.layoutPosition = "custom";
                                            root.saveSandbox();
                                        }
                                    }

                                    SandboxSlider {
                                        label: "vertical anchor (y)"
                                        icon: Theme.iconExpand
                                        from: 0.08
                                        to: 0.92
                                        stepSize: 0.01
                                        value: root.customNormY
                                        displayText: Math.round(root.customNormY * 100) + "%"
                                        onMoved: (v) => {
                                            root.customNormY = Number(v.toFixed(2));
                                            root.layoutPosition = "custom";
                                            root.saveSandbox();
                                        }
                                    }

                                    Text {
                                        text: root.fmtText("text & pill alignment")
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightDemiBold
                                        color: root.uiTextSecondary
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 4

                                        Repeater {
                                            model: ["left", "center", "right"]
                                            delegate: OptChip {
                                                required property string modelData
                                                label: modelData
                                                selected: root.stageAlign === modelData
                                                onClicked: {
                                                    root.stageAlign = modelData;
                                                    root.saveSandbox();
                                                }
                                            }
                                        }
                                    }

                                    Text {
                                        text: root.fmtText("block stack order (all 6 layouts)")
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightDemiBold
                                        color: root.uiTextSecondary
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 4

                                        Repeater {
                                            model: (root.stackOrder || "clock,media,password").split(",").filter(Boolean)
                                            delegate: Rectangle {
                                                id: stackBlockRow
                                                required property string modelData
                                                required property int index
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 30
                                                radius: drawerOverlay.isSharp ? 0 : Math.min(15, root.uiRadiusSm)
                                                color: root.uiWidgetBg
                                                border.color: root.uiWidgetBorder
                                                border.width: drawerOverlay.restingBorderW
                                                opacity: root.studioLocked ? 0.55 : 1.0

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 10
                                                    anchors.rightMargin: 6
                                                    spacing: 6

                                                    Text {
                                                        text: (stackBlockRow.index + 1) + ". " + root.fmtText(
                                                            stackBlockRow.modelData === "clock" ? "clock & quote"
                                                            : (stackBlockRow.modelData === "media" ? "media player" : "password prompt")
                                                        )
                                                        font.family: Theme.fontFamily
                                                        font.variableAxes: Theme.sansAxes
                                                        font.pixelSize: Theme.fontSizeXs
                                                        font.weight: Theme.fontWeightDemiBold
                                                        color: root.uiTextPrimary
                                                        Layout.fillWidth: true
                                                    }

                                                    IconButton {
                                                        icon: Theme.iconChevronUp
                                                        iconSize: 12
                                                        iconColor: root.uiTextPrimary
                                                        enabled: !root.studioLocked && stackBlockRow.index > 0
                                                        tooltip: "move up"
                                                        onClicked: {
                                                            const surf = drawerOverlay.lockSurface;
                                                            root.moveStackBlock(stackBlockRow.modelData, -1);
                                                            surf?.claimSurfaceFocus();
                                                        }
                                                    }

                                                    IconButton {
                                                        icon: Theme.iconChevronDown
                                                        iconSize: 12
                                                        iconColor: root.uiTextPrimary
                                                        enabled: !root.studioLocked && stackBlockRow.index < 2
                                                        tooltip: "move down"
                                                        onClicked: {
                                                            const surf = drawerOverlay.lockSurface;
                                                            root.moveStackBlock(stackBlockRow.modelData, 1);
                                                            surf?.claimSurfaceFocus();
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    SandboxSlider {
                                        label: "block spacing"
                                        icon: Theme.iconGrid
                                        from: 4
                                        to: 48
                                        stepSize: 2
                                        value: root.stageBlockGap
                                        displayText: Math.round(root.stageBlockGap) + "px"
                                        onMoved: (v) => {
                                            root.stageBlockGap = Math.round(v);
                                            root.saveSandbox();
                                        }
                                    }

                                    Text {
                                        text: root.fmtText("corner shape & border")
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightDemiBold
                                        color: root.uiTextSecondary
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 4

                                        Repeater {
                                            model: ["theme", "pill", "squircle", "sharp", "custom"]
                                            delegate: OptChip {
                                                required property string modelData
                                                label: modelData
                                                selected: root.shapePreset === modelData
                                                onClicked: {
                                                    root.shapePreset = modelData;
                                                    root.saveSandbox();
                                                }
                                            }
                                        }
                                    }

                                    SandboxSlider {
                                        visible: root.shapePreset === "custom"
                                        label: "custom corner radius"
                                        icon: Theme.iconRect
                                        from: 0
                                        to: 44
                                        stepSize: 1
                                        value: root.customCornerRadius
                                        displayText: Math.round(root.customCornerRadius) + "px"
                                        onMoved: (v) => {
                                            root.customCornerRadius = Math.round(v);
                                            root.saveSandbox();
                                        }
                                    }

                                    SandboxSlider {
                                        label: "card border thickness"
                                        icon: Theme.iconFrame
                                        from: 0
                                        to: 3
                                        stepSize: 1
                                        value: root.cardBorderWidth
                                        displayText: Math.round(root.cardBorderWidth) + "px"
                                        onMoved: (v) => {
                                            root.cardBorderWidth = Math.round(v);
                                            root.saveSandbox();
                                        }
                                    }

                                    SandboxSlider {
                                        label: "stage width"
                                        icon: Theme.iconExpand
                                        from: 340
                                        to: 620
                                        stepSize: 8
                                        value: root.stageWidth
                                        displayText: Math.round(root.stageWidth) + "px"
                                        onMoved: (v) => {
                                            root.stageWidth = Math.round(v);
                                            root.saveSandbox();
                                        }
                                    }

                                    SandboxToggleRow {
                                        icon: Theme.iconGrid
                                        label: "free drag mode (snap guides + arrow keys)"
                                        checked: root.freeDragMode
                                        onToggled: root.freeDragMode = !root.freeDragMode
                                    }

                                    Text {
                                        text: root.fmtText("lock & unlock transition")
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightDemiBold
                                        color: root.uiTextSecondary
                                    }

                                    GridLayout {
                                        Layout.fillWidth: true
                                        columns: 3
                                        columnSpacing: 4
                                        rowSpacing: 4

                                        Repeater {
                                            model: [
                                                { id: "blur-dissolve",     lbl: "dissolve" },
                                                { id: "slide-up",          lbl: "slide up" },
                                                { id: "zoom-snap",         lbl: "zoom snap" },
                                                { id: "curtain-fade",      lbl: "curtain" },
                                                { id: "editorial-stagger", lbl: "stagger" },
                                                { id: "hyprland",          lbl: "hyprland" }
                                            ]
                                            delegate: OptChip {
                                                required property var modelData
                                                label: modelData.lbl
                                                selected: root.lockTransition === modelData.id
                                                onClicked: {
                                                    root.lockTransition = modelData.id;
                                                    root.saveSandbox();
                                                }
                                            }
                                        }
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 4

                                        Repeater {
                                            model: [
                                                { id: "snappy",    lbl: "fast" },
                                                { id: "hyprland",  lbl: "hyprland" },
                                                { id: "smooth",    lbl: "smooth" },
                                                { id: "cinematic", lbl: "cinematic" }
                                            ]
                                            delegate: OptChip {
                                                required property var modelData
                                                label: modelData.lbl
                                                selected: root.lockAnimSpeed === modelData.id
                                                onClicked: {
                                                    root.lockAnimSpeed = modelData.id;
                                                    root.saveSandbox();
                                                }
                                            }
                                        }
                                    }

                                    OptChip {
                                        label: "match hyprland curves (anims.lua)"
                                        icon: Theme.iconSparkles
                                        selected: root.lockTransition === "hyprland" && root.lockAnimSpeed === "hyprland"
                                        onClicked: {
                                            root.lockTransition = "hyprland";
                                            root.lockAnimSpeed = "hyprland";
                                            root.saveSandbox();
                                            if (!root.locked && Settings) {
                                                Settings.animSpeed = "hyprland";
                                                Settings.animCurve = "hyprland";
                                                Settings.animEasingType = "out";
                                                Settings.animDurationFast = 190;
                                                Settings.animDurationNormal = 260;
                                                Settings.animDurationSlow = 300;
                                                Settings.workspaceTrailDuration = 290;
                                                if (Settings.save) Settings.save();
                                            }
                                        }
                                    }
                                }

                                // tab 2: clock design, date format, text casing, password mask
                                ColumnLayout {
                                    visible: root.studioTab === "clock"
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Text {
                                        text: root.fmtText("clock architecture")
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightDemiBold
                                        color: root.uiTextSecondary
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 4

                                        Repeater {
                                            model: ["inline", "stacked", "split", "typo"]
                                            delegate: OptChip {
                                                required property string modelData
                                                label: modelData
                                                selected: root.clockStyle === modelData
                                                onClicked: {
                                                    root.clockStyle = modelData;
                                                    root.saveSandbox();
                                                }
                                            }
                                        }
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 4

                                        Repeater {
                                            model: ["digital", "editorial", "minimal"]
                                            delegate: OptChip {
                                                required property string modelData
                                                label: modelData
                                                selected: root.clockStyle === modelData
                                                onClicked: {
                                                    root.clockStyle = modelData;
                                                    root.saveSandbox();
                                                }
                                            }
                                        }
                                    }

                                    Text {
                                        text: root.fmtText("clock typeface & weight")
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightDemiBold
                                        color: root.uiTextSecondary
                                    }

                                    GridLayout {
                                        Layout.fillWidth: true
                                        columns: 3
                                        columnSpacing: 4
                                        rowSpacing: 4

                                        Repeater {
                                            model: [
                                                { id: "display", lbl: "display" },
                                                { id: "sans",    lbl: "sans" },
                                                { id: "mono",    lbl: "mono" },
                                                { id: "serif",   lbl: "serif" },
                                                { id: "custom",  lbl: "custom" }
                                            ]
                                            delegate: OptChip {
                                                required property var modelData
                                                label: modelData.lbl
                                                selected: root.clockFont === modelData.id
                                                onClicked: {
                                                    root.clockFont = modelData.id;
                                                    root.saveSandbox();
                                                }
                                            }
                                        }
                                    }

                                    LockStudioField {
                                        id: customClockFontField
                                        lockRoot: drawerOverlay.root
                                        lockSurface: drawerOverlay.lockSurface
                                        visible: root.clockFont === "custom"
                                        text: root.customClockFontFamily
                                        placeholder: "installed font family (e.g. JetBrains Mono)..."
                                        onEdited: newText => {
                                            root.customClockFontFamily = newText;
                                            root.saveSandbox();
                                        }
                                    }

                                    RowLayout {
                                        visible: root.clockFont === "custom"
                                        Layout.fillWidth: true
                                        spacing: 4

                                        Repeater {
                                            model: ["Space Grotesk", "JetBrains Mono", "Inter", "Instrument Serif"]
                                            delegate: OptChip {
                                                required property string modelData
                                                label: modelData
                                                selected: root.customClockFontFamily === modelData
                                                onClicked: {
                                                    root.customClockFontFamily = modelData;
                                                    root.saveSandbox();
                                                }
                                            }
                                        }
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 4

                                        Repeater {
                                            model: ["light", "bold", "black"]
                                            delegate: OptChip {
                                                required property string modelData
                                                label: modelData
                                                selected: root.clockWeight === modelData && root.clockWeightValue < 100
                                                onClicked: {
                                                    root.clockWeightValue = 0;
                                                    root.clockWeight = modelData;
                                                    root.saveSandbox();
                                                }
                                            }
                                        }
                                    }

                                    SandboxSlider {
                                        label: "fine numeric weight"
                                        icon: Theme.iconText
                                        from: 0
                                        to: 900
                                        stepSize: 100
                                        value: root.clockWeightValue
                                        displayText: root.clockWeightValue >= 100 ? ("" + Math.round(root.clockWeightValue)) : "preset"
                                        onMoved: (v) => {
                                            root.clockWeightValue = Math.round(v);
                                            root.saveSandbox();
                                        }
                                    }

                                    SandboxSlider {
                                        label: "clock letter spacing"
                                        icon: Theme.iconSliders
                                        from: -4.0
                                        to: 12.0
                                        stepSize: 0.5
                                        value: root.clockLetterSpacing
                                        displayText: (root.clockLetterSpacing >= 0 ? "+" : "") + Number(root.clockLetterSpacing).toFixed(1) + "px"
                                        onMoved: (v) => {
                                            root.clockLetterSpacing = Number(v.toFixed(1));
                                            root.saveSandbox();
                                        }
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        OptChip {
                                            label: "12-hour"
                                            selected: !root.effectiveClock24h
                                            onClicked: {
                                                root.sandboxClock24h = false;
                                                root.saveSandbox();
                                            }
                                        }
                                        OptChip {
                                            label: "24-hour"
                                            selected: root.effectiveClock24h
                                            onClicked: {
                                                root.sandboxClock24h = true;
                                                root.saveSandbox();
                                            }
                                        }
                                        OptChip {
                                            label: "seconds"
                                            selected: root.effectiveShowSeconds
                                            onClicked: {
                                                root.showSeconds = !root.showSeconds;
                                                root.saveSandbox();
                                            }
                                        }
                                    }

                                    RowLayout {
                                        visible: root.effectiveShowSeconds
                                        Layout.fillWidth: true
                                        spacing: 5

                                        OptChip {
                                            label: "pill"
                                            selected: root.secondsStyle === "badge"
                                            onClicked: { root.secondsStyle = "badge"; root.saveSandbox(); }
                                        }
                                        OptChip {
                                            label: "split"
                                            selected: root.secondsStyle === "supersub"
                                            onClicked: { root.secondsStyle = "supersub"; root.saveSandbox(); }
                                        }
                                        OptChip {
                                            label: "bar"
                                            selected: root.secondsStyle === "tower"
                                            onClicked: { root.secondsStyle = "tower"; root.saveSandbox(); }
                                        }
                                        OptChip {
                                            label: "inline"
                                            selected: root.secondsStyle === "inline"
                                            onClicked: { root.secondsStyle = "inline"; root.saveSandbox(); }
                                        }
                                    }

                                    Text {
                                        text: root.fmtText("date format")
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightDemiBold
                                        color: root.uiTextSecondary
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 4

                                        Repeater {
                                            model: [
                                                { fmt: "dddd, MMMM d", lbl: "full" },
                                                { fmt: "ddd, MMM d",   lbl: "short" },
                                                { fmt: "yyyy-MM-dd",   lbl: "iso" },
                                                { fmt: "dd.MM.yyyy",   lbl: "eu" },
                                                { fmt: "MM/dd/yyyy",   lbl: "us" }
                                            ]
                                            delegate: OptChip {
                                                required property var modelData
                                                label: modelData.lbl
                                                selected: root.dateFormat === modelData.fmt
                                                onClicked: {
                                                    root.dateFormat = modelData.fmt;
                                                    root.saveSandbox();
                                                }
                                            }
                                        }
                                    }

                                    LockStudioField {
                                        id: customDateFormatField
                                        lockRoot: drawerOverlay.root
                                        lockSurface: drawerOverlay.lockSurface
                                        text: root.dateFormat
                                        placeholder: "custom qt date format (e.g. ddd MMM d, yyyy)..."
                                        onEdited: newText => {
                                            if (newText.trim() !== "") {
                                                root.dateFormat = newText.trim();
                                                root.saveSandbox();
                                            }
                                        }
                                    }

                                    SandboxSlider {
                                        label: "date label scale"
                                        icon: Theme.iconCalendar
                                        from: 0.70
                                        to: 1.60
                                        stepSize: 0.05
                                        value: root.dateScale
                                        displayText: Math.round(root.dateScale * 100) + "%"
                                        onMoved: (v) => {
                                            root.dateScale = Number(v.toFixed(2));
                                            root.saveSandbox();
                                        }
                                    }

                                    Text {
                                        text: root.fmtText("text casing (follow user preference)")
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightDemiBold
                                        color: root.uiTextSecondary
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 5

                                        Repeater {
                                            model: [
                                                { id: "lower",  lbl: "lowercase" },
                                                { id: "normal", lbl: "Normal" },
                                                { id: "upper",  lbl: "UPPER" }
                                            ]
                                            delegate: OptChip {
                                                required property var modelData
                                                label: modelData.lbl
                                                selected: root.textCase === modelData.id
                                                onClicked: {
                                                    root.textCase = modelData.id;
                                                    root.saveSandbox();
                                                }
                                            }
                                        }
                                    }

                                    SandboxSlider {
                                        label: "clock scale"
                                        icon: Theme.iconClock
                                        from: 0.70
                                        to: 1.50
                                        stepSize: 0.03
                                        value: root.clockScale
                                        displayText: Math.round(root.clockScale * 100) + "%"
                                        onMoved: (v) => {
                                            root.clockScale = v;
                                            root.saveSandbox();
                                        }
                                    }

                                    SandboxToggleRow {
                                        icon: Theme.iconCalendar
                                        label: "place date above clock"
                                        checked: root.dateAboveClock
                                        onToggled: {
                                            root.dateAboveClock = !root.dateAboveClock;
                                            root.saveSandbox();
                                        }
                                    }

                                    SandboxToggleRow {
                                        icon: Theme.iconClock
                                        label: "sync clock format across rice"
                                        checked: root.syncClockGlobal
                                        onToggled: {
                                            root.syncClockGlobal = !root.syncClockGlobal;
                                            root.saveSandbox();
                                        }
                                    }
                                }

                                // tab 3: theme mode, atmosphere, custom quote, password mask
                                ColumnLayout {
                                    visible: root.studioTab === "vibe"
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Text {
                                        text: root.fmtText("theme mode (" + (root.isLight ? "light" : "dark") + ")")
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightDemiBold
                                        color: root.uiTextSecondary
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 5

                                        OptChip {
                                            label: "auto"
                                            icon: Theme.iconSparkles
                                            selected: root.backdropMode === "auto"
                                            onClicked: { root.backdropMode = "auto"; root.saveSandbox(); }
                                        }
                                        OptChip {
                                            label: "dark"
                                            icon: Theme.iconMoon
                                            selected: root.backdropMode === "dark"
                                            onClicked: { root.backdropMode = "dark"; root.saveSandbox(); }
                                        }
                                        OptChip {
                                            label: "light"
                                            icon: Theme.iconSun
                                            selected: root.backdropMode === "light"
                                            onClicked: { root.backdropMode = "light"; root.saveSandbox(); }
                                        }
                                    }

                                    Text {
                                        text: root.fmtText("backdrop overlay texture")
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightDemiBold
                                        color: root.uiTextSecondary
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 5

                                        Repeater {
                                            model: ["none", "dots", "grid"]
                                            delegate: OptChip {
                                                required property string modelData
                                                label: modelData
                                                selected: root.backdropTexture === modelData
                                                onClicked: { root.backdropTexture = modelData; root.saveSandbox(); }
                                            }
                                        }
                                    }

                                    SandboxSlider {
                                        visible: root.backdropTexture !== "none"
                                        label: "texture opacity"
                                        icon: Theme.iconBlur
                                        from: 0.02
                                        to: 0.40
                                        stepSize: 0.01
                                        value: root.backdropTexOpacity
                                        displayText: Math.round(root.backdropTexOpacity * 100) + "%"
                                        onMoved: (v) => {
                                            root.backdropTexOpacity = Number(v.toFixed(2));
                                            root.saveSandbox();
                                        }
                                    }

                                    SandboxSlider {
                                        visible: root.backdropTexture !== "none"
                                        label: "texture grid pitch"
                                        icon: Theme.iconGrid
                                        from: 12
                                        to: 72
                                        stepSize: 2
                                        value: root.backdropTexSpacing
                                        displayText: Math.round(root.backdropTexSpacing) + "px"
                                        onMoved: (v) => {
                                            root.backdropTexSpacing = Math.round(v);
                                            root.saveSandbox();
                                        }
                                    }

                                    // built-in lockscreen wallpaper picker + custom hex palette engine
                                    Text {
                                        text: root.fmtText("lock wallpaper source")
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightDemiBold
                                        color: root.uiTextSecondary
                                    }

                                    ColumnLayout {
                                        enabled: !root.locked
                                        opacity: root.locked ? 0.55 : 1.0
                                        Layout.fillWidth: true
                                        spacing: 6

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 5

                                            OptChip {
                                                label: "sync desktop"
                                                icon: Theme.iconWallpaper
                                                selected: root.wallpaperSync
                                                onClicked: {
                                                    if (root.locked) return;
                                                    root.wallpaperSync = true;
                                                    root.saveSandbox();
                                                }
                                            }
                                            OptChip {
                                                label: "custom pick"
                                                icon: Theme.iconPalette
                                                selected: !root.wallpaperSync
                                                onClicked: {
                                                    if (root.locked) return;
                                                    root.wallpaperSync = false;
                                                    if (root.localWallpaperOverride === "") {
                                                        let wp = root.pickRandomWallpaperInMemory();
                                                        if (wp) root.localWallpaperOverride = wp;
                                                    }
                                                    if (!root.syncPaletteWithDesktop && !root.isValidHex(root.lockPalPrimary) && root.localWallpaperOverride !== "") {
                                                        root.extractLockPalette(root.localWallpaperOverride);
                                                    }
                                                    root.saveSandbox();
                                                }
                                            }
                                        }

                                        LockStudioField {
                                            id: customWallpaperField
                                            lockRoot: drawerOverlay.root
                                            lockSurface: drawerOverlay.lockSurface
                                            visible: !root.wallpaperSync
                                            text: root.localWallpaperOverride
                                            placeholder: "/path/to/custom/wallpaper.png..."
                                            onEdited: newText => {
                                                if (root.locked) return;
                                                root.localWallpaperOverride = newText.trim();
                                                root.saveSandbox();
                                            }
                                        }

                                        Flickable {
                                            visible: !root.wallpaperSync && (WallpaperService?.wallpaperList?.length ?? 0) > 0
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 62
                                            contentWidth: thumbStrip.implicitWidth
                                            clip: true
                                            boundsBehavior: Flickable.StopAtBounds

                                            Row {
                                                id: thumbStrip
                                                spacing: 6
                                                height: 60

                                                Repeater {
                                                    model: (WallpaperService?.wallpaperList ?? []).slice(0, 24)
                                                    delegate: Rectangle {
                                                        required property var modelData
                                                        readonly property string wpPath: modelData?.path ?? ""
                                                        readonly property string wpThumb: modelData?.thumb || modelData?.path || ""
                                                        readonly property bool isCur: root.localWallpaperOverride === wpPath
                                                        width: 92
                                                        height: 58
                                                        radius: drawerOverlay.isSharp ? 0 : Math.min(16, root.uiRadiusSm)
                                                        color: root.uiWidgetBg
                                                        border.color: isCur ? root.uiAccent : (wpItemMa.containsMouse ? Theme.alpha(root.uiAccent, 0.55) : root.uiWidgetBorder)
                                                        border.width: isCur ? 2 : (wpItemMa.containsMouse ? 1 : drawerOverlay.restingBorderW)
                                                        clip: true

                                                        Image {
                                                            anchors.fill: parent
                                                            source: parent.wpThumb !== "" ? ("file://" + parent.wpThumb) : ""
                                                            sourceSize: Qt.size(140, 90)
                                                            fillMode: Image.PreserveAspectCrop
                                                            asynchronous: true
                                                        }

                                                        MouseArea {
                                                            id: wpItemMa
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            enabled: !root.studioLocked && !root.locked
                                                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                                                            onClicked: {
                                                                if (root.locked) return;
                                                                root.wallpaperSync = false;
                                                                root.localWallpaperOverride = parent.wpPath;
                                                                if (!root.syncPaletteWithDesktop) {
                                                                    root.extractLockPalette(parent.wpPath);
                                                                }
                                                                root.saveSandbox();
                                                                lockSurface.claimSurfaceFocus();
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    Text {
                                        text: root.fmtText(root.isExtractingPalette ? "color palette (extracting matugen...)" : "color palette mode")
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightDemiBold
                                        color: root.uiTextSecondary
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 4

                                        OptChip {
                                            label: "sync desktop"
                                            icon: Theme.iconWallpaper
                                            selected: root.syncPaletteWithDesktop
                                            onClicked: {
                                                root.syncPaletteWithDesktop = true;
                                                root.saveSandbox();
                                            }
                                        }

                                        OptChip {
                                            label: "from wall"
                                            icon: Theme.iconSparkles
                                            selected: !root.syncPaletteWithDesktop && root.lockPalSource === "matugen"
                                            onClicked: {
                                                root.syncPaletteWithDesktop = false;
                                                let wp = (!root.wallpaperSync && root.localWallpaperOverride !== "")
                                                    ? root.localWallpaperOverride
                                                    : (Settings?.currentWallpaper ?? "");
                                                if (wp !== "") root.extractLockPalette(wp);
                                                root.saveSandbox();
                                            }
                                        }

                                        OptChip {
                                            label: "custom hexes"
                                            icon: Theme.iconEyedropper
                                            selected: !root.syncPaletteWithDesktop && (root.lockPalSource === "custom" || (root.useCustomLockPalette && root.lockPalSource !== "matugen"))
                                            onClicked: {
                                                if (!root.isValidHex(root.lockPalPrimary)) root.copyThemeToCustomPalette();
                                                root.lockPalSource = "custom";
                                                root.syncPaletteWithDesktop = false;
                                                root.saveSandbox();
                                            }
                                        }
                                    }

                                    RowLayout {
                                        visible: !root.wallpaperSync && !root.syncPaletteWithDesktop && root.localWallpaperOverride !== ""
                                        Layout.fillWidth: true
                                        spacing: 4

                                        Repeater {
                                            model: [
                                                { id: "scheme-tonal-spot", lbl: "tonal" },
                                                { id: "scheme-vibrant",    lbl: "vibrant" },
                                                { id: "scheme-expressive", lbl: "expressive" },
                                                { id: "scheme-monochrome", lbl: "mono" }
                                            ]
                                            delegate: OptChip {
                                                required property var modelData
                                                label: modelData.lbl
                                                selected: root.lockMatugenScheme === modelData.id
                                                onClicked: {
                                                    root.lockMatugenScheme = modelData.id;
                                                    root.extractLockPalette(root.localWallpaperOverride);
                                                    root.saveSandbox();
                                                }
                                            }
                                        }
                                    }

                                    RowLayout {
                                        visible: root.useCustomLockPalette
                                        Layout.fillWidth: true
                                        spacing: 5

                                        Repeater {
                                            model: [
                                                root.lockPalPrimary,
                                                root.lockPalSecondary,
                                                root.lockPalTertiary,
                                                root.lockPalContainer,
                                                root.lockPalSurface
                                            ]
                                            delegate: Rectangle {
                                                required property string modelData
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 14
                                                radius: drawerOverlay.isSharp ? 0 : 7
                                                color: root.isValidHex(modelData) ? modelData : "transparent"
                                                border.color: Theme.alpha(root.uiTextPrimary, 0.20)
                                                border.width: Theme.isOutlined ? 1 : 0
                                            }
                                        }
                                    }

                                    OptChip {
                                        visible: !root.syncPaletteWithDesktop
                                        label: "copy desktop theme into custom hexes"
                                        icon: Theme.iconCopy
                                        selected: false
                                        onClicked: {
                                            root.copyThemeToCustomPalette();
                                            root.lockPalSource = "custom";
                                        }
                                    }

                                    ColumnLayout {
                                        visible: !root.syncPaletteWithDesktop
                                        Layout.fillWidth: true
                                        spacing: 4

                                        HexColorField {
                                            label: "accent / primary"
                                            hexValue: root.lockPalPrimary
                                            fallbackColor: root.uiAccent
                                            onEdited: h => { root.lockPalSource = "custom"; root.lockPalPrimary = h; root.saveSandbox(); }
                                        }
                                        HexColorField {
                                            label: "text on accent"
                                            hexValue: root.lockPalOnPrimary
                                            fallbackColor: root.uiOnAccent
                                            onEdited: h => { root.lockPalSource = "custom"; root.lockPalOnPrimary = h; root.saveSandbox(); }
                                        }
                                        HexColorField {
                                            label: "tertiary / glow"
                                            hexValue: root.lockPalTertiary
                                            fallbackColor: root.uiTertiary
                                            onEdited: h => { root.lockPalSource = "custom"; root.lockPalTertiary = h; root.saveSandbox(); }
                                        }
                                        HexColorField {
                                            label: "surface base"
                                            hexValue: root.lockPalSurface
                                            fallbackColor: root.uiSurfaceBase
                                            onEdited: h => { root.lockPalSource = "custom"; root.lockPalSurface = h; root.saveSandbox(); }
                                        }
                                        HexColorField {
                                            label: "widget container"
                                            hexValue: root.lockPalContainer
                                            fallbackColor: root.uiWidgetBg
                                            onEdited: h => { root.lockPalSource = "custom"; root.lockPalContainer = h; root.saveSandbox(); }
                                        }
                                        HexColorField {
                                            label: "primary text"
                                            hexValue: root.lockPalText
                                            fallbackColor: root.uiTextPrimary
                                            onEdited: h => { root.lockPalSource = "custom"; root.lockPalText = h; root.saveSandbox(); }
                                        }
                                        HexColorField {
                                            label: "secondary text"
                                            hexValue: root.lockPalSubtext
                                            fallbackColor: root.uiTextSecondary
                                            onEdited: h => { root.lockPalSource = "custom"; root.lockPalSubtext = h; root.saveSandbox(); }
                                        }
                                        HexColorField {
                                            label: "error / danger"
                                            hexValue: root.lockPalError
                                            fallbackColor: root.uiError
                                            allowEmpty: true
                                            onEdited: h => { root.lockPalSource = "custom"; root.lockPalError = h; root.saveSandbox(); }
                                        }
                                    }

                                    Text {
                                        text: root.fmtText("per-element color overrides (optional)")
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightDemiBold
                                        color: root.uiTextSecondary
                                    }

                                    HexColorField {
                                        label: "clock color override"
                                        hexValue: root.clockColorOverride
                                        fallbackColor: root.uiClockColor
                                        allowEmpty: true
                                        onEdited: h => { root.clockColorOverride = h; root.saveSandbox(); }
                                    }
                                    HexColorField {
                                        label: "date color override"
                                        hexValue: root.dateColorOverride
                                        fallbackColor: root.uiDateColor
                                        allowEmpty: true
                                        onEdited: h => { root.dateColorOverride = h; root.saveSandbox(); }
                                    }
                                    HexColorField {
                                        label: "quote color override"
                                        hexValue: root.quoteColorOverride
                                        fallbackColor: root.uiQuoteColor
                                        allowEmpty: true
                                        onEdited: h => { root.quoteColorOverride = h; root.saveSandbox(); }
                                    }
                                    HexColorField {
                                        label: "scrim tint override"
                                        hexValue: root.lockScrimColor
                                        fallbackColor: root.uiScrimColor
                                        allowEmpty: true
                                        onEdited: h => { root.lockScrimColor = h; root.saveSandbox(); }
                                    }

                                    SandboxSlider {
                                        label: root.isLight ? "frost wash intensity" : "backdrop dim"
                                        icon: root.isLight ? Theme.iconSun : Theme.iconMoon
                                        from: 0.05
                                        to: 0.95
                                        stepSize: 0.02
                                        value: root.scrimDim
                                        displayText: Math.round(root.scrimDim * 100) + "%"
                                        onMoved: (v) => {
                                            root.scrimDim = v;
                                            root.saveSandbox();
                                        }
                                    }

                                    SandboxSlider {
                                        label: "card & pill opacity boost"
                                        icon: Theme.iconPalette
                                        from: -0.35
                                        to: 0.35
                                        stepSize: 0.05
                                        value: root.cardOpacityBoost
                                        displayText: (root.cardOpacityBoost >= 0 ? "+" : "") + Math.round(root.cardOpacityBoost * 100) + "%"
                                        onMoved: (v) => {
                                            root.cardOpacityBoost = v;
                                            root.saveSandbox();
                                        }
                                    }

                                    SandboxSlider {
                                        label: "cinematic vignette"
                                        icon: Theme.iconEye
                                        from: 0.0
                                        to: 0.85
                                        stepSize: 0.05
                                        value: root.vignetteStrength
                                        displayText: Math.round(root.vignetteStrength * 100) + "%"
                                        onMoved: (v) => {
                                            root.vignetteStrength = v;
                                            root.saveSandbox();
                                        }
                                    }

                                    SandboxSlider {
                                        label: "focus depth zoom"
                                        icon: Theme.iconExpand
                                        from: 1.00
                                        to: 1.18
                                        stepSize: 0.01
                                        value: root.focusZoom
                                        displayText: Math.round((root.focusZoom - 1.0) * 100) + "%"
                                        onMoved: (v) => {
                                            root.focusZoom = v;
                                            root.saveSandbox();
                                        }
                                    }

                                    SandboxSlider {
                                        visible: root.ambientOrbs
                                        label: "ambient orb opacity"
                                        icon: Theme.iconSparkles
                                        from: 0.0
                                        to: 1.0
                                        stepSize: 0.05
                                        value: root.orbOpacity
                                        displayText: Math.round(root.orbOpacity * 100) + "%"
                                        onMoved: (v) => {
                                            root.orbOpacity = Number(v.toFixed(2));
                                            root.saveSandbox();
                                        }
                                    }

                                    SandboxSlider {
                                        visible: root.ambientOrbs
                                        label: "ambient orb scale"
                                        icon: Theme.iconExpand
                                        from: 0.50
                                        to: 1.80
                                        stepSize: 0.05
                                        value: root.orbScale
                                        displayText: Math.round(root.orbScale * 100) + "%"
                                        onMoved: (v) => {
                                            root.orbScale = Number(v.toFixed(2));
                                            root.saveSandbox();
                                        }
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text {
                                            text: root.fmtText("quote / greeting source")
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.pixelSize: Theme.fontSizeXs
                                            font.weight: Theme.fontWeightDemiBold
                                            color: root.uiTextSecondary
                                            Layout.fillWidth: true
                                        }
                                        IconButton {
                                            icon: Theme.iconRefresh
                                            iconSize: Theme.fontSizeXs
                                            iconColor: root.uiTextPrimary
                                            tooltip: "roll new quote"
                                            visible: root.quoteMode !== "off" && root.quoteMode !== "custom"
                                            onClicked: root.refreshQuotes()
                                        }
                                    }

                                    GridLayout {
                                        Layout.fillWidth: true
                                        columns: 3
                                        columnSpacing: 4
                                        rowSpacing: 4

                                        Repeater {
                                            model: ["smart", "hyprland", "delirium", "quotes", "actions", "custom", "off"]
                                            delegate: OptChip {
                                                required property string modelData
                                                label: modelData
                                                selected: root.quoteMode === modelData
                                                onClicked: {
                                                    root.quoteMode = modelData;
                                                    root.refreshQuotes();
                                                    root.saveSandbox();
                                                }
                                            }
                                        }
                                    }

                                    // custom quote input box when quoteMode === "custom"
                                    LockStudioField {
                                        id: customQuoteInput
                                        lockRoot: drawerOverlay.root
                                        lockSurface: drawerOverlay.lockSurface
                                        visible: root.quoteMode === "custom"
                                        Layout.preferredHeight: 34
                                        text: root.customQuoteText
                                        placeholder: "custom status quote..."
                                        onEdited: newText => {
                                            root.customQuoteText = newText;
                                            root.saveSandbox();
                                        }
                                    }

                                    SandboxSlider {
                                        label: "quote pill scale"
                                        icon: Theme.iconText
                                        from: 0.80
                                        to: 1.60
                                        stepSize: 0.05
                                        value: root.quoteScale
                                        displayText: Math.round(root.quoteScale * 100) + "%"
                                        onMoved: (v) => {
                                            root.quoteScale = Number(v.toFixed(2));
                                            root.saveSandbox();
                                        }
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: Theme.popupActionHeight + 2
                                        radius: drawerOverlay.isSharp ? 0 : Math.min(17, root.uiRadiusMd)
                                        opacity: (root.studioLocked || root.locked) ? 0.5 : 1.0
                                            ? root.uiWidgetActive
                                            : (shuffleMouse.containsMouse ? root.uiWidgetHover : root.uiWidgetBg)
                                        border.color: shuffleMouse.containsMouse ? Theme.alpha(root.uiAccent, 0.55) : root.uiWidgetBorder
                                        border.width: shuffleMouse.containsMouse ? 1 : drawerOverlay.restingBorderW

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 12
                                            anchors.rightMargin: 12
                                            spacing: 8

                                            Text {
                                                text: Theme.iconShuffle
                                                font.family: Theme.fontIcon
                                                font.variableAxes: Theme.iconAxes
                                                font.pixelSize: Theme.fontSizeMd
                                                color: root.uiAccent
                                            }
                                            Text {
                                                text: root.fmtText("shuffle lock wallpaper")
                                                font.family: Theme.fontFamily
                                                font.variableAxes: Theme.sansAxes
                                                font.pixelSize: Theme.fontSizeXs
                                                font.weight: Theme.fontWeightDemiBold
                                                color: root.uiTextPrimary
                                                Layout.fillWidth: true
                                            }
                                        }

                                        MouseArea {
                                            id: shuffleMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            enabled: !root.studioLocked && !root.locked
                                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                                            onClicked: {
                                                if (root.locked) return;
                                                let nextWp = root.pickRandomWallpaperInMemory();
                                                if (nextWp && nextWp !== "") {
                                                    root.wallpaperSync = false;
                                                    root.localWallpaperOverride = nextWp;
                                                    root.saveSandbox();
                                                }
                                                lockSurface.claimSurfaceFocus();
                                            }
                                        }
                                    }
                                }

                                // tab 4: modular widget visibility (nothing forced!)
                                ColumnLayout {
                                    visible: root.studioTab === "widgets"
                                    Layout.fillWidth: true
                                    spacing: 2

                                    SandboxToggleRow {
                                        icon: Theme.iconClock
                                        label: "show clock readout"
                                        checked: root.showClock
                                        onToggled: { root.showClock = !root.showClock; root.saveSandbox(); }
                                    }

                                    SandboxToggleRow {
                                        icon: Theme.iconCalendar
                                        label: "show date label"
                                        checked: root.showDate
                                        onToggled: { root.showDate = !root.showDate; root.saveSandbox(); }
                                    }

                                    SandboxToggleRow {
                                        icon: root.showMediaCard ? Theme.iconMusic : Theme.iconEyeOff
                                        label: "show now playing media card"
                                        checked: root.showMediaCard
                                        onToggled: { root.showMediaCard = !root.showMediaCard; root.saveSandbox(); }
                                    }

                                    SandboxToggleRow {
                                        icon: Theme.iconEqualizer
                                        label: "media spectrum & seekbar"
                                        checked: root.showMediaVisualizer
                                        onToggled: { root.showMediaVisualizer = !root.showMediaVisualizer; root.saveSandbox(); }
                                    }

                                    SandboxToggleRow {
                                        icon: root.showUserPill ? Theme.iconUser : Theme.iconEyeOff
                                        label: "show top-left user & timer pill"
                                        checked: root.showUserPill
                                        onToggled: { root.showUserPill = !root.showUserPill; root.saveSandbox(); }
                                    }

                                    SandboxToggleRow {
                                        icon: Theme.iconSliders
                                        label: "show top-right status bar (hover corner if off)"
                                        checked: root.showStatusBar
                                        onToggled: { root.showStatusBar = !root.showStatusBar; root.saveSandbox(); }
                                    }

                                    SandboxToggleRow {
                                        icon: Theme.iconVolHigh
                                        label: "show system volume in top bar"
                                        checked: root.showSystemVol
                                        onToggled: { root.showSystemVol = !root.showSystemVol; root.saveSandbox(); }
                                    }

                                    SandboxToggleRow {
                                        icon: Theme.iconPower
                                        label: "show bottom power dock"
                                        checked: root.showPowerDock
                                        enabled: !root.locked
                                        opacity: (root.studioLocked || root.locked) ? 0.55 : 1.0
                                        onToggled: { if (root.locked) return; root.showPowerDock = !root.showPowerDock; root.saveSandbox(); }
                                    }

                                    SandboxToggleRow {
                                        icon: Theme.iconShield
                                        label: "2-step confirmation on power buttons"
                                        checked: root.confirmPowerActions
                                        enabled: !root.locked
                                        opacity: (root.studioLocked || root.locked) ? 0.55 : 1.0
                                        onToggled: { if (root.locked) return; root.confirmPowerActions = !root.confirmPowerActions; root.saveSandbox(); }
                                    }

                                    SandboxToggleRow {
                                        icon: Theme.iconLogout
                                        label: "include logout button in power dock"
                                        checked: root.allowLogoutOnLock
                                        enabled: !root.locked
                                        opacity: (root.studioLocked || root.locked) ? 0.55 : 1.0
                                        onToggled: { if (root.locked) return; root.allowLogoutOnLock = !root.allowLogoutOnLock; root.saveSandbox(); }
                                    }

                                    SandboxToggleRow {
                                        icon: Theme.iconSparkles
                                        label: "ambient audio-reactive glow orbs"
                                        checked: root.ambientOrbs
                                        onToggled: { root.ambientOrbs = !root.ambientOrbs; root.saveSandbox(); }
                                    }

                                    SandboxToggleRow {
                                        icon: Theme.iconMusic
                                        label: "album art backdrop when playing"
                                        checked: root.albumArtBackdrop
                                        onToggled: { root.albumArtBackdrop = !root.albumArtBackdrop; root.saveSandbox(); }
                                    }

                                    SandboxToggleRow {
                                        icon: Theme.iconWallpaper
                                        label: "sync wallpaper with desktop"
                                        checked: root.wallpaperSync
                                        enabled: !root.locked
                                        opacity: (root.studioLocked || root.locked) ? 0.55 : 1.0
                                        onToggled: {
                                            if (root.locked) return;
                                            root.wallpaperSync = !root.wallpaperSync;
                                            if (root.wallpaperSync) root.localWallpaperOverride = "";
                                            root.saveSandbox();
                                        }
                                    }

                                    SandboxToggleRow {
                                        icon: Theme.iconCrop
                                        label: "show concave screen corners"
                                        checked: root.showScreenCorners
                                        onToggled: { root.showScreenCorners = !root.showScreenCorners; root.saveSandbox(); }
                                    }

                                    SandboxToggleRow {
                                        icon: Theme.iconMoon
                                        label: "auto-zen screensaver when idle"
                                        checked: root.autoZenIdle
                                        onToggled: { root.autoZenIdle = !root.autoZenIdle; root.saveSandbox(); }
                                    }

                                    SandboxSlider {
                                        visible: root.autoZenIdle
                                        label: "idle before auto-zen"
                                        icon: Theme.iconClock
                                        from: 5
                                        to: 300
                                        stepSize: 5
                                        value: root.autoZenSeconds
                                        displayText: drawerOverlay.fmtIdleSecs(root.autoZenSeconds)
                                        onMoved: (v) => {
                                            root.autoZenSeconds = Math.round(v);
                                            root.saveSandbox();
                                        }
                                    }
                                }

                                // tab 5: auth messages, polkit feedback, idle timers & pam service
                                ColumnLayout {
                                    visible: root.studioTab === "idle"
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Text {
                                        text: root.fmtText("lockscreen auth messages")
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightDemiBold
                                        color: root.uiTextSecondary
                                    }

                                    Text {
                                        text: root.fmtText("wrong password message")
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        color: root.uiTextSecondary
                                    }

                                    GridLayout {
                                        Layout.fillWidth: true
                                        columns: 3
                                        columnSpacing: 4
                                        rowSpacing: 4

                                        Repeater {
                                            model: [
                                                { lbl: "default",       val: "incorrect password, try again" },
                                                { lbl: "???",           val: "???" },
                                                { lbl: "nice try",      val: "nice try" },
                                                { lbl: "access denied", val: "access denied" },
                                                { lbl: "nope",          val: "nope" }
                                            ]
                                            delegate: OptChip {
                                                required property var modelData
                                                label: modelData.lbl
                                                selected: root.wrongPasswordText === modelData.val
                                                onClicked: {
                                                    root.wrongPasswordText = modelData.val;
                                                    root.saveSandbox();
                                                }
                                            }
                                        }
                                    }

                                    LockStudioField {
                                        id: wrongPwField
                                        lockRoot: drawerOverlay.root
                                        lockSurface: drawerOverlay.lockSurface
                                        text: root.wrongPasswordText
                                        placeholder: "incorrect password, try again"
                                        onEdited: newText => {
                                            root.wrongPasswordText = newText;
                                            root.saveSandbox();
                                        }
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 4
                                            Text {
                                                text: root.fmtText("prompt placeholder")
                                                font.family: Theme.fontFamily
                                                font.variableAxes: Theme.sansAxes
                                                font.pixelSize: Theme.fontSizeXs
                                                color: root.uiTextSecondary
                                            }
                                            LockStudioField {
                                                id: placeholderField
                                                lockRoot: drawerOverlay.root
                                                lockSurface: drawerOverlay.lockSurface
                                                text: root.passwordPlaceholder
                                                placeholder: "enter password to unlock..."
                                                onEdited: newText => {
                                                    root.passwordPlaceholder = newText;
                                                    root.saveSandbox();
                                                }
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 4
                                            Text {
                                                text: root.fmtText("unlocked message")
                                                font.family: Theme.fontFamily
                                                font.variableAxes: Theme.sansAxes
                                                font.pixelSize: Theme.fontSizeXs
                                                color: root.uiTextSecondary
                                            }
                                            LockStudioField {
                                                id: unlockedField
                                                lockRoot: drawerOverlay.root
                                                lockSurface: drawerOverlay.lockSurface
                                                text: root.unlockedText
                                                placeholder: "welcome back..."
                                                onEdited: newText => {
                                                    root.unlockedText = newText;
                                                    root.saveSandbox();
                                                }
                                            }
                                        }
                                    }

                                    Text {
                                        text: root.fmtText("checking message")
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        color: root.uiTextSecondary
                                    }

                                    LockStudioField {
                                        id: checkingField
                                        lockRoot: drawerOverlay.root
                                        lockSurface: drawerOverlay.lockSurface
                                        text: root.checkingText
                                        placeholder: "authenticating..."
                                        onEdited: newText => {
                                            root.checkingText = newText;
                                            root.saveSandbox();
                                        }
                                    }

                                    SandboxToggleRow {
                                        icon: Theme.iconShield
                                        label: "show failed attempt count (#1, #2...)"
                                        checked: root.showAttemptBadge
                                        onToggled: { root.showAttemptBadge = !root.showAttemptBadge; root.saveSandbox(); }
                                    }

                                    Text {
                                        text: root.fmtText("password mask character")
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightDemiBold
                                        color: root.uiTextSecondary
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 4

                                        Repeater {
                                            model: [
                                                { ch: "•",    lbl: "dot •" },
                                                { ch: "*",    lbl: "star *" },
                                                { ch: "✦",    lbl: "spark ✦" },
                                                { ch: "▪",    lbl: "block ▪" },
                                                { ch: "none", lbl: "stealth" }
                                            ]
                                            delegate: OptChip {
                                                required property var modelData
                                                label: modelData.lbl
                                                selected: root.pwMaskChar === modelData.ch
                                                onClicked: {
                                                    root.pwMaskChar = modelData.ch;
                                                    root.saveSandbox();
                                                }
                                            }
                                        }
                                    }

                                    LockStudioField {
                                        id: pwMaskField
                                        lockRoot: drawerOverlay.root
                                        lockSurface: drawerOverlay.lockSurface
                                        text: root.pwMaskChar
                                        placeholder: "any custom character or 'none' for stealth..."
                                        onEdited: newText => {
                                            let s = newText.trim();
                                            if (s.toLowerCase() === "none") {
                                                root.pwMaskChar = "none";
                                                root.saveSandbox();
                                            } else if (s.length > 0) {
                                                root.pwMaskChar = Array.from(s)[0];
                                                root.saveSandbox();
                                            }
                                        }
                                    }

                                    ColumnLayout {
                                        enabled: !root.locked
                                        opacity: root.locked ? 0.55 : 1.0
                                        Layout.fillWidth: true
                                        spacing: 8

                                        Rectangle {
                                            visible: root.locked
                                            Layout.fillWidth: true
                                            implicitHeight: lockHintTxt.implicitHeight + 12
                                            radius: drawerOverlay.isSharp ? 0 : Math.min(14, root.uiRadiusSm)
                                            color: root.uiWarnOverlay
                                            border.color: Theme.alpha(root.uiWarn, 0.45)
                                            border.width: Theme.isOutlined ? 1 : 0

                                            Text {
                                                id: lockHintTxt
                                                anchors.centerIn: parent
                                                width: parent.width - 16
                                                text: root.fmtText("unlock screen to edit auto-submit, polkit, idle & pam settings")
                                                font.family: Theme.fontMono
                                                font.variableAxes: Theme.monoAxes
                                                font.pixelSize: Math.max(10, Theme.fontSizeXs)
                                                color: root.uiWarn
                                                horizontalAlignment: Text.AlignHCenter
                                                wrapMode: Text.WordWrap
                                            }
                                        }

                                        SandboxToggleRow {
                                            icon: Theme.iconArrow
                                            label: "auto-submit at target length"
                                            checked: root.autoSubmitLength
                                            onToggled: {
                                                if (root.locked) return;
                                                root.autoSubmitLength = !root.autoSubmitLength;
                                                root.saveSandbox();
                                            }
                                        }

                                        SandboxSlider {
                                            visible: root.autoSubmitLength
                                            label: "auto-submit password length"
                                            icon: Theme.iconKeyboard
                                            from: 4
                                            to: 32
                                            stepSize: 1
                                            value: root.autoSubmitTargetLen
                                            displayText: Math.round(root.autoSubmitTargetLen) + " chars"
                                            onMoved: (v) => {
                                                if (root.locked) return;
                                                root.autoSubmitTargetLen = Math.round(v);
                                                root.saveSandbox();
                                            }
                                        }

                                        Text {
                                            text: root.fmtText("polkit dialog messages")
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.pixelSize: Theme.fontSizeXs
                                            font.weight: Theme.fontWeightDemiBold
                                            color: root.uiTextSecondary
                                        }

                                        Text {
                                            text: root.fmtText("polkit wrong password text")
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.pixelSize: Theme.fontSizeXs
                                            color: root.uiTextSecondary
                                        }

                                        GridLayout {
                                            Layout.fillWidth: true
                                            columns: 3
                                            columnSpacing: 4
                                            rowSpacing: 4

                                            Repeater {
                                                model: [
                                                    { lbl: "default",       val: "" },
                                                    { lbl: "???",           val: "???" },
                                                    { lbl: "nice try",      val: "nice try" },
                                                    { lbl: "access denied", val: "access denied" },
                                                    { lbl: "nope",          val: "nope" }
                                                ]
                                                delegate: OptChip {
                                                    required property var modelData
                                                    label: modelData.lbl
                                                    selected: (Settings?.polkitWrongPasswordText ?? "") === modelData.val
                                                    onClicked: {
                                                        if (Settings) {
                                                            Settings.polkitWrongPasswordText = modelData.val;
                                                            if (Settings.save) Settings.save();
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        LockStudioField {
                                            id: polkitWrongField
                                            lockRoot: drawerOverlay.root
                                            lockSurface: drawerOverlay.lockSurface
                                            text: Settings?.polkitWrongPasswordText ?? ""
                                            placeholder: "authentication failed (leave blank for default)"
                                            onEdited: newText => {
                                                if (Settings) {
                                                    Settings.polkitWrongPasswordText = newText;
                                                    if (Settings.save) Settings.save();
                                                }
                                            }
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 6

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 4
                                                Text {
                                                    text: root.fmtText("polkit title")
                                                    font.family: Theme.fontFamily
                                                    font.variableAxes: Theme.sansAxes
                                                    font.pixelSize: Theme.fontSizeXs
                                                    color: root.uiTextSecondary
                                                }
                                                LockStudioField {
                                                    id: polkitTitleField
                                                    lockRoot: drawerOverlay.root
                                                    lockSurface: drawerOverlay.lockSurface
                                                    text: Settings?.polkitTitleText ?? ""
                                                    placeholder: "authentication required"
                                                    onEdited: newText => {
                                                        if (Settings) {
                                                            Settings.polkitTitleText = newText;
                                                            if (Settings.save) Settings.save();
                                                        }
                                                    }
                                                }
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 4
                                                Text {
                                                    text: root.fmtText("polkit button")
                                                    font.family: Theme.fontFamily
                                                    font.variableAxes: Theme.sansAxes
                                                    font.pixelSize: Theme.fontSizeXs
                                                    color: root.uiTextSecondary
                                                }
                                                LockStudioField {
                                                    id: polkitBtnField
                                                    lockRoot: drawerOverlay.root
                                                    lockSurface: drawerOverlay.lockSurface
                                                    text: Settings?.polkitButtonText ?? ""
                                                    placeholder: "authenticate"
                                                    onEdited: newText => {
                                                        if (Settings) {
                                                            Settings.polkitButtonText = newText;
                                                            if (Settings.save) Settings.save();
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        Text {
                                            text: root.fmtText("polkit prompt placeholder")
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.pixelSize: Theme.fontSizeXs
                                            color: root.uiTextSecondary
                                        }

                                        LockStudioField {
                                            id: polkitPromptField
                                            lockRoot: drawerOverlay.root
                                            lockSurface: drawerOverlay.lockSurface
                                            text: Settings?.polkitPromptPlaceholder ?? ""
                                            placeholder: "enter password... (leave blank for polkit prompt)"
                                            onEdited: newText => {
                                                if (Settings) {
                                                    Settings.polkitPromptPlaceholder = newText;
                                                    if (Settings.save) Settings.save();
                                                }
                                            }
                                        }

                                        Text {
                                            text: root.fmtText("automatic idle timeouts")
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightDemiBold
                                        color: root.uiTextSecondary
                                    }

                                    SandboxToggleRow {
                                        icon: Theme.iconSun
                                        label: "auto dim display when idle"
                                        checked: Settings?.idleDimEnabled ?? true
                                        onToggled: {
                                            if (Settings) {
                                                Settings.idleDimEnabled = !Settings.idleDimEnabled;
                                                if (Settings.save) Settings.save();
                                            }
                                        }
                                    }

                                    SandboxSlider {
                                        visible: Settings?.idleDimEnabled ?? true
                                        label: "dim delay"
                                        icon: Theme.iconClock
                                        from: 30
                                        to: 600
                                        stepSize: 30
                                        value: Settings?.idleDimSeconds ?? 150
                                        displayText: drawerOverlay.fmtIdleSecs(Settings?.idleDimSeconds ?? 150)
                                        onMoved: (v) => {
                                            if (Settings) {
                                                Settings.idleDimSeconds = Math.round(v);
                                                if (Settings.save) Settings.save();
                                            }
                                        }
                                    }

                                    SandboxToggleRow {
                                        icon: Theme.iconLock
                                        label: "auto lock screen on idle"
                                        checked: Settings?.idleLockEnabled ?? true
                                        onToggled: {
                                            if (Settings) {
                                                Settings.idleLockEnabled = !Settings.idleLockEnabled;
                                                if (Settings.save) Settings.save();
                                            }
                                        }
                                    }

                                    SandboxSlider {
                                        visible: Settings?.idleLockEnabled ?? true
                                        label: "lock delay"
                                        icon: Theme.iconClock
                                        from: 30
                                        to: 1800
                                        stepSize: 30
                                        value: Settings?.idleLockSeconds ?? 300
                                        displayText: drawerOverlay.fmtIdleSecs(Settings?.idleLockSeconds ?? 300)
                                        onMoved: (v) => {
                                            if (Settings) {
                                                Settings.idleLockSeconds = Math.round(v);
                                                if (Settings.save) Settings.save();
                                            }
                                        }
                                    }

                                    SandboxToggleRow {
                                        icon: Theme.iconEyeOff
                                        label: "turn display off (dpms)"
                                        checked: Settings?.idleDpmsEnabled ?? true
                                        onToggled: {
                                            if (Settings) {
                                                Settings.idleDpmsEnabled = !Settings.idleDpmsEnabled;
                                                if (Settings.save) Settings.save();
                                            }
                                        }
                                    }

                                    SandboxSlider {
                                        visible: Settings?.idleDpmsEnabled ?? true
                                        label: "screen off delay"
                                        icon: Theme.iconClock
                                        from: 30
                                        to: 2400
                                        stepSize: 30
                                        value: Settings?.idleDpmsSeconds ?? 330
                                        displayText: drawerOverlay.fmtIdleSecs(Settings?.idleDpmsSeconds ?? 330)
                                        onMoved: (v) => {
                                            if (Settings) {
                                                Settings.idleDpmsSeconds = Math.round(v);
                                                if (Settings.save) Settings.save();
                                            }
                                        }
                                    }

                                    SandboxToggleRow {
                                        icon: Theme.iconSuspend
                                        label: "auto suspend when idle"
                                        checked: Settings?.idleSuspendEnabled ?? true
                                        onToggled: {
                                            if (Settings) {
                                                Settings.idleSuspendEnabled = !Settings.idleSuspendEnabled;
                                                if (Settings.save) Settings.save();
                                            }
                                        }
                                    }

                                    SandboxSlider {
                                        visible: Settings?.idleSuspendEnabled ?? true
                                        label: "suspend delay"
                                        icon: Theme.iconClock
                                        from: 60
                                        to: 3600
                                        stepSize: 60
                                        value: Settings?.idleSuspendSeconds ?? 600
                                        displayText: drawerOverlay.fmtIdleSecs(Settings?.idleSuspendSeconds ?? 600)
                                        onMoved: (v) => {
                                            if (Settings) {
                                                Settings.idleSuspendSeconds = Math.round(v);
                                                if (Settings.save) Settings.save();
                                            }
                                        }
                                    }

                                    Text {
                                        text: root.fmtText("pam authentication service")
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightDemiBold
                                        color: root.uiTextSecondary
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 4

                                        Repeater {
                                            model: ["login", "swaylock"]
                                            delegate: OptChip {
                                                required property string modelData
                                                label: modelData
                                                selected: root.pamService === modelData
                                                onClicked: {
                                                    if (root.locked) return;
                                                    if (root.isAllowedPamService(modelData)) {
                                                        root.pamService = modelData;
                                                        root.saveSandbox();
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    LockStudioField {
                                        id: pamServiceField
                                        lockRoot: drawerOverlay.root
                                        lockSurface: drawerOverlay.lockSurface
                                        text: root.pamService
                                        placeholder: "allowed pam service: swaylock or login"
                                        onEdited: newText => {
                                            if (root.locked) return;
                                            let svc = newText.trim();
                                            if (root.isAllowedPamService(svc)) {
                                                root.pamService = svc;
                                                root.saveSandbox();
                                            }
                                        }
                                    }
                                    }
                                }

                                // tab 6: sddm greeter sync & theme overrides
                                ColumnLayout {
                                    id: sddmTabCol
                                    visible: root.studioTab === "sddm"
                                    Layout.fillWidth: true
                                    spacing: 8

                                    property bool sddmJustSynced: false

                                    Timer {
                                        id: sddmSyncedResetTimer
                                        interval: 2400
                                        onTriggered: sddmTabCol.sddmJustSynced = false
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true
                                        implicitHeight: sddmInfoTxt.implicitHeight + 14
                                        radius: drawerOverlay.isSharp ? 0 : Math.min(14, root.uiRadiusSm)
                                        color: root.uiWidgetBg
                                        border.color: root.uiWidgetBorder
                                        border.width: drawerOverlay.restingBorderW

                                        Text {
                                            id: sddmInfoTxt
                                            anchors.centerIn: parent
                                            width: parent.width - 18
                                            text: root.fmtText("delirium-sddm inherits your clock style, custom fonts, colors, layout alignment, and wallpaper automatically whenever lockscreen changes save.")
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.pixelSize: Math.max(10, Theme.fontSizeXs)
                                            color: root.uiTextSecondary
                                            wrapMode: Text.WordWrap
                                        }
                                    }

                                    Rectangle {
                                        visible: root.locked
                                        Layout.fillWidth: true
                                        implicitHeight: sddmLockHintTxt.implicitHeight + 12
                                        radius: drawerOverlay.isSharp ? 0 : Math.min(14, root.uiRadiusSm)
                                        color: root.uiWarnOverlay
                                        border.color: Theme.alpha(root.uiWarn, 0.45)
                                        border.width: Theme.isOutlined ? 1 : 0

                                        Text {
                                            id: sddmLockHintTxt
                                            anchors.centerIn: parent
                                            width: parent.width - 16
                                            text: root.fmtText("unlock screen to edit or sync sddm settings")
                                            font.family: Theme.fontMono
                                            font.variableAxes: Theme.monoAxes
                                            font.pixelSize: Math.max(10, Theme.fontSizeXs)
                                            color: root.uiWarn
                                            horizontalAlignment: Text.AlignHCenter
                                            wrapMode: Text.WordWrap
                                        }
                                    }

                                    ColumnLayout {
                                        enabled: !root.locked
                                        opacity: root.locked ? 0.55 : 1.0
                                        Layout.fillWidth: true
                                        spacing: 8

                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: Theme.popupActionHeight + 2
                                        radius: drawerOverlay.isSharp ? 0 : Math.min(17, root.uiRadiusMd)
                                        opacity: root.studioLocked ? 0.5 : 1.0
                                        color: syncSddmMa.pressed
                                            ? root.uiAccent
                                            : (syncSddmMa.containsMouse ? root.uiAccentOverlay : root.uiWidgetBg)
                                        border.color: Theme.alpha(root.uiAccent, 0.55)
                                        border.width: (syncSddmMa.containsMouse || Theme.isOutlined) ? 1 : drawerOverlay.restingBorderW

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 12
                                            anchors.rightMargin: 12
                                            spacing: 8

                                            Text {
                                                text: sddmTabCol.sddmJustSynced ? Theme.iconCheck : Theme.iconRefresh
                                                font.family: Theme.fontIcon
                                                font.variableAxes: Theme.iconAxes
                                                font.pixelSize: Theme.fontSizeMd
                                                color: syncSddmMa.pressed ? root.uiOnAccent : root.uiAccent
                                            }

                                            Text {
                                                text: root.fmtText(sddmTabCol.sddmJustSynced ? "synced to /var/lib/delirium-sddm" : "sync lockscreen settings to sddm now")
                                                font.family: Theme.fontFamily
                                                font.variableAxes: Theme.sansAxes
                                                font.pixelSize: Theme.fontSizeXs
                                                font.weight: Theme.fontWeightDemiBold
                                                color: syncSddmMa.pressed ? root.uiOnAccent : root.uiTextPrimary
                                                Layout.fillWidth: true
                                            }
                                        }

                                        MouseArea {
                                            id: syncSddmMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            enabled: !root.studioLocked && !root.locked
                                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                                            onClicked: {
                                                if (root.locked) return;
                                                root.flushStateToDisk();
                                                sddmTabCol.sddmJustSynced = true;
                                                sddmSyncedResetTimer.restart();
                                                if (lockSurface?.claimSurfaceFocus) lockSurface.claimSurfaceFocus();
                                            }
                                        }
                                    }

                                    Text {
                                        text: root.fmtText("greeter user pill label")
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightDemiBold
                                        color: root.uiTextSecondary
                                    }

                                    LockStudioField {
                                        id: sddmIdentityField
                                        lockRoot: drawerOverlay.root
                                        lockSurface: drawerOverlay.lockSurface
                                        text: root.sddmIdentityLabel
                                        placeholder: "custom user label (leave blank for username)..."
                                        onEdited: newText => {
                                            if (root.locked) return;
                                            root.sddmIdentityLabel = newText;
                                            root.saveSandbox();
                                        }
                                    }

                                    Text {
                                        text: root.fmtText("greeter greeting / subtitle override")
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightDemiBold
                                        color: root.uiTextSecondary
                                    }

                                    LockStudioField {
                                        id: sddmGreetingField
                                        lockRoot: drawerOverlay.root
                                        lockSurface: drawerOverlay.lockSurface
                                        text: root.sddmGreetingOverride
                                        placeholder: "custom greeter quote/subtitle (blank = sync lock quote)..."
                                        onEdited: newText => {
                                            if (root.locked) return;
                                            root.sddmGreetingOverride = newText;
                                            root.saveSandbox();
                                        }
                                    }

                                    SandboxToggleRow {
                                        icon: Theme.iconCalendar
                                        label: "show date badge in greeter"
                                        checked: root.sddmShowDateBadge
                                        onToggled: {
                                            if (root.locked) return;
                                            root.sddmShowDateBadge = !root.sddmShowDateBadge;
                                            root.saveSandbox();
                                        }
                                    }

                                    Text {
                                        text: root.fmtText("shared lock + sddm surface widgets")
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Theme.fontWeightDemiBold
                                        color: root.uiTextSecondary
                                    }

                                    SandboxToggleRow {
                                        icon: Theme.iconUser
                                        label: "show top-left user badge"
                                        checked: root.showUserPill
                                        onToggled: { if (root.locked) return; root.showUserPill = !root.showUserPill; root.saveSandbox(); }
                                    }

                                    SandboxToggleRow {
                                        icon: Theme.iconSliders
                                        label: "show top-right session & status bar"
                                        checked: root.showStatusBar
                                        onToggled: { if (root.locked) return; root.showStatusBar = !root.showStatusBar; root.saveSandbox(); }
                                    }

                                    SandboxToggleRow {
                                        icon: Theme.iconPower
                                        label: "show bottom power dock"
                                        checked: root.showPowerDock
                                        onToggled: { if (root.locked) return; root.showPowerDock = !root.showPowerDock; root.saveSandbox(); }
                                    }

                                    SandboxToggleRow {
                                        icon: Theme.iconSparkles
                                        label: "ambient audio/theme glow orbs"
                                        checked: root.ambientOrbs
                                        onToggled: { if (root.locked) return; root.ambientOrbs = !root.ambientOrbs; root.saveSandbox(); }
                                    }
                                    }
                                }
                            }
                        }
    }
}
