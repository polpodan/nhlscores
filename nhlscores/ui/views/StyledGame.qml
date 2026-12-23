import QtQuick
import QtQuick.Layouts

// One game of the bar in the RDS, NHL.com, ESPN or Sportsnet look: two team
// rows, with the state of the game above them or, for RDS, on their right.
Item {
    id: cell
    required property var game
    required property var look          // BarStyle
    property bool finished: false
    property string statusLabel: ""    // "FINAL/PROL.", start time…
    property bool showLogos: true
    property bool showCodes: true
    property bool hovered: false
    property bool flash: false
    property color flashColor: "transparent"

    readonly property string kind: look.name
    readonly property var colors: look.colors
    readonly property bool live: !!game.live
    readonly property bool upcoming: !live && !finished
    readonly property bool wide: width >= 130
    readonly property bool sideStatus: kind === "rds" && wide
    readonly property bool framed: kind === "rds"

    // State of a live game, in two parts: period and time left.
    readonly property bool shootout: String(game.periodType || "") === "SO"
    readonly property string period: game.intermission ? qsTr("ENT.") : String(game.periodLabel || qsTr("DIRECT"))
    readonly property string clock: {
        if (!live || (shootout && !game.intermission)) return ""
        if (game.intermission) return Theme.countdown(game.intermissionEnd)
        const left = String(game.clockText || "")
        return kind === "nhl" ? left : left.replace(/^0(?=\d:)/, "")
    }
    // Last five minutes of the third period and overtime.
    readonly property bool critical: live && !game.intermission
        && (Number(game.periodNumber) > 3 || (Number(game.periodNumber) === 3 && clock !== "" && Number(game.secondsLeft) <= 300))
    readonly property real progress: {
        if (!live || game.intermission || shootout) return 0
        const length = Number(game.periodNumber) > 3 && Number(game.gameType) !== 3 ? 300 : 1200
        return Math.max(0, Math.min(1, 1 - Number(game.secondsLeft || 0) / length))
    }
    readonly property string statusLine: {
        if (!live) return statusLabel
        if (kind === "espn") return clock ? clock + " - " + period : period
        if (kind === "sportsnet") return ((clock ? clock + " " : "") + period).toUpperCase()
        return (period + (clock ? " " + clock : "")).toUpperCase()
    }
    readonly property color statusColor: live ? colors.live : finished ? colors.secondary : colors.muted

    readonly property int statusFont: Math.max(8, Math.min(12, Math.round(height * 0.115)))
    readonly property int teamFont: Math.max(10, Math.min(18, Math.round(Math.min(height * 0.155, width * (sideStatus ? 0.095 : 0.12)))))
    readonly property int logoSize: Math.max(12, Math.min(30, Math.round(Math.min(height * 0.25, width * (sideStatus ? 0.16 : 0.2)))))
    readonly property int headerHeight: sideStatus ? 0 : statusFont + (kind === "nhl" ? 7 : 6)
    readonly property bool showNetworks: kind === "nhl" && height >= 88
    readonly property int topGap: height < 70 ? 2 : 5
    readonly property real sideWidth: Math.min(66, width * 0.29)

    Rectangle {
        id: card
        anchors.fill: parent
        anchors.margins: cell.framed ? 2 : 0
        radius: cell.framed ? 4 : 0
        clip: true
        color: cell.flash ? cell.flashColor
             : cell.game.favorite ? (cell.hovered ? cell.colors.favoriteHover : cell.colors.favorite)
             : cell.hovered ? cell.colors.hover : cell.colors.cell

        // RDS underlines the games in progress.
        Rectangle {
            visible: cell.framed && cell.live
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            height: 3; radius: 1; color: cell.colors.critical
        }

        Item {
            anchors.fill: parent

            ColumnLayout {
                anchors.fill: parent
                anchors.leftMargin: cell.wide ? 9 : 6
                anchors.rightMargin: cell.sideStatus ? cell.sideWidth + 8 : cell.wide ? 9 : 6
                anchors.topMargin: cell.topGap
                anchors.bottomMargin: cell.height < 70 ? 3 : 5
                spacing: 0

                // State above the teams.
                RowLayout {
                    id: header
                    visible: !cell.sideStatus
                    Layout.alignment: Qt.AlignTop
                    Layout.fillWidth: true
                    Layout.preferredHeight: cell.headerHeight; Layout.maximumHeight: cell.headerHeight
                    spacing: 5

                    // NHL.com: badge with the period, then the clock and its progress.
                    Rectangle {
                        visible: cell.kind === "nhl"
                        Layout.preferredWidth: Math.min(badgeText.implicitWidth + 8, cell.width - 12)
                        Layout.preferredHeight: cell.statusFont + 5
                        radius: 3
                        color: cell.live ? (cell.game.intermission ? cell.colors.muted : cell.critical ? cell.colors.critical : cell.colors.live) : cell.colors.block
                        Text {
                            id: badgeText
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, cell.width - 16); elide: Text.ElideRight
                            text: cell.live ? cell.period.toUpperCase() : cell.statusLabel
                            color: !cell.live ? cell.colors.blockText : cell.game.intermission && cell.look.dark ? "#000000" : "#ffffff"
                            font.pixelSize: cell.statusFont - 1; font.weight: Font.Bold
                        }
                    }
                    Item {
                        // Left out when a narrow column has no room for it.
                        visible: cell.kind === "nhl" && cell.clock !== ""
                                 && badgeText.implicitWidth + clockText.implicitWidth + 25 <= cell.width
                        Layout.preferredWidth: clockText.implicitWidth; Layout.preferredHeight: cell.statusFont + 5
                        Text {
                            id: clockText
                            anchors.top: parent.top
                            text: cell.clock; color: cell.colors.text
                            font.pixelSize: cell.statusFont - 1; font.weight: Font.Medium
                        }
                        Rectangle {
                            visible: !cell.game.intermission
                            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                            height: 2; color: cell.colors.line
                            Rectangle { width: parent.width * cell.progress; height: parent.height; color: cell.critical ? cell.colors.critical : cell.colors.live }
                        }
                    }
                    Whistle {
                        visible: cell.kind === "nhl" && !!cell.game.clockStopped
                                 && badgeText.implicitWidth + clockText.implicitWidth + implicitWidth + 30 <= cell.width
                        size: cell.statusFont - 1; color: cell.colors.text
                    }
                    Item { visible: cell.kind === "nhl"; Layout.fillWidth: true }

                    // The others: one line of text, the networks on the right.
                    Text {
                        id: statusText
                        visible: cell.kind !== "nhl"
                        Layout.fillWidth: !headerNetworks.visible
                        text: cell.statusLine
                        color: cell.statusColor
                        font.pixelSize: cell.statusFont
                        font.weight: cell.kind === "sportsnet" ? Font.Medium : Font.Bold
                        elide: Text.ElideRight
                    }
                    Text {
                        id: headerNetworks
                        // Shown when at least a short name fits.
                        visible: (cell.kind === "espn" || cell.kind === "sportsnet") && text !== ""
                                 && cell.width - statusText.implicitWidth > 60
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignRight
                        text: String(cell.game.networks || "").split(", ")[0]
                        color: cell.kind === "sportsnet" ? cell.colors.text : cell.colors.muted
                        font.pixelSize: cell.statusFont - (cell.kind === "sportsnet" ? 1 : 0)
                        font.weight: cell.kind === "sportsnet" ? Font.Black : Font.Normal
                        font.italic: cell.kind === "sportsnet"
                        elide: Text.ElideRight
                    }
                }

                Repeater {
                    model: [
                        {code: cell.game.awayCode, score: cell.game.awayScore, other: cell.game.homeScore, record: cell.game.awayRecord},
                        {code: cell.game.homeCode, score: cell.game.homeScore, other: cell.game.awayScore, record: cell.game.homeRecord}
                    ]
                    delegate: RowLayout {
                        id: teamRow
                        required property var modelData
                        readonly property bool loser: cell.finished && modelData.score < modelData.other
                        readonly property bool faded: loser || (cell.kind === "rds" && cell.upcoming)
                        Layout.fillWidth: true; Layout.fillHeight: true
                        spacing: cell.wide && !cell.sideStatus ? 7 : 5
                        TeamLogo {
                            code: teamRow.modelData.code || ""; onDark: cell.look.dark
                            badge: !cell.showLogos; size: cell.logoSize
                            opacity: cell.kind === "rds" && cell.upcoming ? 0.6 : 1
                        }
                        Text {
                            visible: cell.showCodes
                            Layout.fillWidth: true
                            text: teamRow.modelData.code || ""
                            color: teamRow.faded ? cell.colors.muted : cell.colors.text
                            font.pixelSize: cell.teamFont; font.weight: Font.Bold
                        }
                        Item { visible: !cell.showCodes; Layout.fillWidth: true; implicitHeight: 1 }
                        Text {
                            visible: !cell.upcoming || (cell.wide && text !== "")
                            text: cell.upcoming ? String(teamRow.modelData.record || "") : String(teamRow.modelData.score)
                            color: cell.upcoming || teamRow.loser ? cell.colors.muted : cell.colors.text
                            font.pixelSize: cell.upcoming ? Math.max(8, cell.teamFont - 4) : cell.teamFont + 1
                            font.weight: cell.upcoming ? Font.Normal : Font.Bold
                            font.family: cell.upcoming ? "" : Theme.scoreFont
                        }
                    }
                }

                Text {
                    // Kept when empty, so that the rows of all games line up.
                    visible: cell.showNetworks
                    Layout.preferredHeight: font.pixelSize + 3
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: String(cell.game.networks || "")
                    color: cell.colors.muted
                    font.pixelSize: Math.max(8, cell.statusFont - 2); elide: Text.ElideRight
                }
            }

            // RDS: state on the right, behind a thin line.
            Rectangle {
                visible: cell.sideStatus
                x: parent.width - cell.sideWidth; y: 8
                width: 1; height: parent.height - 18
                color: cell.colors.line
            }
            Text {
                visible: cell.sideStatus
                anchors.right: parent.right; anchors.rightMargin: 2
                anchors.verticalCenter: parent.verticalCenter
                width: cell.sideWidth - 4
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: cell.statusLine.replace("/", " ")
                color: cell.statusColor
                font.pixelSize: Math.max(9, cell.statusFont - 1)
            }
        }

        // Sportsnet: thin line under the state.
        Rectangle {
            visible: cell.kind === "sportsnet"
            anchors.left: parent.left; anchors.right: parent.right
            y: header.y + header.height + cell.topGap
            height: 1; color: cell.colors.line
        }
    }
}
