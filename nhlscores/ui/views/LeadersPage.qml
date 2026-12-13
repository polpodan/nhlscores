import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// League leaders for one season. Same filters and same ranking rows as the
// Records tab (StatFilters, LeaderRow).
Item {
    id: page
    required property var engine
    signal playerSelected(int playerId)
    property string season: "current"
    property int seasonType: 2
    property bool goalies: false
    property bool rookiesOnly: false
    property string position: "all"
    property string category: "skaterPoints"

    readonly property var categories: goalies
        ? [{label: qsTr("Victoires"), value: "goalieWins"}, {label: qsTr("Blanchissages"), value: "goalieShutouts"},
           {label: qsTr("Moyenne"), value: "goalieGaa"}, {label: qsTr("% d’arrêts"), value: "goalieSavePct"}]
        : [{label: qsTr("Points"), value: "skaterPoints"}, {label: qsTr("Buts"), value: "skaterGoals"},
           {label: qsTr("Aides"), value: "skaterAssists"}, {label: qsTr("Pénalités"), value: "skaterPim"}]
    readonly property var rows: (engine.leaderGroups || {})[category] || []

    // Every category is fetched at once: switching category is instant, only
    // the season and player filters reload.
    function load() { engine.loadAllLeaders(season, seasonType, rookiesOnly, goalies ? "G" : position) }
    function seasonChoices() {
        const today = new Date()
        const currentStart = today.getMonth() >= 9 ? today.getFullYear() : today.getFullYear() - 1
        const choices = [{label: qsTr("Saison actuelle (%1)").arg(currentStart + "–" + String(currentStart + 1).slice(-2)), value: "current"}]
        for (let start = currentStart - 1; start >= 1917; --start)
            choices.push({label: start + "–" + String(start + 1).slice(-2), value: String(start) + String(start + 1)})
        return choices
    }
    function formatValue(category, value) {
        if (category === "goalsAgainstAverage") return Number(value).toFixed(2)
        if (category === "savePctg") return Number(value).toFixed(3).replace(/^0/, "")
        return String(value ?? "")
    }

    Component.onCompleted: load()

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text { text: qsTr("MENEURS"); color: Theme.text; font.pixelSize: Theme.px(16); font.weight: Font.Black; Layout.fillWidth: true; elide: Text.ElideRight }
            ComboBox {
                Layout.preferredWidth: 170
                model: page.seasonChoices(); textRole: "label"
                currentIndex: { for (let i = 0; i < model.length; ++i) if (model[i].value === page.season) return i; return 0 }
                onActivated: { page.season = model[currentIndex].value; page.load() }
            }
        }
        StatFilters {
            Layout.fillWidth: true
            seasonType: page.seasonType
            goalies: page.goalies
            category: page.category
            position: page.position
            categories: page.categories
            toggleText: qsTr("Recrues")
            toggleChecked: page.rookiesOnly
            onSeasonTypeChosen: value => { page.seasonType = value; page.load() }
            onGoaliesChosen: value => { page.goalies = value; page.position = "all"; page.category = value ? "goalieWins" : "skaterPoints"; page.load() }
            onCategoryChosen: value => page.category = value
            onPositionChosen: value => { page.position = value; page.load() }
            onToggleClicked: { page.rookiesOnly = !page.rookiesOnly; page.load() }
        }
        Text {
            Layout.fillWidth: true
            visible: page.engine.leadersLoading || page.engine.leadersError.length > 0
            text: page.engine.leadersLoading ? qsTr("Chargement des meneurs…") : qsTr("Certains classements n’ont pas pu être chargés : %1").arg(page.engine.leadersError)
            color: page.engine.leadersError.length > 0 ? Theme.loss : Theme.textMuted; font.pixelSize: Theme.px(9); wrapMode: Text.WordWrap
        }

        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: page.rows
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            delegate: LeaderRow {
                required property var modelData
                required property int index
                width: ListView.view.width
                rank: index + 1
                team: modelData.team || ""
                name: modelData.name || ""
                details: [modelData.team || "", modelData.position || ""].filter(part => part).join(" · ")
                value: page.formatValue(modelData.category, modelData.value)
                onClicked: if (modelData.id) page.playerSelected(Number(modelData.id))
            }
            Text {
                anchors.centerIn: parent
                visible: parent.count === 0 && !page.engine.leadersLoading
                text: page.engine.leadersError ? qsTr("Aucun classement disponible.") : qsTr("Aucune statistique pour ces filtres.")
                color: Theme.textMuted; font.pixelSize: Theme.px(10)
            }
        }
    }
}
