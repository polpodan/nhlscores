import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Stanley Cup bracket, one conference at a time (NHL.com bracket layout).
Item {
    id: page
    required property var engine
    signal teamSelected(string code)
    property string mode: "official"
    property string conference: "W"

    readonly property var source: mode === "projection" ? engine.playoffProjection : engine.playoffSeries
    function conferenceOf(row) {
        const value = String(row.conference || "")
        if (Number(row.round) === 4 || value === "F" || value.indexOf("Coupe") === 0) return "F"
        return value.charAt(0).toUpperCase()
    }
    function seriesFor(conf, round, count) {
        const rows = source.filter(row => conferenceOf(row) === conf && Number(row.round) === round)
            .slice().sort((a, b) => String(a.letter).localeCompare(String(b.letter)))
        const result = []
        for (let i = 0; i < count; ++i) result.push(rows[i] || {topTeam: "", bottomTeam: "", topWins: 0, bottomWins: 0})
        return result
    }
    function finalSeries() {
        return source.find(row => conferenceOf(row) === "F") || {topTeam: "", bottomTeam: "", topWins: 0, bottomWins: 0}
    }

    Component.onCompleted: { engine.loadPlayoffs(); engine.loadPlayoffProjection() }

    component SeriesBox: Rectangle {
        id: box
        property var series: ({})
        readonly property int topWins: Number(series.topWins || 0)
        readonly property int bottomWins: Number(series.bottomWins || 0)
        readonly property bool done: Math.max(topWins, bottomWins) >= 4
        implicitHeight: Theme.px(52)
        radius: Theme.radiusSmall
        color: Theme.surface
        border.color: Theme.line
        opacity: !series.topTeam && !series.bottomTeam ? 0.55 : 1
        Column {
            anchors.fill: parent
            anchors.margins: 1
            Repeater {
                model: [
                    {code: box.series.topTeam || "", wins: box.topWins, other: box.bottomWins, seed: box.series.topSeed || ""},
                    {code: box.series.bottomTeam || "", wins: box.bottomWins, other: box.topWins, seed: box.series.bottomSeed || ""}
                ]
                delegate: Rectangle {
                    id: teamSlot
                    required property var modelData
                    required property int index
                    readonly property bool eliminated: box.done && modelData.wins < modelData.other
                    width: parent.width
                    height: (box.height - 2) / 2
                    color: hover.hovered && modelData.code ? Theme.surfaceHover : "transparent"
                    Rectangle { visible: index === 0; anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line }
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 5; anchors.rightMargin: 6
                        spacing: 4
                        TeamLogo { visible: modelData.code !== ""; code: modelData.code; size: Theme.px(18); opacity: teamSlot.eliminated ? 0.45 : 1 }
                        Text {
                            Layout.fillWidth: true
                            text: modelData.code || qsTr("À déterminer")
                            color: teamSlot.eliminated || !modelData.code ? Theme.textMuted : Theme.text
                            font.pixelSize: Theme.px(modelData.code ? 10 : 8); font.weight: modelData.code ? Font.Black : Font.Medium
                            elide: Text.ElideRight
                        }
                        Text { visible: modelData.seed !== ""; text: modelData.seed; color: Theme.textMuted; font.pixelSize: Theme.px(7); font.weight: Font.Bold }
                        Text {
                            visible: modelData.code !== ""
                            text: String(modelData.wins)
                            color: modelData.wins >= 4 ? Theme.win : teamSlot.eliminated ? Theme.textMuted : Theme.text
                            font.pixelSize: Theme.px(12); font.weight: Font.Black; font.family: Theme.scoreFont
                        }
                    }
                    HoverHandler { id: hover; cursorShape: modelData.code ? Qt.PointingHandCursor : Qt.ArrowCursor }
                    TapHandler { onTapped: if (modelData.code) page.teamSelected(modelData.code) }
                }
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            TeamLogo { code: "NHL"; size: Theme.px(26) }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Text { text: qsTr("SÉRIES ÉLIMINATOIRES") + " " + (page.mode === "official" && engine.playoffYear ? engine.playoffYear : ""); color: Theme.text; font.pixelSize: Theme.px(15); font.weight: Font.Black }
                Text {
                    Layout.fillWidth: true
                    text: page.mode === "projection" ? qsTr("Projection calculée d’après le classement actuel")
                        : engine.playoffSeries.length === 0 ? qsTr("Le tableau officiel n’est pas encore publié")
                        : engine.playoffSeries.every(row => Number(row.topWins) + Number(row.bottomWins) === 0) ? qsTr("Tableau officiel · si les séries commençaient aujourd’hui")
                        : qsTr("Tableau officiel de la LNH")
                    color: Theme.textMuted; font.pixelSize: Theme.px(9); elide: Text.ElideRight
                }
            }
        }
        Flow {
            Layout.fillWidth: true
            spacing: 6
            Chip { text: qsTr("Officiel"); checked: page.mode === "official"; onClicked: { page.mode = "official"; engine.loadPlayoffs() } }
            Chip { text: qsTr("Projection"); checked: page.mode === "projection"; onClicked: { page.mode = "projection"; engine.loadPlayoffProjection() } }
            Item { width: 12; height: 1 }
            Chip { text: qsTr("Ouest"); checked: page.conference === "W"; onClicked: page.conference = "W" }
            Chip { text: qsTr("Est"); checked: page.conference === "E"; onClicked: page.conference = "E" }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 0
            Repeater {
                model: [qsTr("1ER TOUR"), qsTr("2E TOUR"), qsTr("FINALE DE CONF.")]
                delegate: Text { required property string modelData; Layout.fillWidth: true; Layout.preferredWidth: 1; text: modelData; color: Theme.textMuted; font.pixelSize: Theme.px(8); font.weight: Font.Black; horizontalAlignment: Text.AlignHCenter }
            }
        }

        Item {
            id: bracket
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: Theme.px(260)
            readonly property real columnWidth: (width - 2 * gap) / 3
            readonly property real gap: 14
            readonly property real boxHeight: Theme.px(52)

            Repeater {
                model: [{round: 1, count: 4}, {round: 2, count: 2}, {round: 3, count: 1}]
                delegate: Item {
                    id: column
                    required property var modelData
                    required property int index
                    x: index * (bracket.columnWidth + bracket.gap)
                    width: bracket.columnWidth
                    height: bracket.height
                    readonly property real slot: height / modelData.count
                    Repeater {
                        model: page.seriesFor(page.conference, column.modelData.round, column.modelData.count)
                        delegate: Item {
                            required property var modelData
                            required property int index
                            width: column.width
                            height: column.slot
                            y: index * column.slot
                            SeriesBox {
                                width: parent.width
                                height: bracket.boxHeight
                                anchors.verticalCenter: parent.verticalCenter
                                series: parent.modelData
                            }
                            // Connector toward the next round
                            Rectangle {
                                visible: column.modelData.round < 3
                                x: parent.width; y: parent.height / 2
                                width: bracket.gap / 2; height: 1; color: Theme.lineStrong
                            }
                            Rectangle {
                                visible: column.modelData.round < 3
                                x: parent.width + bracket.gap / 2
                                y: index % 2 === 0 ? parent.height / 2 : 0
                                width: 1; height: parent.height / 2 + 1; color: Theme.lineStrong
                            }
                            Rectangle {
                                visible: column.modelData.round > 1
                                x: -bracket.gap / 2; y: parent.height / 2
                                width: bracket.gap / 2; height: 1; color: Theme.lineStrong
                            }
                        }
                    }
                }
            }
        }

        // Stanley Cup Final
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            Text { Layout.alignment: Qt.AlignHCenter; text: "🏆  " + qsTr("FINALE DE LA COUPE STANLEY"); color: Theme.gold; font.pixelSize: Theme.px(10); font.weight: Font.Black }
            SeriesBox { Layout.alignment: Qt.AlignHCenter; Layout.preferredWidth: Math.min(220, page.width * 0.6); series: page.finalSeries() }
        }
    }
}
