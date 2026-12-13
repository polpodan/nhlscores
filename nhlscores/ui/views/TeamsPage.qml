import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Team hub: team-coloured header, record, Stanley Cups, recent games,
// next game and the current roster with season statistics.
Item {
    id: page
    required property var engine
    signal playerSelected(int playerId)
    signal gameSelected(int gameId)
    signal franchiseRequested()
    signal scheduleRequested()
    signal calendarRequested()

    readonly property var summary: engine.teamSummary || ({})
    readonly property bool favorite: engine.favoriteTeams.indexOf(engine.selectedTeam) >= 0
    readonly property var nextGame: engine.teamSchedule.find(game => game.gameState === "FUT" || game.gameState === "PRE") || null
    readonly property var lastGames: engine.teamSchedule.filter(game => ["FINAL", "OFF", "OVER", "OFFICIAL"].indexOf(game.gameState) >= 0)

    function divisionName(name) {
        return ({Atlantic: qsTr("Atlantique"), Metropolitan: qsTr("Métropolitaine"), Central: qsTr("Centrale"), Pacific: qsTr("Pacifique")})[name] || name || ""
    }
    function result(game) {
        const home = game.homeCode === engine.selectedTeam
        const forGoals = home ? game.homeScore : game.awayScore
        const against = home ? game.awayScore : game.homeScore
        const extra = game.periodText !== ""
        return {win: forGoals > against, label: (forGoals > against ? qsTr("V", "victoire") : extra ? qsTr("DP", "défaite en prolongation") : qsTr("D", "défaite")) + (extra && forGoals > against ? " " + (game.periodText === qsTr("TB", "tirs de barrage") ? qsTr("TB", "tirs de barrage") : qsTr("PROL.")) : ""), score: forGoals + "-" + against, home: home, opponent: home ? game.awayCode : game.homeCode}
    }

    ScrollView {
        id: teamScroll
        anchors.fill: parent
        clip: true
        contentWidth: availableWidth

        ColumnLayout {
            width: teamScroll.availableWidth - 2
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                Text { text: qsTr("ÉQUIPES"); color: Theme.text; font.pixelSize: Theme.px(16); font.weight: Font.Black; Layout.fillWidth: true }
                ComboBox {
                    id: teamChoice
                    Layout.preferredWidth: 170
                    model: engine.teams
                    textRole: "name"
                    currentIndex: {
                        for (let i = 0; i < model.length; ++i) if (model[i].code === engine.selectedTeam) return i
                        return 0
                    }
                    onActivated: engine.openTeam(model[currentIndex].code)
                }
            }

            // Header band in team colours
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: headerColumn.implicitHeight + 24
                radius: Theme.radius
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Theme.shade(Theme.teamColor(engine.selectedTeam), -25) }
                    GradientStop { position: 1; color: "#000000" }
                }
                TeamLogo { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; anchors.rightMargin: -10; code: engine.selectedTeam; onDark: true; size: Theme.px(120); opacity: 0.15 }
                ColumnLayout {
                    id: headerColumn
                    anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 14; anchors.rightMargin: 14
                    spacing: 8
                    RowLayout {
                        spacing: 12
                        TeamLogo { code: engine.selectedTeam; onDark: true; size: Theme.px(64) }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text { Layout.fillWidth: true; text: page.summary.fullName || page.summary.name || engine.selectedTeam; color: "#ffffff"; font.pixelSize: Theme.px(17); font.weight: Font.Black; wrapMode: Text.WordWrap }
                            Text {
                                Layout.fillWidth: true
                                text: page.summary.games !== undefined
                                    ? page.divisionName(page.summary.division) + " · " + (page.summary.divisionRank ? qsTr("%1e de division").arg(page.summary.divisionRank) + " · " : "") + qsTr("%1e de la LNH").arg(page.summary.rank)
                                    : qsTr("Chargement…")
                                color: "#d6d6dc"; font.pixelSize: Theme.px(9); font.weight: Font.Bold; elide: Text.ElideRight
                            }
                            Text { text: qsTr("Fondée en %1").arg(engine.teamHeritage.foundingYear); color: "#b0b0b8"; font.pixelSize: Theme.px(9) }
                        }
                        Rectangle {
                            implicitWidth: Theme.px(34); implicitHeight: implicitWidth; radius: width / 2
                            color: starHover.hovered ? "#33ffffff" : "transparent"
                            border.color: "#66ffffff"
                            Text { anchors.centerIn: parent; text: page.favorite ? "★" : "☆"; color: Theme.gold; font.pixelSize: Theme.px(18) }
                            HoverHandler { id: starHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: engine.setFavorite(engine.selectedTeam, !page.favorite) }
                            ToolTip.visible: starHover.hovered; ToolTip.text: page.favorite ? qsTr("Retirer des favoris") : qsTr("Ajouter aux favoris"); ToolTip.delay: 500
                        }
                    }
                    // Record
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Repeater {
                            model: [
                                {label: qsTr("PJ"), value: page.summary.games}, {label: qsTr("V", "victoires"), value: page.summary.wins},
                                {label: qsTr("D", "défaites"), value: page.summary.losses}, {label: qsTr("DP", "défaites en prolongation"), value: page.summary.ot},
                                {label: qsTr("PTS"), value: page.summary.points},
                                {label: qsTr("SÉQ."), value: page.summary.streak}
                            ]
                            delegate: ColumnLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                spacing: 0
                                Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; text: modelData.value ?? "—"; color: "#ffffff"; font.pixelSize: Theme.px(18); font.weight: Font.Black; font.family: Theme.scoreFont }
                                Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; text: modelData.label; color: "#b8b8c0"; font.pixelSize: Theme.px(8); font.weight: Font.Black }
                            }
                        }
                    }
                    // Stanley Cups, as the plasmoid's trophy case
                    ColumnLayout {
                        visible: engine.teamHeritage.stanleyCups > 0
                        Layout.fillWidth: true
                        spacing: 2
                        Text { text: (engine.teamHeritage.stanleyCups > 1 ? qsTr("%1 COUPES STANLEY") : qsTr("%1 COUPE STANLEY")).arg(engine.teamHeritage.stanleyCups); color: Theme.gold; font.pixelSize: Theme.px(9); font.weight: Font.Black }
                        Flow {
                            Layout.fillWidth: true
                            spacing: 2
                            Repeater { model: engine.teamHeritage.stanleyCups; delegate: Text { text: "🏆"; font.pixelSize: Theme.px(14) } }
                        }
                    }
                }
            }

            Flow {
                Layout.fillWidth: true
                spacing: 6
                Chip { text: qsTr("Calendrier"); onClicked: page.calendarRequested() }
                Chip { text: qsTr("Calendrier complet et statistiques"); onClicked: page.scheduleRequested() }
                Chip { text: qsTr("Records de franchise"); onClicked: page.franchiseRequested() }
            }

            // Next game
            SectionTitle { text: qsTr("PROCHAIN MATCH"); visible: !!page.nextGame }
            GameCard {
                visible: !!page.nextGame
                Layout.fillWidth: true
                game: page.nextGame || ({})
                layout: "compact"
                dateMode: engine.dateMode
                upcomingColor: engine.upcomingColor || Theme.text
                onOpenRequested: id => page.gameSelected(id)
            }
            Text {
                visible: !!page.nextGame
                text: page.nextGame ? Qt.locale().toString(new Date(page.nextGame.startTime), qsTr("dddd d MMMM")) + (page.nextGame.venue ? " · " + page.nextGame.venue : "") : ""
                color: Theme.textMuted; font.pixelSize: Theme.px(9)
            }

            // Recent results
            SectionTitle { text: qsTr("DERNIERS MATCHS"); visible: page.lastGames.length > 0 }
            Repeater {
                model: page.lastGames.slice().reverse()
                delegate: Rectangle {
                    id: gameRow
                    required property var modelData
                    readonly property var r: page.result(modelData)
                    Layout.fillWidth: true
                    Layout.preferredHeight: Theme.px(34)
                    radius: Theme.radiusSmall
                    color: rowHover.hovered ? Theme.surfaceHover : Theme.surface
                    border.color: Theme.line
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 10
                        spacing: 8
                        Rectangle {
                            radius: 3; color: gameRow.r.win ? Theme.win : Theme.loss
                            Layout.preferredWidth: Theme.px(46); Layout.preferredHeight: Theme.px(18)
                            Text { anchors.centerIn: parent; text: gameRow.r.label; color: Theme.dark ? "#000000" : "#ffffff"; font.pixelSize: Theme.px(8); font.weight: Font.Black }
                        }
                        Text { text: gameRow.r.home ? qsTr("vs") : "@"; color: Theme.textMuted; font.pixelSize: Theme.px(9) }
                        TeamLogo { code: gameRow.r.opponent; size: Theme.px(22) }
                        Text { Layout.fillWidth: true; text: gameRow.r.opponent; color: Theme.text; font.pixelSize: Theme.px(11); font.weight: Font.Black }
                        Text { text: gameRow.r.score; color: Theme.text; font.pixelSize: Theme.px(12); font.weight: Font.Black; font.family: Theme.scoreFont }
                        Text { text: Qt.locale().toString(new Date(gameRow.modelData.startTime), qsTr("d MMM")); color: Theme.textMuted; font.pixelSize: Theme.px(9); Layout.preferredWidth: Theme.px(44); horizontalAlignment: Text.AlignRight }
                    }
                    HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: page.gameSelected(Number(gameRow.modelData.gameId)) }
                }
            }

            // Roster
            SectionTitle { text: qsTr("EFFECTIF"); detail: qsTr("PJ   B   A   PTS") }
            Repeater {
                model: engine.teamSkaters
                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    Layout.preferredHeight: Theme.px(30)
                    color: skaterHover.hovered ? Theme.surfaceHover : (index % 2 ? Theme.surfaceAlt : Theme.surface)
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 8; spacing: 4
                        Item {
                            Layout.preferredWidth: Theme.px(24); Layout.preferredHeight: Theme.px(24)
                            Rectangle { anchors.fill: parent; radius: width / 2; color: Theme.surfaceAlt }
                            Image { anchors.fill: parent; source: modelData.headshot || ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 64 }
                        }
                        Text { text: modelData.number ? "#" + modelData.number : ""; color: Theme.textMuted; font.pixelSize: Theme.px(9); Layout.preferredWidth: Theme.px(24) }
                        Text { text: modelData.name; color: Theme.text; font.pixelSize: Theme.px(10); font.weight: Font.Bold; Layout.fillWidth: true; elide: Text.ElideRight }
                        Text { text: modelData.position; color: Theme.textMuted; font.pixelSize: Theme.px(9); Layout.preferredWidth: Theme.px(14) }
                        Repeater {
                            model: [modelData.games, modelData.goals, modelData.assists, modelData.points]
                            delegate: Text { required property var modelData; required property int index; text: String(modelData); color: index === 3 ? Theme.text : Theme.textSecondary; font.pixelSize: Theme.px(index === 3 ? 11 : 10); font.weight: index === 3 ? Font.Black : Font.Medium; font.family: Theme.scoreFont; horizontalAlignment: Text.AlignRight; Layout.preferredWidth: Theme.px(index === 3 ? 30 : 24) }
                        }
                    }
                    HoverHandler { id: skaterHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: if (modelData.id) page.playerSelected(modelData.id) }
                }
            }
            SectionTitle { text: qsTr("GARDIENS"); detail: qsTr("PJ   V   MOY   %ARR") }
            Repeater {
                model: engine.teamGoalies
                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    Layout.preferredHeight: Theme.px(30)
                    color: goalieHover.hovered ? Theme.surfaceHover : (index % 2 ? Theme.surfaceAlt : Theme.surface)
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 8; spacing: 4
                        Item {
                            Layout.preferredWidth: Theme.px(24); Layout.preferredHeight: Theme.px(24)
                            Rectangle { anchors.fill: parent; radius: width / 2; color: Theme.surfaceAlt }
                            Image { anchors.fill: parent; source: modelData.headshot || ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 64 }
                        }
                        Text { text: modelData.number ? "#" + modelData.number : ""; color: Theme.textMuted; font.pixelSize: Theme.px(9); Layout.preferredWidth: Theme.px(24) }
                        Text { text: modelData.name; color: Theme.text; font.pixelSize: Theme.px(10); font.weight: Font.Bold; Layout.fillWidth: true; elide: Text.ElideRight }
                        Repeater {
                            model: [modelData.games, modelData.wins, Number(modelData.gaa || 0).toFixed(2), Number(modelData.savePct || 0).toFixed(3).replace(/^0/, "")]
                            delegate: Text { required property var modelData; required property int index; text: String(modelData); color: index === 3 ? Theme.text : Theme.textSecondary; font.pixelSize: Theme.px(10); font.weight: index === 3 ? Font.Black : Font.Medium; font.family: Theme.scoreFont; horizontalAlignment: Text.AlignRight; Layout.preferredWidth: Theme.px(index >= 2 ? 36 : 24) }
                        }
                    }
                    HoverHandler { id: goalieHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: if (modelData.id) page.playerSelected(modelData.id) }
                }
            }
            Item { Layout.preferredHeight: 6 }
        }
    }
    Component.onCompleted: engine.openTeam(engine.selectedTeam)
}
