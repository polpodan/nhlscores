import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: page
    required property var engine
    signal teamSelected(string code)
    property string scope: "all"
    property string sortKey: "points"
    property bool sortAscending: false
    function compareTeams(a, b) {
        const checks = [
            Number(b.points || 0) - Number(a.points || 0),
            Number(a.games || 0) - Number(b.games || 0),
            Number(b.regulationWins || 0) - Number(a.regulationWins || 0),
            Number(b.regulationPlusOtWins || 0) - Number(a.regulationPlusOtWins || 0),
            Number(b.wins || 0) - Number(a.wins || 0),
            (Number(b.goalFor || 0) - Number(b.goalAgainst || 0)) - (Number(a.goalFor || 0) - Number(a.goalAgainst || 0)),
        ]
        for (const delta of checks) if (delta) return delta
        return String(a.code || "").localeCompare(String(b.code || ""))
    }
    function visibleRows() {
        const all = engine.standings.slice()
        const metric = row => {
            if (sortKey === "shootouts") return Number(row.shootoutWins || 0) + Number(row.shootoutLosses || 0)
            if (sortKey === "home") return Number(row.homeWins || 0) * 2 - Number(row.homeLosses || 0)
            if (sortKey === "away") return Number(row.roadWins || 0) * 2 - Number(row.roadLosses || 0)
            if (sortKey === "l10") return Number(row.l10Wins || 0) * 2 - Number(row.l10Losses || 0)
            if (sortKey === "streak") return Number(String(row.streak || "").slice(1))
            return Number(row[sortKey] || 0)
        }
        const byPoints = (a, b) => page.compareTeams(a, b)
        const teamItem = row => Object.assign({}, row, {rowType: "team"})
        const headerItem = (rowType, label) => ({rowType, label})
        if (scope === "wildcard") {
            const result = []
            for (const conference of ["Eastern", "Western"]) {
                const confRows = all.filter(row => String(row.conference).toLowerCase().indexOf(conference.toLowerCase()) >= 0)
                result.push(headerItem("conference", conference === "Eastern" ? qsTr("CONFÉRENCE DE L’EST") : qsTr("CONFÉRENCE DE L’OUEST")))
                const divisions = conference === "Eastern" ? ["Atlantic", "Metropolitan"] : ["Central", "Pacific"]
                for (const divisionName of divisions) {
                    const divisionRows = confRows.filter(row => row.division === divisionName).sort(byPoints)
                    result.push(headerItem("division", ({Atlantic: qsTr("ATLANTIQUE"), Metropolitan: qsTr("MÉTROPOLITAINE"), Central: qsTr("CENTRALE"), Pacific: qsTr("PACIFIQUE")})[divisionName] || divisionName.toUpperCase()))
                    result.push(...divisionRows.slice(0, 3).map(teamItem))
                }
                const wildcards = confRows.filter(row => Number(row.divisionRank || 0) > 3
                    || (!Number(row.divisionRank || 0) && Number(row.wildcardRank || 0) > 0)).sort(byPoints)
                result.push(headerItem("wildcard", qsTr("QUATRIÈMES PLACES (WILD CARD)")))
                wildcards.forEach((row, index) => {
                    if (index === 2) result.push(headerItem("separator", ""))
                    result.push(teamItem(row))
                })
            }
            return result
        }
        if (scope === "division") {
            const result = []
            for (const divisionName of ["Atlantic", "Metropolitan", "Central", "Pacific"]) {
                const divisionRows = all.filter(row => row.division === divisionName).sort(byPoints)
                result.push(headerItem("division", ({Atlantic: qsTr("ATLANTIQUE"), Metropolitan: qsTr("MÉTROPOLITAINE"), Central: qsTr("CENTRALE"), Pacific: qsTr("PACIFIQUE")})[divisionName] || divisionName.toUpperCase()))
                result.push(...divisionRows.map(teamItem))
            }
            return result
        }
        let rows = all
        if (scope === "eastern" || scope === "western")
            rows = rows.filter(row => String(row.conference).toLowerCase().indexOf(scope) >= 0)
        rows = rows.slice().sort((a,b) => {
            const delta = metric(a) - metric(b)
            if (delta) return delta * (sortAscending ? 1 : -1)
            return page.compareTeams(a, b)
        })
        return rows.map(teamItem)
    }

    Component.onCompleted: engine.loadStandings()

    readonly property var columns: scope === "league"
        ? [{label: qsTr("PJ"), key: "games"}, {label: qsTr("V", "victoires"), key: "wins"}, {label: qsTr("D", "défaites"), key: "losses"}, {label: qsTr("DP", "défaites en prolongation"), key: "ot"}, {label: qsTr("PTS"), key: "points"}, {label: qsTr("BP", "buts pour"), key: "goalFor"}, {label: qsTr("BC", "buts contre"), key: "goalAgainst"}]
        : [{label: qsTr("PJ"), key: "games"}, {label: qsTr("V", "victoires"), key: "wins"}, {label: qsTr("D", "défaites"), key: "losses"}, {label: qsTr("DP", "défaites en prolongation"), key: "ot"}, {label: qsTr("PTS"), key: "points"}, {label: qsTr("DIFF"), key: "diff"}]
    function cell(row, key) {
        if (key === "diff") { const d = Number(row.goalFor || 0) - Number(row.goalAgainst || 0); return (d > 0 ? "+" : "") + d }
        return String(row[key] ?? 0)
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Text { text: qsTr("CLASSEMENT"); color: Theme.text; font.pixelSize: Theme.px(16); font.weight: Font.Black; Layout.fillWidth: true }
            ComboBox {
                visible: page.scope === "league"
                model: [{label:qsTr("Points"),value:"points"},{label:qsTr("Buts pour"),value:"goalFor"},{label:qsTr("Buts contre"),value:"goalAgainst"},{label:qsTr("Domicile"),value:"home"},{label:qsTr("Extérieur"),value:"away"},{label:qsTr("10 derniers"),value:"l10"},{label:qsTr("Tirs de barrage"),value:"shootouts"},{label:qsTr("Série"),value:"streak"}]
                textRole: "label"; currentIndex: { for (let i = 0; i < model.length; ++i) if (model[i].value === page.sortKey) return i; return 0 }
                onActivated: { page.sortKey = model[currentIndex].value; page.sortAscending = false }
            }
        }
        Flow {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: [{label:qsTr("Ligue"),value:"all"},{label:qsTr("Wild Card"),value:"wildcard"},{label:qsTr("Divisions"),value:"division"},{label:qsTr("Est"),value:"eastern"},{label:qsTr("Ouest"),value:"western"},{label:qsTr("Détaillé"),value:"league"}]
                delegate: Chip { required property var modelData; text: modelData.label; checked: page.scope === modelData.value; onClicked: page.scope = modelData.value }
            }
        }

        // Column headers
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 6; Layout.rightMargin: 8
            spacing: 2
            Text { text: qsTr("ÉQUIPE"); color: Theme.textMuted; font.pixelSize: Theme.px(8); font.weight: Font.Black; Layout.fillWidth: true }
            Repeater {
                model: page.columns
                delegate: Text {
                    required property var modelData
                    readonly property bool sorted: page.sortKey === modelData.key && (page.scope === "league" || page.scope === "all")
                    text: modelData.label + (sorted ? (page.sortAscending ? " ▲" : " ▼") : "")
                    color: sorted || modelData.key === "points" ? Theme.text : Theme.textMuted
                    font.pixelSize: Theme.px(8); font.weight: Font.Black
                    horizontalAlignment: Text.AlignRight
                    Layout.preferredWidth: Theme.px(modelData.key === "diff" || modelData.key === "goalFor" || modelData.key === "goalAgainst" ? 34 : 26)
                    TapHandler {
                        onTapped: {
                            if (modelData.key === "diff") return
                            if (page.scope !== "league" && page.scope !== "all") page.scope = "all"
                            if (page.sortKey === modelData.key) page.sortAscending = !page.sortAscending
                            else { page.sortKey = modelData.key; page.sortAscending = false }
                        }
                    }
                }
            }
        }

        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 0
            model: page.visibleRows()
            boundsBehavior: Flickable.StopAtBounds
            delegate: Rectangle {
                id: teamRow
                required property var modelData
                required property int index
                readonly property string rowType: modelData.rowType || "team"
                readonly property string clinch: String(modelData.clinch || "")
                width: ListView.view.width
                height: rowType === "conference" ? Theme.px(30) : rowType === "division" || rowType === "wildcard" ? Theme.px(26)
                      : rowType === "separator" ? 6 : page.scope === "league" ? Theme.px(50) : Theme.px(34)
                color: rowType === "conference" ? Theme.accent
                     : rowType === "team" ? (rowMouse.containsMouse ? Theme.surfaceHover : (index % 2 ? Theme.surfaceAlt : Theme.surface))
                     : "transparent"
                Text {
                    anchors.left: parent.left; anchors.leftMargin: 8; anchors.verticalCenter: parent.verticalCenter
                    visible: teamRow.rowType === "conference" || teamRow.rowType === "division" || teamRow.rowType === "wildcard"
                    text: teamRow.modelData.label || ""
                    color: teamRow.rowType === "conference" ? Theme.accentText : Theme.text
                    font.pixelSize: Theme.px(teamRow.rowType === "conference" ? 10 : 9); font.weight: Font.Black; font.letterSpacing: 0.5
                }
                Rectangle {
                    visible: teamRow.rowType === "division" || teamRow.rowType === "wildcard"
                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                    height: 2; color: Theme.accent
                }
                Rectangle {
                    visible: teamRow.rowType === "separator"
                    anchors.centerIn: parent; width: parent.width; height: 2; color: Theme.live
                }
                RowLayout {
                    visible: teamRow.rowType === "team"
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    height: Theme.px(34)
                    anchors.leftMargin: 6; anchors.rightMargin: 8
                    spacing: 2
                    Text { text: teamRow.modelData.rank !== undefined && (page.scope === "all" || page.scope === "league") ? String(teamRow.index + 1) : ""; color: Theme.textMuted; font.pixelSize: Theme.px(9); font.weight: Font.Bold; Layout.preferredWidth: (page.scope === "all" || page.scope === "league") ? Theme.px(18) : 0 }
                    TeamLogo { code: teamRow.modelData.code || ""; size: Theme.px(24); Layout.rightMargin: 6 }
                    Text {
                        Layout.fillWidth: true
                        text: (teamRow.clinch ? teamRow.clinch.toLowerCase() + " – " : "") + (teamRow.modelData.name || teamRow.modelData.code || "")
                        color: teamRow.clinch.toLowerCase() === "e" ? Theme.textMuted : Theme.text
                        font.pixelSize: Theme.px(11); font.weight: Font.Bold
                        elide: Text.ElideRight
                    }
                    Repeater {
                        model: page.columns
                        delegate: Text {
                            required property var modelData
                            text: page.cell(teamRow.modelData, modelData.key)
                            color: modelData.key === "points" ? Theme.text
                                 : modelData.key === "diff" ? (text.startsWith("+") ? Theme.win : text.startsWith("-") ? Theme.loss : Theme.textSecondary)
                                 : Theme.textSecondary
                            font.pixelSize: Theme.px(modelData.key === "points" ? 12 : 10)
                            font.weight: modelData.key === "points" ? Font.Black : Font.Medium
                            font.family: Theme.scoreFont
                            horizontalAlignment: Text.AlignRight
                            Layout.preferredWidth: Theme.px(modelData.key === "diff" || modelData.key === "goalFor" || modelData.key === "goalAgainst" ? 34 : 26)
                        }
                    }
                }
                Text {
                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                    anchors.leftMargin: Theme.px(56); anchors.rightMargin: 8; anchors.bottomMargin: 4
                    visible: page.scope === "league" && teamRow.rowType === "team"
                    text: qsTr("DOM") + " " + (teamRow.modelData.homeWins || 0) + "-" + (teamRow.modelData.homeLosses || 0) + "-" + (teamRow.modelData.homeOtLosses || 0)
                        + "   " + qsTr("EXT") + " " + (teamRow.modelData.roadWins || 0) + "-" + (teamRow.modelData.roadLosses || 0) + "-" + (teamRow.modelData.roadOtLosses || 0)
                        + "   " + qsTr("10 DER.") + " " + (teamRow.modelData.l10Wins || 0) + "-" + (teamRow.modelData.l10Losses || 0) + "-" + (teamRow.modelData.l10OtLosses || 0)
                        + "   " + qsTr("TB", "tirs de barrage") + " " + (teamRow.modelData.shootoutWins || 0) + "-" + (teamRow.modelData.shootoutLosses || 0)
                        + "   " + qsTr("SÉQ.") + " " + (teamRow.modelData.streak || "—")
                    color: Theme.textMuted; font.pixelSize: Theme.px(8); elide: Text.ElideRight
                }
                MouseArea { id: rowMouse; anchors.fill: parent; hoverEnabled: true; visible: teamRow.rowType === "team"; cursorShape: Qt.PointingHandCursor; onClicked: page.teamSelected(teamRow.modelData.code) }
            }
            Text {
                anchors.centerIn: parent
                visible: engine.standings.length === 0
                text: qsTr("Chargement du classement…")
                color: Theme.textMuted
                font.pixelSize: Theme.px(12)
            }
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        }
        Text {
            Layout.fillWidth: true
            text: qsTr("x qualifié · y champion de division · z champion de conférence · p trophée des Présidents · e éliminé")
            color: Theme.textMuted; font.pixelSize: Theme.px(8); horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
        }
    }
}
