import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Player page in the spirit of NHL.com: team-coloured hero, bio grid,
// featured stats, last five games and season-by-season history.
Item {
    id: card
    required property var engine
    property real contentScale: 1.0
    property bool careerSelected: false
    property bool playoffsSelected: false
    signal closeRequested()
    signal teamRequested(string code)

    readonly property var p: engine.playerDetail || ({})
    readonly property bool goalie: p.position === "G"
    readonly property color teamColour: Theme.teamColor(p.team)

    function px(size) { return Theme.px(size * contentScale) }
    function age() {
        if (!p.birthDate) return ""
        const birth = new Date(p.birthDate)
        const end = p.deathDate ? new Date(p.deathDate) : new Date()
        let years = end.getFullYear() - birth.getFullYear()
        if (end.getMonth() < birth.getMonth() || (end.getMonth() === birth.getMonth() && end.getDate() < birth.getDate())) years--
        return years >= 0 ? years : ""
    }
    // Same rule as the plasmoid: a recorded death date, or a retired player older than 95.
    function deceased() { return !!p.deathDate || (!p.active && Number(age()) > 95) }
    function positionName(code) {
        return ({C: qsTr("Centre"), L: qsTr("Ailier gauche"), R: qsTr("Ailier droit"), D: qsTr("Défenseur"), G: qsTr("Gardien")})[code] || code || ""
    }
    function dateText(iso) { return iso ? Qt.locale().toString(new Date(iso + "T12:00:00"), qsTr("d MMMM yyyy")) : "" }
    function featured() {
        const pre = careerSelected ? (playoffsSelected ? "playoff" : "career") : (playoffsSelected ? "playoffSeason" : "")
        const key = name => pre ? pre + name.charAt(0).toUpperCase() + name.slice(1) : name
        if (goalie) {
            const games = careerSelected || playoffsSelected ? p[key("games")] : p.games
            const wins = careerSelected || playoffsSelected ? p[key("wins")] : p.seasonWins
            const losses = careerSelected || playoffsSelected ? p[key("losses")] : p.seasonLosses
            const gaa = careerSelected || playoffsSelected ? p[key("gaa")] : p.seasonGaa
            const savePct = careerSelected || playoffsSelected ? p[key("savePct")] : p.seasonSavePct
            const shutouts = careerSelected || playoffsSelected ? p[key("shutouts")] : p.seasonShutouts
            return [{label: qsTr("PJ"), value: games}, {label: qsTr("V", "victoires"), value: wins}, {label: qsTr("D", "défaites"), value: losses},
                    {label: qsTr("MOY"), value: Number(gaa || 0).toFixed(2)}, {label: qsTr("%ARR"), value: Number(savePct || 0).toFixed(3)}, {label: qsTr("BL"), value: shutouts}]
        }
        const pim = careerSelected || playoffsSelected ? p[key("pim")] : p.seasonPim
        return [{label: qsTr("PJ"), value: p[key("games")]}, {label: qsTr("B", "buts"), value: p[key("goals")]}, {label: qsTr("A", "aides"), value: p[key("assists")]},
                {label: qsTr("PTS"), value: p[key("points")]}, {label: "+/-", value: p[key("plusMinus")]}, {label: qsTr("PUN"), value: pim}]
    }
    // Width of a stat column of the season history, shared by headings and rows.
    function historyColumnWidth(index) { return px(goalie && index >= 3 ? 38 : 28) }
    function seasonRows() {
        return (p.seasonTotals || [])
            .filter(row => Number(row.gameTypeId || 2) === (playoffsSelected ? 3 : 2))
            .slice().sort((a, b) => Number(b.season || 0) - Number(a.season || 0) || Number(b.sequence || 0) - Number(a.sequence || 0))
    }
    function teamOf(row) {
        const team = row.teamName || row.teamCommonName || row.teamAbbrev || ""
        return typeof team === "string" ? team : (team[Qt.locale().name.split("_")[0]] || team.default || "")
    }

    Rectangle { anchors.fill: parent; color: Theme.bg; radius: Theme.radius + 4 }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Hero band in team colour
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: hero.implicitHeight + 24
            radius: Theme.radius + 4
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Theme.shade(card.teamColour, -35) }
                GradientStop { position: 1; color: "#000000" }
            }
            Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: parent.radius; color: "#000000"; opacity: 0.0 }
            TeamLogo { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; anchors.rightMargin: 34; code: card.p.team || "NHL"; onDark: true; size: card.px(96); opacity: 0.18 }
            Rectangle {
                z: 2
                anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 6
                width: 28; height: 28; radius: 14
                color: closeHover.hovered ? "#40ffffff" : "#22ffffff"
                Text { anchors.centerIn: parent; text: "✕"; color: "#ffffff"; font.pixelSize: 13; font.weight: Font.Bold }
                HoverHandler { id: closeHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: card.closeRequested() }
                Accessible.name: qsTr("Fermer")
                Accessible.role: Accessible.Button
            }
            RowLayout {
                id: hero
                anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 16; anchors.rightMargin: 40
                spacing: 14
                Item {
                    Layout.preferredWidth: card.px(86); Layout.preferredHeight: card.px(86)
                    Rectangle { anchors.fill: parent; radius: width / 2; color: "#ffffff"; opacity: 0.12 }
                    Image {
                        id: portrait
                        anchors.fill: parent
                        source: card.p.headshot || ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize.width: 200
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: portrait.status !== Image.Ready
                        text: (card.p.name || "?").split(" ").map(part => part[0] || "").join("").substring(0, 2).toUpperCase()
                        color: "#ffffff"; font.pixelSize: card.px(26); font.weight: Font.Black
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        Layout.fillWidth: true
                        text: card.p.loading ? qsTr("Chargement…") : (card.p.name || card.p.error || "")
                        color: "#ffffff"; font.pixelSize: card.px(20); font.weight: Font.Black
                        wrapMode: Text.WordWrap
                    }
                    Text {
                        Layout.fillWidth: true
                        text: [card.p.number ? "#" + card.p.number : "", card.positionName(card.p.position), card.p.teamName || card.p.team || ""].filter(Boolean).join("  ·  ")
                        color: "#e6e6ea"; font.pixelSize: card.px(10); font.weight: Font.Bold
                        wrapMode: Text.WordWrap
                    }
                    RowLayout {
                        spacing: 6
                        Rectangle {
                            visible: !!card.p.hallOfFame
                            radius: 3; color: Theme.gold
                            implicitWidth: hof.implicitWidth + 10; implicitHeight: hof.implicitHeight + 4
                            Text { id: hof; anchors.centerIn: parent; text: qsTr("TEMPLE DE LA RENOMMÉE"); color: "#000000"; font.pixelSize: card.px(8); font.weight: Font.Black }
                        }
                        Rectangle {
                            visible: !card.p.loading && !!card.p.name && !card.p.active
                            radius: 3; color: "#ffffff"; opacity: 0.85
                            implicitWidth: retired.implicitWidth + 10; implicitHeight: retired.implicitHeight + 4
                            Text { id: retired; anchors.centerIn: parent; text: card.deceased() ? qsTr("DÉCÉDÉ") : qsTr("RETRAITÉ"); color: "#000000"; font.pixelSize: card.px(8); font.weight: Font.Black }
                        }
                    }
                }
            }
        }

        ScrollView {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth
            clip: true

            ColumnLayout {
                width: scroll.availableWidth - 20
                x: 10
                spacing: 10

                Item { Layout.preferredHeight: 2 }

                // Bio grid
                GridLayout {
                    Layout.fillWidth: true
                    columns: 3
                    rowSpacing: 8; columnSpacing: 10
                    Repeater {
                        model: [
                            {label: qsTr("TAILLE"), value: card.p.height ? qsTr("%1 cm").arg(card.p.height) : ""},
                            {label: qsTr("POIDS"), value: card.p.weight ? qsTr("%1 kg").arg(card.p.weight) : ""},
                            {label: card.goalie ? qsTr("ATTRAPE") : qsTr("TIRE"), value: card.p.shootsCatches === "L" ? qsTr("Gauche") : card.p.shootsCatches === "R" ? qsTr("Droite") : ""},
                            {label: card.deceased() ? qsTr("ÂGE AU DÉCÈS") : qsTr("ÂGE"), value: String(card.age())},
                            {label: qsTr("NAISSANCE"), value: card.dateText(card.p.birthDate)},
                            {label: qsTr("LIEU"), value: [card.p.birthCity, card.p.birthState, card.p.birthCountry].filter(Boolean).join(", ")},
                            {label: qsTr("REPÊCHAGE"), value: card.p.draftYear ? card.p.draftYear + " · " + (card.p.draftTeam || "") + " · " + qsTr("%1e ronde, %2e choix").arg(card.p.draftRound).arg(card.p.draftPick) : qsTr("Non repêché")}
                        ]
                        delegate: ColumnLayout {
                            required property var modelData
                            required property int index
                            visible: modelData.value !== ""
                            Layout.fillWidth: true
                            Layout.columnSpan: index >= 5 ? 3 : 1
                            spacing: 1
                            Text { text: modelData.label; color: Theme.textMuted; font.pixelSize: card.px(8); font.weight: Font.Black }
                            Text { Layout.fillWidth: true; text: modelData.value; color: Theme.text; font.pixelSize: card.px(11); font.weight: Font.Bold; wrapMode: Text.WordWrap }
                        }
                    }
                }

                // Featured stats
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Chip { text: qsTr("Saison régulière"); checked: !card.playoffsSelected; onClicked: card.playoffsSelected = false }
                    Chip { text: qsTr("Séries"); checked: card.playoffsSelected; onClicked: card.playoffsSelected = true }
                    Item { Layout.fillWidth: true }
                    Chip { text: qsTr("Saison"); checked: !card.careerSelected; onClicked: card.careerSelected = false }
                    Chip { text: qsTr("Carrière"); checked: card.careerSelected; onClicked: card.careerSelected = true }
                }
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: statsRow.implicitHeight + 20
                    radius: Theme.radius; color: Theme.surface; border.color: Theme.line
                    RowLayout {
                        id: statsRow
                        anchors.fill: parent; anchors.margins: 10
                        spacing: 0
                        Repeater {
                            id: statsRepeater
                            model: card.featured()
                            delegate: ColumnLayout {
                                required property var modelData
                                // Equal columns, whatever the width of the value.
                                Layout.preferredWidth: statsRow.width / Math.max(1, statsRepeater.count)
                                spacing: 1
                                Text { Layout.alignment: Qt.AlignHCenter; text: modelData.value ?? "—"; color: Theme.text; font.pixelSize: card.px(20); font.weight: Font.Black; font.family: Theme.scoreFont }
                                Text { Layout.alignment: Qt.AlignHCenter; text: modelData.label; color: Theme.textMuted; font.pixelSize: card.px(8); font.weight: Font.Black }
                            }
                        }
                    }
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: (card.playoffsSelected ? qsTr("Séries") : qsTr("Saison régulière")) + " · " + (card.careerSelected ? qsTr("carrière") : (String(card.p.season || "").length === 8 ? String(card.p.season).slice(0, 4) + "-" + String(card.p.season).slice(6) : qsTr("saison en cours")))
                    color: Theme.textMuted; font.pixelSize: card.px(9)
                }

                // Last 5 games
                SectionTitle { text: qsTr("5 DERNIERS MATCHS"); visible: (card.p.last5Games || []).length > 0 }
                Repeater {
                    model: card.p.last5Games || []
                    delegate: RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 6
                        Text { text: modelData.date ? Qt.locale().toString(new Date(modelData.date + "T12:00:00"), qsTr("d MMM")) : ""; color: Theme.textMuted; font.pixelSize: card.px(9); Layout.preferredWidth: card.px(44) }
                        Text { text: modelData.home ? qsTr("vs") : "@"; color: Theme.textMuted; font.pixelSize: card.px(9) }
                        TeamLogo { code: modelData.opponent || ""; size: card.px(18) }
                        Text { text: modelData.opponent || ""; color: Theme.text; font.pixelSize: card.px(10); font.weight: Font.Black; Layout.fillWidth: true }
                        Text {
                            text: card.goalie
                                ? (modelData.decision || "–") + " · " + qsTr("%1 BA").arg(modelData.goalsAgainst) + " · " + Number(modelData.savePct || 0).toFixed(3)
                                : qsTr("%1 B  %2 A  %3 PTS").arg(modelData.goals).arg(modelData.assists).arg(modelData.points) + "  " + ((modelData.plusMinus > 0 ? "+" : "") + modelData.plusMinus) + "  " + (modelData.toi || "")
                            color: Theme.textSecondary; font.pixelSize: card.px(10); font.family: Theme.scoreFont
                        }
                    }
                }

                // Season history
                SectionTitle { text: qsTr("HISTORIQUE PAR SAISON"); detail: card.playoffsSelected ? qsTr("SÉRIES") : qsTr("SAISON RÉGULIÈRE") }
                // Headings: same margins, spacing and column widths as the rows below.
                Item {
                    Layout.fillWidth: true
                    implicitHeight: historyHeader.implicitHeight
                    RowLayout {
                        id: historyHeader
                        anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: 2; anchors.rightMargin: 2
                        spacing: 2
                        Text { text: qsTr("SAISON"); Layout.preferredWidth: card.px(54); color: Theme.textMuted; font.pixelSize: card.px(8); font.weight: Font.Black }
                        Text { text: qsTr("ÉQUIPE"); Layout.fillWidth: true; color: Theme.textMuted; font.pixelSize: card.px(8); font.weight: Font.Black }
                        Repeater {
                            model: card.goalie ? [qsTr("PJ"), qsTr("V", "victoires"), qsTr("D", "défaites"), qsTr("MOY"), qsTr("%ARR")] : [qsTr("PJ"), qsTr("B", "buts"), qsTr("A", "aides"), qsTr("PTS"), "+/-"]
                            delegate: Text { required property string modelData; required property int index; text: modelData; color: Theme.textMuted; font.pixelSize: card.px(8); font.weight: Font.Black; horizontalAlignment: Text.AlignRight; Layout.preferredWidth: card.historyColumnWidth(index) }
                        }
                    }
                }
                Repeater {
                    model: card.seasonRows()
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        Layout.preferredHeight: card.px(22)
                        color: modelData.leagueAbbrev === "NHL" ? (index % 2 ? Theme.surfaceAlt : Theme.surface) : "transparent"
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 2; anchors.rightMargin: 2
                            spacing: 2
                            Text { text: String(modelData.season || "").slice(0, 4) + "-" + String(modelData.season || "").slice(6); Layout.preferredWidth: card.px(54); color: Theme.textSecondary; font.pixelSize: card.px(9); font.family: Theme.scoreFont }
                            Text { Layout.fillWidth: true; text: card.teamOf(modelData) + (modelData.leagueAbbrev && modelData.leagueAbbrev !== "NHL" ? "  (" + modelData.leagueAbbrev + ")" : ""); color: modelData.leagueAbbrev === "NHL" ? Theme.text : Theme.textMuted; font.pixelSize: card.px(9); font.weight: Font.Bold; elide: Text.ElideRight }
                            Repeater {
                                model: card.goalie
                                    ? [modelData.gamesPlayed ?? 0, modelData.wins ?? 0, modelData.losses ?? 0, Number(modelData.goalsAgainstAvg || modelData.goalsAgainstAverage || 0).toFixed(2), Number(modelData.savePctg || 0).toFixed(3)]
                                    : [modelData.gamesPlayed ?? 0, modelData.goals ?? 0, modelData.assists ?? 0, modelData.points ?? 0, modelData.plusMinus ?? ""]
                                delegate: Text { required property var modelData; required property int index; text: String(modelData); color: Theme.textSecondary; font.pixelSize: card.px(9); font.family: Theme.scoreFont; font.weight: !card.goalie && index === 3 ? Font.Black : Font.Medium; horizontalAlignment: Text.AlignRight; Layout.preferredWidth: card.historyColumnWidth(index) }
                            }
                        }
                    }
                }
                Text { visible: !!card.p.offline; text: qsTr("Statistiques conservées hors ligne"); color: Theme.warning; font.pixelSize: card.px(9) }
                Item { Layout.preferredHeight: 8 }
            }
        }
    }
}
