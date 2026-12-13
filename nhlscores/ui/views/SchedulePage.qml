import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: page
    required property var engine
    signal backRequested()
    signal gameSelected(int gameId)
    signal playerSelected(int playerId)
    function displayTime(game) { return engine.dateMode === "home" ? game.homeTime : game.localTime }
    property string filter: "all"
    property bool showStats: false
    property int seasonType: 2
    property int seasonStartYear: new Date().getMonth() >= 8 ? new Date().getFullYear() : new Date().getFullYear() - 1
    function seasonOptions() {
        const years = []
        const last = new Date().getMonth() >= 8 ? new Date().getFullYear() : new Date().getFullYear() - 1
        for (let y = last; y >= engine.teamHeritage.foundingYear; --y) years.push({label:y + "–" + String(y + 1).slice(-2), value:y})
        return years
    }
    function rows() {
        const now = Date.now()
        return engine.teamScheduleFull.filter(game => {
            const start = new Date(game.startTime).getTime()
            if (page.filter === "past") return start < now
            if (page.filter === "upcoming") return start >= now
            return true
        })
    }
    ColumnLayout {
        anchors.fill: parent; spacing: 8
        RowLayout { Layout.fillWidth: true
            Chip { text:qsTr("‹ Équipe"); onClicked: page.backRequested() }
            TeamLogo { code: page.showStats && engine.teamSeasonCode ? engine.teamSeasonCode : engine.selectedTeam; size: 28 }
            Text { text:(page.showStats && engine.teamSeasonCode ? engine.teamSeasonCode : engine.selectedTeam) + " · " + (page.showStats ? qsTr("STATISTIQUES") : qsTr("CALENDRIER")); color:Theme.text; font.pixelSize: Theme.px(14); font.weight: Font.Black; Layout.fillWidth:true; elide: Text.ElideRight }
            Chip { text: page.showStats ? qsTr("Calendrier") : qsTr("Stats"); onClicked: { page.showStats=!page.showStats; if(page.showStats) engine.loadTeamStats(engine.selectedTeam,page.seasonStartYear,page.seasonType) } }
            ComboBox { visible: page.showStats; model:page.seasonOptions(); textRole:"label"; currentIndex:Math.max(0, (new Date().getMonth()>=8?new Date().getFullYear():new Date().getFullYear()-1)-page.seasonStartYear); onActivated: { page.seasonStartYear=model[currentIndex].value; engine.loadTeamStats(engine.selectedTeam,page.seasonStartYear,page.seasonType) } }
            ComboBox { visible: page.showStats; model:[{label:qsTr("Régulière"),value:2},{label:qsTr("Séries"),value:3}]; textRole:"label"; currentIndex:page.seasonType===2?0:1; onActivated:{page.seasonType=model[currentIndex].value;engine.loadTeamStats(engine.selectedTeam,page.seasonStartYear,page.seasonType)} }
            ComboBox { visible: !page.showStats; model:[{label:qsTr("Tous"),value:"all"},{label:qsTr("Terminés"),value:"past"},{label:qsTr("À venir"),value:"upcoming"}]; textRole:"label"; onActivated:page.filter=model[currentIndex].value }
        }
        Text {
            visible: !page.showStats
            readonly property int preseason: page.rows().filter(game => Number(game.gameType) === 1).length
            text: qsTr("%1 matchs de saison").arg(page.rows().length - preseason) + (preseason ? " · " + qsTr("%1 préparatoires").arg(preseason) : "")
            color: Theme.textMuted; font.pixelSize: Theme.px(9)
        }
        ListView {
            visible:!page.showStats; Layout.fillWidth:true; Layout.fillHeight:true; clip:true; spacing:3; model:page.rows()
            delegate: Rectangle {
                id: scheduleRow
                required property var modelData
                readonly property var g: modelData
                readonly property bool home: g.homeCode === engine.selectedTeam
                readonly property bool finished: ["FINAL", "OFF", "OVER", "OFFICIAL"].includes(g.gameState)
                readonly property int goalsFor: home ? g.homeScore : g.awayScore
                readonly property int goalsAgainst: home ? g.awayScore : g.homeScore
                width:ListView.view.width; height:36; radius:Theme.radiusSmall
                color: scheduleHover.hovered ? Theme.surfaceHover : Theme.surface
                RowLayout { anchors.fill:parent; anchors.leftMargin:10; anchors.rightMargin:10; spacing:8
                    Text { text:Qt.locale().toString(new Date(scheduleRow.g.startTime),qsTr("ddd d MMM")); color:Theme.textMuted; font.pixelSize: Theme.px(9); font.weight: Font.Bold; Layout.preferredWidth:70 }
                    Text { text: scheduleRow.home ? qsTr("vs") : "@"; color:Theme.textMuted; font.pixelSize: Theme.px(9) }
                    TeamLogo { code: scheduleRow.home ? scheduleRow.g.awayCode : scheduleRow.g.homeCode; size: 22 }
                    Text { text: scheduleRow.home ? scheduleRow.g.awayCode : scheduleRow.g.homeCode; color:Theme.text; font.pixelSize: Theme.px(11); font.weight: Font.Black }
                    Rectangle {
                        visible: Number(scheduleRow.g.gameType) !== 2
                        radius: 3; color: "transparent"; border.color: Theme.lineStrong
                        implicitWidth: typeLabel.implicitWidth + 8; implicitHeight: typeLabel.implicitHeight + 2
                        Text { id: typeLabel; anchors.centerIn: parent; text: Number(scheduleRow.g.gameType) === 1 ? qsTr("PRÉPARATOIRE") : Number(scheduleRow.g.gameType) === 3 ? qsTr("SÉRIES") : qsTr("SPÉCIAL"); color: Theme.textMuted; font.pixelSize: Theme.px(7); font.weight: Font.Black }
                    }
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        visible: scheduleRow.finished
                        radius: 3; color: scheduleRow.goalsFor > scheduleRow.goalsAgainst ? Theme.win : Theme.loss
                        implicitWidth: 18; implicitHeight: 16
                        Text { anchors.centerIn: parent; text: scheduleRow.goalsFor > scheduleRow.goalsAgainst ? qsTr("V", "victoire") : (scheduleRow.g.periodText ? qsTr("DP", "défaite en prolongation") : qsTr("D", "défaite")); color: Theme.dark ? "#000000" : "#ffffff"; font.pixelSize: Theme.px(8); font.weight: Font.Black }
                    }
                    Text {
                        text: scheduleRow.finished ? scheduleRow.goalsFor + "-" + scheduleRow.goalsAgainst + (scheduleRow.g.periodText ? " " + scheduleRow.g.periodText : "")
                            : scheduleRow.g.live ? qsTr("EN DIRECT") : page.displayTime(scheduleRow.g)
                        color: scheduleRow.g.live ? Theme.live : Theme.text; font.pixelSize: Theme.px(11); font.weight: Font.Black; font.family: scheduleRow.finished ? Theme.scoreFont : font.family
                        Layout.preferredWidth: 74; horizontalAlignment:Text.AlignRight
                    }
                }
                HoverHandler { id: scheduleHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: page.gameSelected(Number(scheduleRow.g.gameId)) }
            }
            Text { anchors.centerIn:parent; visible:page.rows().length===0; text:engine.loading?qsTr("Chargement du calendrier…"):qsTr("Aucun match à afficher"); color:Theme.textMuted; font.pixelSize: Theme.px(10) }
            ScrollBar.vertical:ScrollBar { policy:ScrollBar.AsNeeded }
        }
        ListView {
            visible:page.showStats; Layout.fillWidth:true; Layout.fillHeight:true; clip:true; spacing:3
            model:engine.teamSeasonSkaters.length + engine.teamSeasonGoalies.length + (engine.teamSeasonGoalies.length ? 1 : 0)
            delegate:Rectangle {
                required property int index
                readonly property int skaterCount:engine.teamSeasonSkaters.length
                readonly property bool separator:index===skaterCount && engine.teamSeasonGoalies.length>0
                readonly property bool goalie:index>skaterCount
                readonly property var item: separator ? null : goalie ? engine.teamSeasonGoalies[index-skaterCount-1] : engine.teamSeasonSkaters[index]
                width:ListView.view.width; height:separator?28:38; radius:8; color:separator?"transparent":Theme.surface
                Text { anchors.centerIn:parent; visible:parent.separator; text:qsTr("GARDIENS"); color:Theme.textMuted; font.pixelSize: Theme.px(9); font.bold:true }
                RowLayout { anchors.fill:parent; anchors.leftMargin:10; anchors.rightMargin:10; visible:!parent.separator
                    Text { text:parent.parent.item ? parent.parent.item.name : ""; color:Theme.text; font.pixelSize: Theme.px(9); Layout.fillWidth:true; elide:Text.ElideRight }
                    Text { text:parent.parent.goalie ? qsTr("%1 PJ · %2 V · %3 D · %4 MOY · %5").arg(parent.parent.item.games).arg(parent.parent.item.wins).arg(parent.parent.item.losses).arg(Number(parent.parent.item.gaa).toFixed(2)).arg(Number(parent.parent.item.savePct).toFixed(3)) : parent.parent.item.position + " · " + qsTr("%1 PJ · %2 B · %3 A · %4 PTS").arg(parent.parent.item.games).arg(parent.parent.item.goals).arg(parent.parent.item.assists).arg(parent.parent.item.points) + " · " + parent.parent.item.plusMinus + " +/-"; color:Theme.text; font.pixelSize: Theme.px(8) }
                }
                TapHandler { enabled:parent.item && parent.item.id>0; onTapped:page.playerSelected(parent.item.id) }
            }
            Text { anchors.centerIn:parent; visible:engine.teamSeasonSkaters.length===0 && engine.teamSeasonGoalies.length===0; text:qsTr("Aucune statistique pour cette saison"); color:Theme.textMuted; font.pixelSize: Theme.px(10) }
            ScrollBar.vertical:ScrollBar { policy:ScrollBar.AsNeeded }
        }
    }
    Component.onCompleted: engine.openTeam(engine.selectedTeam)
}
