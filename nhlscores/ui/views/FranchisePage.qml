import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// All-time leaders of a franchise or of the whole league, same look as the league leaders page.
Item {
    id: page
    required property var engine
    signal playerSelected(int playerId)
    property string category: "points"
    property bool goalies: false
    property bool activeOnly: false
    property string position: "all"
    property int seasonType: 2
    property bool allTeams: false
    readonly property var teamChoices: [{code: "NHL", name: qsTr("Toutes les équipes")}].concat(Array.from(engine.teams))

    readonly property var categories: goalies
        ? [{label: qsTr("Victoires"), value: "wins"}, {label: qsTr("Blanchissages"), value: "shutouts"}, {label: qsTr("Matchs"), value: "gamesPlayed"}]
        : [{label: qsTr("Points"), value: "points"}, {label: qsTr("Buts"), value: "goals"}, {label: qsTr("Aides"), value: "assists"}, {label: qsTr("Matchs"), value: "gamesPlayed"}]

    function load() { engine.loadFranchiseLeaders(allTeams ? "NHL" : engine.selectedTeam, category, goalies, seasonType, engine.franchiseLeadersLimit, activeOnly, position) }
    // "PIT, WSH, NYR +6": a long career would push the name out.
    function teamList(codes) {
        const list = Array.from(codes || [])
        return list.length > 4 ? list.slice(0, 3).join(", ") + " +" + (list.length - 3) : list.join(", ")
    }
    Component.onCompleted: load()

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            TeamLogo { code: page.allTeams ? "NHL" : engine.selectedTeam; size: Theme.px(28) }
            Text { text: page.allTeams ? qsTr("RECORDS DE LA LNH") : qsTr("RECORDS DE FRANCHISE"); color: Theme.text; font.pixelSize: Theme.px(16); font.weight: Font.Black; Layout.fillWidth: true; elide: Text.ElideRight }
            ComboBox {
                Layout.preferredWidth: 170
                model: page.teamChoices; textRole: "name"
                currentIndex: { if (page.allTeams) return 0; for (let i = 1; i < model.length; ++i) if (model[i].code === engine.selectedTeam) return i; return 0 }
                onActivated: index => {
                    page.allTeams = index === 0
                    if (index > 0) engine.setTeam(model[index].code)
                    page.load()
                }
            }
        }
        StatFilters {
            Layout.fillWidth: true
            seasonType: page.seasonType
            goalies: page.goalies
            category: page.category
            position: page.position
            categories: page.categories
            toggleText: qsTr("Actifs seulement")
            toggleChecked: page.activeOnly
            onSeasonTypeChosen: value => { page.seasonType = value; page.load() }
            onGoaliesChosen: value => { page.goalies = value; page.position = "all"; page.category = value ? "wins" : "points"; page.load() }
            onCategoryChosen: value => { page.category = value; page.load() }
            onPositionChosen: value => { page.position = value; page.load() }
            onToggleClicked: { page.activeOnly = !page.activeOnly; page.load() }
        }

        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: engine.franchiseLeaders
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            delegate: LeaderRow {
                required property var modelData
                required property int index
                width: ListView.view.width
                rank: index + 1
                name: modelData.name || ""
                active: !!modelData.active
                details: [page.allTeams ? page.teamList(modelData.teams) : "", modelData.position || ""].filter(part => part).join(" · ")
                value: String(modelData.value ?? "")
                onClicked: if (modelData.id) page.playerSelected(Number(modelData.id))
            }
            Text {
                anchors.centerIn: parent
                width: parent.width - 24
                horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                visible: parent.count === 0
                text: engine.franchiseLoading ? qsTr("Chargement des records…")
                    : engine.franchiseError ? qsTr("Les records n’ont pas pu être chargés. Réessaie plus tard.")
                    : qsTr("Aucun record pour ces filtres.")
                color: engine.franchiseError ? Theme.loss : Theme.textMuted; font.pixelSize: Theme.px(10)
            }
        }
    }
}
