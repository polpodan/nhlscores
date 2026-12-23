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
            // Records rank by the points they are worth, shootouts by wins then
            // fewest losses, streaks from the longest winning to the longest losing.
            if (sortKey === "diff") return Number(row.goalFor || 0) - Number(row.goalAgainst || 0)
            if (sortKey === "shootouts") return Number(row.shootoutWins || 0) * 100 - Number(row.shootoutLosses || 0)
            if (sortKey === "home") return Number(row.homeWins || 0) * 2 + Number(row.homeOtLosses || 0)
            if (sortKey === "away") return Number(row.roadWins || 0) * 2 + Number(row.roadOtLosses || 0)
            if (sortKey === "l10") return Number(row.l10Wins || 0) * 2 + Number(row.l10OtLosses || 0)
            if (sortKey === "streak") {
                const streak = String(row.streak || "")
                return Number(streak.replace(/\D/g, "")) * (streak.startsWith("W") ? 1 : -1)
            }
            return Number(row[sortKey] || 0)
        }
        const byPoints = (a, b) => page.compareTeams(a, b)
        const bySort = (a, b) => {
            const delta = metric(a) - metric(b)
            if (delta) return delta * (sortAscending ? 1 : -1)
            return page.compareTeams(a, b)
        }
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
                const divisionRows = all.filter(row => row.division === divisionName).sort(bySort)
                result.push(headerItem("division", ({Atlantic: qsTr("ATLANTIQUE"), Metropolitan: qsTr("MÉTROPOLITAINE"), Central: qsTr("CENTRALE"), Pacific: qsTr("PACIFIQUE")})[divisionName] || divisionName.toUpperCase()))
                result.push(...divisionRows.map(teamItem))
            }
            return result
        }
        let rows = all
        if (scope === "eastern" || scope === "western")
            rows = rows.filter(row => String(row.conference).toLowerCase().indexOf(scope) >= 0)
        rows = rows.slice().sort(bySort)
        return rows.map(teamItem)
    }

    Component.onCompleted: engine.loadStandings()

    // Every view shows the same columns. low: lower is better, so the first tap
    // sorts upward · fields: a won-lost record made of several fields of the row.
    readonly property var columns: [
        {key: "games", label: qsTr("PJ"), tip: qsTr("Matchs joués"), width: 26},
        {key: "wins", label: qsTr("V", "victoires"), tip: qsTr("Victoires"), width: 26},
        {key: "losses", label: qsTr("D", "défaites"), tip: qsTr("Défaites"), width: 26, low: true},
        {key: "ot", label: qsTr("DP", "défaites en prolongation"), tip: qsTr("Défaites en prolongation ou en tirs de barrage"), width: 28, low: true},
        {key: "points", label: qsTr("PTS"), tip: qsTr("Points"), width: 30, strong: true},
        {key: "goalFor", label: qsTr("BP", "buts pour"), tip: qsTr("Buts pour"), width: 30},
        {key: "goalAgainst", label: qsTr("BC", "buts contre"), tip: qsTr("Buts contre"), width: 30, low: true},
        {key: "diff", label: qsTr("DIFF"), tip: qsTr("Différence de buts"), width: 36},
        {key: "home", label: qsTr("DOM"), tip: qsTr("Domicile"), width: 48, fields: ["homeWins", "homeLosses", "homeOtLosses"]},
        {key: "away", label: qsTr("EXT"), tip: qsTr("Extérieur"), width: 48, fields: ["roadWins", "roadLosses", "roadOtLosses"]},
        {key: "l10", label: qsTr("10 DER."), tip: qsTr("10 derniers"), width: 44, fields: ["l10Wins", "l10Losses", "l10OtLosses"]},
        {key: "shootouts", label: qsTr("TB", "tirs de barrage"), tip: qsTr("Tirs de barrage"), width: 34, fields: ["shootoutWins", "shootoutLosses"]},
        {key: "streak", label: qsTr("SÉQ."), tip: qsTr("Série"), width: 38}
    ]
    readonly property int columnGap: Theme.px(4)
    readonly property real statsWidth: {
        let total = 8
        for (const column of columns) total += Theme.px(column.width) + columnGap
        return total
    }
    // The team column takes the room left; below its minimum, the statistics
    // scroll sideways instead.
    readonly property real teamWidth: Math.max(Math.min(Theme.px(172), width * 0.42), width - statsWidth)

    function cell(row, column) {
        if (column.fields) return column.fields.map(field => Number(row[field] || 0)).join("-")
        if (column.key === "diff") { const d = Number(row.goalFor || 0) - Number(row.goalAgainst || 0); return (d > 0 ? "+" : "") + d }
        if (column.key === "streak") return String(row.streak || "—")
        return String(row[column.key] ?? 0)
    }
    function sortBy(column) {
        // The wild card view only makes sense in the official order.
        if (scope === "wildcard") scope = "all"
        else if (sortKey === column.key) { sortAscending = !sortAscending; return }
        sortKey = column.key
        sortAscending = !!column.low
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

        Text { text: qsTr("CLASSEMENT"); color: Theme.text; font.pixelSize: Theme.px(16); font.weight: Font.Black; Layout.fillWidth: true }
        Flow {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: [{label:qsTr("Ligue"),value:"all"},{label:qsTr("Wild Card"),value:"wildcard"},{label:qsTr("Divisions"),value:"division"},{label:qsTr("Est"),value:"eastern"},{label:qsTr("Ouest"),value:"western"}]
                delegate: Chip { required property var modelData; text: modelData.label; checked: page.scope === modelData.value; onClicked: page.scope = modelData.value }
            }
        }

        // Column headers. This Flickable also drives the sideways scrolling of
        // the rows below: they follow its contentX.
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: Theme.px(24)
            Text {
                x: 6; height: statsFlick.headingHeight; verticalAlignment: Text.AlignVCenter
                text: qsTr("ÉQUIPE"); color: Theme.textMuted; font.pixelSize: Theme.px(9); font.weight: Font.Black
            }
            Flickable {
                id: statsFlick
                readonly property int headingHeight: Theme.px(18)
                readonly property bool overflows: contentWidth > width + 1
                x: page.teamWidth; width: parent.width - x; height: parent.height
                clip: true
                interactive: false
                contentWidth: Math.max(width, page.statsWidth)
                contentHeight: height
                boundsBehavior: Flickable.StopAtBounds
                function scrollBy(delta) { contentX = Math.max(0, Math.min(contentWidth - width, contentX - delta)) }
                onWidthChanged: scrollBy(0)
                ScrollBar.horizontal: ScrollBar {
                    height: Theme.px(4)
                    policy: statsFlick.overflows ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
                }
                Row {
                    spacing: page.columnGap
                    Repeater {
                        model: page.columns
                        delegate: Text {
                            id: heading
                            required property var modelData
                            readonly property bool sorted: page.scope !== "wildcard" && page.sortKey === modelData.key
                            width: Theme.px(modelData.width); height: statsFlick.headingHeight
                            text: (sorted ? (page.sortAscending ? "▴" : "▾") : "") + modelData.label
                            color: sorted || modelData.strong ? Theme.text : Theme.textMuted
                            font.pixelSize: Theme.px(9); font.weight: Font.Black
                            horizontalAlignment: Text.AlignRight; verticalAlignment: Text.AlignVCenter
                            HoverHandler { id: headingHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: page.sortBy(heading.modelData) }
                            ToolTip.visible: headingHover.hovered
                            ToolTip.text: modelData.tip
                            ToolTip.delay: 500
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
                      : rowType === "separator" ? 6 : Theme.px(34)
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
                    x: 6; width: page.teamWidth - x - 4; height: parent.height
                    spacing: 2
                    Text { text: teamRow.modelData.rank !== undefined && page.scope === "all" ? String(teamRow.index + 1) : ""; color: Theme.textMuted; font.pixelSize: Theme.px(9); font.weight: Font.Bold; Layout.preferredWidth: page.scope === "all" ? Theme.px(18) : 0 }
                    TeamLogo { code: teamRow.modelData.code || ""; size: Theme.px(24); Layout.rightMargin: 6 }
                    Text {
                        Layout.fillWidth: true
                        text: (teamRow.clinch ? teamRow.clinch.toLowerCase() + " – " : "") + (teamRow.modelData.name || teamRow.modelData.code || "")
                        color: teamRow.clinch.toLowerCase() === "e" ? Theme.textMuted : Theme.text
                        font.pixelSize: Theme.px(11); font.weight: Font.Bold
                        elide: Text.ElideRight
                    }
                }
                Item {
                    visible: teamRow.rowType === "team"
                    x: page.teamWidth; width: parent.width - x; height: parent.height
                    clip: true
                    Row {
                        x: -statsFlick.contentX
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: page.columnGap
                        Repeater {
                            model: teamRow.rowType === "team" ? page.columns : []
                            delegate: Text {
                                required property var modelData
                                readonly property bool sorted: page.scope !== "wildcard" && page.sortKey === modelData.key
                                width: Theme.px(modelData.width)
                                text: page.cell(teamRow.modelData, modelData)
                                color: modelData.key === "diff" ? (text.startsWith("+") ? Theme.win : text.startsWith("-") ? Theme.loss : Theme.textSecondary)
                                     : modelData.strong || sorted ? Theme.text : Theme.textSecondary
                                font.pixelSize: Theme.px(modelData.strong ? 12 : 10)
                                font.weight: modelData.strong ? Font.Black : sorted ? Font.Bold : Font.Medium
                                font.family: Theme.scoreFont
                                horizontalAlignment: Text.AlignRight
                            }
                        }
                    }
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

            // Sideways scrolling: horizontal wheel or touchpad, or Shift + wheel.
            // The plain vertical wheel matches neither and scrolls the list.
            Item {
                anchors.fill: parent; z: 2
                WheelHandler {
                    orientation: Qt.Horizontal
                    enabled: statsFlick.overflows
                    onWheel: event => statsFlick.scrollBy(event.angleDelta.x)
                }
                WheelHandler {
                    acceptedModifiers: Qt.ShiftModifier
                    enabled: statsFlick.overflows
                    onWheel: event => statsFlick.scrollBy(event.angleDelta.y)
                }
            }
        }
        Text {
            Layout.fillWidth: true
            text: qsTr("x qualifié · y champion de division · z champion de conférence · p trophée des Présidents · e éliminé")
            color: Theme.textMuted; font.pixelSize: Theme.px(8); horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
        }
    }
}
