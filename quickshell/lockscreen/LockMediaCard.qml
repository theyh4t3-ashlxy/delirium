// LockMediaCard.qml
import QtQuick
import QtQuick.Layouts
import ".."
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Mpris

ClippingRectangle {
    id: mediaBlock

    property var root: null
    property var lockSurface: null
    property var stage: null
    property var peakMonitor: null
    readonly property bool isSeeking: seekMouse.pressed
    readonly property bool isSharp: (root?.shapePreset === "sharp") || ((root?.shapePreset ?? "theme") === "theme" && Theme.widgetRadius === 0)
    readonly property int restingBorderW: (Theme.isOutlined || (root?.cardBorderWidth ?? 1) > 1) ? Math.max(1, root?.cardBorderWidth ?? 1) : 0

                            width: parent.width
                            y: stage.blockY("media")
                            implicitHeight: mediaCardCol.implicitHeight + 24
                            height: implicitHeight
                            radius: mediaBlock.isSharp ? 0 : root.uiRadiusLg
                            color: Theme.blend(root.uiCardBg, lockSurface.artAccent, lockSurface.playerIsPlaying ? 0.14 : 0.04)
                            border.color: lockSurface.playerIsPlaying ? Theme.alpha(lockSurface.artAccent, 0.45) : root.uiCardBorder
                            border.width: (lockSurface.playerIsPlaying || Theme.isOutlined || (root?.cardBorderWidth ?? 1) > 1) ? Math.max(1, root?.cardBorderWidth ?? 1) : 0
                            visible: root.showMediaCard
                                && lockSurface.activePlayer !== null
                                && ((lockSurface.activePlayer?.trackTitle ?? "") !== "" || lockSurface.playerIsPlaying)

                            Behavior on y { NumberAnimation { duration: Theme.spatialDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialDefault } }
                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                            Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.NoButton
                                onWheel: (wheel) => {
                                    if (lockSurface.activePlayer && (lockSurface.activePlayer.volumeSupported ?? true)) {
                                        let delta = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
                                        let cur = (lockSurface.activePlayer.volume !== undefined && !isNaN(lockSurface.activePlayer.volume))
                                            ? lockSurface.activePlayer.volume
                                            : 1.0;
                                        let next = Math.max(0.0, Math.min(1.0, cur + delta));
                                        lockSurface.activePlayer.volume = next;
                                        lockSurface.showVolumeToast("vol " + Math.round(next * 100) + "%");
                                    } else {
                                        lockSurface.adjustSystemVolume(wheel.angleDelta.y > 0 ? 0.05 : -0.05);
                                    }
                                }
                            }

                            RowLayout {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                height: 42
                                spacing: 3
                                visible: root.showMediaVisualizer
                                opacity: lockSurface.playerIsPlaying ? (root.isLight ? 0.28 : 0.22) : 0.06

                                Behavior on opacity { NumberAnimation { duration: Theme.animNormal } }

                                Repeater {
                                    model: 24
                                    Rectangle {
                                        required property int index
                                        Layout.fillWidth: true
                                        Layout.alignment: Qt.AlignBottom
                                        radius: 2

                                        readonly property real env: {
                                            let norm = index / 23.0;
                                            return Math.sin(norm * Math.PI) * 0.72 + 0.28;
                                        }

                                        readonly property real chPeak: {
                                            let pList = (peakMonitor?.peaks && peakMonitor.peaks.length > 0) ? peakMonitor.peaks : [];
                                            if (pList.length >= 2) {
                                                let mix = index / 23.0;
                                                return (pList[0] * (1.0 - mix)) + (pList[1] * mix);
                                            }
                                            return peakMonitor?.peak ?? 0;
                                        }

                                        readonly property real spectrumAmp: {
                                            if (!lockSurface.playerIsPlaying) return 0.0;
                                            let bands = root?.spectrumBands;
                                            if (bands && bands.length === 24) {
                                                return bands[index] || 0.0;
                                            }
                                            return 0.0;
                                        }

                                        height: {
                                            if (!lockSurface.playerIsPlaying || spectrumAmp <= 0.015) return 2;
                                            return Math.max(2, Math.min(42, Math.round(2 + spectrumAmp * 38)));
                                        }
                                        opacity: (!lockSurface.playerIsPlaying || spectrumAmp <= 0.015) ? 0.28 : (0.55 + spectrumAmp * 0.45)

                                        color: spectrumAmp > 0.65 ? (root?.uiTertiary ?? Theme.tertiary) : lockSurface.artAccent

                                        Behavior on height {
                                            NumberAnimation { duration: 55; easing.type: Theme.animColorEasing }
                                        }
                                        Behavior on opacity {
                                            NumberAnimation { duration: 90 }
                                        }
                                    }
                                }
                            }

                            ColumnLayout {
                                id: mediaCardCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.margins: 12
                                spacing: 10

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 12

                                    ClippingRectangle {
                                        Layout.preferredWidth: 56
                                        Layout.preferredHeight: 56
                                        radius: mediaBlock.isSharp ? 0 : Math.min(28, Math.max(6, Theme.innerRadius(mediaBlock.radius, 10)))
                                        color: root.uiWidgetBg
                                        border.color: root.uiCardBorder
                                        border.width: Theme.isOutlined ? 1 : 0

                                        Image {
                                            anchors.fill: parent
                                            source: lockSurface.safeArtImageUrl
                                            fillMode: Image.PreserveAspectCrop
                                            asynchronous: true
                                            visible: status === Image.Ready && source != ""
                                        }

                                        Text {
                                            anchors.centerIn: parent
                                            text: Theme.iconSet === "kaomoji" ? Theme.kaoMusic : Theme.iconMusic
                                            font.family: Theme.fontIcon
                                            font.variableAxes: Theme.iconAxes
                                            font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeSm : Theme.fontSizeLg
                                            color: lockSurface.artAccent
                                            visible: lockSurface.safeArtImageUrl === ""
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.alignment: Qt.AlignVCenter
                                        spacing: 2

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 6

                                            Text {
                                                textFormat: Text.PlainText
                                                text: root.fmtText(lockSurface.activePlayer?.trackTitle || "Unknown Track")
                                                font.family: Theme.fontDisplay
                                                font.variableAxes: Theme.displayAxes
                                                font.pixelSize: Theme.fontSizeSm
                                                font.weight: Theme.fontWeightBold
                                                color: root.uiTextPrimary
                                                Layout.fillWidth: true
                                                elide: Text.ElideRight
                                            }

                                            Rectangle {
                                                visible: lockSurface.volumeHudVisible || lockSurface.playerList.length > 1
                                                height: 20
                                                implicitWidth: mediaBadgeTxt.implicitWidth + 12
                                                radius: mediaBlock.isSharp ? 0 : 10
                                                color: lockSurface.volumeHudVisible ? root.uiAccentOverlay : root.uiPillBg
                                                border.color: Theme.alpha(lockSurface.artAccent, 0.45)
                                                border.width: Theme.isOutlined ? 1 : 0

                                                Text {
                                                    id: mediaBadgeTxt
                                                    anchors.centerIn: parent
                                                    textFormat: Text.PlainText
                                                    text: lockSurface.volumeHudVisible
                                                        ? lockSurface.volumeHudLabel
                                                        : root.fmtText((lockSurface.activePlayer?.identity || "player") + " " + (lockSurface.currentPlayerIdx + 1) + "/" + lockSurface.playerList.length)
                                                    font.family: Theme.fontMono
                                                    font.variableAxes: Theme.monoAxes
                                                    font.pixelSize: Theme.fontSizeXs
                                                    font.weight: Theme.monoWeightBold
                                                    color: lockSurface.artAccent
                                                }

                                                MouseArea {
                                                    anchors.fill: parent
                                                    enabled: lockSurface.playerList.length > 1
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        root.manualPlayerIndex = (lockSurface.currentPlayerIdx + 1) % lockSurface.playerList.length;
                                                        lockSurface.claimSurfaceFocus();
                                                    }
                                                }
                                            }
                                        }

                                        Text {
                                            textFormat: Text.PlainText
                                            text: root.fmtText(lockSurface.activePlayer?.trackArtist || "Unknown Artist")
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.pixelSize: Math.max(10, Theme.fontSizeXs)
                                            font.weight: Theme.fontWeightDemiBold
                                            color: lockSurface.artAccent
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            Behavior on color { ColorAnimation { duration: Theme.animNormal; easing.type: Theme.animColorEasing } }
                                        }
                                    }

                                    IconButton {
                                        icon: Theme.iconPrev
                                        iconSize: Theme.fontSizeSm
                                        iconColor: root.uiTextPrimary
                                        tooltip: "previous"
                                        enabled: lockSurface.activePlayer?.canGoPrevious ?? false
                                        onClicked: {
                                            lockSurface.activePlayer?.previous();
                                            lockSurface.claimSurfaceFocus();
                                        }
                                    }

                                    Rectangle {
                                        Layout.preferredWidth: lockSurface.playerIsPlaying ? 48 : 38
                                        Layout.preferredHeight: 36
                                        radius: mediaBlock.isSharp
                                            ? 0
                                            : (lockSurface.playerIsPlaying
                                                ? Math.min(18, Math.max(8, Math.round(36 * 0.34)))
                                                : 18)
                                        scale: lockPlayMouse.pressed ? 0.91 : 1.0
                                        color: lockPlayMouse.pressed
                                            ? Theme.statePress(lockSurface.artAccent, root.uiOnAccent)
                                            : (lockPlayMouse.containsMouse
                                                ? Theme.stateHover(lockSurface.artAccent, root.uiOnAccent)
                                                : lockSurface.artAccent)

                                        Behavior on Layout.preferredWidth { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                        Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                        Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: lockSurface.playerIsPlaying ? Theme.iconPause : Theme.iconPlay
                                            font.family: Theme.fontIcon
                                            font.variableAxes: Theme.iconAxes
                                            font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeMd
                                            font.weight: Theme.fontWeightBold
                                            color: root.uiOnAccent
                                        }

                                        MouseArea {
                                            id: lockPlayMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                lockSurface.activePlayer?.togglePlaying();
                                                lockSurface.claimSurfaceFocus();
                                            }
                                        }
                                    }

                                    IconButton {
                                        icon: Theme.iconNext
                                        iconSize: Theme.fontSizeSm
                                        iconColor: root.uiTextPrimary
                                        tooltip: "next"
                                        enabled: lockSurface.activePlayer?.canGoNext ?? false
                                        onClicked: {
                                            lockSurface.activePlayer?.next();
                                            lockSurface.claimSurfaceFocus();
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    visible: root.showMediaVisualizer && (lockSurface.activePlayer?.length ?? 0) > 0

                                    Text {
                                        text: root.formatTime(lockSurface.trackPosition)
                                        font.family: Theme.fontMono
                                        font.variableAxes: Theme.monoAxes
                                        font.weight: Theme.monoWeightRegular
                                        font.pixelSize: Math.max(10, Theme.fontSizeXs)
                                        font.features: ({ "tnum": 1 })
                                        color: root.uiTextSecondary
                                    }

                                    Item {
                                        id: seekWrap
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 20

                                        readonly property real progRatio: {
                                            let len = lockSurface.activePlayer?.length ?? 0;
                                            if (len <= 0) return 0;
                                            return Math.max(0.0, Math.min(1.0, lockSurface.trackPosition / len));
                                        }
                                        readonly property real trackGap: 4
                                        readonly property real handleW: seekMouse.pressed ? 5 : 4
                                        readonly property real handleX: Math.max(handleW / 2, Math.min(width - handleW / 2, width * progRatio))
                                        readonly property real trackH: seekMouse.pressed ? 10 : (seekMouse.containsMouse ? 8 : 6)

                                        function seekToMouse(mx: real) {
                                            let len = lockSurface.activePlayer?.length ?? 0;
                                            if (len > 0 && lockSurface.activePlayer) {
                                                let pos = Math.max(0, Math.min(len, (mx / Math.max(1, width)) * len));
                                                lockSurface.trackPosition = pos;
                                                lockSurface.activePlayer.position = pos;
                                            }
                                        }

                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.verticalCenter: parent.verticalCenter
                                            height: parent.trackH
                                            width: Math.max(0, parent.handleX - (parent.handleW / 2) - parent.trackGap)
                                            radius: mediaBlock.isSharp ? 0 : Math.round(height / 2)
                                            color: lockSurface.artAccent
                                            visible: width > 2

                                            Behavior on height { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                        }

                                        Rectangle {
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            height: parent.trackH
                                            width: Math.max(0, parent.width - parent.handleX - (parent.handleW / 2) - parent.trackGap)
                                            radius: mediaBlock.isSharp ? 0 : Math.round(height / 2)
                                            color: Theme.alpha(root.uiTextPrimary, root.isLight ? 0.16 : 0.14)
                                            visible: width > 2

                                            Behavior on height { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                        }

                                        Rectangle {
                                            width: parent.handleW
                                            height: seekMouse.pressed ? 20 : (seekMouse.containsMouse ? 18 : 14)
                                            radius: mediaBlock.isSharp ? 0 : Math.round(width / 2)
                                            color: lockSurface.artAccent
                                            anchors.verticalCenter: parent.verticalCenter
                                            x: parent.handleX - (width / 2)

                                            Behavior on width { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                            Behavior on height { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                        }

                                        MouseArea {
                                            id: seekMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            enabled: (lockSurface.activePlayer?.canSeek ?? true) && (lockSurface.activePlayer?.length ?? 0) > 0
                                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onPressed: (mouse) => parent.seekToMouse(mouse.x)
                                            onPositionChanged: (mouse) => {
                                                if (pressed) parent.seekToMouse(mouse.x);
                                            }
                                            onReleased: lockSurface.claimSurfaceFocus()
                                        }
                                    }

                                    Text {
                                        text: root.formatTime(lockSurface.activePlayer?.length ?? 0)
                                        font.family: Theme.fontMono
                                        font.variableAxes: Theme.monoAxes
                                        font.weight: Theme.monoWeightRegular
                                        font.pixelSize: Math.max(10, Theme.fontSizeXs)
                                        font.features: ({ "tnum": 1 })
                                        color: root.uiTextSecondary
                                    }
                                }
                            }
                        }
