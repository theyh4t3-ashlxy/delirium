// LockClockCard.qml
import QtQuick
import QtQuick.Layouts
import ".."
import Quickshell

ColumnLayout {
    id: clockBlock

    property var root: null
    property var lockSurface: null
    property var stage: null

    visible: root.showClock || root.showDate || root.activeQuoteText !== ""
    width: parent.width
    y: stage.blockY("clock")
    spacing: 6

    readonly property bool isSharp: (root?.shapePreset === "sharp") || ((root?.shapePreset ?? "theme") === "theme" && Theme.widgetRadius === 0)
    readonly property int restingBorderW: (Theme.isOutlined || (root?.cardBorderWidth ?? 1) > 1) ? Math.max(1, root?.cardBorderWidth ?? 1) : 0
    readonly property int hAlign: root.stageAlign === "left" ? Qt.AlignLeft : (root.stageAlign === "right" ? Qt.AlignRight : Qt.AlignHCenter)
    readonly property int txtAlign: root.stageAlign === "left" ? Text.AlignLeft : (root.stageAlign === "right" ? Text.AlignRight : Text.AlignHCenter)

    Behavior on y { NumberAnimation { duration: Theme.spatialDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialDefault } }

                            readonly property int baseClockPx: Math.round((root.clockStyle === "minimal" ? 56 : 86) * Theme.fontScale * root.clockScale)
                            readonly property int rawHours: root.currentTime.getHours()
                            readonly property int displayHourNum: root.effectiveClock24h ? rawHours : ((rawHours % 12) || 12)
                            readonly property int displayMinNum: root.currentTime.getMinutes()
                            readonly property int displaySecNum: root.currentTime.getSeconds()

                            readonly property string mainHoursText: (displayHourNum < 10 ? "0" : "") + displayHourNum
                            readonly property string mainMinutesText: (displayMinNum < 10 ? "0" : "") + displayMinNum
                            readonly property string secondsDigits: (displaySecNum < 10 ? "0" : "") + displaySecNum
                            readonly property string amPmText: root.fmtText(rawHours >= 12 ? "PM" : "AM")
                            readonly property string formattedDateText: root.fmtText(Qt.formatDateTime(root.currentTime, root.dateFormat))

                            Text {
                                visible: root.showDate && root.dateAboveClock && root.clockStyle !== "editorial"
                                text: clockBlock.formattedDateText
                                font.family: Theme.fontDisplay
                                font.variableAxes: Theme.displayAxes
                                font.pixelSize: Math.max(10, Math.round(Theme.fontSizeMd * root.dateScale))
                                font.weight: Theme.fontWeightDemiBold
                                color: root.uiDateColor
                                Layout.alignment: clockBlock.hAlign
                                horizontalAlignment: clockBlock.txtAlign
                            }

                            // style 1 & 2: inline or minimal clock
                            RowLayout {
                                visible: root.showClock && (root.clockStyle === "inline" || root.clockStyle === "minimal")
                                Layout.alignment: clockBlock.hAlign
                                spacing: 10

                                Text {
                                    text: {
                                        let hm = clockBlock.mainHoursText + ":" + clockBlock.mainMinutesText;
                                        if (root.effectiveShowSeconds && root.secondsStyle === "inline") {
                                            return hm + ":" + clockBlock.secondsDigits + (!root.effectiveClock24h ? (" " + clockBlock.amPmText) : "");
                                        }
                                        if (!root.effectiveShowSeconds && !root.effectiveClock24h) {
                                            return hm + " " + clockBlock.amPmText;
                                        }
                                        return hm;
                                    }
                                    font.family: root.resolvedClockFontFamily
                                    font.pixelSize: (root.effectiveShowSeconds && root.secondsStyle === "inline")
                                        ? Math.round(clockBlock.baseClockPx * 0.76)
                                        : clockBlock.baseClockPx
                                    font.variableAxes: root.resolvedClockAxes((root.effectiveShowSeconds && root.secondsStyle === "inline")
                                        ? Math.round(clockBlock.baseClockPx * 0.76)
                                        : clockBlock.baseClockPx)
                                    font.weight: root.clockStyle === "minimal" ? (root.clockWeight === "black" ? Font.Bold : Font.Light) : root.resolvedClockWeight
                                    font.letterSpacing: root.clockLetterSpacing
                                    font.features: ({ "tnum": 1 })
                                    color: root.uiClockColor
                                    Layout.alignment: Qt.AlignVCenter

                                    Behavior on font.pixelSize { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                }

                                ColumnLayout {
                                    visible: root.effectiveShowSeconds && root.secondsStyle === "badge"
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 4

                                    Rectangle {
                                        readonly property int badgeFontPx: Math.max(18, Math.round(clockBlock.baseClockPx * 0.38))
                                        Layout.preferredHeight: badgeFontPx + 14
                                        implicitWidth: secBadgeTxt.implicitWidth + 20
                                        radius: clockBlock.isSharp ? 0 : Math.min(Math.round(Layout.preferredHeight / 2), root.uiRadiusMd)
                                        color: root.uiAccentOverlay
                                        border.color: Theme.alpha(root.uiAccent, 0.55)
                                        border.width: clockBlock.restingBorderW

                                        Text {
                                            id: secBadgeTxt
                                            anchors.centerIn: parent
                                            text: clockBlock.secondsDigits
                                            font.family: Theme.fontMono
                                            font.variableAxes: Theme.monoAxes
                                            font.pixelSize: parent.badgeFontPx
                                            font.weight: Theme.monoWeightBold
                                            font.features: ({ "tnum": 1 })
                                            color: root.uiAccent
                                        }
                                    }

                                    Text {
                                        visible: !root.effectiveClock24h
                                        text: clockBlock.amPmText
                                        font.family: Theme.fontMono
                                        font.variableAxes: Theme.monoAxes
                                        font.pixelSize: Math.max(11, Math.round(clockBlock.baseClockPx * 0.18))
                                        font.weight: Theme.monoWeightBold
                                        color: root.uiTextSecondary
                                        Layout.alignment: Qt.AlignHCenter
                                    }
                                }

                                ColumnLayout {
                                    visible: root.effectiveShowSeconds && root.secondsStyle === "supersub"
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: -2

                                    Text {
                                        text: ":" + clockBlock.secondsDigits
                                        font.family: root.resolvedClockFontFamily
                                        font.pixelSize: Math.max(20, Math.round(clockBlock.baseClockPx * 0.44))
                                        font.variableAxes: root.resolvedClockAxes(Math.max(20, Math.round(clockBlock.baseClockPx * 0.44)))
                                        font.weight: root.resolvedClockWeight
                                        font.letterSpacing: root.clockLetterSpacing
                                        font.features: ({ "tnum": 1 })
                                        color: root.uiAccent
                                    }

                                    Text {
                                        visible: !root.effectiveClock24h
                                        text: clockBlock.amPmText
                                        font.family: Theme.fontMono
                                        font.variableAxes: Theme.monoAxes
                                        font.pixelSize: Math.max(12, Math.round(clockBlock.baseClockPx * 0.22))
                                        font.weight: Theme.monoWeightBold
                                        color: root.uiTextSecondary
                                    }
                                }
                            }

                            // style 3: stacked m3 expressive clock
                            RowLayout {
                                visible: root.showClock && root.clockStyle === "stacked"
                                Layout.alignment: clockBlock.hAlign
                                spacing: 14

                                ColumnLayout {
                                    spacing: -20

                                    Text {
                                        text: clockBlock.mainHoursText
                                        font.family: root.resolvedClockFontFamily
                                        font.pixelSize: Math.round(92 * Theme.fontScale * root.clockScale)
                                        font.variableAxes: root.resolvedClockAxes(Math.round(92 * Theme.fontScale * root.clockScale))
                                        font.weight: root.resolvedClockWeight
                                        font.letterSpacing: root.clockLetterSpacing
                                        font.features: ({ "tnum": 1 })
                                        color: root.uiClockColor
                                        Layout.alignment: clockBlock.hAlign
                                    }

                                    Text {
                                        text: clockBlock.mainMinutesText
                                        font.family: root.resolvedClockFontFamily
                                        font.pixelSize: Math.round(92 * Theme.fontScale * root.clockScale)
                                        font.variableAxes: root.resolvedClockAxes(Math.round(92 * Theme.fontScale * root.clockScale))
                                        font.weight: root.resolvedClockWeight
                                        font.letterSpacing: root.clockLetterSpacing
                                        font.features: ({ "tnum": 1 })
                                        color: root.uiAccent
                                        Layout.alignment: clockBlock.hAlign
                                    }

                                    Text {
                                        visible: root.effectiveShowSeconds && root.secondsStyle === "tower"
                                        text: clockBlock.secondsDigits
                                        font.family: root.resolvedClockFontFamily
                                        font.pixelSize: Math.round(92 * Theme.fontScale * root.clockScale)
                                        font.variableAxes: root.resolvedClockAxes(Math.round(92 * Theme.fontScale * root.clockScale))
                                        font.weight: root.resolvedClockWeight
                                        font.letterSpacing: root.clockLetterSpacing
                                        font.features: ({ "tnum": 1 })
                                        color: root.uiTertiary
                                        Layout.alignment: clockBlock.hAlign
                                    }
                                }

                                ColumnLayout {
                                    visible: (root.effectiveShowSeconds && root.secondsStyle !== "tower") || !root.effectiveClock24h
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 8

                                    Rectangle {
                                        visible: !root.effectiveClock24h
                                        readonly property int amPx: Math.max(14, Math.round(22 * Theme.fontScale * root.clockScale))
                                        Layout.preferredHeight: amPx + 14
                                        implicitWidth: stackAmTxt.implicitWidth + 18
                                        radius: clockBlock.isSharp ? 0 : Math.min(Math.round(Layout.preferredHeight / 2), root.uiRadiusMd)
                                        color: root.uiPillBg
                                        border.color: root.uiPillBorder
                                        border.width: clockBlock.restingBorderW

                                        Text {
                                            id: stackAmTxt
                                            anchors.centerIn: parent
                                            text: clockBlock.amPmText
                                            font.family: Theme.fontMono
                                            font.variableAxes: Theme.monoAxes
                                            font.pixelSize: parent.amPx
                                            font.weight: Theme.monoWeightBold
                                            color: root.uiTextSecondary
                                        }
                                    }

                                    Rectangle {
                                        visible: root.effectiveShowSeconds && root.secondsStyle !== "tower"
                                        readonly property int secPx: Math.max(22, Math.round(38 * Theme.fontScale * root.clockScale))
                                        Layout.preferredHeight: secPx + 18
                                        implicitWidth: stackSecTxt.implicitWidth + 22
                                        radius: clockBlock.isSharp ? 0 : Math.min(Math.round(Layout.preferredHeight / 2), root.uiRadiusLg)
                                        color: root.uiAccentOverlay
                                        border.color: Theme.alpha(root.uiAccent, 0.55)
                                        border.width: clockBlock.restingBorderW

                                        Text {
                                            id: stackSecTxt
                                            anchors.centerIn: parent
                                            text: ":" + clockBlock.secondsDigits
                                            font.family: Theme.fontMono
                                            font.variableAxes: Theme.monoAxes
                                            font.pixelSize: parent.secPx
                                            font.weight: Theme.monoWeightBold
                                            font.features: ({ "tnum": 1 })
                                            color: root.uiAccent
                                        }
                                    }
                                }
                            }

                            // style 4: "split" twin squircle flip-cards
                            RowLayout {
                                visible: root.showClock && root.clockStyle === "split"
                                Layout.alignment: clockBlock.hAlign
                                spacing: 10

                                readonly property int cardSize: Math.round(108 * Theme.fontScale * root.clockScale)
                                readonly property int digitPx: Math.round(62 * Theme.fontScale * root.clockScale)

                                Rectangle {
                                    Layout.preferredWidth: parent.cardSize
                                    Layout.preferredHeight: parent.cardSize
                                    radius: clockBlock.isSharp ? 0 : Math.min(Math.round(parent.cardSize / 2), root.uiRadiusXl)
                                    color: root.uiCardBg
                                    border.color: Theme.alpha(root.uiAccent, 0.38)
                                    border.width: clockBlock.restingBorderW

                                    Text {
                                        anchors.centerIn: parent
                                        anchors.verticalCenterOffset: -4
                                        text: clockBlock.mainHoursText
                                        font.family: root.resolvedClockFontFamily
                                        font.pixelSize: parent.parent.digitPx
                                        font.variableAxes: root.resolvedClockAxes(parent.parent.digitPx)
                                        font.weight: root.resolvedClockWeight
                                        font.letterSpacing: root.clockLetterSpacing
                                        font.features: ({ "tnum": 1 })
                                        color: root.uiClockColor
                                    }

                                    Text {
                                        visible: !root.effectiveClock24h
                                        anchors.bottom: parent.bottom
                                        anchors.right: parent.right
                                        anchors.margins: 10
                                        text: clockBlock.amPmText
                                        font.family: Theme.fontMono
                                        font.variableAxes: Theme.monoAxes
                                        font.pixelSize: Math.max(10, Theme.fontSizeXs)
                                        font.weight: Theme.monoWeightBold
                                        color: root.uiAccent
                                    }
                                }

                                ColumnLayout {
                                    spacing: 10
                                    Layout.alignment: Qt.AlignVCenter
                                    Rectangle {
                                        width: 8; height: 8; radius: clockBlock.isSharp ? 0 : 4
                                        color: root.uiAccent
                                        opacity: (clockBlock.displaySecNum % 2 === 0) ? 1.0 : 0.35
                                        Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                                    }
                                    Rectangle {
                                        width: 8; height: 8; radius: clockBlock.isSharp ? 0 : 4
                                        color: root.uiAccent
                                        opacity: (clockBlock.displaySecNum % 2 === 0) ? 1.0 : 0.35
                                        Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                                    }
                                }

                                Rectangle {
                                    Layout.preferredWidth: parent.cardSize
                                    Layout.preferredHeight: parent.cardSize
                                    radius: clockBlock.isSharp ? 0 : Math.min(Math.round(parent.cardSize / 2), root.uiRadiusXl)
                                    color: Theme.blend(root.uiCardBg, root.uiAccent, 0.14)
                                    border.color: Theme.alpha(root.uiAccent, 0.55)
                                    border.width: clockBlock.restingBorderW

                                    Text {
                                        anchors.centerIn: parent
                                        anchors.verticalCenterOffset: -4
                                        text: clockBlock.mainMinutesText
                                        font.family: root.resolvedClockFontFamily
                                        font.pixelSize: parent.parent.digitPx
                                        font.variableAxes: root.resolvedClockAxes(parent.parent.digitPx)
                                        font.weight: root.resolvedClockWeight
                                        font.letterSpacing: root.clockLetterSpacing
                                        font.features: ({ "tnum": 1 })
                                        color: root.uiAccent
                                    }

                                    Text {
                                        visible: root.effectiveShowSeconds
                                        anchors.bottom: parent.bottom
                                        anchors.right: parent.right
                                        anchors.margins: 10
                                        text: ":" + clockBlock.secondsDigits
                                        font.family: Theme.fontMono
                                        font.variableAxes: Theme.monoAxes
                                        font.pixelSize: Math.max(10, Theme.fontSizeXs)
                                        font.weight: Theme.monoWeightBold
                                        font.features: ({ "tnum": 1 })
                                        color: root.uiTextSecondary
                                    }
                                }
                            }

                            // style 5: "typo" word clock
                            ColumnLayout {
                                visible: root.showClock && root.clockStyle === "typo"
                                Layout.alignment: clockBlock.hAlign
                                spacing: -6

                                Text {
                                    text: root.numberToWords(clockBlock.displayHourNum)
                                    font.family: root.resolvedClockFontFamily
                                    font.pixelSize: Math.round(56 * Theme.fontScale * root.clockScale)
                                    font.variableAxes: root.resolvedClockAxes(Math.round(56 * Theme.fontScale * root.clockScale))
                                    font.weight: root.resolvedClockWeight
                                    font.letterSpacing: root.clockLetterSpacing
                                    color: root.uiClockColor
                                    Layout.alignment: clockBlock.hAlign
                                }

                                Text {
                                    text: clockBlock.displayMinNum === 0
                                        ? root.fmtText("o'clock")
                                        : (clockBlock.displayMinNum < 10
                                            ? (root.fmtText("oh ") + root.numberToWords(clockBlock.displayMinNum))
                                            : root.numberToWords(clockBlock.displayMinNum))
                                    font.family: root.resolvedClockFontFamily
                                    font.pixelSize: Math.round(48 * Theme.fontScale * root.clockScale)
                                    font.variableAxes: root.resolvedClockAxes(Math.round(48 * Theme.fontScale * root.clockScale))
                                    font.italic: true
                                    font.weight: Font.DemiBold
                                    font.letterSpacing: root.clockLetterSpacing
                                    color: root.uiAccent
                                    Layout.alignment: clockBlock.hAlign
                                }
                            }

                            // style 6: "digital" terminal monospace readout
                            Rectangle {
                                visible: root.showClock && root.clockStyle === "digital"
                                Layout.alignment: clockBlock.hAlign
                                implicitWidth: digRow.implicitWidth + 36
                                implicitHeight: digRow.implicitHeight + 24
                                radius: clockBlock.isSharp ? 0 : Math.min(Math.round(implicitHeight / 2), root.uiRadiusLg)
                                color: root.uiCardBg
                                border.color: Theme.alpha(root.uiAccent, 0.55)
                                border.width: clockBlock.restingBorderW

                                RowLayout {
                                    id: digRow
                                    anchors.centerIn: parent
                                    spacing: 6

                                    Text {
                                        text: clockBlock.mainHoursText + ":" + clockBlock.mainMinutesText + (root.effectiveShowSeconds ? (":" + clockBlock.secondsDigits) : "")
                                        font.family: Theme.fontMono
                                        font.variableAxes: Theme.monoAxes
                                        font.pixelSize: Math.round(54 * Theme.fontScale * root.clockScale)
                                        font.weight: Theme.monoWeightBold
                                        font.letterSpacing: root.clockLetterSpacing
                                        font.features: ({ "tnum": 1 })
                                        color: root.isValidHex(root.clockColorOverride) ? root.uiClockColor : root.uiAccent
                                    }

                                    Text {
                                        visible: !root.effectiveClock24h
                                        text: clockBlock.amPmText
                                        font.family: Theme.fontMono
                                        font.variableAxes: Theme.monoAxes
                                        font.pixelSize: Theme.fontSizeSm
                                        font.weight: Theme.monoWeightBold
                                        color: root.uiTextSecondary
                                        Layout.alignment: Qt.AlignBottom
                                        Layout.bottomMargin: 8
                                    }
                                }
                            }

                            // style 7: "editorial" magazine weekday banner + time pill
                            ColumnLayout {
                                visible: root.showClock && root.clockStyle === "editorial"
                                Layout.alignment: clockBlock.hAlign
                                spacing: 6

                                Text {
                                    text: root.fmtText(Qt.formatDateTime(root.currentTime, "dddd"))
                                    font.family: root.resolvedClockFontFamily
                                    font.pixelSize: Math.round(58 * Theme.fontScale * root.clockScale)
                                    font.variableAxes: root.resolvedClockAxes(Math.round(58 * Theme.fontScale * root.clockScale))
                                    font.weight: root.resolvedClockWeight
                                    font.letterSpacing: root.clockLetterSpacing
                                    color: root.uiClockColor
                                    Layout.alignment: clockBlock.hAlign
                                }

                                RowLayout {
                                    Layout.alignment: clockBlock.hAlign
                                    spacing: 8

                                    Rectangle {
                                        height: 34
                                        implicitWidth: edTimeTxt.implicitWidth + 24
                                        radius: clockBlock.isSharp ? 0 : Math.min(root.uiRadiusPill, Math.round(height / 2))
                                        color: root.uiAccent

                                        Text {
                                            id: edTimeTxt
                                            anchors.centerIn: parent
                                            text: clockBlock.mainHoursText + ":" + clockBlock.mainMinutesText
                                                + (root.effectiveShowSeconds ? (":" + clockBlock.secondsDigits) : "")
                                                + (!root.effectiveClock24h ? (" " + clockBlock.amPmText) : "")
                                            font.family: Theme.fontMono
                                            font.variableAxes: Theme.monoAxes
                                            font.pixelSize: Theme.fontSizeMd
                                            font.weight: Theme.monoWeightBold
                                            font.features: ({ "tnum": 1 })
                                            color: root.uiOnAccent
                                        }
                                    }

                                    Rectangle {
                                        visible: root.showDate
                                        height: Math.max(30, Math.round(34 * root.dateScale))
                                        implicitWidth: edDateTxt.implicitWidth + 24
                                        radius: clockBlock.isSharp ? 0 : Math.min(root.uiRadiusPill, Math.round(height / 2))
                                        color: root.uiPillBg
                                        border.color: root.uiPillBorder
                                        border.width: clockBlock.restingBorderW

                                        Text {
                                            id: edDateTxt
                                            anchors.centerIn: parent
                                            text: clockBlock.formattedDateText
                                            font.family: Theme.fontFamily
                                            font.variableAxes: Theme.sansAxes
                                            font.pixelSize: Math.max(10, Math.round(Theme.fontSizeSm * root.dateScale))
                                            font.weight: Theme.fontWeightDemiBold
                                            color: root.isValidHex(root.dateColorOverride) ? root.uiDateColor : root.uiTextPrimary
                                        }
                                    }
                                }
                            }

                            // 60-second animated bar when secondsStyle === "tower"
                            RowLayout {
                                visible: root.showClock && root.clockStyle !== "stacked" && root.clockStyle !== "editorial" && root.effectiveShowSeconds && (root.secondsStyle === "tower" || root.clockStyle === "typo")
                                Layout.alignment: clockBlock.hAlign
                                spacing: 10

                                Rectangle {
                                    Layout.preferredWidth: 150
                                    Layout.preferredHeight: 8
                                    radius: clockBlock.isSharp ? 0 : 4
                                    color: root.uiPillBg
                                    border.color: root.uiPillBorder
                                    border.width: clockBlock.restingBorderW

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.top: parent.top
                                        anchors.bottom: parent.bottom
                                        width: Math.max(parent.height, parent.width * ((clockBlock.displaySecNum + 1) / 60.0))
                                        radius: clockBlock.isSharp ? 0 : 4
                                        color: root.uiAccent

                                        Behavior on width { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                    }
                                }

                                Text {
                                    text: clockBlock.secondsDigits + "s" + (!root.effectiveClock24h ? (" • " + clockBlock.amPmText) : "")
                                    font.family: Theme.fontMono
                                    font.variableAxes: Theme.monoAxes
                                    font.pixelSize: Math.max(12, Math.round(Theme.fontSizeSm * root.clockScale))
                                    font.weight: Theme.monoWeightBold
                                    font.features: ({ "tnum": 1 })
                                    color: root.uiAccent
                                }
                            }

                            Text {
                                visible: root.showDate && !root.dateAboveClock && root.clockStyle !== "editorial"
                                text: clockBlock.formattedDateText
                                font.family: Theme.fontDisplay
                                font.variableAxes: Theme.displayAxes
                                font.pixelSize: Math.max(10, Math.round(Theme.fontSizeMd * root.dateScale))
                                font.weight: Theme.fontWeightDemiBold
                                color: root.uiDateColor
                                Layout.alignment: clockBlock.hAlign
                                horizontalAlignment: clockBlock.txtAlign
                            }

                            // quote pill (centered or stage-aligned inside full-width wrapper)
                            Item {
                                visible: root.activeQuoteText !== ""
                                Layout.fillWidth: true
                                Layout.topMargin: 6
                                Layout.preferredHeight: quotePill.height

                                TextMetrics {
                                    id: quoteMetrics
                                    font.family: Theme.fontFamily
                                    font.variableAxes: Theme.sansAxes
                                    font.weight: Theme.fontWeightMedium
                                    font.pixelSize: Math.max(10, Math.round(Math.max(11, Theme.fontSizeXs) * root.quoteScale))
                                    font.italic: root.quoteMode === "quotes" || root.quoteMode === "custom"
                                    text: root.activeQuoteText
                                }

                                Rectangle {
                                    id: quotePill
                                    x: root.stageAlign === "left"
                                        ? 0
                                        : (root.stageAlign === "right"
                                            ? Math.max(0, parent.width - width)
                                            : Math.max(0, Math.round((parent.width - width) * 0.5)))
                                    width: Math.min(parent.width - 16, Math.max(80, quoteMetrics.advanceWidth + 28))
                                    height: quoteTxt.implicitHeight + 14
                                    radius: clockBlock.isSharp ? 0 : Math.min(root.uiRadiusPill, Math.round(height / 2))
                                    color: quoteMouse.containsMouse
                                        ? root.uiPillHover
                                        : Theme.alpha(root.uiPillBg, root.isLight ? 0.76 : 0.56)
                                    border.color: quoteMouse.containsMouse
                                        ? root.uiPillBorder
                                        : Theme.alpha(root.uiPillBorder, 0.55)
                                    border.width: quoteMouse.containsMouse ? 1 : clockBlock.restingBorderW

                                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                                    Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                    Text {
                                        id: quoteTxt
                                        anchors.centerIn: parent
                                        width: parent.width - 24
                                        text: root.activeQuoteText
                                        font.family: Theme.fontFamily
                                        font.variableAxes: Theme.sansAxes
                                        font.weight: Theme.fontWeightMedium
                                        font.pixelSize: quoteMetrics.font.pixelSize
                                        font.italic: root.quoteMode === "quotes" || root.quoteMode === "custom"
                                        color: quoteMouse.containsMouse ? root.uiTextPrimary : root.uiQuoteColor
                                        horizontalAlignment: clockBlock.txtAlign
                                        wrapMode: Text.WordWrap
                                    }

                                    MouseArea {
                                        id: quoteMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.refreshQuotes();
                                            lockSurface.claimSurfaceFocus();
                                        }
                                    }
                                }
                            }
                        }
