import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import org.kde.layershell 1.0 as LayerShell
import "views" as Views

// A score bar stuck to one screen edge. Horizontal on the top or bottom
// edge, vertical on the left or right edge. Everything else (Gamecenter,
// player cards, standings, settings…) opens in pop-ups next to the bar.
Window {
    id: root
    Binding { target: Views.Theme; property: "logoBase"; value: nhlEngine.logoDirectory }
    Binding { target: Views.Theme; property: "logoRevision"; value: nhlEngine.logoRevision }
    Binding { target: Views.Theme; property: "logosReady"; value: nhlEngine.logosReady }

    // ── Geometry ──────────────────────────────────────────────────────────
    readonly property string edge: nhlEngine.ribbonEdge
    readonly property bool horizontal: edge === "top" || edge === "bottom"
    readonly property int thickness: nhlEngine.ribbonThickness
    readonly property bool fullLength: nhlEngine.ribbonLength >= 100
    readonly property var desktopScreens: Qt.application.screens
    readonly property var targetScreen: {
        for (let i = 0; i < desktopScreens.length; ++i)
            if (desktopScreens[i].name === nhlEngine.screenName) return desktopScreens[i]
        return desktopScreens.length ? desktopScreens[0] : null
    }
    readonly property int screenWidth: targetScreen ? targetScreen.width : 1920
    readonly property int screenHeight: targetScreen ? targetScreen.height : 1080
    // Length of the screen edge the bar runs along, and of the bar itself.
    readonly property int edgeLength: horizontal ? screenWidth : screenHeight
    readonly property int barLength: Math.round(edgeLength * nhlEngine.ribbonLength / 100)
    // Where the bar starts along its edge, used to keep pop-ups on screen.
    readonly property int barOffset: fullLength || nhlEngine.ribbonAlign === "start" ? 0
                                   : nhlEngine.ribbonAlign === "end" ? edgeLength - barLength
                                   : Math.round((edgeLength - barLength) / 2)

    // Top-left corner of the bar on its screen.
    readonly property int originX: horizontal ? barOffset : (edge === "left" ? 0 : screenWidth - thickness)
    readonly property int originY: horizontal ? (edge === "top" ? 0 : screenHeight - thickness) : barOffset

    // ‹ › ☰ : stacked in a horizontal bar, side by side in a vertical one,
    // unless the bar is too thin for that.
    readonly property bool buttonsStacked: horizontal ? thickness >= 54 : thickness < 54
    readonly property int buttonSide: buttonsStacked === horizontal
                                      ? Math.max(14, Math.min(28, Math.floor((thickness - 12) / 3)))
                                      : Math.max(14, Math.min(28, thickness - 8))

    width: horizontal ? barLength : thickness
    height: horizontal ? thickness : barLength
    color: "transparent"
    title: "NHL Scores"

    // Size classes of the bar content.
    readonly property bool singleLine: horizontal && thickness < 56      // one line per game
    readonly property bool narrow: !horizontal && thickness < 64         // logos stacked
    readonly property bool showCodes: horizontal || thickness >= 96

    // Bar colours follow the theme and the look chosen in the settings.
    readonly property bool dark: Views.Theme.dark
    Views.BarStyle { id: barStyle; name: nhlEngine.ribbonStyle; dark: root.dark }
    readonly property bool styled: barStyle.styled
    readonly property color barBg: barStyle.colors.bg
    readonly property color barText: barStyle.colors.text
    readonly property color barSecondary: barStyle.colors.secondary
    readonly property color barMuted: barStyle.colors.muted
    readonly property color barHover: barStyle.colors.hover
    readonly property color barLine: barStyle.colors.line
    readonly property color barFlash: dark ? "#3a2f10" : "#ffe9a8"
    // Games with a favourite team stand out from the others.
    readonly property color favoriteBg: barStyle.colors.favorite
    readonly property color favoriteHover: barStyle.colors.favoriteHover
    function gameBackground(game, hovered, flash) {
        if (flash) return barFlash
        if (game.favorite) return hovered ? favoriteHover : favoriteBg
        return hovered ? barHover : "transparent"
    }

    // Scores of games in progress stand out from the team names.
    readonly property color liveScoreColor: styled ? barText : nhlEngine.liveColor
    property int blinkingGameId: 0
    property bool blinkOn: false
    readonly property real popupScale: nhlEngine.popupInfoScale / 85.0
    // Position along the bar (window coordinates) the next pop-up is centred on.
    property real popupAnchor: barLength / 2

    Binding { target: Views.Theme; property: "dark"; value: nhlEngine.themeMode !== "light" }
    Binding { target: Views.Theme; property: "scoreFont"; value: nhlEngine.scoreFontFamily }
    Binding { target: Views.Theme; property: "scale"; value: nhlEngine.desktopFontSize / 12.0 }

    palette.window: Views.Theme.surface
    palette.windowText: Views.Theme.text
    palette.base: Views.Theme.surfaceAlt
    palette.alternateBase: Views.Theme.surface
    palette.text: Views.Theme.text
    palette.button: Views.Theme.surfaceAlt
    palette.buttonText: Views.Theme.text
    palette.highlight: Views.Theme.dark ? "#3a3a40" : "#1f1f22"
    palette.highlightedText: "#ffffff"
    palette.placeholderText: Views.Theme.textMuted
    palette.mid: Views.Theme.line
    palette.dark: Views.Theme.lineStrong
    palette.light: Views.Theme.surfaceHover
    palette.toolTipBase: Views.Theme.surface
    palette.toolTipText: Views.Theme.text

    // ── Layer shell ───────────────────────────────────────────────────────
    // Reserved space: the bar sits above application windows, and maximised
    // or tiled windows stay out of it. Otherwise it lives under them, like a
    // desktop widget.
    readonly property bool reserveSpace: nhlEngine.ribbonReserveSpace
    LayerShell.Window.layer: reserveSpace ? LayerShell.Window.LayerTop : LayerShell.Window.LayerBottom
    // A native QScreen supplied by app.py (QQuickScreenInfo cannot be assigned).
    LayerShell.Window.screen: targetQScreen
    LayerShell.Window.wantsToBeOnActiveScreen: false
    // Always anchored to its edge and to both ends of it, then placed along
    // the edge with margins: compositors only honour an exclusive zone for a
    // surface anchored like that (not for one anchored in a corner).
    LayerShell.Window.anchors: {
        const side = edge === "top" ? LayerShell.Window.AnchorTop
                   : edge === "bottom" ? LayerShell.Window.AnchorBottom
                   : edge === "left" ? LayerShell.Window.AnchorLeft : LayerShell.Window.AnchorRight
        return side | (horizontal ? LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
                                  : LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom)
    }
    readonly property int marginBefore: barOffset
    readonly property int marginAfter: Math.max(0, edgeLength - barLength - barOffset)
    LayerShell.Window.margins: horizontal
        ? ({left: marginBefore, right: marginAfter, top: 0, bottom: 0})
        : ({left: 0, right: 0, top: marginBefore, bottom: marginAfter})
    LayerShell.Window.exclusionZone: reserveSpace ? thickness : 0
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityOnDemand

    // ── Entry points (also used by the offscreen test harness) ───────────
    function anchorOn(item) {
        if (!item) return
        const point = item.mapToItem(root.contentItem, item.width / 2, item.height / 2)
        root.popupAnchor = horizontal ? point.x : point.y
    }
    function openGameDetail(gameId) {
        if (!gameId) return
        nhlEngine.openGame(Number(gameId))
        gameDetailPopup.open()
    }
    function openPlayerCard(playerId) {
        if (!playerId) return
        nhlEngine.openPlayer(Number(playerId))
        playerPopup.open()
    }
    function openTeamPage(code) {
        if (!code) return
        nhlEngine.openTeam(code)
        gameDetailPopup.close()
        playerPopup.close()
        showPage("teams")
    }
    // ☰ toggles the menu. A press outside the open menu already closes it,
    // so ignore the tap that follows that press.
    function toggleMenu() {
        if (hubPopup.visible) hubPopup.closeMenu()
        else if (Date.now() - hubPopup.closedAt > 300) showPage(hubPopup.page)
    }
    function showPage(id) {
        hubPopup.page = id
        if (id === "playoffs") nhlEngine.loadPlayoffs()
        if (!hubPopup.visible) hubPopup.openMenu()
    }

    // Pop-up placement: beside the bar, centred on the clicked item and
    // kept inside the screen.
    readonly property int popupGap: 6
    readonly property int popupMargin: 8
    function popupMaxWidth() { return horizontal ? screenWidth - 2 * popupMargin : screenWidth - thickness - popupGap - popupMargin }
    function popupMaxHeight() { return horizontal ? screenHeight - thickness - popupGap - popupMargin : screenHeight - 2 * popupMargin }
    function popupX(w) {
        if (!horizontal) return edge === "left" ? width + popupGap : -w - popupGap
        const lowest = -barOffset + popupMargin
        const highest = screenWidth - barOffset - w - popupMargin
        return Math.round(Math.max(lowest, Math.min(highest, popupAnchor - w / 2)))
    }
    function popupY(h) {
        if (horizontal) return edge === "top" ? height + popupGap : -h - popupGap
        const lowest = -barOffset + popupMargin
        const highest = screenHeight - barOffset - h - popupMargin
        return Math.round(Math.max(lowest, Math.min(highest, popupAnchor - h / 2)))
    }

    Connections {
        target: nhlEngine
        function onGoalScored(gameId, teamCode, opponentCode, teamScore, opponentScore, scorer) {
            goalBanner.show(teamCode, opponentCode, teamScore, opponentScore, scorer)
            if (nhlEngine.blinkDuration <= 0) return
            root.blinkingGameId = gameId
            root.blinkOn = true
            blinkStop.restart()
        }
    }
    Timer { interval: 420; repeat: true; running: root.blinkingGameId !== 0; onTriggered: root.blinkOn = !root.blinkOn }
    Timer { id: blinkStop; interval: Math.max(1, nhlEngine.blinkDuration) * 1000; onTriggered: { root.blinkingGameId = 0; root.blinkOn = false } }

    // ── Small building blocks ────────────────────────────────────────────
    component BarButton: Rectangle {
        id: barButton
        property string glyph: ""
        property string tip: ""
        property color glyphColor: root.barText
        property color hoverColor: root.barHover
        property bool spinning: false
        property int side: root.buttonSide
        signal clicked()
        width: side; height: side
        radius: side / 2
        color: buttonHover.hovered ? barButton.hoverColor : "transparent"
        Text {
            anchors.centerIn: parent
            text: barButton.glyph
            color: barButton.glyphColor
            font.pixelSize: Math.round(barButton.side * (barButton.glyph === "‹" || barButton.glyph === "›" ? 0.8 : 0.58))
            font.weight: Font.Bold
            RotationAnimation on rotation { running: barButton.spinning; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
        }
        HoverHandler { id: buttonHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: { root.anchorOn(barButton); barButton.clicked() } }
        ToolTip.visible: buttonHover.hovered && tip !== ""
        ToolTip.text: tip
        ToolTip.delay: 600
    }

    // The only buttons of the bar; refresh, settings and quit live in the menu.
    component BarButtons: Grid {
        columns: root.buttonsStacked ? 1 : 3
        spacing: 2
        BarButton { glyph: "‹"; glyphColor: barStyle.colors.arrow; tip: qsTr("Jour précédent"); onClicked: nhlEngine.previousDay() }
        BarButton { glyph: "›"; glyphColor: barStyle.colors.arrow; tip: qsTr("Jour suivant"); onClicked: nhlEngine.nextDay() }
        BarButton { glyph: "☰"; tip: qsTr("Menu : classement, statistiques, équipes, réglages…"); onClicked: root.toggleMenu() }
    }

    function isFinal(state) { return ["FINAL", "OFF", "OVER", "OFFICIAL"].indexOf(String(state || "")) >= 0 }
    function statusOf(game, short) {
        if (game.live) {
            if (game.intermission) {
                const left = Views.Theme.countdown(game.intermissionEnd)
                if (short) return left || qsTr("ENT.")
                return qsTr("ENTRACTE") + (left ? " " + left : "")
            }
            const period = String(game.periodText || "")
            return short ? (period.split(" ")[0] || qsTr("DIRECT")) : (period || qsTr("EN DIRECT"))
        }
        if (isFinal(game.gameState)) return short ? qsTr("F", "final abrégé") : qsTr("FINAL") + (game.periodText ? "/" + game.periodText : "")
        if (!nhlEngine.showUpcomingTime) return short ? "—" : qsTr("À VENIR")
        return nhlEngine.dateMode === "home" ? game.homeTime : game.localTime
    }
    // Whistle while the clock is stopped: original look here, NHL.com look in
    // StyledGame and, for the thin bars, here too.
    function whistleFor(game) { return !!game.clockStopped && (!styled || barStyle.name === "nhl") }
    function statusColor(game) {
        // The other looks come with their own colours.
        if (styled) return game.live ? barStyle.colors.live : isFinal(game.gameState) ? barSecondary : barMuted
        if (game.live) return nhlEngine.liveColor
        if (isFinal(game.gameState)) return nhlEngine.finalColor || barSecondary
        return nhlEngine.upcomingColor || barMuted
    }

    // ── The bar ───────────────────────────────────────────────────────────
    Rectangle {
        id: bar
        anchors.fill: parent
        radius: root.fullLength || root.styled ? 0 : 8
        color: root.barBg
        border.color: root.fullLength ? "transparent" : root.barLine

        // Horizontal bar ------------------------------------------------
        RowLayout {
            visible: root.horizontal
            anchors.fill: parent
            // The styled blocks run up to the edges of the bar.
            readonly property bool flush: root.styled && !root.singleLine
            anchors.margins: flush && !root.fullLength ? 1 : 0
            anchors.leftMargin: flush ? anchors.margins : 8; anchors.rightMargin: 8
            spacing: flush ? 0 : 6

            // Date block: tap to come back to today.
            Item {
                id: dateBlock
                Layout.fillHeight: true
                Layout.preferredWidth: root.singleLine ? dateLine.implicitWidth + logoSmall.width + 6 : styledDate.active ? styledDate.implicitWidth : 92
                Row {
                    visible: root.singleLine
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    Views.TeamLogo { id: logoSmall; code: "NHL"; onDark: root.dark; size: Math.max(16, root.thickness - 8) }
                    Text {
                        id: dateLine
                        anchors.verticalCenter: parent.verticalCenter
                        text: Qt.locale().toString(new Date(nhlEngine.selectedDate + "T12:00:00"), qsTr("d MMM")).replace(/\./g, "").toUpperCase()
                              + (nhlEngine.liveCount ? "  ● " + nhlEngine.liveCount : "")
                        color: nhlEngine.liveCount ? Views.Theme.live : root.barText
                        font.pixelSize: Math.max(9, Math.min(13, root.thickness * 0.42)); font.weight: Font.Black
                    }
                }
                Loader {
                    id: styledDate
                    anchors.fill: parent
                    active: root.styled && !root.singleLine
                    sourceComponent: Views.StyledDate {
                        look: barStyle
                        day: new Date(nhlEngine.selectedDate + "T12:00:00")
                        note: nhlEngine.offline ? qsTr("HORS LIGNE")
                        : nhlEngine.liveCount ? qsTr("%1 EN DIRECT").arg(nhlEngine.liveCount)
                        : (nhlEngine.gameCount === 1 ? qsTr("%1 MATCH") : qsTr("%1 MATCHS")).arg(nhlEngine.gameCount)
                        noteColor: nhlEngine.offline ? Views.Theme.warning : barStyle.name === "rds" ? "#c9cbcf" : nhlEngine.liveCount ? Views.Theme.live : root.barMuted
                    }
                }
                ColumnLayout {
                    visible: !root.singleLine && !root.styled
                    anchors.centerIn: parent
                    spacing: 0
                    Views.TeamLogo { Layout.alignment: Qt.AlignHCenter; code: "NHL"; onDark: root.dark; size: Math.min(34, root.thickness * 0.38) }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: Qt.locale().toString(new Date(nhlEngine.selectedDate + "T12:00:00"), qsTr("ddd d MMM")).replace(/\./g, "").toUpperCase()
                        color: root.barText; font.pixelSize: 9; font.weight: Font.Black
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: nhlEngine.offline ? qsTr("HORS LIGNE")
                            : nhlEngine.liveCount ? qsTr("%1 EN DIRECT").arg(nhlEngine.liveCount)
                            : (nhlEngine.gameCount === 1 ? qsTr("%1 MATCH") : qsTr("%1 MATCHS")).arg(nhlEngine.gameCount)
                        color: nhlEngine.offline ? Views.Theme.warning : nhlEngine.liveCount ? Views.Theme.live : root.barMuted
                        font.pixelSize: 8; font.weight: Font.Black
                    }
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: nhlEngine.today() }
            }

            ListView {
                id: hGames
                Layout.fillWidth: true; Layout.fillHeight: true
                orientation: ListView.Horizontal
                clip: true; model: nhlEngine.games
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded; visible: !root.singleLine }
                delegate: Rectangle {
                    id: hGame
                    required property var model
                    readonly property bool hasScore: model.live || root.isFinal(model.gameState)
                    readonly property bool flash: Number(model.gameId) === root.blinkingGameId && root.blinkOn
                    width: nhlEngine.ribbonGameWidth
                    height: hGames.height
                    readonly property bool styledCell: root.styled && !root.singleLine
                    clip: true
                    color: root.gameBackground(model, hGameHover.hovered, flash)
                    Loader {
                        anchors.fill: parent
                        active: hGame.styledCell
                        sourceComponent: Views.StyledGame {
                            game: hGame.model; look: barStyle
                            finished: root.isFinal(hGame.model.gameState)
                            statusLabel: root.statusOf(hGame.model, false)
                            showLogos: nhlEngine.showLogos; showCodes: root.showCodes
                            hovered: hGameHover.hovered; flash: hGame.flash; flashColor: root.barFlash
                        }
                    }
                    Rectangle { visible: !hGame.styledCell; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; height: parent.height * 0.6; width: 1; color: root.barLine }

                    // One line: AWAY 2  HOME 3  status
                    Row {
                        id: lineRow
                        visible: root.singleLine
                        anchors.left: parent.left; anchors.leftMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 5
                        readonly property int font: Math.max(10, Math.min(14, root.thickness * 0.45))
                        readonly property int logo: Math.max(14, Math.min(22, root.thickness - 8))
                        Repeater {
                            model: [
                                {code: hGame.model.awayCode, score: hGame.model.awayScore, other: hGame.model.homeScore},
                                {code: hGame.model.homeCode, score: hGame.model.homeScore, other: hGame.model.awayScore}
                            ]
                            delegate: Row {
                                required property var modelData
                                required property int index
                                readonly property bool loser: root.isFinal(hGame.model.gameState) && modelData.score < modelData.other
                                spacing: 4
                                Item { width: index === 1 ? 4 : 0; height: 1 }
                                Views.TeamLogo { anchors.verticalCenter: parent.verticalCenter; code: modelData.code || ""; onDark: root.dark; size: lineRow.logo; badge: !nhlEngine.showLogos }
                                Text { anchors.verticalCenter: parent.verticalCenter; text: modelData.code || ""; color: parent.loser ? root.barMuted : root.barText; font.pixelSize: lineRow.font; font.weight: Font.Black }
                                Text { anchors.verticalCenter: parent.verticalCenter; visible: hGame.hasScore; text: String(modelData.score); color: hGame.model.live ? root.liveScoreColor : parent.loser ? root.barMuted : root.barText; font.pixelSize: lineRow.font + 1; font.weight: Font.Black; font.family: Views.Theme.scoreFont }
                            }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.statusOf(hGame.model, false)
                            color: root.statusColor(hGame.model)
                            font.pixelSize: Math.max(8, lineRow.font - 3); font.weight: Font.Black
                            rightPadding: root.whistleFor(hGame.model) ? 18 : 0
                            Views.Whistle { visible: root.whistleFor(hGame.model); size: 8; color: parent.color; x: parent.contentWidth + 4; anchors.verticalCenter: parent.verticalCenter }
                        }
                    }

                    // Two rows with a status line above.
                    ColumnLayout {
                        visible: !root.singleLine && !hGame.styledCell
                        anchors.fill: parent
                        anchors.leftMargin: 10; anchors.rightMargin: 12; anchors.topMargin: 6; anchors.bottomMargin: 6
                        spacing: 1
                        Text {
                            Layout.fillWidth: true
                            text: root.statusOf(hGame.model, false)
                            color: root.statusColor(hGame.model)
                            font.pixelSize: 9; font.weight: Font.Black; elide: Text.ElideRight
                            // Room kept for the whistle, so that it is never cut off.
                            rightPadding: root.whistleFor(hGame.model) ? 20 : 0
                            Views.Whistle { visible: root.whistleFor(hGame.model); size: 9; color: parent.color; x: parent.contentWidth + 5; anchors.verticalCenter: parent.verticalCenter }
                        }
                        Repeater {
                            model: [
                                {code: hGame.model.awayCode, score: hGame.model.awayScore, other: hGame.model.homeScore},
                                {code: hGame.model.homeCode, score: hGame.model.homeScore, other: hGame.model.awayScore}
                            ]
                            delegate: RowLayout {
                                required property var modelData
                                readonly property bool loser: root.isFinal(hGame.model.gameState) && modelData.score < modelData.other
                                Layout.fillWidth: true; Layout.fillHeight: true
                                spacing: 6
                                Views.TeamLogo { code: modelData.code || ""; onDark: root.dark; badge: !nhlEngine.showLogos; size: Math.max(16, Math.min(26, root.thickness * 0.24)) }
                                Text { Layout.fillWidth: true; text: modelData.code || ""; color: parent.loser ? root.barMuted : root.barText; font.pixelSize: Math.max(11, Math.min(15, root.thickness * 0.12)); font.weight: Font.Black }
                                Text { visible: hGame.hasScore; text: String(modelData.score); color: hGame.model.live ? root.liveScoreColor : parent.loser ? root.barMuted : root.barText; font.pixelSize: Math.max(12, Math.min(17, root.thickness * 0.14)); font.weight: Font.Black; font.family: Views.Theme.scoreFont }
                            }
                        }
                    }
                    // Separator between the styled games (RDS spaces its cards instead).
                    Rectangle { visible: hGame.styledCell && barStyle.name !== "rds"; anchors.right: parent.right; width: 1; height: parent.height; color: root.barLine }
                    HoverHandler { id: hGameHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: { root.anchorOn(hGame); root.openGameDetail(Number(hGame.model.gameId)) } }
                }
                Text {
                    anchors.centerIn: parent; visible: hGames.count === 0
                    text: nhlEngine.loading ? qsTr("Chargement des matchs…") : qsTr("Aucun match à cette date")
                    color: root.barMuted; font.pixelSize: root.singleLine ? 9 : 10; font.weight: Font.Bold
                }
            }

            BarButtons { Layout.alignment: Qt.AlignVCenter }
        }

        // Vertical bar --------------------------------------------------
        ColumnLayout {
            visible: !root.horizontal
            anchors.fill: parent
            anchors.topMargin: 8; anchors.bottomMargin: 8
            spacing: 6

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: vDate.implicitHeight
                ColumnLayout {
                    id: vDate
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 0
                    Views.TeamLogo { Layout.alignment: Qt.AlignHCenter; code: "NHL"; onDark: root.dark; size: Math.max(18, Math.min(34, root.thickness - 10)) }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        horizontalAlignment: Text.AlignHCenter
                        text: {
                            const day = new Date(nhlEngine.selectedDate + "T12:00:00")
                            return root.narrow ? Qt.locale().toString(day, "d") + "\n" + Qt.locale().toString(day, qsTr("MMM")).replace(/\./g, "").toUpperCase()
                                               : Qt.locale().toString(day, qsTr("ddd d MMM")).replace(/\./g, "").toUpperCase()
                        }
                        color: root.barText; font.pixelSize: root.narrow ? 8 : 9; font.weight: Font.Black
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        visible: nhlEngine.liveCount > 0 || nhlEngine.offline
                        text: nhlEngine.offline ? (root.narrow ? "⚠" : qsTr("HORS LIGNE")) : (root.narrow ? "● " + nhlEngine.liveCount : qsTr("%1 EN DIRECT").arg(nhlEngine.liveCount))
                        color: nhlEngine.offline ? Views.Theme.warning : Views.Theme.live
                        font.pixelSize: 8; font.weight: Font.Black
                    }
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: nhlEngine.today() }
            }

            ListView {
                id: vGames
                Layout.fillWidth: true; Layout.fillHeight: true
                clip: true; model: nhlEngine.games
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; visible: !root.narrow }
                delegate: Rectangle {
                    id: vGame
                    required property var model
                    readonly property bool hasScore: model.live || root.isFinal(model.gameState)
                    readonly property bool flash: Number(model.gameId) === root.blinkingGameId && root.blinkOn
                    width: vGames.width
                    height: nhlEngine.ribbonGameHeight
                    readonly property bool styledCell: root.styled && !root.narrow
                    clip: true
                    color: root.gameBackground(model, vGameHover.hovered, flash)
                    Loader {
                        anchors.fill: parent
                        active: vGame.styledCell
                        sourceComponent: Views.StyledGame {
                            game: vGame.model; look: barStyle
                            finished: root.isFinal(vGame.model.gameState)
                            statusLabel: root.statusOf(vGame.model, false)
                            showLogos: nhlEngine.showLogos; showCodes: root.showCodes
                            hovered: vGameHover.hovered; flash: vGame.flash; flashColor: root.barFlash
                        }
                    }
                    Rectangle { visible: !vGame.styledCell; anchors.bottom: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter; width: parent.width * 0.7; height: 1; color: root.barLine }
                    ColumnLayout {
                        id: vColumn
                        visible: !vGame.styledCell
                        anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: root.narrow ? 1 : 8; anchors.rightMargin: root.narrow ? 1 : 8
                        spacing: root.narrow ? 1 : 2
                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: root.narrow ? Text.AlignHCenter : Text.AlignLeft
                            text: root.statusOf(vGame.model, root.narrow)
                            color: root.statusColor(vGame.model)
                            font.pixelSize: root.narrow ? 7 : 9; font.weight: Font.Black; elide: Text.ElideRight
                            rightPadding: root.whistleFor(vGame.model) && !root.narrow ? 20 : 0
                            Views.Whistle { visible: root.whistleFor(vGame.model); size: root.narrow ? 6 : 9; color: parent.color; x: root.narrow ? (parent.width + parent.contentWidth) / 2 + 2 : parent.contentWidth + 5; anchors.verticalCenter: parent.verticalCenter }
                        }
                        Repeater {
                            model: [
                                {code: vGame.model.awayCode, score: vGame.model.awayScore, other: vGame.model.homeScore},
                                {code: vGame.model.homeCode, score: vGame.model.homeScore, other: vGame.model.awayScore}
                            ]
                            delegate: GridLayout {
                                required property var modelData
                                readonly property bool loser: root.isFinal(vGame.model.gameState) && modelData.score < modelData.other
                                Layout.fillWidth: true
                                // Narrow: logo above score. Otherwise: logo, code, score on one row.
                                columns: root.narrow ? 1 : 3
                                rowSpacing: 0; columnSpacing: 6
                                Views.TeamLogo {
                                    Layout.alignment: root.narrow ? Qt.AlignHCenter : Qt.AlignVCenter
                                    code: modelData.code || ""; onDark: root.dark; badge: !nhlEngine.showLogos
                                    size: root.narrow
                                          // status, two scores and spacing take about 48 px of the game height
                                          ? Math.max(10, Math.min(22, root.thickness - 6, Math.floor((nhlEngine.ribbonGameHeight - 48) / 2)))
                                          : Math.max(12, Math.min(26, root.thickness * (root.showCodes ? 0.22 : 0.32), Math.floor((nhlEngine.ribbonGameHeight - 26) / 2)))
                                }
                                Text {
                                    visible: root.showCodes
                                    Layout.fillWidth: true
                                    text: modelData.code || ""
                                    color: parent.loser ? root.barMuted : root.barText
                                    font.pixelSize: 13; font.weight: Font.Black
                                }
                                Item { visible: !root.narrow && !root.showCodes; Layout.fillWidth: true; implicitHeight: 1 }
                                Text {
                                    Layout.alignment: root.narrow ? Qt.AlignHCenter : Qt.AlignVCenter
                                    visible: vGame.hasScore
                                    text: String(modelData.score)
                                    color: vGame.model.live ? root.liveScoreColor : parent.loser ? root.barMuted : root.barText
                                    font.pixelSize: root.narrow ? 11 : 15; font.weight: Font.Black; font.family: Views.Theme.scoreFont
                                }
                            }
                        }
                    }
                    Rectangle { visible: vGame.styledCell && barStyle.name !== "rds"; anchors.bottom: parent.bottom; width: parent.width; height: 1; color: root.barLine }
                    HoverHandler { id: vGameHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: { root.anchorOn(vGame); root.openGameDetail(Number(vGame.model.gameId)) } }
                }
                Text {
                    anchors.centerIn: parent; width: parent.width - 4
                    visible: vGames.count === 0
                    horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                    text: nhlEngine.loading ? "…" : (root.narrow ? "—" : qsTr("Aucun match à cette date"))
                    color: root.barMuted; font.pixelSize: 9; font.weight: Font.Bold
                }
            }

            BarButtons { Layout.alignment: Qt.AlignHCenter }
        }
    }

    // Goal banner over the bar.
    Rectangle {
        id: goalBanner
        property string team: ""
        property string line: ""
        property string scorer: ""
        function show(team, opponent, teamScore, opponentScore, scorerName) {
            goalBanner.team = team
            goalBanner.line = team + " " + teamScore + "–" + opponentScore + " " + opponent
            goalBanner.scorer = scorerName || ""
            goalBanner.opacity = 1
            bannerHide.restart()
        }
        anchors.fill: parent
        anchors.margins: 2
        radius: bar.radius
        color: Views.Theme.teamColor(team)
        border.color: "#ffffff"; border.width: 2
        opacity: 0
        visible: opacity > 0
        clip: true
        Behavior on opacity { NumberAnimation { duration: 250 } }
        Timer { id: bannerHide; interval: 6000; onTriggered: goalBanner.opacity = 0 }
        Grid {
            anchors.centerIn: parent
            columns: root.horizontal ? 4 : 1
            spacing: root.horizontal ? 10 : 4
            horizontalItemAlignment: Grid.AlignHCenter
            verticalItemAlignment: Grid.AlignVCenter
            readonly property int fontSize: root.horizontal ? Math.max(10, Math.min(16, root.thickness * 0.4)) : (root.narrow ? 8 : 12)
            Views.TeamLogo { code: goalBanner.team; onDark: true; size: root.horizontal ? Math.max(16, Math.min(44, root.thickness - 10)) : Math.min(44, root.thickness - 8) }
            Text { text: root.narrow ? qsTr("BUT!") : qsTr("🚨 BUT!"); color: Views.Theme.badgeText(goalBanner.team); font.pixelSize: parent.fontSize + 2; font.weight: Font.Black }
            Text {
                width: root.horizontal ? implicitWidth : root.thickness - 8
                horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                text: goalBanner.line; color: Views.Theme.badgeText(goalBanner.team); font.pixelSize: parent.fontSize; font.weight: Font.Black
            }
            Text {
                visible: text !== "" && !root.narrow
                width: root.horizontal ? Math.min(implicitWidth, 240) : root.thickness - 8
                horizontalAlignment: Text.AlignHCenter; wrapMode: root.horizontal ? Text.NoWrap : Text.WordWrap; elide: Text.ElideRight
                text: goalBanner.scorer; color: Views.Theme.badgeText(goalBanner.team); font.pixelSize: parent.fontSize - 1; font.weight: Font.Bold
            }
        }
        TapHandler { onTapped: goalBanner.opacity = 0 }
    }

    // ── Pop-ups ───────────────────────────────────────────────────────────
    // The side of a pop-up that faces the bar cannot be resized; the three
    // others and their corners can.
    readonly property string popupBarSide: edge   // "top" bar → the pop-up's top side faces it
    // Area a pop-up may cover: the screen minus a margin, never over the bar.
    readonly property int popupMinLeft: (edge === "left" ? thickness + popupGap : popupMargin)
    readonly property int popupMaxRight: screenWidth - (edge === "right" ? thickness + popupGap : popupMargin)
    readonly property int popupMinTop: (edge === "top" ? thickness + popupGap : popupMargin)
    readonly property int popupMaxBottom: screenHeight - (edge === "bottom" ? thickness + popupGap : popupMargin)

    // One resize handle: an edge strip or a corner of a pop-up. Wayland
    // pop-ups have no frame the compositor could resize, so the pop-up
    // resizes itself. Each move waits for the window to reach the previous
    // size, so the edge never lags behind the pointer.
    component ResizeHandle: MouseArea {
        id: handle
        required property var popup
        property bool moveLeft: false
        property bool moveRight: false
        property bool moveTop: false
        property bool moveBottom: false
        readonly property bool horizontalEdge: moveLeft || moveRight
        readonly property bool verticalEdge: moveTop || moveBottom
        property real pressX: 0
        property real pressY: 0
        property int wantedWidth: -1
        property int wantedHeight: -1
        visible: !(moveLeft && root.popupBarSide === "left") && !(moveRight && root.popupBarSide === "right")
                 && !(moveTop && root.popupBarSide === "top") && !(moveBottom && root.popupBarSide === "bottom")
        hoverEnabled: true
        cursorShape: horizontalEdge && verticalEdge
                     ? ((moveLeft === moveTop) ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor)
                     : horizontalEdge ? Qt.SizeHorCursor : Qt.SizeVerCursor
        onPressed: mouse => { pressX = mouse.x; pressY = mouse.y }
        onPositionChanged: mouse => {
            if (!pressed) return
            if ((wantedWidth >= 0 && handle.Window.width !== wantedWidth)
                    || (wantedHeight >= 0 && handle.Window.height !== wantedHeight)) return
            const dx = mouse.x - pressX
            const dy = mouse.y - pressY
            popup.moveEdges(moveLeft ? dx : 0, moveRight ? dx : 0, moveTop ? dy : 0, moveBottom ? dy : 0)
            wantedWidth = popup.fixedWidth
            wantedHeight = popup.fixedHeight
        }
        onReleased: { wantedWidth = -1; wantedHeight = -1; popup.saveSize() }
    }

    component ResizeHandles: Item {
        id: handles
        required property var popup
        readonly property int strip: 6
        readonly property int corner: 16
        // Edges
        ResizeHandle { popup: handles.popup; moveLeft: true; width: handles.strip; anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.topMargin: handles.corner; anchors.bottomMargin: handles.corner }
        ResizeHandle { popup: handles.popup; moveRight: true; width: handles.strip; anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.topMargin: handles.corner; anchors.bottomMargin: handles.corner }
        ResizeHandle { popup: handles.popup; moveTop: true; height: handles.strip; anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: handles.corner; anchors.rightMargin: handles.corner }
        ResizeHandle { popup: handles.popup; moveBottom: true; height: handles.strip; anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: handles.corner; anchors.rightMargin: handles.corner }
        // Corners
        Repeater {
            model: [{l: true, t: true}, {l: false, t: true}, {l: true, t: false}, {l: false, t: false}]
            delegate: ResizeHandle {
                id: cornerHandle
                required property var modelData
                popup: handles.popup
                moveLeft: modelData.l; moveRight: !modelData.l; moveTop: modelData.t; moveBottom: !modelData.t
                width: handles.corner; height: handles.corner
                x: modelData.l ? 0 : handles.width - width
                y: modelData.t ? 0 : handles.height - height
                // Grip: three short diagonal strokes, on the corner farthest from the bar.
                readonly property bool showGrip: modelData.l === (root.edge === "right") && modelData.t === (root.edge === "bottom")
                Canvas {
                    id: grip
                    visible: cornerHandle.showGrip
                    anchors.fill: parent
                    readonly property color stroke: cornerHandle.containsMouse || cornerHandle.pressed ? Views.Theme.text : Views.Theme.textMuted
                    onStrokeChanged: requestPaint()
                    onVisibleChanged: requestPaint()
                    onPaint: {
                        const ctx = getContext("2d")
                        ctx.reset()
                        ctx.strokeStyle = stroke
                        ctx.lineWidth = 1.5
                        ctx.lineCap = "round"
                        // Mirror so the strokes sit in the chosen corner.
                        const l = cornerHandle.modelData.l, t = cornerHandle.modelData.t
                        ctx.translate(l ? 0 : width, t ? 0 : height)
                        ctx.scale(l ? 1 : -1, t ? 1 : -1)
                        // Three parallel diagonals across the corner, from the
                        // longest to the shortest.
                        for (const d of [12, 8, 4]) {
                            ctx.beginPath()
                            ctx.moveTo(3, 3 + d)
                            ctx.lineTo(3 + d, 3)
                            ctx.stroke()
                        }
                    }
                }
            }
        }
    }

    component SidePopup: Popup {
        id: sidePopup
        // Key under which the size chosen by the user is remembered.
        property string sizeKey: ""
        property int preferredWidth: 500
        property int preferredHeight: 700
        readonly property int minimumWidth: 360
        readonly property int minimumHeight: 320
        // Geometry fixed on the screen when the pop-up opens, so resizing
        // the bar from the settings does not move or resize the pop-up.
        property int screenX: 0
        property int screenY: 0
        property int fixedWidth: preferredWidth
        property int fixedHeight: preferredHeight
        // Opened while the menu is shown (from the calendar, a team…): the
        // pop-up covers the menu, child of the menu's window.
        property bool overMenu: false
        function place() {
            overMenu = hubPopup.visible
            if (overMenu) {
                screenX = hubPopup.screenX; screenY = hubPopup.screenY
                fixedWidth = hubPopup.fixedWidth; fixedHeight = hubPopup.fixedHeight
                return
            }
            const saved = nhlEngine.popupSizes[sizeKey]
            fixedWidth = Math.max(minimumWidth, Math.min(root.popupMaxWidth(), saved ? saved.width : preferredWidth))
            fixedHeight = Math.max(minimumHeight, Math.min(root.popupMaxHeight(), saved ? saved.height : preferredHeight))
            screenX = root.originX + root.popupX(fixedWidth)
            screenY = root.originY + root.popupY(fixedHeight)
        }
        // Move some edges (screen pixels), keeping the pop-up inside the screen,
        // off the bar and at least its minimum size.
        function moveEdges(dLeft, dRight, dTop, dBottom) {
            let left = screenX + dLeft, right = screenX + fixedWidth + dRight
            let top = screenY + dTop, bottom = screenY + fixedHeight + dBottom
            left = Math.max(root.popupMinLeft, Math.min(left, right - minimumWidth))
            right = Math.min(root.popupMaxRight, Math.max(right, left + minimumWidth))
            top = Math.max(root.popupMinTop, Math.min(top, bottom - minimumHeight))
            bottom = Math.min(root.popupMaxBottom, Math.max(bottom, top + minimumHeight))
            screenX = Math.round(left); screenY = Math.round(top)
            fixedWidth = Math.round(right - left); fixedHeight = Math.round(bottom - top)
        }
        function saveSize() { if (sizeKey && !overMenu) nhlEngine.setPopupSize(sizeKey, fixedWidth, fixedHeight) }
        parent: overMenu ? hubPopup.contentItem : root.contentItem
        popupType: Popup.Window
        width: fixedWidth
        height: fixedHeight
        x: screenX - (overMenu ? hubPopup.screenX : root.originX)
        y: screenY - (overMenu ? hubPopup.screenY : root.originY)
        padding: 0
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        onAboutToShow: place()
        background: Rectangle { radius: 14; color: Views.Theme.bg; border.color: Views.Theme.lineStrong }
        // Above the content: a child of the pop-up item, not of contentItem.
        property Item resizeHandles: ResizeHandles {
            popup: sidePopup
            parent: sidePopup.contentItem ? sidePopup.contentItem.parent : null
            anchors.fill: parent
            z: 1000
        }
        // Moving the bar to another edge is the only change that re-places it.
        Connections { target: root; function onEdgeChanged() { if (sidePopup.visible) sidePopup.place() } }
    }

    // Everything that does not fit in the bar: standings, stats, teams…
    // The menu is its own layer-shell surface rather than a pop-up of the
    // bar: it asks for the keyboard itself, so the player search and the
    // settings fields always receive typing. It sits next to the bar like
    // the pop-ups, resizes the same way and closes on Escape, on ☰ or when
    // another application is clicked.
    Window {
        id: hubPopup
        readonly property string sizeKey: "menu"
        property string page: "standings"
        property real closedAt: 0
        property real openedAt: 0
        readonly property int preferredWidth: 540
        readonly property int preferredHeight: 760
        property int screenX: 0
        property int screenY: 0
        property int fixedWidth: preferredWidth
        property int fixedHeight: preferredHeight
        minimumWidth: 360
        minimumHeight: 320
        width: fixedWidth
        height: fixedHeight
        visible: false
        color: "transparent"
        title: "NHL Scores – menu"
        onVisibleChanged: if (!visible) closedAt = Date.now()

        function place() {
            const saved = nhlEngine.popupSizes[sizeKey]
            fixedWidth = Math.max(minimumWidth, Math.min(root.popupMaxWidth(), saved ? saved.width : preferredWidth))
            fixedHeight = Math.max(minimumHeight, Math.min(root.popupMaxHeight(), saved ? saved.height : preferredHeight))
            screenX = root.originX + root.popupX(fixedWidth)
            screenY = root.originY + root.popupY(fixedHeight)
        }
        function moveEdges(dLeft, dRight, dTop, dBottom) {
            let left = screenX + dLeft, right = screenX + fixedWidth + dRight
            let top = screenY + dTop, bottom = screenY + fixedHeight + dBottom
            left = Math.max(root.popupMinLeft, Math.min(left, right - minimumWidth))
            right = Math.min(root.popupMaxRight, Math.max(right, left + minimumWidth))
            top = Math.max(root.popupMinTop, Math.min(top, bottom - minimumHeight))
            bottom = Math.min(root.popupMaxBottom, Math.max(bottom, top + minimumHeight))
            screenX = Math.round(left); screenY = Math.round(top)
            fixedWidth = Math.round(right - left); fixedHeight = Math.round(bottom - top)
        }
        function saveSize() { nhlEngine.setPopupSize(sizeKey, fixedWidth, fixedHeight) }
        function openMenu() {
            place()
            openedAt = Date.now()
            visible = true
            requestActivate()
        }
        function closeMenu() { visible = false }

        // Placed by anchoring to the bar's edge: the distance from that edge
        // is the bar plus a gap (only the gap when the bar reserves its
        // space, the compositor already keeps us out of it); along the edge,
        // the pop-up position computed by place().
        readonly property int awayMargin: (nhlEngine.ribbonReserveSpace ? 0 : root.thickness) + root.popupGap
        LayerShell.Window.scope: "nhlscores-menu"
        LayerShell.Window.layer: LayerShell.Window.LayerTop
        LayerShell.Window.screen: targetQScreen
        LayerShell.Window.wantsToBeOnActiveScreen: false
        LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityOnDemand
        LayerShell.Window.exclusionZone: 0
        LayerShell.Window.anchors: root.edge === "top" ? (LayerShell.Window.AnchorTop | LayerShell.Window.AnchorLeft)
                                 : root.edge === "bottom" ? (LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft)
                                 : root.edge === "left" ? (LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorTop)
                                 : (LayerShell.Window.AnchorRight | LayerShell.Window.AnchorTop)
        LayerShell.Window.margins: root.horizontal
            ? ({left: screenX, right: 0, top: root.edge === "top" ? awayMargin : 0, bottom: root.edge === "bottom" ? awayMargin : 0})
            : ({left: root.edge === "left" ? awayMargin : 0, right: root.edge === "right" ? awayMargin : 0, top: screenY, bottom: 0})

        palette.window: Views.Theme.surface
        palette.windowText: Views.Theme.text
        palette.base: Views.Theme.surfaceAlt
        palette.alternateBase: Views.Theme.surface
        palette.text: Views.Theme.text
        palette.button: Views.Theme.surfaceAlt
        palette.buttonText: Views.Theme.text
        palette.highlight: Views.Theme.dark ? "#3a3a40" : "#1f1f22"
        palette.highlightedText: "#ffffff"
        palette.placeholderText: Views.Theme.textMuted
        palette.mid: Views.Theme.line
        palette.dark: Views.Theme.lineStrong
        palette.light: Views.Theme.surfaceHover
        palette.toolTipBase: Views.Theme.surface
        palette.toolTipText: Views.Theme.text

        Shortcut { sequence: "Escape"; onActivated: hubPopup.closeMenu() }
        // Clicking another application closes the menu, as a pop-up would.
        Connections {
            target: Qt.application
            function onStateChanged() {
                if (hubPopup.visible && Qt.application.state !== Qt.ApplicationActive && Date.now() - hubPopup.openedAt > 500)
                    hubPopup.closeMenu()
            }
        }

        Rectangle { anchors.fill: parent; radius: 14; color: Views.Theme.bg; border.color: Views.Theme.lineStrong }
        ResizeHandles { popup: hubPopup; anchors.fill: parent; z: 1000 }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 1
            spacing: 0
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: hubHeader.implicitHeight
                color: Views.Theme.header
                radius: 14
                Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 14; color: parent.color }
                ColumnLayout {
                    id: hubHeader
                    anchors.left: parent.left; anchors.right: parent.right
                    spacing: 0
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 14; Layout.rightMargin: 8; Layout.topMargin: 8
                        Views.TeamLogo { code: "NHL"; onDark: true; size: 30 }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Text { text: qsTr("SCORES NHL"); color: Views.Theme.headerText; font.pixelSize: 14; font.weight: Font.Black; font.letterSpacing: 1 }
                            Text {
                                Layout.fillWidth: true
                                text: nhlEngine.offline ? qsTr("HORS LIGNE · DONNÉES EN CACHE") : qsTr("MIS À JOUR %1").arg(nhlEngine.updatedText || "—")
                                color: nhlEngine.offline ? Views.Theme.warning : Views.Theme.headerMuted
                                font.pixelSize: 8; font.weight: Font.Bold; elide: Text.ElideRight
                            }
                        }
                        BarButton { side: 28; glyph: "↻"; tip: qsTr("Actualiser"); glyphColor: Views.Theme.headerText; hoverColor: "#2a2a2f"; spinning: nhlEngine.loading; onClicked: nhlEngine.refresh() }
                        BarButton { side: 28; glyph: "⏻"; tip: qsTr("Quitter NHL Scores"); glyphColor: "#ff8a98"; hoverColor: "#2a2a2f"; onClicked: Qt.quit() }
                        Rectangle {
                            implicitWidth: 28; implicitHeight: 28; radius: 14
                            color: hubCloseHover.hovered ? "#2a2a2f" : "transparent"
                            Text { anchors.centerIn: parent; text: "✕"; color: Views.Theme.headerText; font.pixelSize: 13; font.weight: Font.Bold }
                            HoverHandler { id: hubCloseHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: hubPopup.closeMenu() }
                        }
                    }
                    Views.TabBarNhl {
                        Layout.fillWidth: true
                        Layout.leftMargin: 6; Layout.rightMargin: 6
                        onHeader: true
                        fontSize: 9
                        model: [
                            {id: "calendar", label: qsTr("CALENDRIER")},
                            {id: "standings", label: qsTr("CLASSEMENT")},
                            {id: "leaders", label: qsTr("STATS")},
                            {id: "playoffs", label: qsTr("SÉRIES")},
                            {id: "teams", label: qsTr("ÉQUIPES")},
                            {id: "franchise", label: qsTr("RECORDS")},
                            {id: "players", label: qsTr("JOUEURS")},
                            {id: "settings", label: qsTr("⚙ RÉGLAGES")}
                        ]
                        current: hubPopup.page === "teamCalendar" || hubPopup.page === "schedule" ? "teams" : hubPopup.page
                        onSelected: id => root.showPage(id)
                    }
                }
            }
            Loader {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: 12
                active: hubPopup.visible
                sourceComponent: hubPopup.page === "calendar" ? calendarComponent
                               : hubPopup.page === "franchise" ? franchiseComponent
                               : hubPopup.page === "standings" ? standingsComponent
                               : hubPopup.page === "leaders" ? leadersComponent
                               : hubPopup.page === "players" ? playersComponent
                               : hubPopup.page === "playoffs" ? playoffsComponent
                               : hubPopup.page === "teams" ? teamsComponent
                               : hubPopup.page === "teamCalendar" ? teamCalendarComponent
                               : hubPopup.page === "schedule" ? scheduleComponent
                               : settingsComponent
            }
        }
    }

    SidePopup {
        id: gameDetailPopup
        sizeKey: "gamecenter"
        preferredWidth: Math.round(500 * root.popupScale)
        preferredHeight: Math.round(700 * root.popupScale)
        onOpened: nhlEngine.setGameDetailVisible(true)
        onClosed: nhlEngine.setGameDetailVisible(false)
        contentItem: Views.GameCenter {
            engine: nhlEngine
            contentScale: root.popupScale
            onCloseRequested: gameDetailPopup.close()
            onPlayerRequested: playerId => { gameDetailPopup.close(); root.openPlayerCard(playerId) }
            onTeamRequested: code => root.openTeamPage(code)
        }
    }

    SidePopup {
        id: playerPopup
        sizeKey: "player"
        preferredWidth: Math.round(500 * root.popupScale)
        preferredHeight: Math.round(700 * root.popupScale)
        contentItem: Views.PlayerCard {
            engine: nhlEngine
            contentScale: root.popupScale
            onCloseRequested: playerPopup.close()
            onTeamRequested: code => root.openTeamPage(code)
        }
    }

    Component { id: calendarComponent; Views.CalendarPage { engine: nhlEngine; onGameSelected: gameId => root.openGameDetail(gameId) } }
    Component { id: franchiseComponent; Views.FranchisePage { engine: nhlEngine; onPlayerSelected: playerId => root.openPlayerCard(playerId) } }
    Component { id: standingsComponent; Views.StandingsPage { engine: nhlEngine; onTeamSelected: code => root.openTeamPage(code) } }
    Component { id: leadersComponent; Views.LeadersPage { engine: nhlEngine; onPlayerSelected: playerId => root.openPlayerCard(playerId) } }
    Component { id: playersComponent; Views.PlayersPage { engine: nhlEngine; onPlayerSelected: playerId => root.openPlayerCard(playerId) } }
    Component { id: playoffsComponent; Views.PlayoffsPage { engine: nhlEngine; onTeamSelected: code => root.openTeamPage(code) } }
    Component {
        id: teamsComponent
        Views.TeamsPage {
            engine: nhlEngine
            onPlayerSelected: playerId => root.openPlayerCard(playerId)
            onGameSelected: gameId => root.openGameDetail(gameId)
            onFranchiseRequested: hubPopup.page = "franchise"
            onScheduleRequested: hubPopup.page = "schedule"
            onCalendarRequested: hubPopup.page = "teamCalendar"
        }
    }
    Component { id: teamCalendarComponent; Views.TeamCalendarPage { engine: nhlEngine; onBackRequested: hubPopup.page = "teams"; onGameSelected: gameId => root.openGameDetail(gameId) } }
    Component { id: scheduleComponent; Views.SchedulePage { engine: nhlEngine; onBackRequested: hubPopup.page = "teams"; onGameSelected: gameId => root.openGameDetail(gameId); onPlayerSelected: playerId => root.openPlayerCard(playerId) } }
    Component { id: settingsComponent; Views.SettingsPage { engine: nhlEngine; screens: root.desktopScreens } }
}
