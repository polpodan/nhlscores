import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Match details laid out like NHL.com Gamecenter: scoreboard, line score,
// then summary, statistics, players, head-to-head and preview tabs.
Item {
    id: center
    required property var engine
    property real contentScale: 1.0
    property string tab: "summary"
    property string boxSide: "away"
    property int initializedGameId: 0
    signal playerRequested(int playerId)
    signal teamRequested(string code)
    signal closeRequested()

    readonly property var d: engine.detail || ({})
    readonly property string state_: String(d.gameState || "")
    readonly property bool isLive: state_ === "LIVE" || state_ === "CRIT"
    readonly property bool isFinal: ["FINAL", "OFF", "OVER", "OFFICIAL"].indexOf(state_) >= 0
    readonly property bool isUpcoming: !!d.gameState && !isLive && !isFinal
    readonly property color awayColor: Theme.teamAccent(d.away, d.home, true)
    readonly property color homeColor: Theme.teamAccent(d.home, d.away, false)

    function px(size) { return Theme.px(size * contentScale) }
    function teamName(side) {
        return d[side + "Name"] || d[side] || "—"
    }
    function displayTime() {
        if (!d.startTime) return ""
        const date = new Date(d.startTime)
        return Qt.formatTime(date, "HH:mm")
    }
    function displayDate() {
        if (!d.startTime) return ""
        return Qt.locale().toString(new Date(d.startTime), qsTr("dddd d MMMM yyyy"))
    }
    function statusLine() {
        if (isFinal) {
            const type = String(d.lastPeriodType || "")
            return qsTr("FINAL") + (type === "OT" ? "/" + qsTr("PROL.") : type === "SO" ? "/" + qsTr("TB", "tirs de barrage") : "")
        }
        if (isLive) {
            if (d.intermission) {
                const left = Theme.countdown(d.intermissionEnd)
                return qsTr("ENTRACTE") + " · " + (d.periodLabel || "") + (left ? " · " + left : "")
            }
            return (d.periodLabel ? (d.periodType === "REG" && d.periodTitle ? String(d.periodTitle).toUpperCase() : d.periodLabel) : qsTr("EN DIRECT")) + (d.clock && d.periodType !== "SO" ? " · " + d.clock : "")
        }
        if (state_ === "PPD") return qsTr("REPORTÉ")
        return displayTime()
    }
    function percent(value) {
        const number = Number(value)
        if (!isFinite(number)) return String(value ?? "—")
        return (number <= 1 ? number * 100 : number).toFixed(1) + " %"
    }
    function statNumber(value) {
        if (typeof value === "string" && value.indexOf("/") > 0) return Number(value.split("/")[0])
        const number = Number(value)
        return isFinite(number) ? number : 0
    }
    function statText(key, value) {
        if (key === "faceoffWinningPctg") return percent(value)
        return String(value ?? "—")
    }
    function situation() {
        const code = String(d.situationCode || "1551")
        if (!isLive || code.length !== 4 || d.intermission) return ""
        const awayGoalie = code[0] === "1", homeGoalie = code[3] === "1"
        const awaySkaters = Number(code[1]), homeSkaters = Number(code[2])
        const parts = []
        if (awaySkaters !== homeSkaters)
            parts.push(qsTr("AVANTAGE NUMÉRIQUE %1 · %2 c. %3").arg(awaySkaters > homeSkaters ? d.away : d.home).arg(Math.max(awaySkaters, homeSkaters)).arg(Math.min(awaySkaters, homeSkaters)))
        if (!awayGoalie) parts.push(qsTr("FILET DÉSERT %1").arg(d.away))
        if (!homeGoalie) parts.push(qsTr("FILET DÉSERT %1").arg(d.home))
        return parts.join("  ·  ")
    }
    function groupedByPeriod(list) {
        const groups = []
        for (const item of (list || [])) {
            let group = groups.find(g => g.period === item.period)
            if (!group) { group = {period: item.period, periodTitle: item.periodTitle || item.period, items: []}; groups.push(group) }
            group.items.push(item)
        }
        return groups
    }
    function periodTitle(group) { return String(group.periodTitle || "").toUpperCase() }
    function strengthTag(goal) {
        const strength = String(goal.strength || "").toLowerCase()
        const tags = []
        if (strength === "pp") tags.push(qsTr("AN", "avantage numérique"))
        if (strength === "sh") tags.push(qsTr("DN", "désavantage numérique"))
        if (goal.en) tags.push(qsTr("FD", "filet désert"))
        return tags.join(" · ")
    }
    function openVideo(goal) {
        if (goal.highlightUrl) Qt.openUrlExternally(goal.highlightUrl)
        else if (Number(goal.highlightId || 0) > 0)
            Qt.openUrlExternally("https://players.brightcove.net/6415718365001/EXtG1xJ7H_default/index.html?videoId=" + goal.highlightId)
    }
    function tabs() {
        const list = []
        if (isUpcoming) list.push({id: "preview", label: qsTr("APERÇU")})
        if (!isUpcoming) list.push({id: "summary", label: qsTr("SOMMAIRE")}, {id: "stats", label: qsTr("STATISTIQUES")}, {id: "players", label: qsTr("JOUEURS")})
        list.push({id: "h2h", label: qsTr("CONFRONTATIONS")})
        if (!isUpcoming && ((d.teamComparison || []).length || (d.awayLeaders || []).length)) list.push({id: "preview", label: qsTr("SAISON")})
        return list
    }

    Connections {
        target: center.engine
        function onDetailChanged() {
            const id = Number(center.d.gameId || 0)
            if (id > 0 && !center.d.loading && center.d.gameState && id !== center.initializedGameId) {
                center.initializedGameId = id
                center.tab = center.isUpcoming ? "preview" : "summary"
                center.boxSide = "away"
            }
        }
    }

    Rectangle { anchors.fill: parent; color: Theme.bg; radius: Theme.radius + 4 }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Black NHL.com bar
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: center.px(38)
            color: Theme.header
            radius: Theme.radius + 4
            Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: parent.radius; color: parent.color }
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 6
                TeamLogo { code: "NHL"; onDark: true; size: center.px(22) }
                Text { text: qsTr("GAMECENTER"); color: Theme.headerText; font.pixelSize: center.px(12); font.weight: Font.Black; font.letterSpacing: 1 }
                Text { Layout.fillWidth: true; text: center.d.offline ? qsTr("HORS LIGNE") : ""; color: Theme.warning; font.pixelSize: center.px(9); font.weight: Font.Bold }
                ToolButton {
                    text: "✕"
                    palette.buttonText: Theme.headerText
                    onClicked: center.closeRequested()
                    Accessible.name: qsTr("Fermer")
                }
            }
        }

        // Scoreboard
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: scoreboard.implicitHeight + center.px(22)
            color: Theme.surface
            Rectangle {
                anchors.left: parent.left; anchors.right: parent.horizontalCenter; anchors.bottom: parent.bottom
                height: 3; color: center.awayColor
            }
            Rectangle {
                anchors.left: parent.horizontalCenter; anchors.right: parent.right; anchors.bottom: parent.bottom
                height: 3; color: center.homeColor
            }
            RowLayout {
                id: scoreboard
                anchors.left: parent.left; anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 12; anchors.rightMargin: 12
                spacing: 6

                ColumnLayout {
                    Layout.preferredWidth: center.px(110)
                    spacing: 2
                    TeamLogo { Layout.alignment: Qt.AlignHCenter; code: center.d.away || ""; size: center.px(58)
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: if (center.d.away) center.teamRequested(center.d.away) } }
                    Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; text: center.d.awayPlace || ""; color: Theme.textMuted; font.pixelSize: center.px(9); font.weight: Font.Bold; elide: Text.ElideRight }
                    Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; text: center.teamName("away"); color: Theme.text; font.pixelSize: center.px(13); font.weight: Font.Black; elide: Text.ElideRight }
                    Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; visible: text !== ""; text: center.d.awayRecord || ""; color: Theme.textMuted; font.pixelSize: center.px(9) }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        visible: !center.isUpcoming
                        text: (center.d.awayScore ?? 0) + "  –  " + (center.d.homeScore ?? 0)
                        color: Theme.text
                        font.pixelSize: center.px(36)
                        font.weight: Font.Black
                        font.family: Theme.scoreFont
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: center.d.loading ? qsTr("Chargement…") : center.statusLine()
                        color: center.isLive ? Theme.live : Theme.text
                        font.pixelSize: center.px(center.isUpcoming ? 22 : 11)
                        font.weight: Font.Black
                        font.family: center.isUpcoming ? Theme.scoreFont : ""
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        visible: center.isUpcoming
                        text: center.displayDate()
                        color: Theme.textSecondary
                        font.pixelSize: center.px(10)
                        wrapMode: Text.WordWrap
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        visible: !center.isUpcoming && center.d.awaySog !== undefined
                        text: qsTr("TIRS") + "  " + (center.d.awaySog ?? 0) + " – " + (center.d.homeSog ?? 0)
                        color: Theme.textMuted
                        font.pixelSize: center.px(9)
                        font.weight: Font.Bold
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: center.d.venue ? center.d.venue + (center.d.venueLocation ? " · " + center.d.venueLocation : "") : ""
                        color: Theme.textMuted
                        font.pixelSize: center.px(9)
                        elide: Text.ElideRight
                    }
                }

                ColumnLayout {
                    Layout.preferredWidth: center.px(110)
                    spacing: 2
                    TeamLogo { Layout.alignment: Qt.AlignHCenter; code: center.d.home || ""; size: center.px(58)
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: if (center.d.home) center.teamRequested(center.d.home) } }
                    Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; text: center.d.homePlace || ""; color: Theme.textMuted; font.pixelSize: center.px(9); font.weight: Font.Bold; elide: Text.ElideRight }
                    Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; text: center.teamName("home"); color: Theme.text; font.pixelSize: center.px(13); font.weight: Font.Black; elide: Text.ElideRight }
                    Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; visible: text !== ""; text: center.d.homeRecord || ""; color: Theme.textMuted; font.pixelSize: center.px(9) }
                }
            }
        }

        // Live situation, penalty box and playoff series
        Rectangle {
            Layout.fillWidth: true
            visible: center.situation() !== "" || (center.d.penaltyBoxAway || []).length + (center.d.penaltyBoxHome || []).length > 0
            Layout.preferredHeight: visible ? situationColumn.implicitHeight + 10 : 0
            color: Theme.live
            ColumnLayout {
                id: situationColumn
                anchors.centerIn: parent
                spacing: 1
                Text { Layout.alignment: Qt.AlignHCenter; visible: text !== ""; text: center.situation(); color: "#ffffff"; font.pixelSize: center.px(10); font.weight: Font.Black }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    visible: text !== ""
                    text: (center.d.penaltyBoxAway || []).map(p => center.d.away + " #" + p.number + " " + p.name + (p.time ? " " + p.time : ""))
                          .concat((center.d.penaltyBoxHome || []).map(p => center.d.home + " #" + p.number + " " + p.name + (p.time ? " " + p.time : ""))).join("  ·  ")
                    color: "#ffffff"; font.pixelSize: center.px(9)
                }
            }
        }
        Rectangle {
            Layout.fillWidth: true
            visible: Number(center.d.gameType || 2) === 3
            Layout.preferredHeight: visible ? center.px(26) : 0
            color: Theme.surfaceAlt
            Text {
                anchors.centerIn: parent
                text: {
                    const wins = center.d.playoffWins || {away: 0, home: 0}
                    const a = Number(wins.away || 0), h = Number(wins.home || 0)
                    const lead = a === h ? qsTr("Série égale %1-%2").arg(a).arg(h)
                        : (Math.max(a, h) >= 4 ? qsTr("%1 remporte la série %2-%3") : qsTr("%1 mène la série %2-%3"))
                              .arg(a > h ? center.d.away : center.d.home).arg(Math.max(a, h)).arg(Math.min(a, h))
                    return "🏆  " + qsTr("SÉRIES ÉLIMINATOIRES") + " · " + lead
                }
                color: Theme.text; font.pixelSize: center.px(10); font.weight: Font.Black
            }
        }

        // Line score
        Rectangle {
            Layout.fillWidth: true
            visible: (center.d.linescore || []).length > 0
            Layout.preferredHeight: visible ? lineGrid.implicitHeight + 14 : 0
            color: Theme.surface
            border.color: Theme.line
            ColumnLayout {
                id: lineGrid
                anchors.fill: parent; anchors.margins: 7; anchors.leftMargin: 14; anchors.rightMargin: 14
                spacing: 3
                Repeater {
                    model: ["header", "away", "home"]
                    delegate: RowLayout {
                        id: lineRow
                        required property string modelData
                        readonly property bool header: modelData === "header"
                        Layout.fillWidth: true
                        Layout.preferredHeight: header ? center.px(14) : center.px(22)
                        spacing: 4
                        // Plain Item: unlike a nested layout it can grow to fill the row.
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Row {
                                visible: !lineRow.header
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6
                                TeamLogo { code: center.d[lineRow.modelData] || ""; size: center.px(20) }
                                Text { anchors.verticalCenter: parent.verticalCenter; text: center.d[lineRow.modelData] || ""; color: Theme.text; font.pixelSize: center.px(11); font.weight: Font.Black }
                            }
                        }
                        Repeater {
                            model: center.d.linescore || []
                            delegate: Text {
                                required property var modelData
                                text: lineRow.header ? modelData.label : String(modelData[lineRow.modelData] ?? "")
                                color: lineRow.header ? Theme.textMuted : Theme.textSecondary
                                font.pixelSize: center.px(lineRow.header ? 9 : 11); font.weight: lineRow.header ? Font.Black : Font.Bold
                                font.family: lineRow.header ? font.family : Theme.scoreFont
                                horizontalAlignment: Text.AlignHCenter; Layout.preferredWidth: center.px(34)
                            }
                        }
                        Text {
                            text: lineRow.header ? qsTr("T", "total") : String((center.d.linescoreTotals || {})[lineRow.modelData] ?? "")
                            color: Theme.text; font.pixelSize: center.px(lineRow.header ? 9 : 13); font.weight: Font.Black
                            horizontalAlignment: Text.AlignHCenter; Layout.preferredWidth: center.px(30)
                        }
                        Text {
                            text: lineRow.header ? qsTr("TIRS") : String(center.d[lineRow.modelData + "Sog"] ?? "")
                            color: Theme.textMuted; font.pixelSize: center.px(lineRow.header ? 9 : 11); font.weight: lineRow.header ? Font.Black : Font.Bold
                            horizontalAlignment: Text.AlignHCenter; Layout.preferredWidth: center.px(38)
                        }
                    }
                }
            }
        }

        TabBarNhl {
            Layout.fillWidth: true
            Layout.leftMargin: 8; Layout.rightMargin: 8
            model: center.tabs()
            current: center.tab
            onSelected: id => center.tab = id
        }

        ScrollView {
            id: tabScroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth
            clip: true

            ColumnLayout {
                width: tabScroll.availableWidth - 4
                x: 2
                spacing: 10

                Item { Layout.preferredHeight: 2 }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    visible: !!center.d.error
                    text: center.d.error || ""
                    color: Theme.loss; font.pixelSize: center.px(11)
                }

                // SOMMAIRE: goals and penalties grouped by period
                ColumnLayout {
                    visible: center.tab === "summary"
                    Layout.fillWidth: true
                    Layout.leftMargin: 10; Layout.rightMargin: 10
                    spacing: 6
                    SectionTitle { text: qsTr("BUTS") }
                    Text { visible: (center.d.events || []).length === 0; text: center.d.loading ? qsTr("Chargement…") : qsTr("Aucun but"); color: Theme.textMuted; font.pixelSize: center.px(10) }
                    Repeater {
                        model: center.groupedByPeriod(center.d.events)
                        delegate: ColumnLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 4
                            Text { text: center.periodTitle(modelData); color: Theme.textMuted; font.pixelSize: center.px(9); font.weight: Font.Black; font.letterSpacing: 0.5; Layout.topMargin: 4 }
                            Repeater {
                                model: modelData.items
                                delegate: Rectangle {
                                    id: goalRow
                                    required property var modelData
                                    Layout.fillWidth: true
                                    implicitHeight: goalLayout.implicitHeight + 14
                                    radius: Theme.radius
                                    color: Theme.surface
                                    border.color: Theme.line
                                    Rectangle { width: 3; anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.margins: 1; color: Theme.teamAccent(goalRow.modelData.team, goalRow.modelData.team === center.d.away ? center.d.home : center.d.away, goalRow.modelData.team === center.d.away) }
                                    RowLayout {
                                        id: goalLayout
                                        anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                        anchors.leftMargin: 10; anchors.rightMargin: 8
                                        spacing: 8
                                        Item {
                                            Layout.preferredWidth: center.px(38); Layout.preferredHeight: center.px(38)
                                            Rectangle { anchors.fill: parent; radius: width / 2; color: Theme.surfaceAlt; clip: true }
                                            Image { id: mug; anchors.fill: parent; source: goalRow.modelData.headshot || ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; visible: status === Image.Ready; sourceSize.width: 96 }
                                            TeamLogo { anchors.fill: parent; visible: mug.status !== Image.Ready; code: goalRow.modelData.team || ""; size: center.px(38) }
                                            TeamLogo { anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: -3; visible: mug.status === Image.Ready; code: goalRow.modelData.team || ""; size: center.px(16) }
                                        }
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1
                                            RowLayout {
                                                spacing: 6
                                                Text {
                                                    text: (goalRow.modelData.scorer || "") + (goalRow.modelData.goalsToDate > 0 ? " (" + goalRow.modelData.goalsToDate + ")" : "")
                                                    color: Theme.text; font.pixelSize: center.px(12); font.weight: Font.Black
                                                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                                                    TapHandler { onTapped: if (goalRow.modelData.id) center.playerRequested(Number(goalRow.modelData.id)) }
                                                }
                                                Rectangle {
                                                    visible: center.strengthTag(goalRow.modelData) !== ""
                                                    radius: 3; color: Theme.accent
                                                    implicitWidth: tag.implicitWidth + 8; implicitHeight: tag.implicitHeight + 2
                                                    Text { id: tag; anchors.centerIn: parent; text: center.strengthTag(goalRow.modelData); color: Theme.accentText; font.pixelSize: center.px(8); font.weight: Font.Black }
                                                }
                                            }
                                            Flow {
                                                Layout.fillWidth: true
                                                spacing: 4
                                                Text { visible: (goalRow.modelData.assistPlayers || []).length === 0; text: qsTr("Sans aide"); color: Theme.textMuted; font.pixelSize: center.px(9) }
                                                Repeater {
                                                    model: goalRow.modelData.assistPlayers || []
                                                    delegate: Text {
                                                        required property var modelData
                                                        required property int index
                                                        text: modelData.name + (modelData.assistsToDate > 0 ? " (" + modelData.assistsToDate + ")" : "") + (index < (goalRow.modelData.assistPlayers || []).length - 1 ? "," : "")
                                                        color: Theme.textSecondary; font.pixelSize: center.px(9)
                                                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                                                        TapHandler { onTapped: if (modelData.id) center.playerRequested(Number(modelData.id)) }
                                                    }
                                                }
                                            }
                                            Text { text: goalRow.modelData.time + (goalRow.modelData.shotType ? " · " + goalRow.modelData.shotType : ""); color: Theme.textMuted; font.pixelSize: center.px(9) }
                                        }
                                        Text { text: goalRow.modelData.awayScore + "-" + goalRow.modelData.homeScore; color: Theme.text; font.pixelSize: center.px(13); font.weight: Font.Black; font.family: Theme.scoreFont }
                                        Rectangle {
                                            visible: !!goalRow.modelData.highlightUrl || Number(goalRow.modelData.highlightId || 0) > 0
                                            implicitWidth: center.px(28); implicitHeight: implicitWidth; radius: width / 2
                                            color: playHover.hovered ? Theme.accent : Theme.surfaceAlt
                                            Text { anchors.centerIn: parent; text: "▶"; color: playHover.hovered ? Theme.accentText : Theme.text; font.pixelSize: center.px(10) }
                                            HoverHandler { id: playHover; cursorShape: Qt.PointingHandCursor }
                                            TapHandler { onTapped: center.openVideo(goalRow.modelData) }
                                            ToolTip.visible: playHover.hovered; ToolTip.text: qsTr("Voir le but sur NHL.com"); ToolTip.delay: 500
                                        }
                                    }
                                }
                            }
                        }
                    }

                    SectionTitle { text: qsTr("PÉNALITÉS"); Layout.topMargin: 8 }
                    Text { visible: (center.d.penalties || []).length === 0; text: qsTr("Aucune pénalité"); color: Theme.textMuted; font.pixelSize: center.px(10) }
                    Repeater {
                        model: center.groupedByPeriod(center.d.penalties)
                        delegate: ColumnLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 2
                            Text { text: center.periodTitle(modelData); color: Theme.textMuted; font.pixelSize: center.px(9); font.weight: Font.Black; Layout.topMargin: 3 }
                            Repeater {
                                model: modelData.items
                                delegate: RowLayout {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: 8
                                    Text { text: modelData.time; color: Theme.textMuted; font.pixelSize: center.px(10); font.family: Theme.scoreFont; Layout.preferredWidth: center.px(36) }
                                    TeamLogo { code: modelData.team || ""; size: center.px(18) }
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 0
                                        Text { Layout.fillWidth: true; text: (modelData.number ? "#" + modelData.number + " " : "") + (modelData.player || modelData.team || ""); color: Theme.text; font.pixelSize: center.px(10); font.weight: Font.Bold; elide: Text.ElideRight }
                                        Text { Layout.fillWidth: true; text: modelData.reason + (modelData.drawnBy ? " · " + qsTr("subie par %1").arg(modelData.drawnBy) : ""); color: Theme.textMuted; font.pixelSize: center.px(9); elide: Text.ElideRight }
                                    }
                                    Text { text: qsTr("%1 min").arg(modelData.minutes); color: Theme.textSecondary; font.pixelSize: center.px(10); font.weight: Font.Bold }
                                }
                            }
                        }
                    }
                }

                // STATISTIQUES: three stars and team game stats
                ColumnLayout {
                    visible: center.tab === "stats"
                    Layout.fillWidth: true
                    Layout.leftMargin: 10; Layout.rightMargin: 10
                    spacing: 8
                    SectionTitle { text: qsTr("TROIS ÉTOILES"); visible: (center.d.stars || []).length > 0 }
                    RowLayout {
                        visible: (center.d.stars || []).length > 0
                        Layout.fillWidth: true
                        spacing: 6
                        Repeater {
                            model: center.d.stars || []
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: starColumn.implicitHeight + 14
                                radius: Theme.radius; color: Theme.surface; border.color: Theme.line
                                ColumnLayout {
                                    id: starColumn
                                    anchors.centerIn: parent
                                    width: parent.width - 10
                                    spacing: 2
                                    Text { Layout.alignment: Qt.AlignHCenter; text: "★".repeat(Number(modelData.rank || 1)); color: Theme.gold; font.pixelSize: center.px(12) }
                                    TeamLogo { Layout.alignment: Qt.AlignHCenter; code: modelData.team || ""; size: center.px(26) }
                                    Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; text: modelData.name || ""; color: Theme.text; font.pixelSize: center.px(10); font.weight: Font.Black; elide: Text.ElideRight }
                                    Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; text: (modelData.position || "") + " · " + qsTr("%1 B · %2 A").arg(modelData.goals || 0).arg(modelData.assists || 0); color: Theme.textMuted; font.pixelSize: center.px(9) }
                                }
                                HoverHandler { cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: if (modelData.id) center.playerRequested(Number(modelData.id)) }
                            }
                        }
                    }
                    SectionTitle { text: qsTr("STATISTIQUES D’ÉQUIPE"); detail: (center.d.away || "") + " · " + (center.d.home || "") }
                    Repeater {
                        model: center.d.matchStats || []
                        delegate: StatBar {
                            required property var modelData
                            label: modelData.label
                            awayText: center.statText(modelData.key, modelData.away)
                            homeText: center.statText(modelData.key, modelData.home)
                            awayValue: center.statNumber(modelData.away)
                            homeValue: center.statNumber(modelData.home)
                            awayColor: center.awayColor
                            homeColor: center.homeColor
                            lowerIsBetter: modelData.key === "giveaways" || modelData.key === "pim"
                        }
                    }
                }

                // JOUEURS: boxscore per team
                ColumnLayout {
                    visible: center.tab === "players"
                    Layout.fillWidth: true
                    Layout.leftMargin: 10; Layout.rightMargin: 10
                    spacing: 6
                    RowLayout {
                        spacing: 6
                        Chip { text: center.d.away || qsTr("Visiteurs"); checked: center.boxSide === "away"; onClicked: center.boxSide = "away" }
                        Chip { text: center.d.home || qsTr("Domicile"); checked: center.boxSide === "home"; onClicked: center.boxSide = "home" }
                    }
                    Text { visible: (center.d.boxscore || []).length === 0; text: center.d.boxscoreError || qsTr("Feuille de match non disponible"); color: Theme.textMuted; font.pixelSize: center.px(10) }
                    Repeater {
                        model: [
                            {group: "forwards", title: qsTr("ATTAQUANTS")}, {group: "defense", title: qsTr("DÉFENSEURS")}, {group: "goalies", title: qsTr("GARDIENS")}
                        ]
                        delegate: ColumnLayout {
                            id: boxGroup
                            required property var modelData
                            readonly property bool goalies: modelData.group === "goalies"
                            readonly property var rows: (center.d.boxscore || []).filter(r => r.side === center.boxSide && r.group === modelData.group)
                            visible: rows.length > 0
                            Layout.fillWidth: true
                            spacing: 0
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.preferredHeight: center.px(24)
                                spacing: 2
                                Text { text: boxGroup.modelData.title; Layout.fillWidth: true; color: Theme.text; font.pixelSize: center.px(9); font.weight: Font.Black }
                                Repeater {
                                    model: boxGroup.goalies ? [qsTr("TA", "tirs accordés"), qsTr("ARR", "arrêts"), qsTr("%ARR"), qsTr("TG", "temps de glace")] : [qsTr("B", "buts"), qsTr("A", "aides"), qsTr("PTS"), "+/-", qsTr("TB", "tirs au but"), qsTr("MÉ", "mises en échec"), qsTr("TG", "temps de glace")]
                                    delegate: Text { required property string modelData; required property int index; text: modelData; color: Theme.textMuted; font.pixelSize: center.px(8); font.weight: Font.Black; horizontalAlignment: Text.AlignRight; Layout.preferredWidth: index === (boxGroup.goalies ? 3 : 6) ? center.px(36) : center.px(modelData.length > 2 ? 30 : 22) }
                                }
                            }
                            Repeater {
                                model: boxGroup.rows
                                delegate: Rectangle {
                                    required property var modelData
                                    required property int index
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: center.px(24)
                                    color: boxHover.hovered ? Theme.surfaceHover : (index % 2 ? Theme.surfaceAlt : Theme.surface)
                                    RowLayout {
                                        anchors.fill: parent; anchors.leftMargin: 4; anchors.rightMargin: 0
                                        spacing: 2
                                        Text { text: modelData.number ? String(modelData.number) : ""; color: Theme.textMuted; font.pixelSize: center.px(9); Layout.preferredWidth: center.px(18) }
                                        Text { Layout.fillWidth: true; text: modelData.name + (boxGroup.goalies ? "" : "  " + modelData.position); color: Theme.text; font.pixelSize: center.px(10); font.weight: Font.Bold; elide: Text.ElideRight }
                                        Repeater {
                                            model: boxGroup.goalies
                                                ? [modelData.shotsAgainst, modelData.saves, Number(modelData.savePct || 0).toFixed(3), modelData.toi]
                                                : [modelData.goals, modelData.assists, modelData.points, (modelData.plusMinus > 0 ? "+" : "") + modelData.plusMinus, modelData.shots, modelData.hits, modelData.toi]
                                            delegate: Text {
                                                required property var modelData
                                                required property int index
                                                text: String(modelData)
                                                color: Theme.textSecondary; font.pixelSize: center.px(10); font.family: Theme.scoreFont
                                                font.weight: !boxGroup.goalies && index === 2 ? Font.Black : Font.Medium
                                                horizontalAlignment: Text.AlignRight
                                                Layout.preferredWidth: (boxGroup.goalies ? index === 3 : index === 6) ? center.px(36) : center.px((boxGroup.goalies && index === 2) || (!boxGroup.goalies && (index === 2 || index === 3)) ? 30 : 22)
                                            }
                                        }
                                    }
                                    HoverHandler { id: boxHover; cursorShape: Qt.PointingHandCursor }
                                    TapHandler { onTapped: if (modelData.id) center.playerRequested(Number(modelData.id)) }
                                }
                            }
                        }
                    }
                }

                // CONFRONTATIONS: season series and playoff games
                ColumnLayout {
                    visible: center.tab === "h2h"
                    Layout.fillWidth: true
                    Layout.leftMargin: 10; Layout.rightMargin: 10
                    spacing: 6
                    StatBar {
                        visible: !!center.d.seriesWins && (center.d.seriesWins.awayTeamWins !== undefined)
                        label: qsTr("VICTOIRES CETTE SAISON")
                        awayText: String((center.d.seriesWins || {}).awayTeamWins ?? 0)
                        homeText: String((center.d.seriesWins || {}).homeTeamWins ?? 0)
                        awayValue: Number((center.d.seriesWins || {}).awayTeamWins || 0)
                        homeValue: Number((center.d.seriesWins || {}).homeTeamWins || 0)
                        awayColor: center.awayColor; homeColor: center.homeColor
                    }
                    SectionTitle { text: qsTr("SÉRIES ÉLIMINATOIRES"); visible: (center.d.playoffSeries || []).length > 0 }
                    Repeater {
                        model: center.d.playoffSeries || []
                        delegate: GameCard { required property var modelData; Layout.fillWidth: true; game: modelData; layout: "ultra"; showLogos: true; onOpenRequested: id => center.engine.openGame(id) }
                    }
                    SectionTitle { text: qsTr("SAISON RÉGULIÈRE") }
                    Text { visible: (center.d.seasonSeries || []).length === 0; text: qsTr("Aucun affrontement cette saison"); color: Theme.textMuted; font.pixelSize: center.px(10) }
                    Repeater {
                        model: center.d.seasonSeries || []
                        delegate: ColumnLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 2
                            Text { text: modelData.startTime ? Qt.locale().toString(new Date(modelData.startTime), qsTr("ddd d MMMM yyyy")).toUpperCase() : ""; color: Theme.textMuted; font.pixelSize: center.px(8); font.weight: Font.Black }
                            GameCard { Layout.fillWidth: true; game: modelData; layout: "ultra"; showLogos: true; onOpenRequested: id => center.engine.openGame(id) }
                        }
                    }
                }

                // APERÇU / SAISON: season comparison, leaders, probable goalies
                ColumnLayout {
                    visible: center.tab === "preview"
                    Layout.fillWidth: true
                    Layout.leftMargin: 10; Layout.rightMargin: 10
                    spacing: 8
                    SectionTitle { text: qsTr("COMPARAISON DE SAISON"); visible: (center.d.teamComparison || []).length > 0 }
                    Repeater {
                        model: center.d.teamComparison || []
                        delegate: StatBar {
                            required property var modelData
                            readonly property bool pct: ["ppPctg", "pkPctg", "faceoffWinningPctg"].indexOf(modelData.key) >= 0
                            label: modelData.label
                            awayText: pct ? center.percent(modelData.away) : Number(modelData.away || 0).toFixed(2)
                            homeText: pct ? center.percent(modelData.home) : Number(modelData.home || 0).toFixed(2)
                            awayValue: Number(modelData.away || 0); homeValue: Number(modelData.home || 0)
                            lowerIsBetter: modelData.key === "goalsAgainstPerGamePlayed"
                            awayColor: center.awayColor; homeColor: center.homeColor
                        }
                    }
                    SectionTitle {
                        text: qsTr("JOUEURS À SURVEILLER")
                        // The NHL gives the period the stats cover, e.g. "last_5_games".
                        detail: {
                            const match = /^last_(\d+)_games$/.exec(String(center.d.leadersContext || ""))
                            if (match) return qsTr("%1 derniers matchs").arg(match[1])
                            return center.d.leadersContext === "season" ? qsTr("Saison") : ""
                        }
                        visible: (center.d.awayLeaders || []).length + (center.d.homeLeaders || []).length > 0 }
                    Repeater {
                        model: [{key: "points", label: qsTr("POINTS")}, {key: "goals", label: qsTr("BUTS")}, {key: "assists", label: qsTr("AIDES")}]
                        delegate: RowLayout {
                            id: leaderRow
                            required property var modelData
                            readonly property var away: (center.d.awayLeaders || []).find(p => p.category === modelData.key)
                            readonly property var home: (center.d.homeLeaders || []).find(p => p.category === modelData.key)
                            visible: !!away || !!home
                            Layout.fillWidth: true
                            spacing: 6
                            Text { Layout.fillWidth: true; Layout.preferredWidth: 1; text: leaderRow.away ? leaderRow.away.name : "—"; color: Theme.text; font.pixelSize: center.px(10); font.weight: Font.Bold; elide: Text.ElideRight
                                TapHandler { onTapped: if (leaderRow.away && leaderRow.away.id) center.playerRequested(Number(leaderRow.away.id)) } }
                            Text { text: leaderRow.away ? String(leaderRow.away.value) : ""; color: center.awayColor; font.pixelSize: center.px(14); font.weight: Font.Black; font.family: Theme.scoreFont }
                            Text { text: leaderRow.modelData.label; color: Theme.textMuted; font.pixelSize: center.px(8); font.weight: Font.Black; horizontalAlignment: Text.AlignHCenter; Layout.preferredWidth: center.px(54) }
                            Text { text: leaderRow.home ? String(leaderRow.home.value) : ""; color: center.homeColor; font.pixelSize: center.px(14); font.weight: Font.Black; font.family: Theme.scoreFont }
                            Text { Layout.fillWidth: true; Layout.preferredWidth: 1; horizontalAlignment: Text.AlignRight; text: leaderRow.home ? leaderRow.home.name : "—"; color: Theme.text; font.pixelSize: center.px(10); font.weight: Font.Bold; elide: Text.ElideRight
                                TapHandler { onTapped: if (leaderRow.home && leaderRow.home.id) center.playerRequested(Number(leaderRow.home.id)) } }
                        }
                    }
                    SectionTitle { text: qsTr("GARDIENS"); visible: !!(center.d.awayGoalie || {}).name || !!(center.d.homeGoalie || {}).name }
                    RowLayout {
                        visible: !!(center.d.awayGoalie || {}).name || !!(center.d.homeGoalie || {}).name
                        Layout.fillWidth: true
                        spacing: 8
                        Repeater {
                            model: ["away", "home"]
                            delegate: Rectangle {
                                id: goalieCard
                                required property string modelData
                                readonly property var goalie: center.d[modelData + "Goalie"] || ({})
                                Layout.fillWidth: true; Layout.preferredWidth: 1
                                implicitHeight: goalieColumn.implicitHeight + 14
                                radius: Theme.radius; color: Theme.surface; border.color: Theme.line
                                ColumnLayout {
                                    id: goalieColumn
                                    anchors.centerIn: parent; width: parent.width - 12; spacing: 2
                                    RowLayout { spacing: 6
                                        TeamLogo { code: center.d[goalieCard.modelData] || ""; size: center.px(20) }
                                        Text { Layout.fillWidth: true; text: goalieCard.goalie.name || "—"; color: Theme.text; font.pixelSize: center.px(11); font.weight: Font.Black; elide: Text.ElideRight }
                                    }
                                    Text { text: qsTr("Fiche %1").arg(goalieCard.goalie.record || "—"); color: Theme.textSecondary; font.pixelSize: center.px(9) }
                                    Text {
                                        text: qsTr("MOY") + " " + (isFinite(Number(goalieCard.goalie.gaa)) ? Number(goalieCard.goalie.gaa).toFixed(2) : "—") + "  ·  " + qsTr("%ARR") + " " + (isFinite(Number(goalieCard.goalie.savePct)) ? Number(goalieCard.goalie.savePct).toFixed(3) : "—")
                                        color: Theme.textMuted; font.pixelSize: center.px(9)
                                    }
                                }
                                TapHandler { onTapped: if (goalieCard.goalie.id) center.playerRequested(Number(goalieCard.goalie.id)) }
                            }
                        }
                    }
                }
                Item { Layout.preferredHeight: 8 }
            }
        }
    }
}
