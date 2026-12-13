import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: page
    required property var engine
    signal gameSelected(int gameId)
    signal backRequested()
    property int shownYear: new Date().getFullYear()
    property int shownMonth: new Date().getMonth() + 1

    function shiftMonth(delta) {
        const date = new Date(shownYear, shownMonth - 1 + delta, 1)
        shownYear = date.getFullYear()
        shownMonth = date.getMonth() + 1
    }
    function gameFor(isoDate) {
        const dateField = engine.dateMode === "home" ? "homeDate" : "localDate"
        return engine.teamScheduleFull.find(game => game[dateField] === isoDate) || null
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 8
        RowLayout {
            Layout.fillWidth: true
            Chip { text: qsTr("‹ Équipe"); onClicked: page.backRequested() }
            Chip { text: "‹"; onClicked: page.shiftMonth(-1) }
            Text {
                Layout.fillWidth: true
                text: (Qt.locale().monthName(page.shownMonth - 1, Locale.LongFormat)  /* monthName() is 0-based */ + " " + page.shownYear).toUpperCase()
                color: Theme.text; font.pixelSize: Theme.px(15); font.weight: Font.Black; horizontalAlignment: Text.AlignHCenter
            }
            Chip { text: "›"; onClicked: page.shiftMonth(1) }
            Chip { text: qsTr("Aujourd’hui"); onClicked: { const d = new Date(); page.shownYear = d.getFullYear(); page.shownMonth = d.getMonth() + 1 } }
        }
        RowLayout {
            Layout.fillWidth: true
            Repeater {
                model: [1, 2, 3, 4, 5, 6, 0].map(day => Qt.locale().dayName(day, Locale.NarrowFormat).toUpperCase())
                delegate: Text { required property string modelData; Layout.fillWidth: true; text: modelData; horizontalAlignment: Text.AlignHCenter; color: Theme.textMuted; font.pixelSize: Theme.px(9); font.bold: true }
            }
        }
        GridView {
            id: monthGrid
            Layout.fillWidth: true; Layout.fillHeight: true
            cellWidth: width / 7; cellHeight: Math.max(54, height / 6)
            interactive: false; clip: true; model: 42
            delegate: Rectangle {
                required property int index
                readonly property var firstDay: new Date(page.shownYear, page.shownMonth - 1, 1)
                readonly property int offset: (firstDay.getDay() + 6) % 7   // weeks start on Monday
                readonly property var dateValue: new Date(page.shownYear, page.shownMonth - 1, index - offset + 1)
                readonly property bool inMonth: dateValue.getMonth() + 1 === page.shownMonth
                readonly property string isoDate: dateValue.getFullYear() + "-" + String(dateValue.getMonth() + 1).padStart(2, "0") + "-" + String(dateValue.getDate()).padStart(2, "0")
                readonly property var game: inMonth ? page.gameFor(isoDate) : null
                width: monthGrid.cellWidth - 3; height: monthGrid.cellHeight - 3
                radius: 7
                color: game ? (home ? Theme.surfaceAlt : Theme.surface) : Theme.bg
                opacity: inMonth ? 1 : 0.24
                border.color: game ? Theme.line : Theme.line
                readonly property bool home: !!game && game.homeCode === page.engine.selectedTeam
                readonly property bool finished: !!game && ["FINAL", "OFF", "OVER", "OFFICIAL"].includes(game.gameState)
                readonly property int goalsFor: !game ? 0 : home ? game.homeScore : game.awayScore
                readonly property int goalsAgainst: !game ? 0 : home ? game.awayScore : game.homeScore
                readonly property bool today: isoDate === Qt.formatDate(new Date(), "yyyy-MM-dd")
                Rectangle { visible: today; anchors.fill: parent; radius: parent.radius; color: "transparent"; border.color: Theme.accent; border.width: 2 }
                Text { x: 4; y: 3; text: dateValue.getDate(); color: Theme.textMuted; font.pixelSize: Theme.px(8); font.weight: Font.Bold }
                ColumnLayout {
                    visible: !!game
                    anchors.centerIn: parent; anchors.verticalCenterOffset: 4
                    spacing: 1
                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 2
                        Text { text: home ? qsTr("vs") : "@"; color: Theme.textMuted; font.pixelSize: Theme.px(7) }
                        TeamLogo { code: game ? (home ? game.awayCode : game.homeCode) : ""; size: Math.min(22, monthGrid.cellWidth * 0.4) }
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: !game ? "" : finished ? (goalsFor > goalsAgainst ? "V " : "D ") + goalsFor + "-" + goalsAgainst
                            : game.live ? qsTr("EN DIRECT") : (engine.dateMode === "home" ? game.homeTime : game.localTime)
                        color: !game ? Theme.text : finished ? (goalsFor > goalsAgainst ? Theme.win : Theme.loss) : game.live ? Theme.live : Theme.textSecondary
                        font.pixelSize: Theme.px(8); font.weight: Font.Black
                    }
                }
                HoverHandler { cursorShape: game ? Qt.PointingHandCursor : Qt.ArrowCursor }
                TapHandler { onTapped: if (game && game.gameId) page.gameSelected(Number(game.gameId)) }
            }
        }
        Text { text: qsTr("Fond plus clair : à domicile · clique sur un match pour ouvrir le Gamecenter"); color: Theme.textMuted; font.pixelSize: Theme.px(8); Layout.alignment: Qt.AlignHCenter }
    }
    // Opened directly (not from the team page): load the schedule.
    Component.onCompleted: if (engine.teamScheduleFull.length === 0) engine.openTeam(engine.selectedTeam)
}
