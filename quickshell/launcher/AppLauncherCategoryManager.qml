// AppLauncherCategoryManager.qml — custom launcher category studio and app assignment view
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import ".."
import "../controls"
import "../services"
import "../theme/confFormat.mjs" as ConfFmt
import "launcherHelpers.mjs" as LHelpers

ColumnLayout {
    id: mgrRoot

    property string textCase: "lower"
    property string activeManagingCatId: ""
    property var availableIcons: []

    readonly property bool isSharp: Theme.widgetRadius <= 0
    readonly property int cardR: isSharp ? 0 : Theme.radiusLg
    readonly property int innerItemR: isSharp ? 0 : Math.max(Theme.radiusSm, Theme.innerRadius(cardR, 10))

    property string categoryAppFilter: ""
    property string newCategoryIcon: "terminal"
    property string newCategoryColor: ""
    property string editingCatId: ""
    property string editCatName: ""
    property string editCatIcon: "folder"
    property string editCatColor: ""

    signal backRequested()
    signal doneRequested()
    signal managingCatChanged(string catId)

    function resolveCategoryIcon(iconKey) {
        if (!iconKey) return Theme?.iconFolder ?? "dir";
        for (let i = 0; i < mgrRoot.availableIcons.length; i++) {
            if (mgrRoot.availableIcons[i].key === iconKey) return mgrRoot.availableIcons[i].icon;
        }
        return iconKey;
    }

    function resolveIconSource(app) {
        if (!app) return "";
        let ic = String(app.icon || "").trim();
        if (ic !== "") {
            if (ic.startsWith("/")) return "file://" + ic;
            if (Quickshell?.hasThemeIcon && Quickshell.hasThemeIcon(ic)) {
                return Quickshell.iconPath(ic);
            }
            if (Quickshell?.iconPath) {
                let p = Quickshell.iconPath(ic, true);
                if (p) return p;
            }
        }
        if (Quickshell?.hasThemeIcon && Quickshell.hasThemeIcon("application-x-executable")) {
            return Quickshell.iconPath("application-x-executable");
        }
        return "";
    }

    function getActiveCatName() {
        let custom = Settings?.launcherCustomCategories ?? [];
        let c = custom.find(x => x && x.id === mgrRoot.activeManagingCatId);
        return c ? LHelpers.fmtText(c.name, mgrRoot.textCase) : "";
    }

    onVisibleChanged: {
        if (!visible) {
            mgrRoot.editingCatId = "";
            mgrRoot.categoryAppFilter = "";
        }
    }

    Layout.fillWidth: true
    Layout.fillHeight: true
    spacing: Theme.popupSpacing

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Rectangle {
            Layout.preferredWidth: 30
            Layout.preferredHeight: 30
            radius: mgrRoot.isSharp ? 0 : 15
            color: managerBackHover.containsMouse
                ? (Theme.isGlass ? Theme.widgetHover : Theme.tonalSurface(3))
                : (Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(2))
            border.color: managerBackHover.containsMouse ? Theme.alpha(Theme.primary, 0.4) : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
            border.width: (managerBackHover.containsMouse || Theme.isOutlined) ? 1 : 0

            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

            Text {
                anchors.centerIn: parent
                text: Theme.iconChevronLeft
                font.family: Theme.fontIcon
                font.variableAxes: Theme.iconAxes
                font.pixelSize: Theme.fontSizeSm
                color: managerBackHover.containsMouse ? Theme.primary : Theme.textPrimary
            }

            MouseArea {
                id: managerBackHover
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: mgrRoot.backRequested()
            }
        }

        Text {
            text: LHelpers.fmtText(mgrRoot.activeManagingCatId !== "" ? ("assign apps: " + mgrRoot.getActiveCatName()) : "category studio", mgrRoot.textCase)
            textFormat: Text.PlainText
            font.family: Theme.fontDisplay
            font.variableAxes: Theme.displayAxes
            font.pixelSize: Theme.fontSizeMd
            font.weight: Theme.fontWeightBold
            color: Theme.textPrimary
            elide: Text.ElideRight
            Layout.fillWidth: true
        }

        Rectangle {
            Layout.preferredWidth: 58
            Layout.preferredHeight: 28
            radius: mgrRoot.isSharp ? 0 : 14
            color: doneHover.pressed
                ? Theme.statePress(Theme.primary, Theme.on_primary)
                : (doneHover.containsMouse ? Theme.stateHover(Theme.primary, Theme.on_primary) : Theme.primary)

            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

            Text {
                anchors.centerIn: parent
                text: LHelpers.fmtText("done", mgrRoot.textCase)
                font.family: Theme.fontFamily
                font.variableAxes: Theme.sansAxes
                font.pixelSize: Theme.fontSizeXs
                font.weight: Theme.fontWeightBold
                color: Theme.on_primary
            }

            MouseArea {
                id: doneHover
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: mgrRoot.doneRequested()
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Theme.popupDividerHeight
        color: Theme.alpha(Theme.outline_variant, 0.22)
    }

    ColumnLayout {
        visible: mgrRoot.activeManagingCatId === ""
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: Theme.popupSpacing

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: createCatCol.implicitHeight + 20
            radius: mgrRoot.cardR
            color: Theme.isGlass ? Theme.cardBg : Theme.tonalSurface(1)
            border.color: Theme.isOutlined ? Theme.cardBorder : "transparent"
            border.width: Theme.isOutlined ? 1 : 0

            ColumnLayout {
                id: createCatCol
                anchors.fill: parent
                anchors.margins: 10
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        radius: mgrRoot.isSharp ? 0 : Math.min(17, mgrRoot.innerItemR + 4)
                        color: newCatInput.activeFocus
                            ? (Theme.isGlass ? Theme.pillHover : Theme.tonalSurface(3))
                            : (Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(2))
                        border.color: newCatInput.activeFocus ? Theme.primary : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                        border.width: (newCatInput.activeFocus || Theme.isOutlined) ? 1 : 0

                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        TextInput {
                            id: newCatInput
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            verticalAlignment: TextInput.AlignVCenter
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.weight: Theme.fontWeightRegular
                            font.pixelSize: Theme.fontSizeXs
                            color: Theme.textPrimary
                            selectByMouse: true
                            clip: true

                            Text {
                                text: LHelpers.fmtText("new category name (e.g. work,rice,music)...", mgrRoot.textCase)
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.weight: Theme.fontWeightRegular
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.on_surface_disabled
                                anchors.verticalCenter: parent.verticalCenter
                                visible: !newCatInput.text && !newCatInput.inputMethodComposing
                            }

                            onAccepted: {
                                if (newCatInput.text.trim().length > 0 && Settings?.addLauncherCategory) {
                                    Settings.addLauncherCategory(newCatInput.text.trim(), mgrRoot.newCategoryIcon, mgrRoot.newCategoryColor);
                                    newCatInput.text = "";
                                }
                            }
                        }
                    }

                    Rectangle {
                        readonly property bool canAdd: newCatInput.text.trim().length > 0
                        Layout.preferredWidth: 66
                        Layout.preferredHeight: 34
                        radius: mgrRoot.isSharp ? 0 : 17
                        color: canAdd ? Theme.primary : (Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(2))
                        border.color: (!canAdd && Theme.isOutlined) ? Theme.widgetBorder : "transparent"
                        border.width: (!canAdd && Theme.isOutlined) ? 1 : 0

                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        Text {
                            anchors.centerIn: parent
                            text: LHelpers.fmtText("+ add", mgrRoot.textCase)
                            font.family: Theme.fontFamily
                            font.variableAxes: Theme.sansAxes
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Theme.fontWeightBold
                            color: parent.canAdd ? Theme.on_primary : Theme.textSecondary
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: parent.canAdd ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                if (parent.canAdd && Settings?.addLauncherCategory) {
                                    Settings.addLauncherCategory(newCatInput.text.trim(), mgrRoot.newCategoryIcon, mgrRoot.newCategoryColor);
                                    newCatInput.text = "";
                                }
                            }
                        }
                    }
                }

                Flickable {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    contentWidth: iconRow.implicitWidth
                    contentHeight: 28
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Row {
                        id: iconRow
                        spacing: 6

                        Repeater {
                            model: mgrRoot.availableIcons
                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool isCurrent: mgrRoot.newCategoryIcon === modelData.key
                                width: 30
                                height: 26
                                radius: mgrRoot.isSharp ? 0 : (isCurrent ? 13 : Math.min(13, Theme.connectedInnerRadius + 3))
                                color: isCurrent
                                    ? Theme.primary_overlay
                                    : (iconHover.containsMouse ? Theme.tonalSurface(3) : (Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(2)))
                                border.color: isCurrent ? Theme.primary : (iconHover.containsMouse ? Theme.alpha(Theme.primary, 0.35) : (Theme.isOutlined ? Theme.widgetBorder : "transparent"))
                                border.width: (isCurrent || iconHover.containsMouse || Theme.isOutlined) ? 1 : 0

                                Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.icon
                                    font.family: Theme.fontIcon
                                    font.variableAxes: Theme.iconAxes
                                    font.pixelSize: Theme.fontSizeXs
                                    color: isCurrent ? Theme.primary : Theme.textSecondary
                                }

                                MouseArea {
                                    id: iconHover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: mgrRoot.newCategoryIcon = modelData.key
                                }
                            }
                        }
                    }
                }

                TagColorRow {
                    Layout.fillWidth: true
                    selectedColor: mgrRoot.newCategoryColor
                    onColorPicked: (c) => mgrRoot.newCategoryColor = c
                }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                id: catManageList
                anchors.fill: parent
                anchors.rightMargin: contentHeight > height ? 8 : 0
                clip: true
                spacing: 6
                boundsBehavior: Flickable.StopAtBounds
                model: Settings?.launcherCustomCategories ?? []

            delegate: Rectangle {
                id: catRowCard
                required property var modelData
                readonly property bool isEditing: mgrRoot.editingCatId === modelData.id
                readonly property string normColor: ConfFmt.normalizeTagColor(modelData.color)
                readonly property color catAccent: normColor !== "" ? normColor : Theme.primary
                readonly property int rowR: mgrRoot.isSharp ? 0 : (isEditing ? Theme.radiusLg : Theme.radiusMd)
                width: catManageList.width
                implicitHeight: isEditing ? (editCatCol.implicitHeight + 20) : 52
                radius: rowR
                color: Theme.isGlass ? Theme.cardBg : Theme.tonalSurface(isEditing ? 2 : 1)
                border.color: isEditing ? catAccent : (normColor !== "" ? Theme.alpha(catAccent, 0.38) : (Theme.isOutlined ? Theme.cardBorder : "transparent"))
                border.width: (isEditing || normColor !== "" || Theme.isOutlined) ? 1 : 0

                Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                ColumnLayout {
                    id: editCatCol
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 10
                    anchors.topMargin: 8
                    anchors.bottomMargin: 8
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Rectangle {
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 32
                            radius: mgrRoot.isSharp ? 0 : Math.min(16, Math.max(Theme.radiusSm, Theme.innerRadius(catRowCard.rowR, 8)))
                            color: Theme.alpha(catRowCard.catAccent, 0.16)

                            Text {
                                anchors.centerIn: parent
                                text: mgrRoot.resolveCategoryIcon(catRowCard.isEditing ? mgrRoot.editCatIcon : modelData.icon)
                                font.family: Theme.fontIcon
                                font.variableAxes: Theme.iconAxes
                                font.pixelSize: Theme.fontSizeSm
                                color: catRowCard.catAccent
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                visible: !catRowCard.isEditing
                                text: LHelpers.fmtText(modelData.name || "", mgrRoot.textCase)
                                textFormat: Text.PlainText
                                font.family: Theme.fontDisplay
                                font.variableAxes: Theme.displayAxes
                                font.pixelSize: Theme.fontSizeSm
                                font.weight: Theme.fontWeightBold
                                color: catRowCard.normColor !== "" ? catRowCard.catAccent : Theme.textPrimary
                            }

                            Rectangle {
                                visible: catRowCard.isEditing
                                Layout.fillWidth: true
                                Layout.preferredHeight: 28
                                radius: mgrRoot.isSharp ? 0 : Theme.radiusSm
                                color: Theme.tonalSurface(3)
                                border.color: editCatNameInput.activeFocus ? Theme.primary : Theme.alpha(Theme.primary, 0.45)
                                border.width: 1

                                TextInput {
                                    id: editCatNameInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    verticalAlignment: TextInput.AlignVCenter
                                    font.family: Theme.fontDisplay
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.textPrimary
                                    clip: true
                                    text: mgrRoot.editCatName
                                    onTextEdited: mgrRoot.editCatName = text
                                    onAccepted: {
                                        if (Settings?.updateLauncherCategory) {
                                            Settings.updateLauncherCategory(modelData.id, mgrRoot.editCatName, mgrRoot.editCatIcon, mgrRoot.editCatColor);
                                        }
                                        mgrRoot.editingCatId = "";
                                    }
                                }
                            }

                            Text {
                                visible: !catRowCard.isEditing
                                text: LHelpers.fmtText((modelData.appIds ? modelData.appIds.length : 0) + " apps assigned" + (catRowCard.normColor ? (" • " + catRowCard.normColor) : ""), mgrRoot.textCase)
                                textFormat: Text.PlainText
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.weight: Theme.monoWeightRegular
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.textSecondary
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 52
                            Layout.preferredHeight: 28
                            radius: mgrRoot.isSharp ? 0 : 14
                            color: catRowCard.isEditing
                                ? Theme.primary
                                : (editBtnHover.containsMouse ? Theme.tonalSurface(3) : (Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(2)))
                            border.color: (editBtnHover.containsMouse && !catRowCard.isEditing) ? Theme.alpha(Theme.primary, 0.4) : (!catRowCard.isEditing && Theme.isOutlined ? Theme.widgetBorder : "transparent")
                            border.width: ((editBtnHover.containsMouse && !catRowCard.isEditing) || (!catRowCard.isEditing && Theme.isOutlined)) ? 1 : 0

                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                            Text {
                                anchors.centerIn: parent
                                text: LHelpers.fmtText(catRowCard.isEditing ? "save" : "edit", mgrRoot.textCase)
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Theme.fontWeightBold
                                color: catRowCard.isEditing ? Theme.on_primary : Theme.textPrimary
                            }

                            MouseArea {
                                id: editBtnHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (catRowCard.isEditing) {
                                        if (Settings?.updateLauncherCategory) {
                                            Settings.updateLauncherCategory(modelData.id, mgrRoot.editCatName, mgrRoot.editCatIcon, mgrRoot.editCatColor);
                                        }
                                        mgrRoot.editingCatId = "";
                                    } else {
                                        mgrRoot.editingCatId = modelData.id;
                                        mgrRoot.editCatName = modelData.name || "";
                                        mgrRoot.editCatIcon = modelData.icon || "folder";
                                        mgrRoot.editCatColor = catRowCard.normColor;
                                    }
                                }
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 82
                            Layout.preferredHeight: 28
                            radius: mgrRoot.isSharp ? 0 : 14
                            color: manageAppsHover.containsMouse ? Theme.primary_overlay : (Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(2))
                            border.color: manageAppsHover.containsMouse ? Theme.primary : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                            border.width: (manageAppsHover.containsMouse || Theme.isOutlined) ? 1 : 0

                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                            Text {
                                anchors.centerIn: parent
                                text: LHelpers.fmtText("assign apps", mgrRoot.textCase)
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Theme.fontWeightBold
                                color: manageAppsHover.containsMouse ? Theme.primary : Theme.textPrimary
                            }

                            MouseArea {
                                id: manageAppsHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    mgrRoot.editingCatId = "";
                                    mgrRoot.categoryAppFilter = "";
                                    mgrRoot.managingCatChanged(modelData.id);
                                }
                            }
                        }

                        IconButton {
                            icon: Theme.iconTrash
                            iconSize: Theme.fontSizeXs
                            tooltip: "delete category"
                            onClicked: {
                                if (mgrRoot.editingCatId === modelData.id) mgrRoot.editingCatId = "";
                                if (Settings?.removeLauncherCategory) {
                                    Settings.removeLauncherCategory(modelData.id);
                                }
                            }
                        }
                    }

                    Flickable {
                        visible: catRowCard.isEditing
                        Layout.fillWidth: true
                        Layout.preferredHeight: 26
                        contentWidth: editIconRow.implicitWidth
                        contentHeight: 26
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        Row {
                            id: editIconRow
                            spacing: 5
                            Repeater {
                                model: mgrRoot.availableIcons
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool isCur: mgrRoot.editCatIcon === modelData.key
                                    width: 26
                                    height: 24
                                    radius: mgrRoot.isSharp ? 0 : (isCur ? 12 : Math.min(12, Theme.connectedInnerRadius + 3))
                                    color: isCur ? Theme.primary_overlay : Theme.tonalSurface(3)
                                    border.color: isCur ? Theme.primary : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                                    border.width: (isCur || Theme.isOutlined) ? 1 : 0

                                    Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.icon
                                        font.family: Theme.fontIcon
                                        font.variableAxes: Theme.iconAxes
                                        font.pixelSize: 11
                                        color: isCur ? Theme.primary : Theme.textSecondary
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: mgrRoot.editCatIcon = modelData.key
                                    }
                                }
                            }
                        }
                    }

                    TagColorRow {
                        visible: catRowCard.isEditing
                        Layout.fillWidth: true
                        selectedColor: mgrRoot.editCatColor
                        onColorPicked: (c) => mgrRoot.editCatColor = c
                    }
                }
            }
            }

            TabScrollTrack {
                target: catManageList
                anchors.right: parent.right
                rightInset: 0
                verticalInset: 2
            }
        }
    }

    ColumnLayout {
        visible: mgrRoot.activeManagingCatId !== ""
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 8

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            color: catAppFilterInput.activeFocus
                ? (Theme.isGlass ? Theme.pillHover : Theme.tonalSurface(3))
                : (Theme.isGlass ? Theme.pillBg : Theme.tonalSurface(2))
            radius: mgrRoot.isSharp ? 0 : 20
            border.color: catAppFilterInput.activeFocus ? Theme.primary : (Theme.isOutlined ? Theme.pillBorder : "transparent")
            border.width: (catAppFilterInput.activeFocus || Theme.isOutlined) ? 1 : 0

            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
            Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 8

                Text {
                    text: Theme.iconSearch
                    font.family: Theme.fontIcon
                    font.variableAxes: Theme.iconAxes
                    font.pixelSize: Theme.fontSizeSm
                    color: catAppFilterInput.activeFocus ? Theme.primary : Theme.textSecondary
                }

                TextInput {
                    id: catAppFilterInput
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: Theme.fontFamily
                    font.variableAxes: Theme.sansAxes
                    font.weight: Theme.fontWeightRegular
                    font.pixelSize: Theme.fontSizeXs
                    color: Theme.textPrimary
                    selectByMouse: true
                    clip: true

                    Text {
                        text: LHelpers.fmtText("filter apps to assign...", mgrRoot.textCase)
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.weight: Theme.fontWeightRegular
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.on_surface_disabled
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !catAppFilterInput.text && !catAppFilterInput.inputMethodComposing
                    }

                    onTextChanged: mgrRoot.categoryAppFilter = text.trim().toLowerCase()
                }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                id: catAppPickList
                anchors.fill: parent
                anchors.rightMargin: contentHeight > height ? 8 : 0
                clip: true
                spacing: 4
                boundsBehavior: Flickable.StopAtBounds
                model: LHelpers.filterAssignApps(DesktopEntries?.applications?.values ?? [], mgrRoot.categoryAppFilter)

            delegate: Rectangle {
                id: pickRow
                required property var modelData
                readonly property bool isChecked: LHelpers.isAppInCategory(modelData, Settings?.launcherCustomCategories ?? [], mgrRoot.activeManagingCatId)
                readonly property int rowR: mgrRoot.isSharp ? 0 : (isChecked ? Theme.radiusLg : Theme.radiusMd)
                width: catAppPickList.width
                implicitHeight: 46
                radius: rowR
                color: isChecked
                    ? Theme.primary_overlay
                    : (rowHover.containsMouse ? (Theme.isGlass ? Theme.widgetHover : Theme.tonalSurface(2)) : (Theme.isGlass ? Theme.cardBg : Theme.tonalSurface(1)))
                border.color: isChecked ? Theme.alpha(Theme.primary, 0.5) : (rowHover.containsMouse ? Theme.alpha(Theme.primary, 0.25) : (Theme.isOutlined ? Theme.cardBorder : "transparent"))
                border.width: (isChecked || rowHover.containsMouse || Theme.isOutlined) ? 1 : 0

                Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 12
                    spacing: 10

                    Rectangle {
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        radius: mgrRoot.isSharp ? 0 : Math.min(15, Math.max(Theme.radiusSm, Theme.innerRadius(pickRow.rowR, 8)))
                        color: Theme.isGlass ? Theme.widgetBg : Theme.tonalSurface(2)

                        IconImage {
                            anchors.centerIn: parent
                            width: 20
                            height: 20
                            source: mgrRoot.resolveIconSource(modelData)
                        }
                    }

                    Text {
                        text: LHelpers.fmtText(modelData?.name ?? "", mgrRoot.textCase)
                        textFormat: Text.PlainText
                        font.family: Theme.fontFamily
                        font.variableAxes: Theme.sansAxes
                        font.pixelSize: Theme.fontSizeSm
                        font.weight: isChecked ? Theme.fontWeightBold : Theme.fontWeightMedium
                        color: isChecked ? Theme.primary : Theme.textPrimary
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Rectangle {
                        Layout.preferredWidth: 22
                        Layout.preferredHeight: 22
                        radius: mgrRoot.isSharp ? 0 : (isChecked ? 11 : 6)
                        color: isChecked ? Theme.primary : Theme.tonalSurface(3)
                        border.color: isChecked ? Theme.primary : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                        border.width: (isChecked || Theme.isOutlined) ? 1 : 0

                        Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                        Text {
                            anchors.centerIn: parent
                            visible: isChecked
                            text: Theme.iconCheck
                            font.family: Theme.fontIcon
                            font.variableAxes: Theme.iconAxes
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Theme.fontWeightBold
                            color: Theme.on_primary
                        }
                    }
                }

                MouseArea {
                    id: rowHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (Settings?.toggleAppInLauncherCategory) {
                            Settings.toggleAppInLauncherCategory(mgrRoot.activeManagingCatId, modelData.id || modelData.name);
                        }
                    }
                }
            }
            }

            TabScrollTrack {
                target: catAppPickList
                anchors.right: parent.right
                rightInset: 0
                verticalInset: 2
            }
        }
    }
}
