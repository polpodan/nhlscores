import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: page
    required property var engine
    signal gameSelected(int gameId)
    property int shownYear: new Date().getFullYear()
    property int shownMonth: new Date().getMonth() + 1
    property string selectedDay: engine.selectedDate
    function changeMonth(delta) {
        const d = new Date(shownYear, shownMonth - 1 + delta, 1)
        shownYear = d.getFullYear(); shownMonth = d.getMonth() + 1
        engine.loadCalendarMonth(shownYear, shownMonth)
    }
    Component.onCompleted: { engine.loadCalendarMonth(shownYear, shownMonth); engine.loadDay(selectedDay) }
    ColumnLayout {
        anchors.fill: parent; spacing: 8
        RowLayout {
            Layout.fillWidth: true
            Chip { text: "‹"; onClicked: page.changeMonth(-1) }
            Text { Layout.fillWidth: true; text: Qt.locale().monthName(page.shownMonth - 1, Locale.LongFormat)  /* monthName() is 0-based */.toUpperCase(); color: Theme.text; font.pixelSize: Theme.px(15); font.weight: Font.Black; horizontalAlignment: Text.AlignHCenter }
            ComboBox {
                id: calendarYear
                model: { const years = []; for (let y = Math.max(new Date().getFullYear(), page.shownYear); y >= 2006; --y) years.push(String(y)); return years }
                currentIndex: Math.max(0, Math.max(new Date().getFullYear(), page.shownYear) - page.shownYear)
                onActivated: { page.shownYear = Number(currentText); engine.loadCalendarMonth(page.shownYear, page.shownMonth) }
                implicitWidth: 78
            }
            Chip { text: "›"; onClicked: page.changeMonth(1) }
            Chip {
                text: qsTr("Aujourd’hui")
                onClicked: {
                    const d = new Date()
                    page.shownYear = d.getFullYear(); page.shownMonth = d.getMonth() + 1
                    page.selectedDay = Qt.formatDate(d, "yyyy-MM-dd")
                    engine.loadCalendarMonth(page.shownYear, page.shownMonth)
                    engine.loadDay(page.selectedDay)
                    engine.setDate(page.selectedDay)
                }
            }
        }
        RowLayout { Layout.fillWidth: true; Repeater { model: [1, 2, 3, 4, 5, 6, 0].map(day => Qt.locale().dayName(day, Locale.NarrowFormat).toUpperCase()); delegate: Text { required property string modelData; Layout.fillWidth: true; text: modelData; horizontalAlignment: Text.AlignHCenter; color: Theme.textMuted; font.pixelSize: Theme.px(9); font.bold: true } } }
        GridView {
            id: calendarGrid
            Layout.fillWidth: true; Layout.preferredHeight: Math.min(210, width * 0.72)
            cellWidth: width / 7; cellHeight: height / 6; interactive: false; clip: true
            model: 42
            delegate: Rectangle {
                required property int index
                readonly property var first: new Date(page.shownYear, page.shownMonth - 1, 1)
                readonly property int offset: (first.getDay() + 6) % 7
                readonly property var dateValue: new Date(page.shownYear, page.shownMonth - 1, index - offset + 1)
                readonly property string iso: dateValue.getFullYear() + "-" + String(dateValue.getMonth()+1).padStart(2,"0") + "-" + String(dateValue.getDate()).padStart(2,"0")
                width: GridView.view.cellWidth - 3; height: GridView.view.cellHeight - 3; radius: 8
                color: iso === page.selectedDay ? Theme.accent : Theme.surface
                opacity: dateValue.getMonth() + 1 === page.shownMonth ? 1 : 0.35
                Column { anchors.centerIn: parent; spacing: 2
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: dateValue.getDate(); color: iso === page.selectedDay ? Theme.accentText : Theme.text; font.pixelSize: Theme.px(11); font.weight: Font.Black }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: engine.calendarCounts[iso] > 0 ? qsTr("%1 m.", "nombre de matchs").arg(engine.calendarCounts[iso]) : ""; color: iso === page.selectedDay ? Theme.accentText : Theme.textMuted; font.pixelSize: Theme.px(7); font.weight: Font.Bold }
                }
                TapHandler { onTapped: { page.selectedDay = parent.iso; engine.loadDay(parent.iso); engine.setDate(parent.iso) } }
            }
        }
        RowLayout { Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: Qt.locale().toString(new Date(page.selectedDay + "T12:00:00"), qsTr("dddd d MMMM")).toUpperCase(); color: Theme.text; font.pixelSize: Theme.px(10); font.weight: Font.Black }
            Item { implicitHeight: 1 }
        }
        ListView {
            Layout.fillWidth: true; Layout.fillHeight: true; clip: true; spacing: 4; model: engine.dayGames
            delegate: GameCard {
                required property var model
                width: ListView.view.width
                game: model
                layout: "ultra"
                showLogos: engine.showLogos
                dateMode: engine.dateMode
                liveColor: engine.liveColor
                upcomingColor: engine.upcomingColor || Theme.text
                finalColor: engine.finalColor || Theme.text
                onOpenRequested: gameId => page.gameSelected(gameId)
            }
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        }
    }
}
