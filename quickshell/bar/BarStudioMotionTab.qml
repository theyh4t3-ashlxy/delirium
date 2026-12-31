// BarStudioMotionTab.qml — animation speed, easing curves, live curve tester, and interactive minigames
import QtQuick
import QtQuick.Layouts
import ".."
import "../controls"
import "../services"

Item {
    id: root

    property bool activeTabOpen: false
    property string activeSandboxMode: "pinball" // "pinball" | "cards" | "expand"
    property string gravityMode: "normal"
    property bool springMode: true
    property string cardsSubMode: "pairs" // "pairs" | "flick"

    property bool curveTestAtEnd: false
    property bool curveAutoLoop: false

    // pinball state
    property int bounceScore: 0
    property int bestScore: 0
    property int ballsLeft: 3
    property int comboMult: 1
    property bool gameOver: false
    property real ballSaveTimer: 0
    property int hitTargetsMask: 0 // 3 bits for top 1x/2x/3x targets
    property bool leftFlipHeld: false
    property bool rightFlipHeld: false
    property bool plungerHeld: false
    property real plungerCharge: 0.0
    onBounceScoreChanged: if (bounceScore > bestScore) bestScore = bounceScore

    // cards game state
    property var cardDeck: []
    property var openedIndices: []
    property bool cardsBusy: false
    property bool cardShake: false
    property int cardMoves: 0
    property int cardPairs: 0
    property int cardStreak: 0
    property bool cardsDealt: true
    property bool flickFanned: false

    // dynamic expansion lab + sprint minigame state
    property string capsuleState: "media" // "idle" | "media" | "drawer"
    property int expandedCardIdx: 0
    property bool expandAutoCycle: false
    property bool sprintActive: false
    property int sprintTarget: 0 // 0=capsule, 1..3=bento cards
    property int sprintHits: 0
    property int sprintBest: 0
    property int sprintSecsLeft: 12

    readonly property string barDock: {
        const p = Settings?.barPosition ?? "top";
        return (p === "bottom" || p === "left" || p === "right") ? p : "top";
    }
    readonly property bool isTop: barDock === "top"
    readonly property bool isBottom: barDock === "bottom"
    readonly property bool isLeft: barDock === "left"
    readonly property bool isRight: barDock === "right"
    readonly property bool isVertical: isLeft || isRight
    readonly property int barDx: isLeft ? -1 : (isRight ? 1 : 0)
    readonly property int barDy: isTop ? -1 : (isBottom ? 1 : 0)

    function resetScroll() {
        if (leftFlick) leftFlick.contentY = 0;
    }

    function handleKey(event, pressed) {
        if (!root.activeTabOpen || root.activeSandboxMode !== "pinball") return false;
        if (event.isAutoRepeat) return true;
        if (event.key === Qt.Key_A || event.key === Qt.Key_Left) {
            root.leftFlipHeld = pressed;
            return true;
        }
        if (event.key === Qt.Key_D || event.key === Qt.Key_Right) {
            root.rightFlipHeld = pressed;
            return true;
        }
        if (event.key === Qt.Key_Space) {
            if (root.gameOver && pressed) {
                root.resetPinball();
                return true;
            }
            if (pressed && toyBall.inLane) {
                root.plungerHeld = true;
            } else if (!pressed && root.plungerHeld) {
                root.plungerHeld = false;
                toyBall.launchFromPlunger(root.plungerCharge);
                root.plungerCharge = 0;
            }
            return true;
        }
        if (pressed && event.key === Qt.Key_R) {
            root.resetPinball();
            return true;
        }
        return false;
    }

    function resetPinball() {
        root.bounceScore = 0;
        root.ballsLeft = 3;
        root.comboMult = 1;
        root.hitTargetsMask = 0;
        root.gameOver = false;
        root.plungerHeld = false;
        root.plungerCharge = 0;
        toyBall.resetToLane();
    }

    function shuffleCardsGame() {
        const defs = [
            { rank: "A", suit: "♠", role: "primary" },
            { rank: "K", suit: "♥", role: "error" },
            { rank: "Q", suit: "♦", role: "warn" },
            { rank: "J", suit: "♣", role: "secondary" }
        ];
        let arr = [];
        for (let i = 0; i < defs.length; i++) {
            arr.push({ key: i, rank: defs[i].rank, suit: defs[i].suit, role: defs[i].role, flipped: false, matched: false });
            arr.push({ key: i, rank: defs[i].rank, suit: defs[i].suit, role: defs[i].role, flipped: false, matched: false });
        }
        for (let i = arr.length - 1; i > 0; i--) {
            let j = Math.floor(Math.random() * (i + 1));
            let tmp = arr[i];
            arr[i] = arr[j];
            arr[j] = tmp;
        }
        root.cardDeck = arr;
        root.openedIndices = [];
        root.cardsBusy = false;
        root.cardShake = false;
        root.cardMoves = 0;
        root.cardPairs = 0;
        root.cardStreak = 0;
        root.cardsDealt = false;
        dealGatherTimer.restart();
    }

    function clickMatchCard(idx) {
        if (root.cardsBusy || idx < 0 || idx >= root.cardDeck.length) return;
        let deck = root.cardDeck.slice();
        let c = deck[idx];
        if (!c || c.flipped || c.matched) return;
        deck[idx] = Object.assign({}, c, { flipped: true });
        root.cardDeck = deck;

        let opened = root.openedIndices.slice();
        opened.push(idx);
        root.openedIndices = opened;

        if (opened.length < 2) return;
        root.cardMoves += 1;
        let a = deck[opened[0]];
        let b = deck[opened[1]];
        if (a.key === b.key) {
            root.cardsBusy = true;
            matchResolveTimer.isMatch = true;
            matchResolveTimer.interval = Math.max(120, Theme.animFast);
            matchResolveTimer.restart();
        } else {
            root.cardsBusy = true;
            root.cardShake = true;
            matchResolveTimer.isMatch = false;
            matchResolveTimer.interval = Math.max(360, Theme.animSlow + 140);
            matchResolveTimer.restart();
        }
    }

    function resetFlickCards() {
        dragCard1.snapHome();
        dragCard2.snapHome();
        dragCard3.snapHome();
        dragCard4.snapHome();
    }

    function resetPlayground() {
        if (activeSandboxMode === "pinball") {
            resetPinball();
        } else if (activeSandboxMode === "cards") {
            if (cardsSubMode === "pairs") shuffleCardsGame();
            else resetFlickCards();
        } else {
            capsuleState = "media";
            expandedCardIdx = 0;
            sprintActive = false;
        }
    }

    function nextSprintTarget() {
        let nxt = Math.floor(Math.random() * 4);
        if (nxt === root.sprintTarget) nxt = (nxt + 1) % 4;
        root.sprintTarget = nxt;
    }

    function triggerSprintHit(targetId) {
        if (!root.sprintActive || targetId !== root.sprintTarget) return;
        root.sprintHits += 1;
        if (root.sprintHits > root.sprintBest) root.sprintBest = root.sprintHits;
        root.nextSprintTarget();
    }

    function startSprint() {
        root.expandAutoCycle = false;
        root.sprintHits = 0;
        root.sprintSecsLeft = 12;
        root.sprintActive = true;
        root.nextSprintTarget();
    }

    Component.onCompleted: shuffleCardsGame()

    onActiveTabOpenChanged: {
        if (activeTabOpen) {
            if (!toyBall.placed && canvasArea.width > 60 && canvasArea.height > 60) {
                layoutSettle.restart();
            } else if (!toyBall.inLane) {
                toyBall.wake();
            }
        } else {
            root.leftFlipHeld = false;
            root.rightFlipHeld = false;
            root.plungerHeld = false;
            root.sprintActive = false;
        }
    }

    onGravityModeChanged: if (activeTabOpen && !toyBall.inLane) toyBall.wake()
    onBarDockChanged: if (activeTabOpen) layoutSettle.restart()

    Timer {
        id: layoutSettle
        interval: 90
        onTriggered: {
            if (canvasArea.width > 60 && canvasArea.height > 60) {
                if (!toyBall.placed) toyBall.resetToLane();
                else if (root.activeSandboxMode === "cards" && root.cardsSubMode === "flick") root.resetFlickCards();
            }
        }
    }

    Timer {
        id: dealGatherTimer
        interval: 50
        onTriggered: root.cardsDealt = true
    }

    Timer {
        id: matchResolveTimer
        property bool isMatch: false
        onTriggered: {
            let deck = root.cardDeck.slice();
            let o = root.openedIndices;
            if (o.length >= 2) {
                if (isMatch) {
                    deck[o[0]] = Object.assign({}, deck[o[0]], { matched: true });
                    deck[o[1]] = Object.assign({}, deck[o[1]], { matched: true });
                    root.cardPairs += 1;
                    root.cardStreak += 1;
                } else {
                    deck[o[0]] = Object.assign({}, deck[o[0]], { flipped: false });
                    deck[o[1]] = Object.assign({}, deck[o[1]], { flipped: false });
                    root.cardStreak = 0;
                }
            }
            root.cardDeck = deck;
            root.openedIndices = [];
            root.cardShake = false;
            root.cardsBusy = false;
        }
    }

    Timer {
        id: targetResetTimer
        interval: 380
        onTriggered: root.hitTargetsMask = 0
    }

    Timer {
        id: curveLoopTimer
        interval: Math.max(260, Theme.animSlow + 240)
        running: root.activeTabOpen && root.curveAutoLoop
        repeat: true
        onTriggered: root.curveTestAtEnd = !root.curveTestAtEnd
    }

    Timer {
        id: expandCycleTimer
        interval: Math.max(550, Theme.animSlow + 350)
        running: root.activeTabOpen && root.activeSandboxMode === "expand" && root.expandAutoCycle && !root.sprintActive
        repeat: true
        onTriggered: {
            const states = ["idle", "media", "drawer"];
            root.capsuleState = states[(states.indexOf(root.capsuleState) + 1) % states.length];
            root.expandedCardIdx = (root.expandedCardIdx + 1) % 3;
        }
    }

    Timer {
        id: sprintClockTimer
        interval: 1000
        running: root.activeTabOpen && root.sprintActive
        repeat: true
        onTriggered: {
            if (root.sprintSecsLeft > 1) {
                root.sprintSecsLeft -= 1;
            } else {
                root.sprintSecsLeft = 0;
                root.sprintActive = false;
            }
        }
    }

    component Chip: Rectangle {
        id: chip
        property string label: ""
        property bool active: false
        property color activeColor: Theme.primary
        property color activeTextColor: Theme.on_primary
        property real leftRadius: Theme.widgetRadius === 0 ? 0 : Math.round(implicitHeight / 2)
        property real rightRadius: Theme.widgetRadius === 0 ? 0 : Math.round(implicitHeight / 2)
        signal clicked

        implicitWidth: chipText.implicitWidth + 16
        implicitHeight: 26
        topLeftRadius: leftRadius
        bottomLeftRadius: leftRadius
        topRightRadius: rightRadius
        bottomRightRadius: rightRadius
        color: active ? activeColor : Theme.tonalSurface(2)
        border.color: active ? activeColor : (chipMouse.containsMouse ? Theme.alpha(Theme.primary, 0.4) : (Theme.isOutlined ? Theme.widgetBorder : "transparent"))
        border.width: (active || chipMouse.containsMouse || Theme.isOutlined) ? 1 : 0
        scale: chipMouse.pressed ? 0.95 : 1.0

        Behavior on topLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on topRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on bottomRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
        Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }

        Rectangle {
            anchors.fill: parent
            topLeftRadius: chip.topLeftRadius
            bottomLeftRadius: chip.bottomLeftRadius
            topRightRadius: chip.topRightRadius
            bottomRightRadius: chip.bottomRightRadius
            color: Theme.on_surface
            opacity: chipMouse.pressed ? 0.14 : (chipMouse.containsMouse ? 0.07 : 0)
            Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
        }

        Text {
            id: chipText
            anchors.centerIn: parent
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: chip.label
            font.family: Theme.fontFamily
            font.variableAxes: Theme.sansAxes
            font.pixelSize: Theme.fontSizeXs
            font.weight: Theme.fontWeightBold
            color: chip.active ? chip.activeTextColor : Theme.on_surface
        }

        MouseArea {
            id: chipMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.clicked()
        }
    }

    component ChipGroup: Row {
        id: group
        property var options: []
        property string current: ""
        property color activeColor: Theme.primary
        property color activeTextColor: Theme.on_primary
        signal picked(string key)

        spacing: Theme.connectedGap

        Repeater {
            model: group.options
            delegate: Chip {
                required property var modelData
                required property int index
                readonly property bool isCur: group.current === modelData.id
                readonly property real outerR: Theme.widgetRadius === 0 ? 0 : Math.round(implicitHeight / 2)
                readonly property real innerR: Math.min(outerR, Theme.connectedInnerRadius)
                label: modelData.label
                active: isCur
                activeColor: group.activeColor
                activeTextColor: group.activeTextColor
                leftRadius: (isCur || index === 0) ? outerR : innerR
                rightRadius: (isCur || index === group.options.length - 1) ? outerR : innerR
                onClicked: group.picked(modelData.id)
            }
        }
    }

    component Bumper: Rectangle {
        id: bmp
        property int points: 50
        property real flash: 0
        property alias icon: bmpIcon.text

        width: 46
        height: 46
        radius: 23
        color: Qt.tint(Theme.cardBg, Qt.alpha(Theme.primary, flash * 0.72 + 0.08))
        border.color: flash > 0.1 ? Theme.primary : Theme.widgetBorder
        border.width: 2

        function pulse() {
            pulseAnim.restart();
        }

        SequentialAnimation {
            id: pulseAnim
            ParallelAnimation {
                NumberAnimation { target: bmp; property: "flash"; to: 1; duration: Math.max(40, Math.round(Theme.animFast * 0.45)) }
                NumberAnimation { target: bmp; property: "scale"; to: 1.24; duration: Math.max(40, Math.round(Theme.animFast * 0.55)); easing.type: Easing.OutBack }
            }
            ParallelAnimation {
                NumberAnimation { target: bmp; property: "flash"; to: 0; duration: Theme.animNormal }
                NumberAnimation { target: bmp; property: "scale"; to: 1.0; duration: Theme.animNormal; easing.type: Theme.animEasing }
            }
        }

        Column {
            anchors.centerIn: parent
            spacing: 0
            Text {
                id: bmpIcon
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                font.family: Theme.fontIcon
                font.variableAxes: Theme.iconAxes
                font.pixelSize: 13
                color: Theme.primary
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                text: "+" + bmp.points
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.pixelSize: 8
                font.weight: Theme.monoWeightBold
                color: Theme.on_surface_variant
            }
        }
    }

    component MatchCard: Item {
        id: mcRoot
        property var cardData: ({})
        property int cardIdx: 0
        property real targetX: 0
        property real targetY: 0
        signal clicked

        x: root.cardsDealt ? targetX : (cardsLayer.width / 2 - width / 2)
        y: root.cardsDealt ? targetY : (cardsLayer.height / 2 - height / 2)

        readonly property bool isOpen: Boolean(cardData?.flipped || cardData?.matched)
        readonly property bool isMatched: Boolean(cardData?.matched)
        readonly property color suitColor: {
            let role = cardData?.role || "primary";
            if (role === "error") return Theme.error;
            if (role === "warn") return Theme.warn;
            if (role === "secondary") return Theme.secondary;
            return Theme.primary;
        }

        property bool showFace: false
        property real flipX: 1.0

        onIsOpenChanged: flipAnim.restart()

        SequentialAnimation {
            id: flipAnim
            NumberAnimation {
                target: mcRoot
                property: "flipX"
                to: 0.02
                duration: Math.max(45, Math.round(Theme.animFast * 0.65))
                easing.type: Easing.InQuad
            }
            ScriptAction {
                script: mcRoot.showFace = mcRoot.isOpen
            }
            NumberAnimation {
                target: mcRoot
                property: "flipX"
                to: 1.0
                duration: Math.max(60, Math.round(Theme.animNormal * 0.65))
                easing.type: Theme.animEasing
            }
        }

        Behavior on x { NumberAnimation { duration: Theme.animNormal + (mcRoot.cardIdx * 24); easing.type: Theme.animEasingEntrance } }
        Behavior on y { NumberAnimation { duration: Theme.animNormal + (mcRoot.cardIdx * 24); easing.type: Theme.animEasingEntrance } }

        Rectangle {
            id: cardBody
            anchors.fill: parent
            anchors.topMargin: mcMouse.containsMouse && !mcRoot.isOpen ? -3 : 0
            anchors.bottomMargin: mcMouse.containsMouse && !mcRoot.isOpen ? 3 : 0
            radius: Theme.radiusMd
            color: mcRoot.showFace
                ? (mcRoot.isMatched ? Theme.alpha(mcRoot.suitColor, 0.16) : Theme.cardBg)
                : (mcMouse.containsMouse ? Theme.widgetHover : Theme.widgetBg)
            border.color: mcRoot.isMatched
                ? mcRoot.suitColor
                : (mcMouse.containsMouse ? Theme.primary : Theme.widgetBorder)
            border.width: mcRoot.isMatched ? 2 : 1
            clip: true

            transform: Scale {
                origin.x: cardBody.width / 2
                origin.y: cardBody.height / 2
                xScale: mcRoot.flipX
            }

            Behavior on anchors.topMargin { NumberAnimation { duration: Theme.animFast; easing.type: Theme.animEasing } }
            Behavior on anchors.bottomMargin { NumberAnimation { duration: Theme.animFast; easing.type: Theme.animEasing } }
            Behavior on color { ColorAnimation { duration: Theme.animFast; easing.type: Theme.animColorEasing } }
            Behavior on border.color { ColorAnimation { duration: Theme.animFast; easing.type: Theme.animColorEasing } }

            // card back diamond grid
            Item {
                anchors.fill: parent
                visible: !mcRoot.showFace

                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width - 14
                    height: parent.height - 14
                    radius: Theme.widgetRadius === 0 ? 0 : Theme.innerRadius(Theme.radiusMd, 7)
                    color: Theme.primary_overlay
                    border.color: Theme.isOutlined ? Theme.alpha(Theme.primary, 0.35) : "transparent"
                    border.width: Theme.isOutlined ? 1 : 0

                    Text {
                        anchors.centerIn: parent
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: Theme.iconSparkles
                        font.family: Theme.fontIcon
                        font.variableAxes: Theme.iconAxes
                        font.pixelSize: 16
                        color: Theme.alpha(Theme.primary, 0.72)
                    }
                }
            }

            // card face
            Item {
                anchors.fill: parent
                visible: mcRoot.showFace

                Text {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.margins: 7
                    text: (mcRoot.cardData?.rank || "") + (mcRoot.cardData?.suit || "")
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.pixelSize: 10
                    font.weight: Theme.monoWeightBold
                    color: mcRoot.suitColor
                }

                Text {
                    anchors.centerIn: parent
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: mcRoot.cardData?.suit || ""
                    font.family: Theme.fontDisplay
                    font.variableAxes: Theme.displayAxes
                    font.pixelSize: 26
                    font.weight: Theme.fontWeightBold
                    color: mcRoot.suitColor
                }

                Text {
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    anchors.margins: 7
                    rotation: 180
                    text: (mcRoot.cardData?.rank || "") + (mcRoot.cardData?.suit || "")
                    font.family: Theme.fontMono
                    font.variableAxes: Theme.monoAxes
                    font.pixelSize: 10
                    font.weight: Theme.monoWeightBold
                    color: mcRoot.suitColor
                }
            }

            MouseArea {
                id: mcMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: mcRoot.clicked()
            }
        }
    }

    component PhysicsCard: Rectangle {
        id: pcRoot
        property int slot: 0
        property string rank: "A"
        property string suit: "♠"
        property string title: "curve card"
        property color accentColor: Theme.primary

        readonly property real spreadW: Math.max(120, cardsLayer.width - width - 24)
        readonly property int homeX: root.flickFanned
            ? Math.round(12 + (slot / 3.0) * spreadW)
            : Math.round(cardsLayer.width / 2 - width / 2 + (slot - 1.5) * 14)
        readonly property int homeY: root.flickFanned
            ? Math.round(cardsLayer.height / 2 - height / 2 + Math.abs(slot - 1.5) * 10 - 10)
            : Math.round(cardsLayer.height / 2 - height / 2 + (slot - 1.5) * 3)
        readonly property real homeRot: root.flickFanned ? ((slot - 1.5) * 7) : ((slot - 1.5) * 2)

        x: homeX
        y: homeY
        rotation: homeRot
        width: 96
        height: 126
        radius: Theme.radiusMd
        color: Theme.cardBg
        border.color: cardDrag.active ? accentColor : Theme.widgetBorder
        border.width: cardDrag.active ? 2 : 1
        z: cardDrag.active ? 20 : (slot + 1)
        scale: cardDrag.active ? 1.05 : 1.0

        Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Theme.animEasing } }

        function snapHome() {
            if (cardDrag.active) return;
            animX.to = Math.max(0, Math.min(Math.max(0, cardsLayer.width - width), homeX));
            animY.to = Math.max(0, Math.min(Math.max(0, cardsLayer.height - height), homeY));
            animR.to = homeRot;
            const e = root.springMode ? Theme.animExpressiveEasing : Theme.animEasing;
            animX.easing.type = e;
            animY.easing.type = e;
            animR.easing.type = e;
            const d = Theme.animSlow + slot * 35;
            animX.duration = d;
            animY.duration = d;
            animR.duration = d;
            momentumAnim.restart();
        }

        function animateTo(targetX, targetY, velX) {
            if (cardDrag.active) return;
            animX.to = Math.max(6, Math.min(Math.max(6, cardsLayer.width - width - 6), targetX));
            animY.to = Math.max(6, Math.min(Math.max(6, cardsLayer.height - height - 6), targetY));
            animR.to = Math.max(-18, Math.min(18, velX * 0.014));
            animX.easing.type = Theme.animEasing;
            animY.easing.type = Theme.animEasing;
            animR.easing.type = Theme.animEasing;
            animX.duration = Theme.animNormal;
            animY.duration = Theme.animNormal;
            animR.duration = Theme.animNormal;
            momentumAnim.restart();
        }

        ParallelAnimation {
            id: momentumAnim
            NumberAnimation { id: animX; target: pcRoot; property: "x" }
            NumberAnimation { id: animY; target: pcRoot; property: "y" }
            NumberAnimation { id: animR; target: pcRoot; property: "rotation" }
        }

        Text {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.margins: 7
            text: pcRoot.rank + pcRoot.suit
            font.family: Theme.fontMono
            font.variableAxes: Theme.monoAxes
            font.pixelSize: 10
            font.weight: Theme.monoWeightBold
            color: pcRoot.accentColor
        }

        ColumnLayout {
            anchors.centerIn: parent
            spacing: 3

            Text {
                text: pcRoot.suit
                font.family: Theme.fontDisplay
                font.variableAxes: Theme.displayAxes
                font.pixelSize: 22
                font.weight: Theme.fontWeightBold
                color: pcRoot.accentColor
                Layout.alignment: Qt.AlignHCenter
                horizontalAlignment: Text.AlignHCenter
            }
            Text {
                text: pcRoot.title
                font.family: Theme.fontFamily
                font.variableAxes: Theme.sansAxes
                font.pixelSize: 9
                font.weight: Theme.fontWeightBold
                color: Theme.on_surface
                Layout.alignment: Qt.AlignHCenter
            }
            Text {
                text: Math.round(pcRoot.x) + "," + Math.round(pcRoot.y)
                font.family: Theme.fontMono
                font.variableAxes: Theme.monoAxes
                font.weight: Theme.monoWeightRegular
                font.pixelSize: 8
                color: Theme.on_surface_variant
                Layout.alignment: Qt.AlignHCenter
            }
        }

        DragHandler {
            id: cardDrag
            target: pcRoot
            xAxis.minimum: 0
            xAxis.maximum: Math.max(0, cardsLayer.width - pcRoot.width)
            yAxis.minimum: 0
            yAxis.maximum: Math.max(0, cardsLayer.height - pcRoot.height)
            cursorShape: active ? Qt.ClosedHandCursor : Qt.OpenHandCursor

            onActiveChanged: {
                if (active) {
                    momentumAnim.stop();
                } else if (root.springMode) {
                    pcRoot.snapHome();
                } else {
                    pcRoot.animateTo(
                        pcRoot.x + centroid.velocity.x * 0.24,
                        pcRoot.y + centroid.velocity.y * 0.24,
                        centroid.velocity.x
                    );
                }
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: Theme.popupSpacing + 2

        // Left: Animation Timing & Live Curve Test
        Item {
            Layout.fillHeight: true
            Layout.preferredWidth: Math.max(310, Math.round(parent.width * 0.42))

            Flickable {
                id: leftFlick
                anchors.fill: parent
                clip: true
                contentWidth: width
                contentHeight: leftCol.implicitHeight + 16
                boundsBehavior: Flickable.StopAtBounds

                WheelHandler {
                    orientation: Qt.Vertical
                    target: parent
                }

                ColumnLayout {
                    id: leftCol
                    width: parent.width - 10
                    spacing: Theme.popupSpacing

                    CategoryHeader {
                        title: "animation timing & easing"
                        subtitle: "global motion multipliers, curve family, and base durations"
                        icon: Theme.iconFlame
                    }

                    SettingCard {
                        ChoiceGrid {
                            columns: 3
                            buttonHeight: 28
                            title: "animation speed preset"
                            model: [
                                { label: "hyprland", value: "hyprland" },
                                { label: "snappy", value: "snappy" },
                                { label: "hyper", value: "hyper" },
                                { label: "normal", value: "normal" },
                                { label: "chill", value: "chill" },
                                { label: "instant", value: "instant" }
                            ]
                            currentValue: Settings.animSpeed
                            onSelected: (val) => Settings.animSpeed = val
                        }

                        ChoiceRow {
                            title: "easing curve profile"
                            model: [
                                { label: "cubic", value: "cubic" },
                                { label: "hyprland", value: "hyprland" },
                                { label: "snappy", value: "snappy" },
                                { label: "expressive", value: "expressive" },
                                { label: "linear", value: "linear" }
                            ]
                            currentValue: Settings.animCurve || "cubic"
                            onSelected: (val) => Settings.animCurve = val
                        }

                        ChoiceRow {
                            title: "easing direction"
                            model: [
                                { label: "out", value: "out" },
                                { label: "in", value: "in" },
                                { label: "in-out", value: "inout" }
                            ]
                            currentValue: Settings.animEasingType || "out"
                            onSelected: (val) => Settings.animEasingType = val
                        }

                        RowDivider {}

                        SliderRow {
                            title: "fast base duration"
                            from: 60
                            to: 240
                            stepSize: 10
                            value: Settings.animDurationFast
                            formatter: (v) => Math.round(v) + "ms → " + Theme.animFast + "ms"
                            onMoved: (val) => Settings.animDurationFast = val
                        }

                        SliderRow {
                            title: "normal base duration"
                            from: 100
                            to: 400
                            stepSize: 10
                            value: Settings.animDurationNormal
                            formatter: (v) => Math.round(v) + "ms → " + Theme.animNormal + "ms"
                            onMoved: (val) => Settings.animDurationNormal = val
                        }

                        SliderRow {
                            title: "slow base duration"
                            from: 180
                            to: 600
                            stepSize: 10
                            value: Settings.animDurationSlow
                            formatter: (v) => Math.round(v) + "ms → " + Theme.animSlow + "ms"
                            onMoved: (val) => Settings.animDurationSlow = val
                        }

                        RowDivider {}

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 36
                            radius: Theme.widgetRadius === 0 ? 0 : Math.min(Theme.radiusMd, 12)
                            readonly property bool isHyprSynced: Settings.animSpeed === "hyprland" && Settings.animCurve === "hyprland"
                            color: isHyprSynced
                                ? Theme.primary_container
                                : (hyprSyncMouse.pressed ? Theme.widgetActive : (hyprSyncMouse.containsMouse ? Theme.tonalSurface(3) : Theme.tonalSurface(2)))
                            border.color: isHyprSynced ? Theme.alpha(Theme.primary, Theme.isOutlined ? 1.0 : 0.65) : (hyprSyncMouse.containsMouse ? Theme.alpha(Theme.primary, 0.35) : (Theme.isOutlined ? Theme.widgetBorder : "transparent"))
                            border.width: (isHyprSynced || hyprSyncMouse.containsMouse || Theme.isOutlined) ? 1 : 0
                            scale: hyprSyncMouse.pressed ? 0.985 : 1.0

                            Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                            Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8

                                Text {
                                    text: Theme.iconWorkspaces
                                    font.family: Theme.fontIcon
                                    font.variableAxes: Theme.iconAxes
                                    font.pixelSize: Theme.fontSizeSm
                                    color: parent.parent.isHyprSynced ? Theme.primary : Theme.textSecondary
                                }

                                Text {
                                    text: parent.parent.isHyprSynced ? "matched to hypr/anims.lua (lucidIn / silkOut)" : "match hyprland animations (anims.lua curves)"
                                    font.family: Theme.fontFamily
                                    font.variableAxes: Theme.sansAxes
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Theme.fontWeightDemiBold
                                    color: parent.parent.isHyprSynced ? Theme.primary : Theme.textPrimary
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                }
                            }

                            MouseArea {
                                id: hyprSyncMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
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

                    CategoryHeader {
                        title: "live curve preview"
                        subtitle: "test active slide, resize, and scale transitions together"
                        icon: Theme.iconSparkles
                    }

                    SettingCard {
                        RowLayout {
                            width: parent.width
                            spacing: 6

                            Text {
                                text: "scale " + Theme.animSpeedMult.toFixed(2) + "x · " + Theme.animNormal + "ms"
                                font.family: Theme.fontMono
                                font.variableAxes: Theme.monoAxes
                                font.weight: Theme.monoWeightRegular
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.textSecondary
                                Layout.fillWidth: true
                            }

                            Chip {
                                label: root.curveAutoLoop ? "auto: on" : "auto: off"
                                active: root.curveAutoLoop
                                onClicked: root.curveAutoLoop = !root.curveAutoLoop
                            }

                            Chip {
                                label: "trigger"
                                active: true
                                onClicked: root.curveTestAtEnd = !root.curveTestAtEnd
                            }
                        }

                        Rectangle {
                            id: previewTrack
                            width: parent.width
                            height: 44
                            radius: Theme.widgetRadius === 0 ? 0 : Math.min(Theme.radiusMd, 22)
                            color: Theme.tonalSurface(2)
                            border.color: Theme.isOutlined ? Theme.widgetBorder : "transparent"
                            border.width: Theme.isOutlined ? 1 : 0
                            clip: true

                            Rectangle {
                                id: previewKnob
                                width: root.curveTestAtEnd ? 116 : 64
                                height: root.curveTestAtEnd ? 30 : 26
                                anchors.verticalCenter: parent.verticalCenter
                                x: root.curveTestAtEnd ? Math.max(7, previewTrack.width - width - 7) : 7
                                radius: Theme.widgetRadius === 0
                                    ? 0
                                    : (root.curveTestAtEnd ? Math.min(Theme.radiusMd, Math.round(height / 2)) : Math.round(height / 2))
                                color: root.curveTestAtEnd ? Theme.primary : Theme.secondary

                                Behavior on x { NumberAnimation { duration: Theme.animNormal; easing.type: Theme.animEasing } }
                                Behavior on width { NumberAnimation { duration: Theme.animNormal; easing.type: Theme.animEasing } }
                                Behavior on height { NumberAnimation { duration: Theme.animFast; easing.type: Theme.animEasing } }
                                Behavior on radius { NumberAnimation { duration: Theme.animFast; easing.type: Theme.animEasing } }
                                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                Text {
                                    anchors.centerIn: parent
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    text: root.curveTestAtEnd ? (Theme.animCurve + " · wide") : Theme.animCurve
                                    font.family: Theme.fontMono
                                    font.variableAxes: Theme.monoAxes
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Theme.monoWeightBold
                                    color: Theme.on_primary
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.curveTestAtEnd = !root.curveTestAtEnd
                            }
                        }
                    }
                }
            }

            TabScrollTrack { target: leftFlick }
        }

        // Right: Interactive Motion Arcade & Dynamic Expansion Lab
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Theme.widgetRadius === 0 ? 0 : Theme.innerRadius(Theme.popupRadius, Theme.popupPadding)
            color: Theme.isOled ? Theme.surface_container_low : Theme.tonalSurface(1)
            border.color: (Theme.isOutlined || Theme.isOled) ? Theme.cardBorder : "transparent"
            border.width: (Theme.isOutlined || Theme.isOled) ? Math.max(1, Theme.popupBorderWidth) : 0
            clip: true

            Rectangle {
                visible: Theme.isGlass
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: parent.radius
                anchors.rightMargin: parent.radius
                height: 1
                color: Theme.glassHighlight
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: "motion arcade & expansion lab"
                        font.family: Theme.fontDisplay
                        font.variableAxes: Theme.displayAxes
                        font.pixelSize: Theme.fontSizeSm
                        font.weight: Theme.fontWeightBold
                        color: Theme.primary
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Rectangle {
                        height: 22
                        implicitWidth: statPillTxt.implicitWidth + 14
                        radius: Theme.widgetRadius === 0 ? 0 : Math.round(height / 2)
                        color: Theme.tonalSurface(2)
                        border.color: Theme.isOutlined ? Theme.widgetBorder : "transparent"
                        border.width: Theme.isOutlined ? 1 : 0

                        Text {
                            id: statPillTxt
                            anchors.centerIn: parent
                            text: Settings.animSpeed + " · " + Theme.animCurve + " (" + Theme.animNormal + "ms)"
                            font.family: Theme.fontMono
                            font.variableAxes: Theme.monoAxes
                            font.pixelSize: 9
                            color: Theme.textSecondary
                        }
                    }

                    IconButton {
                        icon: Theme.iconRefresh
                        iconSize: Theme.fontSizeXs
                        tooltip: "reset active game"
                        onClicked: root.resetPlayground()
                    }
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 6

                    ChipGroup {
                        options: [
                            { id: "pinball", label: "pinball" },
                            { id: "cards", label: "cards" },
                            { id: "expand", label: "dynamic expand" }
                        ]
                        current: root.activeSandboxMode
                        onPicked: key => root.activeSandboxMode = key
                    }

                    ChipGroup {
                        visible: root.activeSandboxMode === "pinball"
                        options: [
                            { id: "normal", label: "grav" },
                            { id: "zero", label: "zero-g" },
                            { id: "reverse", label: "anti-g" },
                            { id: "orbit", label: "orbit" }
                        ]
                        current: root.gravityMode
                        activeColor: Theme.secondary
                        activeTextColor: Theme.on_secondary
                        onPicked: key => root.gravityMode = key
                    }

                    ChipGroup {
                        visible: root.activeSandboxMode === "cards"
                        options: [
                            { id: "pairs", label: "match pairs" },
                            { id: "flick", label: "flick deck" }
                        ]
                        current: root.cardsSubMode
                        activeColor: Theme.secondary
                        activeTextColor: Theme.on_secondary
                        onPicked: key => root.cardsSubMode = key
                    }

                    Chip {
                        visible: root.activeSandboxMode === "cards" && root.cardsSubMode === "flick"
                        label: root.springMode ? "spring" : "flick"
                        active: true
                        activeColor: root.springMode ? Theme.warn_container : Theme.primary_overlay
                        activeTextColor: root.springMode ? Theme.on_warn_container : Theme.primary
                        onClicked: root.springMode = !root.springMode
                    }

                    Chip {
                        visible: root.activeSandboxMode === "cards" && root.cardsSubMode === "flick"
                        label: root.flickFanned ? "stack" : "fan deck"
                        active: root.flickFanned
                        onClicked: {
                            root.flickFanned = !root.flickFanned;
                            root.resetFlickCards();
                        }
                    }

                    Chip {
                        visible: root.activeSandboxMode === "expand"
                        label: root.expandAutoCycle ? "cycle: on" : "cycle: off"
                        active: root.expandAutoCycle
                        onClicked: root.expandAutoCycle = !root.expandAutoCycle
                    }

                    Chip {
                        visible: root.activeSandboxMode === "expand"
                        label: root.sprintActive ? ("sprint " + root.sprintSecsLeft + "s") : "pop sprint"
                        active: root.sprintActive
                        activeColor: Theme.error
                        activeTextColor: Theme.on_error
                        onClicked: {
                            if (root.sprintActive) root.sprintActive = false;
                            else root.startSprint();
                        }
                    }
                }

                Rectangle {
                    id: canvasArea
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 200
                    radius: Theme.widgetRadius === 0 ? 0 : Theme.innerRadius(Theme.innerRadius(Theme.popupRadius, Theme.popupPadding), 12)
                    color: Theme.isOled ? Theme.surface_container_lowest : Qt.alpha(Theme.surface_container_high, 0.32)
                    border.color: Theme.isOutlined ? Theme.widgetBorder : "transparent"
                    border.width: Theme.isOutlined ? 1 : 0
                    clip: true

                    onWidthChanged: if (width > 60) layoutSettle.restart()
                    onHeightChanged: if (height > 60) layoutSettle.restart()

                    // ==========================================
                    // 1. PLAYABLE PINBALL MINIGAME
                    // ==========================================
                    Item {
                        id: pinballLayer
                        anchors.fill: parent
                        visible: root.activeSandboxMode === "pinball"

                        readonly property real laneW: 32
                        readonly property real playW: Math.max(180, canvasArea.width - laneW)
                        readonly property real playH: Math.max(180, canvasArea.height)
                        readonly property real flipperY: playH - 36
                        readonly property real flipLen: Math.max(44, Math.min(68, playW * 0.21))
                        readonly property real leftPivotX: playW * 0.26
                        readonly property real rightPivotX: playW * 0.74
                        property real leftAngle: 26.0
                        property real rightAngle: 26.0
                        property real leftFlash: 0.0
                        property real rightFlash: 0.0

                        // launch lane divider wall
                        Rectangle {
                            x: pinballLayer.playW - 2
                            y: 62
                            width: 4
                            height: Math.max(40, pinballLayer.playH - 70)
                            radius: 2
                            color: Theme.widgetBorder
                        }

                        // bottom angled guide rails channeling ball to flippers
                        Rectangle {
                            id: leftRail
                            readonly property real len: Math.hypot(pinballLayer.leftPivotX - 8, 52)
                            x: 6
                            y: pinballLayer.flipperY - 52
                            width: len
                            height: 4
                            radius: 2
                            color: Theme.alpha(Theme.primary, 0.45)
                            transformOrigin: Item.Left
                            rotation: Math.atan2(52, Math.max(20, pinballLayer.leftPivotX - 8)) * 180 / Math.PI
                        }

                        Rectangle {
                            id: rightRail
                            readonly property real dx: Math.max(20, (pinballLayer.playW - 10) - pinballLayer.rightPivotX)
                            x: pinballLayer.rightPivotX
                            y: pinballLayer.flipperY
                            width: Math.hypot(dx, 52)
                            height: 4
                            radius: 2
                            color: Theme.alpha(Theme.primary, 0.45)
                            transformOrigin: Item.Left
                            rotation: Math.atan2(-52, dx) * 180 / Math.PI
                        }

                        // 3 top multiplier drop targets (1x / 2x / 3x)
                        Row {
                            id: targetRow
                            anchors.top: parent.top
                            anchors.topMargin: 34
                            x: Math.round(pinballLayer.playW / 2 - width / 2)
                            spacing: 12

                            Repeater {
                                id: dropTargets
                                model: 3
                                delegate: Rectangle {
                                    required property int index
                                    readonly property bool lit: (root.hitTargetsMask & (1 << index)) !== 0
                                    width: 34
                                    height: 14
                                    radius: Theme.widgetRadius === 0 ? 0 : Math.round(height / 2)
                                    color: lit ? Theme.primary : Theme.tonalSurface(2)
                                    border.color: lit ? Theme.primary : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                                    border.width: (lit || Theme.isOutlined) ? 1 : 0
                                    scale: lit ? 1.12 : 1.0

                                    Behavior on color { ColorAnimation { duration: Theme.animFast; easing.type: Theme.animColorEasing } }
                                    Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Theme.animEasing } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: (index + 1) + "x"
                                        font.family: Theme.fontMono
                                        font.variableAxes: Theme.monoAxes
                                        font.pixelSize: 8
                                        font.weight: Theme.monoWeightBold
                                        color: parent.lit ? Theme.on_primary : Theme.on_surface_variant
                                    }
                                }
                            }
                        }

                        // 3 center arcade bumpers
                        Repeater {
                            id: bumperRepeater
                            model: [
                                { u: 0.28, d: 0.36, points: 25, icon: Theme.iconSparkles },
                                { u: 0.50, d: 0.25, points: 100, icon: Theme.iconFlame },
                                { u: 0.72, d: 0.36, points: 50, icon: Theme.iconShield }
                            ]
                            delegate: Bumper {
                                required property var modelData
                                points: modelData.points * root.comboMult
                                icon: modelData.icon
                                x: Math.round(modelData.u * pinballLayer.playW - width / 2)
                                y: Math.round(modelData.d * pinballLayer.playH - height / 2)
                            }
                        }

                        // slingshot kickers above flippers
                        Rectangle {
                            id: leftKicker
                            x: Math.round(pinballLayer.playW * 0.14)
                            y: Math.round(pinballLayer.playH * 0.58)
                            width: 14
                            height: 44
                            radius: 7
                            rotation: -24
                            color: Qt.tint(Theme.widgetBg, Qt.alpha(Theme.secondary, pinballLayer.leftFlash))
                            border.color: Theme.secondary
                            border.width: 1.5
                        }

                        Rectangle {
                            id: rightKicker
                            x: Math.round(pinballLayer.playW * 0.86 - 14)
                            y: Math.round(pinballLayer.playH * 0.58)
                            width: 14
                            height: 44
                            radius: 7
                            rotation: 24
                            color: Qt.tint(Theme.widgetBg, Qt.alpha(Theme.secondary, pinballLayer.rightFlash))
                            border.color: Theme.secondary
                            border.width: 1.5
                        }

                        // left flipper paddle visual
                        Rectangle {
                            x: pinballLayer.leftPivotX - 5
                            y: pinballLayer.flipperY - 5
                            width: pinballLayer.flipLen + 5
                            height: 10
                            radius: 5
                            color: root.leftFlipHeld ? Theme.primary : Theme.on_surface
                            border.color: Theme.on_primary
                            border.width: 1
                            transform: Rotation {
                                origin.x: 5
                                origin.y: 5
                                angle: pinballLayer.leftAngle
                            }
                        }

                        // right flipper paddle visual
                        Rectangle {
                            x: pinballLayer.rightPivotX - pinballLayer.flipLen
                            y: pinballLayer.flipperY - 5
                            width: pinballLayer.flipLen + 5
                            height: 10
                            radius: 5
                            color: root.rightFlipHeld ? Theme.primary : Theme.on_surface
                            border.color: Theme.on_primary
                            border.width: 1
                            transform: Rotation {
                                origin.x: pinballLayer.flipLen
                                origin.y: 5
                                angle: -pinballLayer.rightAngle
                            }
                        }

                        // spring plunger in right chute
                        Item {
                            x: pinballLayer.playW + 4
                            y: pinballLayer.playH - 68
                            width: pinballLayer.laneW - 8
                            height: 60

                            Rectangle {
                                anchors.bottom: parent.bottom
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 6
                                height: Math.max(8, 36 - Math.round(root.plungerCharge * 26))
                                radius: 3
                                color: root.plungerCharge > 0.75 ? Theme.error : (root.plungerCharge > 0.35 ? Theme.warn : Theme.primary)
                            }

                            Rectangle {
                                width: parent.width
                                height: 10
                                y: 20 + Math.round(root.plungerCharge * 26)
                                radius: 4
                                color: Theme.on_surface
                                border.color: Theme.primary
                                border.width: 1
                            }
                        }

                        // hud overlay
                        RowLayout {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.margins: 8
                            spacing: 6

                            Rectangle {
                                implicitHeight: 20
                                implicitWidth: scText.implicitWidth + 12
                                radius: Theme.widgetRadius === 0 ? 0 : Math.round(height / 2)
                                color: Theme.primary_container

                                Text {
                                    id: scText
                                    anchors.centerIn: parent
                                    text: root.bounceScore + " pts · " + root.comboMult + "x · best " + root.bestScore
                                    font.family: Theme.fontMono
                                    font.variableAxes: Theme.monoAxes
                                    font.pixelSize: 9
                                    font.weight: Theme.monoWeightBold
                                    color: Theme.on_primary_container
                                }
                            }

                            Rectangle {
                                implicitHeight: 20
                                implicitWidth: ballsText.implicitWidth + 12
                                radius: Theme.widgetRadius === 0 ? 0 : Math.round(height / 2)
                                color: root.ballSaveTimer > 0 ? Theme.warn_container : Theme.tonalSurface(2)
                                border.color: (root.ballSaveTimer > 0 || Theme.isOutlined) ? (root.ballSaveTimer > 0 ? Theme.warn : Theme.widgetBorder) : "transparent"
                                border.width: (root.ballSaveTimer > 0 || Theme.isOutlined) ? 1 : 0

                                Text {
                                    id: ballsText
                                    anchors.centerIn: parent
                                    text: root.ballSaveTimer > 0 ? "ball save" : ("balls " + root.ballsLeft)
                                    font.family: Theme.fontMono
                                    font.variableAxes: Theme.monoAxes
                                    font.pixelSize: 9
                                    font.weight: Theme.monoWeightBold
                                    color: root.ballSaveTimer > 0 ? Theme.on_warn_container : Theme.on_surface_variant
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: toyBall.inLane ? "hold space / lane = launch · a/d = flip" : "a/d or click sides = flip"
                                horizontalAlignment: Text.AlignRight
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.pixelSize: 9
                                color: Theme.on_surface_variant
                            }
                        }

                        // interactive mouse controls: hold bottom-right lane to pull plunger, hold left/right halves to flip
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            onPressed: mouse => {
                                if (root.gameOver) {
                                    root.resetPinball();
                                    return;
                                }
                                if (mouse.x >= pinballLayer.playW && toyBall.inLane) {
                                    root.plungerHeld = true;
                                } else if (mouse.y > pinballLayer.playH * 0.55) {
                                    if (mouse.x < pinballLayer.playW / 2) root.leftFlipHeld = true;
                                    else root.rightFlipHeld = true;
                                } else if (!toyBall.inLane) {
                                    const dx = toyBall.x + toyBall.width / 2 - mouse.x;
                                    const dy = toyBall.y + toyBall.height / 2 - mouse.y;
                                    const dist = Math.max(16, Math.hypot(dx, dy));
                                    const force = Math.min(1200, 26000 / dist);
                                    toyBall.vx += (dx / dist) * force;
                                    toyBall.vy += (dy / dist) * force;
                                    toyBall.wake();
                                }
                            }
                            onReleased: {
                                root.leftFlipHeld = false;
                                root.rightFlipHeld = false;
                                if (root.plungerHeld) {
                                    root.plungerHeld = false;
                                    toyBall.launchFromPlunger(root.plungerCharge);
                                    root.plungerCharge = 0;
                                }
                            }
                        }

                        // pinball itself
                        Rectangle {
                            id: toyBall
                            width: 18
                            height: 18
                            radius: 9
                            color: Theme.primary
                            border.color: Theme.on_primary
                            border.width: 2
                            z: 10
                            visible: !root.gameOver

                            property real vx: 0
                            property real vy: 0
                            property real chaosAngle: 0
                            property bool placed: false
                            property bool asleep: false
                            property bool inLane: true

                            function wake() {
                                asleep = false;
                            }

                            function resetToLane() {
                                if (canvasArea.width <= 60 || canvasArea.height <= 60) return;
                                x = Math.round(pinballLayer.playW + (pinballLayer.laneW - width) / 2);
                                y = Math.round(pinballLayer.playH - 64);
                                vx = 0;
                                vy = 0;
                                inLane = true;
                                placed = true;
                                asleep = false;
                            }

                            function launchFromPlunger(charge) {
                                if (!inLane) return;
                                const p = Math.max(0.28, Math.min(1.0, charge));
                                vx = 0;
                                vy = -(680 + p * 820);
                                root.ballSaveTimer = 2.4;
                                wake();
                            }
                        }

                        // game over card
                        Rectangle {
                            visible: root.gameOver
                            anchors.centerIn: parent
                            width: 220
                            height: 112
                            radius: Theme.radiusLg
                            color: Theme.cardBg
                            border.color: Theme.primary
                            border.width: 1.5
                            z: 30

                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: 6

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: "game over"
                                    font.family: Theme.fontDisplay
                                    font.variableAxes: Theme.displayAxes
                                    font.pixelSize: Theme.fontSizeMd
                                    font.weight: Theme.fontWeightBold
                                    color: Theme.on_surface
                                }
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: "score " + root.bounceScore + " · best " + root.bestScore
                                    font.family: Theme.fontMono
                                    font.variableAxes: Theme.monoAxes
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.primary
                                }
                                Chip {
                                    Layout.alignment: Qt.AlignHCenter
                                    label: "play again (space)"
                                    active: true
                                    onClicked: root.resetPinball()
                                }
                            }
                        }

                        FrameAnimation {
                            running: root.activeTabOpen && root.activeSandboxMode === "pinball" && !root.gameOver

                            function resolveSegment(cx, cy, r, x1, y1, x2, y2, boostVy) {
                                const sx = x2 - x1;
                                const sy = y2 - y1;
                                const lenSq = sx * sx + sy * sy;
                                if (lenSq < 1) return false;
                                const t = Math.max(0, Math.min(1, ((cx - x1) * sx + (cy - y1) * sy) / lenSq));
                                const px = x1 + t * sx;
                                const py = y1 + t * sy;
                                const dx = cx - px;
                                const dy = cy - py;
                                const dist = Math.hypot(dx, dy);
                                if (dist < r && dist > 0.0001) {
                                    const nx = dx / dist;
                                    const ny = dy / dist;
                                    toyBall.x = px + nx * (r + 0.5) - toyBall.width / 2;
                                    toyBall.y = py + ny * (r + 0.5) - toyBall.height / 2;
                                    const dot = toyBall.vx * nx + toyBall.vy * ny;
                                    if (dot < 0) {
                                        toyBall.vx -= 1.65 * dot * nx;
                                        toyBall.vy -= 1.65 * dot * ny;
                                    }
                                    if (boostVy !== 0) {
                                        const kick = (0.45 + 0.75 * t) * Math.abs(boostVy);
                                        toyBall.vx += nx * kick * 0.45;
                                        toyBall.vy = Math.min(toyBall.vy, -kick);
                                    }
                                    return true;
                                }
                                return false;
                            }

                            onTriggered: {
                                const dt = Math.min(0.035, frameTime);
                                if (dt <= 0 || !toyBall.placed) return;

                                if (root.ballSaveTimer > 0) root.ballSaveTimer = Math.max(0, root.ballSaveTimer - dt);
                                if (pinballLayer.leftFlash > 0) pinballLayer.leftFlash = Math.max(0, pinballLayer.leftFlash - dt * 4);
                                if (pinballLayer.rightFlash > 0) pinballLayer.rightFlash = Math.max(0, pinballLayer.rightFlash - dt * 4);

                                if (root.plungerHeld && toyBall.inLane) {
                                    root.plungerCharge = Math.min(1.0, root.plungerCharge + dt * 1.35);
                                    toyBall.y = Math.round(pinballLayer.playH - 64 + root.plungerCharge * 26);
                                    return;
                                }

                                // update flippers
                                const prevL = pinballLayer.leftAngle;
                                const prevR = pinballLayer.rightAngle;
                                const targetL = root.leftFlipHeld ? -32.0 : 26.0;
                                const targetR = root.rightFlipHeld ? -32.0 : 26.0;
                                const speed = 920.0 * dt;
                                pinballLayer.leftAngle = Math.abs(targetL - prevL) <= speed ? targetL : prevL + Math.sign(targetL - prevL) * speed;
                                pinballLayer.rightAngle = Math.abs(targetR - prevR) <= speed ? targetR : prevR + Math.sign(targetR - prevR) * speed;
                                const lRising = pinballLayer.leftAngle < prevL - 0.5;
                                const rRising = pinballLayer.rightAngle < prevR - 0.5;

                                if (toyBall.inLane && toyBall.vy === 0 && toyBall.vx === 0) return;

                                // gravity
                                const gMag = 740;
                                let gx = 0, gy = 0;
                                if (root.gravityMode === "normal") gy = gMag;
                                else if (root.gravityMode === "reverse") gy = -gMag * 0.6;
                                else if (root.gravityMode === "orbit") {
                                    toyBall.chaosAngle += dt * 4.5;
                                    gx = Math.sin(toyBall.chaosAngle) * 520;
                                    gy = Math.cos(toyBall.chaosAngle * 1.2) * 520;
                                }

                                toyBall.vx += gx * dt;
                                toyBall.vy += gy * dt;
                                const drag = Math.pow(0.996, dt / 0.016);
                                toyBall.vx *= drag;
                                toyBall.vy *= drag;
                                toyBall.x += toyBall.vx * dt;
                                toyBall.y += toyBall.vy * dt;

                                const r = toyBall.width / 2;
                                let bx = toyBall.x + r;
                                let by = toyBall.y + r;

                                // top arch guides ball cleanly left out of launch chute
                                if (toyBall.inLane) {
                                    if (by < 56 && toyBall.vy < 0) {
                                        toyBall.vx -= 680 * dt;
                                    }
                                    if (bx < pinballLayer.playW - r - 6) {
                                        toyBall.inLane = false;
                                    } else {
                                        // keep in lane walls
                                        const laneLeft = pinballLayer.playW + 2;
                                        const laneRight = canvasArea.width - 2;
                                        if (bx - r < laneLeft && by > 62) {
                                            toyBall.x = laneLeft;
                                            toyBall.vx = Math.abs(toyBall.vx) * 0.6;
                                        }
                                        if (bx + r > laneRight) {
                                            toyBall.x = laneRight - toyBall.width;
                                            toyBall.vx = -Math.abs(toyBall.vx) * 0.6;
                                        }
                                        if (by - r < 4) {
                                            toyBall.y = 4;
                                            toyBall.vy = Math.abs(toyBall.vy) * 0.55;
                                            toyBall.vx = Math.min(toyBall.vx, -280);
                                        }
                                        if (by + r > pinballLayer.playH - 64 && toyBall.vy > 0) {
                                            toyBall.resetToLane();
                                        }
                                        return;
                                    }
                                }

                                // main table walls (left, top, one-way right divider wall)
                                if (toyBall.x < 2) {
                                    toyBall.x = 2;
                                    toyBall.vx = Math.abs(toyBall.vx) * 0.78;
                                }
                                if (toyBall.x + toyBall.width > pinballLayer.playW - 2) {
                                    toyBall.x = pinballLayer.playW - 2 - toyBall.width;
                                    toyBall.vx = -Math.abs(toyBall.vx) * 0.78;
                                }
                                if (toyBall.y < 2) {
                                    toyBall.y = 2;
                                    toyBall.vy = Math.abs(toyBall.vy) * 0.78;
                                }

                                bx = toyBall.x + r;
                                by = toyBall.y + r;

                                // side guide rails to flippers
                                resolveSegment(bx, by, r + 2, 6, pinballLayer.flipperY - 52, pinballLayer.leftPivotX - 2, pinballLayer.flipperY, 0);
                                resolveSegment(bx, by, r + 2, pinballLayer.playW - 8, pinballLayer.flipperY - 52, pinballLayer.rightPivotX + 2, pinballLayer.flipperY, 0);

                                // flippers
                                const lRad = pinballLayer.leftAngle * Math.PI / 180;
                                const lTipX = pinballLayer.leftPivotX + Math.cos(lRad) * pinballLayer.flipLen;
                                const lTipY = pinballLayer.flipperY + Math.sin(lRad) * pinballLayer.flipLen;
                                resolveSegment(bx, by, r + 5, pinballLayer.leftPivotX, pinballLayer.flipperY, lTipX, lTipY, lRising ? 740 : 0);

                                const rRad = (180 - pinballLayer.rightAngle) * Math.PI / 180;
                                const rTipX = pinballLayer.rightPivotX + Math.cos(rRad) * pinballLayer.flipLen;
                                const rTipY = pinballLayer.flipperY + Math.sin(rRad) * pinballLayer.flipLen;
                                resolveSegment(bx, by, r + 5, pinballLayer.rightPivotX, pinballLayer.flipperY, rTipX, rTipY, rRising ? 740 : 0);

                                // slingshot kickers
                                if (resolveSegment(bx, by, r + 5, leftKicker.x + 7, leftKicker.y + 4, leftKicker.x + 14, leftKicker.y + 40, 220)) {
                                    pinballLayer.leftFlash = 1.0;
                                    toyBall.vx = Math.max(toyBall.vx, 280);
                                    root.bounceScore += 15 * root.comboMult;
                                }
                                if (resolveSegment(bx, by, r + 5, rightKicker.x + 7, rightKicker.y + 4, rightKicker.x, rightKicker.y + 40, 220)) {
                                    pinballLayer.rightFlash = 1.0;
                                    toyBall.vx = Math.min(toyBall.vx, -280);
                                    root.bounceScore += 15 * root.comboMult;
                                }

                                // top drop targets
                                for (let i = 0; i < dropTargets.count; i++) {
                                    const dtItem = dropTargets.itemAt(i);
                                    if (!dtItem) continue;
                                    const tx = targetRow.x + dtItem.x;
                                    const ty = targetRow.y + dtItem.y;
                                    if (bx + r > tx && bx - r < tx + dtItem.width && by + r > ty && by - r < ty + dtItem.height) {
                                        toyBall.vy = Math.abs(toyBall.vy) + 120;
                                        if ((root.hitTargetsMask & (1 << i)) === 0) {
                                            root.hitTargetsMask = root.hitTargetsMask | (1 << i);
                                            root.bounceScore += 75 * root.comboMult;
                                            if (root.hitTargetsMask === 7) {
                                                root.comboMult = Math.min(5, root.comboMult + 1);
                                                root.bounceScore += 250 * root.comboMult;
                                                targetResetTimer.restart();
                                            }
                                        }
                                    }
                                }

                                // 3 bumpers
                                for (let i = 0; i < bumperRepeater.count; ++i) {
                                    const b = bumperRepeater.itemAt(i);
                                    if (!b) continue;
                                    const cx = b.x + b.width / 2;
                                    const cy = b.y + b.height / 2;
                                    const dist = Math.hypot(bx - cx, by - cy);
                                    const minDist = r + b.width / 2;
                                    if (dist < minDist && dist > 0.001) {
                                        const nx = (bx - cx) / dist;
                                        const ny = (by - cy) / dist;
                                        toyBall.x = cx + nx * (minDist + 1) - r;
                                        toyBall.y = cy + ny * (minDist + 1) - r;
                                        const dot = toyBall.vx * nx + toyBall.vy * ny;
                                        if (dot < 0) {
                                            toyBall.vx -= 1.85 * dot * nx;
                                            toyBall.vy -= 1.85 * dot * ny;
                                        }
                                        toyBall.vx += nx * 160;
                                        toyBall.vy += ny * 160;
                                        b.pulse();
                                        root.bounceScore += b.points;
                                    }
                                }

                                // drain check at bottom
                                if (toyBall.y > pinballLayer.playH + 8) {
                                    if (root.ballSaveTimer > 0) {
                                        toyBall.x = Math.round(pinballLayer.playW / 2 - r);
                                        toyBall.y = Math.round(pinballLayer.flipperY - 24);
                                        toyBall.vx = (Math.random() - 0.5) * 260;
                                        toyBall.vy = -780;
                                    } else if (root.ballsLeft > 1) {
                                        root.ballsLeft -= 1;
                                        root.comboMult = 1;
                                        toyBall.resetToLane();
                                    } else {
                                        root.ballsLeft = 0;
                                        root.gameOver = true;
                                    }
                                }
                            }
                        }
                    }

                    // ==========================================
                    // 2. ACTUAL CARDS MINIGAME & FLICK DECK
                    // ==========================================
                    Item {
                        id: cardsLayer
                        anchors.fill: parent
                        visible: root.activeSandboxMode === "cards"

                        // top HUD
                        RowLayout {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.margins: 8
                            spacing: 8
                            z: 30

                            Rectangle {
                                visible: root.cardsSubMode === "pairs"
                                implicitHeight: 20
                                implicitWidth: cHud.implicitWidth + 12
                                radius: Theme.widgetRadius === 0 ? 0 : Math.round(height / 2)
                                color: root.cardPairs === 4 ? Theme.primary : Theme.primary_container

                                Text {
                                    id: cHud
                                    anchors.centerIn: parent
                                    text: root.cardPairs === 4
                                        ? ("cleared in " + root.cardMoves + " moves!")
                                        : ("pairs " + root.cardPairs + "/4 · moves " + root.cardMoves + (root.cardStreak > 1 ? (" · " + root.cardStreak + "x") : ""))
                                    font.family: Theme.fontMono
                                    font.variableAxes: Theme.monoAxes
                                    font.pixelSize: 9
                                    font.weight: Theme.monoWeightBold
                                    color: root.cardPairs === 4 ? Theme.on_primary : Theme.on_primary_container
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: root.cardsSubMode === "pairs"
                                    ? "flip speed & easing follow Theme.animFast/Normal"
                                    : (root.springMode ? "drag & release for spring overshoot" : "flick cards across the felt")
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.variableAxes: Theme.sansAxes
                                font.pixelSize: 9
                                color: Theme.on_surface_variant
                            }

                            Chip {
                                visible: root.cardsSubMode === "pairs"
                                label: "redeal"
                                active: root.cardPairs === 4
                                onClicked: root.shuffleCardsGame()
                            }
                        }

                        // 2a: Playable 4-pair Matching Cards
                        Item {
                            id: matchGrid
                            visible: root.cardsSubMode === "pairs"
                            anchors.fill: parent
                            anchors.topMargin: 32
                            anchors.bottomMargin: 10
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14

                            readonly property real cellW: Math.max(54, Math.min(86, (width - 36) / 4))
                            readonly property real cellH: Math.max(72, Math.min(116, (height - 18) / 2))
                            readonly property real gridX: Math.max(0, (width - (cellW * 4 + 30)) / 2)
                            readonly property real gridY: Math.max(0, (height - (cellH * 2 + 12)) / 2)

                            transform: Translate { id: gridShake }
                            Connections {
                                target: root
                                function onCardShakeChanged() {
                                    if (root.cardShake) gridShakeAnim.restart();
                                }
                            }
                            SequentialAnimation {
                                id: gridShakeAnim
                                NumberAnimation { target: gridShake; property: "x"; to: 5; duration: 42 }
                                NumberAnimation { target: gridShake; property: "x"; to: -5; duration: 42 }
                                NumberAnimation { target: gridShake; property: "x"; to: 3; duration: 42 }
                                NumberAnimation { target: gridShake; property: "x"; to: 0; duration: 42 }
                            }

                            Repeater {
                                model: root.cardDeck
                                delegate: MatchCard {
                                    required property var modelData
                                    required property int index
                                    cardData: modelData
                                    cardIdx: index
                                    width: matchGrid.cellW
                                    height: matchGrid.cellH
                                    targetX: matchGrid.gridX + (index % 4) * (matchGrid.cellW + 10)
                                    targetY: matchGrid.gridY + Math.floor(index / 4) * (matchGrid.cellH + 12)
                                    onClicked: root.clickMatchCard(index)
                                }
                            }
                        }

                        // 2b: Draggable Physics Suit Deck
                        Item {
                            id: flickDeckLayer
                            anchors.fill: parent
                            visible: root.cardsSubMode === "flick"

                            PhysicsCard { id: dragCard1; slot: 0; rank: "A"; suit: "♠"; title: "entrance"; accentColor: Theme.primary }
                            PhysicsCard { id: dragCard2; slot: 1; rank: "K"; suit: "♥"; title: "spring"; accentColor: Theme.error }
                            PhysicsCard { id: dragCard3; slot: 2; rank: "Q"; suit: "♦"; title: "overshoot"; accentColor: Theme.warn }
                            PhysicsCard { id: dragCard4; slot: 3; rank: "J"; suit: "♣"; title: "momentum"; accentColor: Theme.secondary }
                        }
                    }

                    // ==========================================
                    // 3. DYNAMIC EXPANSION & MORPH LAB
                    // ==========================================
                    Item {
                        id: expandLayer
                        anchors.fill: parent
                        visible: root.activeSandboxMode === "expand"

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 10

                            // HUD bar + Sprint stats
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                ChipGroup {
                                    options: [
                                        { id: "idle", label: "pill" },
                                        { id: "media", label: "media" },
                                        { id: "drawer", label: "drawer" }
                                    ]
                                    current: root.capsuleState
                                    onPicked: key => {
                                        root.capsuleState = key;
                                        root.triggerSprintHit(0);
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    implicitHeight: 20
                                    implicitWidth: sprTxt.implicitWidth + 14
                                    radius: Theme.widgetRadius === 0 ? 0 : Math.round(height / 2)
                                    color: root.sprintActive ? Theme.error_container : Theme.tonalSurface(2)
                                    border.color: (root.sprintActive || Theme.isOutlined) ? (root.sprintActive ? Theme.error : Theme.widgetBorder) : "transparent"
                                    border.width: (root.sprintActive || Theme.isOutlined) ? 1 : 0

                                    Text {
                                        id: sprTxt
                                        anchors.centerIn: parent
                                        text: root.sprintActive
                                            ? ("hits " + root.sprintHits + " · " + root.sprintSecsLeft + "s left")
                                            : ("sprint best: " + root.sprintBest)
                                        font.family: Theme.fontMono
                                        font.variableAxes: Theme.monoAxes
                                        font.pixelSize: 9
                                        font.weight: Theme.monoWeightBold
                                        color: root.sprintActive ? Theme.on_error_container : Theme.on_surface_variant
                                    }
                                }
                            }

                            // Top stage: Dynamic Island Capsule Morph
                            Item {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 96

                                Rectangle {
                                    id: morphCapsule
                                    anchors.centerIn: parent
                                    readonly property bool isTarget: root.sprintActive && root.sprintTarget === 0
                                    width: {
                                        if (root.capsuleState === "idle") return Math.min(parent.width, 152);
                                        if (root.capsuleState === "media") return Math.min(parent.width, 286);
                                        return Math.min(parent.width, 356);
                                    }
                                    height: {
                                        if (root.capsuleState === "idle") return 34;
                                        if (root.capsuleState === "media") return 54;
                                        return 90;
                                    }
                                    radius: Theme.widgetRadius === 0
                                        ? 0
                                        : (root.capsuleState === "drawer" ? Math.min(Theme.radiusLg, Math.round(height / 2)) : Math.round(height / 2))
                                    color: isTarget ? Theme.primary_container : Theme.tonalSurface(2)
                                    border.color: isTarget ? Theme.primary : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
                                    border.width: isTarget ? 2 : (Theme.isOutlined ? 1 : 0)
                                    clip: true

                                    Behavior on width { NumberAnimation { duration: Theme.spatialDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialDefault } }
                                    Behavior on height { NumberAnimation { duration: Theme.spatialDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialDefault } }
                                    Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.margins: root.capsuleState === "idle" ? 8 : 12
                                        spacing: 10

                                        Rectangle {
                                            Layout.preferredWidth: root.capsuleState === "drawer" ? 44 : 20
                                            Layout.preferredHeight: root.capsuleState === "drawer" ? 44 : 20
                                            Layout.alignment: Qt.AlignVCenter
                                            radius: root.capsuleState === "drawer" ? Theme.radiusMd : 10
                                            color: Theme.primary
                                            Behavior on Layout.preferredWidth { NumberAnimation { duration: Theme.animNormal; easing.type: Theme.animEasing } }
                                            Behavior on Layout.preferredHeight { NumberAnimation { duration: Theme.animNormal; easing.type: Theme.animEasing } }

                                            Text {
                                                anchors.centerIn: parent
                                                text: root.capsuleState === "drawer" ? Theme.iconEqualizer : Theme.iconMusic
                                                font.family: Theme.fontIcon
                                                font.variableAxes: Theme.iconAxes
                                                font.pixelSize: root.capsuleState === "drawer" ? 18 : 11
                                                color: Theme.on_primary
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            Layout.alignment: Qt.AlignVCenter
                                            spacing: 2

                                            Text {
                                                text: root.capsuleState === "idle"
                                                    ? "dynamic pill"
                                                    : (root.capsuleState === "media" ? "live capsule morph" : "expanded drawer state")
                                                font.family: Theme.fontDisplay
                                                font.variableAxes: Theme.displayAxes
                                                font.pixelSize: Theme.fontSizeXs
                                                font.weight: Theme.fontWeightBold
                                                color: Theme.on_surface
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }

                                            Text {
                                                visible: root.capsuleState !== "idle"
                                                text: root.capsuleState === "media"
                                                    ? (Theme.animCurve + " · " + Theme.animNormal + "ms resize")
                                                    : "tests height + radius + child reflow together"
                                                font.family: Theme.fontMono
                                                font.variableAxes: Theme.monoAxes
                                                font.pixelSize: 9
                                                color: Theme.textSecondary
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }

                                            Row {
                                                visible: root.capsuleState === "drawer"
                                                spacing: 6
                                                Layout.topMargin: 2

                                                Rectangle {
                                                    width: 72; height: 20; radius: Theme.widgetRadius === 0 ? 0 : 10
                                                    color: Theme.primary_container
                                                    Text { anchors.centerIn: parent; text: "fast " + Theme.animFast + "ms"; font.family: Theme.fontMono; font.pixelSize: 8; color: Theme.on_primary_container }
                                                }
                                                Rectangle {
                                                    width: 72; height: 20; radius: Theme.widgetRadius === 0 ? 0 : 10
                                                    color: Theme.secondary_container
                                                    Text { anchors.centerIn: parent; text: "slow " + Theme.animSlow + "ms"; font.family: Theme.fontMono; font.pixelSize: 8; color: Theme.on_secondary_container }
                                                }
                                            }
                                        }

                                        // equalizer bars shown in media state
                                        Row {
                                            visible: root.capsuleState === "media"
                                            spacing: 3
                                            Layout.alignment: Qt.AlignVCenter
                                            Repeater {
                                                model: 4
                                                delegate: Rectangle {
                                                    required property int index
                                                    width: 3
                                                    height: 8 + ((index % 2 === 0 ? 12 : 6))
                                                    radius: 1.5
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    color: Theme.primary
                                                }
                                            }
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            const order = ["idle", "media", "drawer"];
                                            root.capsuleState = order[(order.indexOf(root.capsuleState) + 1) % order.length];
                                            root.triggerSprintHit(0);
                                        }
                                    }
                                }
                            }

                            // Bottom stage: Expanding Bento Accordion Tiles
                            Row {
                                id: bentoRow
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 8

                                readonly property real totalAvail: Math.max(120, bentoRow.width - (spacing * 2))

                                Repeater {
                                    model: [
                                        { idx: 0, title: "expand left", sub: "leading flex expansion", badge: "card 1", icon: Theme.iconWorkspaces },
                                        { idx: 1, title: "expand center", sub: "dual sibling squeeze test", badge: "card 2", icon: Theme.iconSliders },
                                        { idx: 2, title: "expand right", sub: "trailing flex & elide check", badge: "card 3", icon: Theme.iconSparkles }
                                    ]
                                    delegate: Rectangle {
                                        id: bentoTile
                                        required property var modelData
                                        readonly property bool isExp: root.expandedCardIdx === modelData.idx
                                        readonly property bool isTarget: root.sprintActive && root.sprintTarget === (modelData.idx + 1)

                                        width: isExp ? Math.round(bentoRow.totalAvail * 0.54) : Math.round(bentoRow.totalAvail * 0.23)
                                        height: bentoRow.height
                                        radius: Theme.widgetRadius === 0 ? 0 : (isExp ? Theme.radiusLg : Theme.radiusSm)
                                        color: isTarget
                                            ? Theme.error_container
                                            : (isExp ? Theme.primary_container : Theme.tonalSurface(2))
                                        border.color: isTarget
                                            ? Theme.error
                                            : (isExp ? Theme.alpha(Theme.primary, Theme.isOutlined ? 1.0 : 0.6) : (Theme.isOutlined ? Theme.widgetBorder : "transparent"))
                                        border.width: (isTarget || isExp || Theme.isOutlined) ? ((isTarget || isExp) ? 1.5 : 1) : 0
                                        clip: true

                                        Behavior on width { NumberAnimation { duration: Theme.spatialDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialDefault } }
                                        Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                                        Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                                        Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                                        ColumnLayout {
                                            anchors.centerIn: parent
                                            width: Math.max(20, bentoTile.width - 16)
                                            spacing: 4

                                            Text {
                                                Layout.alignment: Qt.AlignHCenter
                                                horizontalAlignment: Text.AlignHCenter
                                                verticalAlignment: Text.AlignVCenter
                                                text: isTarget ? Theme.iconFlame : modelData.icon
                                                font.family: Theme.fontIcon
                                                font.variableAxes: Theme.iconAxes
                                                font.pixelSize: isExp ? 20 : 15
                                                color: isTarget ? Theme.error : (isExp ? Theme.primary : Theme.on_surface_variant)
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                horizontalAlignment: Text.AlignHCenter
                                                text: modelData.badge
                                                font.family: Theme.fontDisplay
                                                font.variableAxes: Theme.displayAxes
                                                font.pixelSize: Theme.fontSizeXs
                                                font.weight: Theme.fontWeightBold
                                                color: isExp ? Theme.on_surface : Theme.textSecondary
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                visible: bentoTile.width > 120
                                                opacity: isExp ? 1.0 : 0.0
                                                Layout.fillWidth: true
                                                horizontalAlignment: Text.AlignHCenter
                                                text: modelData.sub
                                                font.family: Theme.fontFamily
                                                font.variableAxes: Theme.sansAxes
                                                font.pixelSize: 9
                                                color: Theme.textSecondary
                                                elide: Text.ElideRight
                                                Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
                                            }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                root.expandedCardIdx = modelData.idx;
                                                root.triggerSprintHit(modelData.idx + 1);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
