import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: page
    required property var engine
    signal playerSelected(int playerId)
    property string query: ""

    Timer { id: searchDelay; interval: 450; repeat: false; onTriggered: page.engine.searchPlayers(page.query) }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10
        Text { text: qsTr("JOUEURS"); color: Theme.text; font.pixelSize: Theme.px(16); font.weight: Font.Black }
        TextField {
            id: searchField
            Layout.fillWidth: true
            placeholderText: qsTr("Rechercher un joueur (2 lettres minimum)…")
            selectByMouse: true
            onTextEdited: { page.query = text; searchDelay.restart() }
            onAccepted: { searchDelay.stop(); page.engine.searchPlayers(text) }
            leftPadding: 32
            background: Rectangle {
                radius: Theme.radius; color: Theme.surface
                border.color: searchField.activeFocus ? Theme.text : Theme.line
                Text { anchors.left: parent.left; anchors.leftMargin: 11; anchors.verticalCenter: parent.verticalCenter; text: "⌕"; color: Theme.textMuted; font.pixelSize: Theme.px(15) }
            }
        }
        Text {
            Layout.fillWidth: true
            visible: page.engine.searchLoading || page.engine.searchError.length > 0
            text: page.engine.searchLoading ? qsTr("Recherche des joueurs…") : qsTr("Impossible de charger les résultats : %1").arg(page.engine.searchError)
            color: page.engine.searchError.length > 0 ? Theme.loss : Theme.textMuted
            font.pixelSize: Theme.px(10); wrapMode: Text.WordWrap
        }
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: page.engine.players
            boundsBehavior: Flickable.StopAtBounds
            delegate: Rectangle {
                id: playerRow
                required property var modelData
                required property int index
                readonly property var p: modelData
                width: ListView.view.width
                height: Theme.px(52)
                color: rowHover.hovered ? Theme.surfaceHover : (index % 2 ? Theme.surfaceAlt : Theme.surface)
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 10; spacing: 10
                    Item {
                        Layout.preferredWidth: Theme.px(40); Layout.preferredHeight: Theme.px(40)
                        Rectangle { anchors.fill: parent; radius: width / 2; color: Theme.teamColor(playerRow.p.team || "NHL"); opacity: 0.9 }
                        Text {
                            anchors.centerIn: parent
                            visible: shot.status !== Image.Ready
                            text: String(playerRow.p.name || "?").split(" ").map(part => part[0] || "").join("").substring(0, 2).toUpperCase()
                            color: Theme.badgeText(playerRow.p.team || "NHL"); font.pixelSize: Theme.px(13); font.weight: Font.Black
                        }
                        Image { id: shot; anchors.fill: parent; source: playerRow.p.headshot || ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 96 }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 1
                        Text { Layout.fillWidth: true; text: playerRow.p.name || ""; color: Theme.text; font.pixelSize: Theme.px(12); font.weight: Font.Black; elide: Text.ElideRight }
                        Text {
                            Layout.fillWidth: true
                            text: [playerRow.p.number ? "#" + playerRow.p.number : "", playerRow.p.position || "", playerRow.p.birthCountry || "", playerRow.p.active ? "" : qsTr("Retraité")].filter(part => part).join(" · ")
                            color: Theme.textMuted; font.pixelSize: Theme.px(9); elide: Text.ElideRight
                        }
                    }
                    TeamLogo { visible: !!playerRow.p.team; code: playerRow.p.team || ""; size: Theme.px(26); opacity: playerRow.p.active ? 1 : 0.5 }
                    Text { text: "›"; color: Theme.textMuted; font.pixelSize: Theme.px(18) }
                }
                HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: if (playerRow.p.id) page.playerSelected(Number(playerRow.p.id)) }
            }
            Text {
                anchors.centerIn: parent
                width: parent.width - 40
                horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                visible: parent.count === 0 && !page.engine.searchLoading && !page.engine.searchError
                text: page.query.length > 1 ? qsTr("Aucun résultat pour « %1 »").arg(page.query) : qsTr("Tape le nom d’un joueur actuel ou retraité.")
                color: Theme.textMuted; font.pixelSize: Theme.px(11)
            }
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        }
    }
    Component.onCompleted: searchField.forceActiveFocus()
}
