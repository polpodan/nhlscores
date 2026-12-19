import QtQuick
import QtQuick.Layouts

// Score card used in the calendar, the team page and the Gamecenter.
// Same rules as the bar: live scores in the live colour, the losing side of
// a final greyed out.
Rectangle {
    id: card
    property var game: ({})
    property string layout: "compact"          // compact | ultra
    property bool showLogos: true
    property bool showUpcomingTime: true
    property string dateMode: "local"
    property color liveColor: Theme.live
    property color upcomingColor: Theme.textSecondary
    property color finalColor: Theme.text
    signal openRequested(int gameId)

    readonly property string state_: String(game.gameState || "")
    readonly property bool isLive: !!game.live
    readonly property bool isFinal: ["FINAL", "OFF", "OVER", "OFFICIAL"].indexOf(state_) >= 0
    readonly property bool isUpcoming: !isLive && !isFinal
    readonly property bool hasScore: isLive || isFinal
    readonly property bool ultra: layout === "ultra"
    readonly property string timeText: dateMode === "home" ? (game.homeTime || "") : (game.localTime || "")

    function statusLabel() {
        if (isFinal) return qsTr("FINAL") + (game.periodText ? "/" + game.periodText : "")
        if (isLive) {
            if (!game.intermission) return qsTr("EN DIRECT")
            const left = Theme.countdown(game.intermissionEnd)
            return qsTr("ENTRACTE") + (left ? " " + left : "")
        }
        if (state_ === "PPD") return qsTr("REPORTÉ")
        return showUpcomingTime ? (timeText || qsTr("À VENIR")) : qsTr("À VENIR")
    }
    function scoreColor(score, other) {
        if (isLive) return liveColor
        return isFinal && score < other ? Theme.textMuted : Theme.text
    }
    function nameColor(score, other) { return isFinal && score < other ? Theme.textMuted : Theme.text }

    implicitHeight: Theme.px(ultra ? 46 : 84)
    radius: Theme.radius
    color: cardHover.hovered ? Theme.surfaceHover : Theme.surface
    border.color: isLive ? Qt.rgba(liveColor.r, liveColor.g, liveColor.b, 0.55) : Theme.line

    HoverHandler { id: cardHover; cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: if (card.game.gameId) card.openRequested(Number(card.game.gameId)) }

    component StatusText: Row {
        spacing: 5
        Rectangle {
            visible: card.isLive && !card.game.intermission
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.px(7); height: width; radius: width / 2
            color: card.liveColor
            SequentialAnimation on opacity { running: card.isLive && card.visible; loops: Animation.Infinite; NumberAnimation { to: 0.25; duration: 700 } NumberAnimation { to: 1; duration: 700 } }
        }
        Text {
            text: card.statusLabel()
            color: card.isLive ? card.liveColor : card.isFinal ? card.finalColor : card.upcomingColor
            font.pixelSize: Theme.px(10)
            font.weight: Font.Black
            font.letterSpacing: 0.5
        }
    }

    component TeamLine: RowLayout {
        id: line
        property string code: ""
        property int score: 0
        property int otherScore: 0
        spacing: Theme.px(8)
        TeamLogo { code: line.code; badge: !card.showLogos; size: Theme.px(24) }
        Text {
            Layout.fillWidth: true
            text: line.code
            color: card.nameColor(line.score, line.otherScore)
            font.pixelSize: Theme.px(12); font.weight: Font.Black
            elide: Text.ElideRight
        }
        Text {
            visible: card.hasScore
            text: String(line.score)
            color: card.scoreColor(line.score, line.otherScore)
            font.pixelSize: Theme.px(18); font.weight: Font.Black; font.family: Theme.scoreFont
            horizontalAlignment: Text.AlignRight
            Layout.preferredWidth: Theme.px(22)
        }
    }

    // Live strip on the left edge, as NHL.com flags games in progress.
    Rectangle {
        visible: card.isLive
        anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
        anchors.margins: 1
        width: 3; radius: 1
        color: card.liveColor
    }

    // Ultra: a single scoreboard row.
    RowLayout {
        visible: card.ultra
        anchors.fill: parent
        anchors.leftMargin: Theme.px(10); anchors.rightMargin: Theme.px(10)
        spacing: Theme.px(6)
        TeamLogo { code: card.game.awayCode || ""; badge: !card.showLogos; size: Theme.px(22) }
        Text { text: card.game.awayCode || ""; color: card.nameColor(card.game.awayScore, card.game.homeScore); font.pixelSize: Theme.px(12); font.weight: Font.Black }
        Text { visible: card.hasScore; text: String(card.game.awayScore); color: card.scoreColor(card.game.awayScore, card.game.homeScore); font.pixelSize: Theme.px(16); font.weight: Font.Black; font.family: Theme.scoreFont }
        Text { text: card.hasScore ? "–" : "@"; color: Theme.textMuted; font.pixelSize: Theme.px(11) }
        Text { visible: card.hasScore; text: String(card.game.homeScore); color: card.scoreColor(card.game.homeScore, card.game.awayScore); font.pixelSize: Theme.px(16); font.weight: Font.Black; font.family: Theme.scoreFont }
        Text { text: card.game.homeCode || ""; color: card.nameColor(card.game.homeScore, card.game.awayScore); font.pixelSize: Theme.px(12); font.weight: Font.Black }
        TeamLogo { code: card.game.homeCode || ""; badge: !card.showLogos; size: Theme.px(22) }
        Item { Layout.fillWidth: true }
        ColumnLayout {
            spacing: 0
            StatusText { Layout.alignment: Qt.AlignRight }
            Text { visible: card.isLive && text !== ""; Layout.alignment: Qt.AlignRight; text: card.game.periodText || ""; color: Theme.textMuted; font.pixelSize: Theme.px(9); font.weight: Font.DemiBold }
        }
    }

    // Compact: status line, then both teams side by side.
    ColumnLayout {
        visible: !card.ultra
        anchors.fill: parent
        anchors.leftMargin: Theme.px(12); anchors.rightMargin: Theme.px(12)
        anchors.topMargin: Theme.px(7); anchors.bottomMargin: Theme.px(6)
        spacing: Theme.px(3)

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            StatusText {}
            Text {
                Layout.fillWidth: true
                text: card.isLive ? (card.game.periodText || "") : card.isUpcoming ? (card.game.venue || "") : ""
                color: card.isLive ? Theme.textSecondary : Theme.textMuted
                font.pixelSize: Theme.px(10)
                font.weight: card.isLive ? Font.Bold : Font.Medium
                elide: Text.ElideRight
            }
            Rectangle {
                visible: (card.game.situationText || "") !== ""
                radius: 3
                color: card.liveColor
                implicitWidth: situation.implicitWidth + 10
                implicitHeight: situation.implicitHeight + 4
                Text { id: situation; anchors.centerIn: parent; text: card.game.situationText || ""; color: "#ffffff"; font.pixelSize: Theme.px(8); font.weight: Font.Black }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Theme.px(14)
            TeamLine { Layout.fillWidth: true; code: card.game.awayCode || ""; score: card.game.awayScore || 0; otherScore: card.game.homeScore || 0 }
            TeamLine { Layout.fillWidth: true; code: card.game.homeCode || ""; score: card.game.homeScore || 0; otherScore: card.game.awayScore || 0 }
        }
    }
}
