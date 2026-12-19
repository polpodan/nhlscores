import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Season statistics of a team's players: the player column stays put, the
// statistics scroll sideways when they do not fit. A tap on a column heading
// sorts by it; a second tap reverses the order.
Item {
    id: table
    property var rows: []
    property bool goalies: false
    property bool showHeadshots: true
    signal playerSelected(int playerId)

    // Sort state: the key, and descending or not. "" keeps the given order.
    property string sortKey: ""
    property bool sortDescending: true
    property int hoveredRow: -1

    readonly property int rowHeight: Theme.px(30)
    readonly property int headerHeight: Theme.px(26)
    // Headings sit above the horizontal scroll bar.
    readonly property int headingHeight: headerHeight - Theme.px(6)
    readonly property int playerWidth: Math.min(Theme.px(190), Math.max(Theme.px(130), width * 0.42))

    function count(value) { return value === null || value === undefined ? "—" : String(value) }
    function signed(value) { return value > 0 ? "+" + value : String(value ?? "—") }
    function percent(value) { return value === null || value === undefined ? "—" : (Number(value) * 100).toFixed(1) }
    function decimals(value, digits) { return value === null || value === undefined ? "—" : Number(value).toFixed(digits) }
    function clock(seconds) {
        if (seconds === null || seconds === undefined) return "—"
        const total = Math.round(Number(seconds))
        const rest = total % 60
        return Math.floor(total / 60) + ":" + (rest < 10 ? "0" : "") + rest
    }

    // key: field of a row · low: lower is better, so the first tap sorts upward.
    readonly property var columns: goalies ? [
        {key: "games", label: qsTr("PJ"), tip: qsTr("Matchs joués"), width: 26},
        {key: "starts", label: qsTr("DÉB", "matchs commencés"), tip: qsTr("Matchs commencés"), width: 30},
        {key: "wins", label: qsTr("V", "victoires"), tip: qsTr("Victoires"), width: 26},
        {key: "losses", label: qsTr("D", "défaites"), tip: qsTr("Défaites"), width: 26},
        {key: "otLosses", label: qsTr("DP", "défaites en prolongation"), tip: qsTr("Défaites en prolongation ou en tirs de barrage"), width: 26},
        {key: "gaa", label: qsTr("MOY"), tip: qsTr("Moyenne de buts accordés"), width: 38, low: true, format: value => decimals(value, 2)},
        {key: "savePct", label: qsTr("%ARR"), tip: qsTr("Pourcentage d’arrêts"), width: 42, format: value => decimals(value, 3)},
        {key: "shutouts", label: qsTr("BL"), tip: qsTr("Blanchissages"), width: 26},
        {key: "shotsAgainst", label: qsTr("TA", "tirs accordés"), tip: qsTr("Tirs accordés"), width: 34},
        {key: "saves", label: qsTr("ARR", "arrêts"), tip: qsTr("Arrêts"), width: 34},
        {key: "goalsAgainst", label: qsTr("BC", "buts contre"), tip: qsTr("Buts accordés"), width: 30, low: true},
        {key: "toi", label: qsTr("MIN", "minutes jouées"), tip: qsTr("Minutes jouées"), width: 40, format: value => count(Math.round(Number(value || 0) / 60))}
    ] : [
        {key: "games", label: qsTr("PJ"), tip: qsTr("Matchs joués"), width: 26},
        {key: "goals", label: qsTr("B", "buts"), tip: qsTr("Buts"), width: 26},
        {key: "assists", label: qsTr("A", "aides"), tip: qsTr("Aides"), width: 26},
        {key: "points", label: qsTr("PTS"), tip: qsTr("Points"), width: 30, strong: true},
        {key: "plusMinus", label: "+/-", tip: qsTr("Différentiel"), width: 30, format: signed},
        {key: "pim", label: qsTr("PUN"), tip: qsTr("Minutes de pénalité"), width: 30},
        {key: "ppGoals", label: qsTr("BAN", "buts en avantage numérique"), tip: qsTr("Buts en avantage numérique"), width: 30},
        {key: "shGoals", label: qsTr("BIN", "buts en infériorité numérique"), tip: qsTr("Buts en infériorité numérique"), width: 30},
        {key: "gwGoals", label: qsTr("BG", "buts gagnants"), tip: qsTr("Buts gagnants"), width: 28},
        {key: "shots", label: qsTr("TIRS"), tip: qsTr("Tirs au but"), width: 34},
        {key: "shootingPct", label: qsTr("%TIR", "pourcentage de tirs"), tip: qsTr("Pourcentage de tirs"), width: 36, format: percent},
        {key: "toi", label: qsTr("TG", "temps de glace"), tip: qsTr("Temps de glace moyen par match"), width: 40, format: clock},
        {key: "faceoffPct", label: qsTr("%MJ", "mises en jeu"), tip: qsTr("Pourcentage de mises en jeu gagnées"), width: 36, format: value => Number(value) > 0 ? percent(value) : "—"},
        {key: "hits", label: qsTr("MÉ", "mises en échec"), tip: qsTr("Mises en échec"), width: 30},
        {key: "blocks", label: qsTr("TBL", "tirs bloqués"), tip: qsTr("Tirs bloqués"), width: 30},
        {key: "giveaways", label: qsTr("REV", "revirements"), tip: qsTr("Revirements"), width: 30},
        {key: "takeaways", label: qsTr("REC", "récupérations"), tip: qsTr("Récupérations"), width: 30}
    ]
    readonly property real statsWidth: {
        let total = 8
        for (const column of columns) total += Theme.px(column.width) + Theme.px(4)
        return total
    }

    function cell(row, column) {
        const value = row[column.key]
        return column.format ? column.format(value) : count(value)
    }
    function sortBy(key, lowFirst) {
        if (sortKey === key) sortDescending = !sortDescending
        else { sortKey = key; sortDescending = key === "name" ? false : !lowFirst }
    }
    // Missing values (not loaded yet) always go last.
    readonly property var sortedRows: {
        const list = (rows || []).slice()
        if (!sortKey) return list
        const key = sortKey, sign = sortDescending ? -1 : 1
        return list.sort((a, b) => {
            const x = a[key], y = b[key]
            const xMissing = x === null || x === undefined, yMissing = y === null || y === undefined
            if (xMissing || yMissing) return xMissing === yMissing ? 0 : xMissing ? 1 : -1
            if (key === "name") return sign * String(x).localeCompare(String(y))
            return sign * (Number(x) - Number(y)) || String(a.name).localeCompare(String(b.name))
        })
    }

    implicitHeight: headerHeight + sortedRows.length * rowHeight

    component Heading: Text {
        id: heading
        property string key: ""
        property string tip: ""
        property bool low: false
        readonly property bool active: table.sortKey === key
        text: (active ? (table.sortDescending ? "▾" : "▴") : "") + label
        property string label: ""
        color: active ? Theme.text : Theme.textMuted
        font.pixelSize: Theme.px(9); font.weight: Font.Black
        verticalAlignment: Text.AlignVCenter
        HoverHandler { id: headingHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: table.sortBy(heading.key, heading.low) }
        ToolTip.visible: headingHover.hovered && tip !== ""
        ToolTip.text: tip
        ToolTip.delay: 500
    }

    function rowColor(index) {
        return index === hoveredRow ? Theme.surfaceHover : (index % 2 ? Theme.surfaceAlt : Theme.surface)
    }

    // Player column, fixed.
    Column {
        id: playerColumn
        width: table.playerWidth
        Heading {
            width: parent.width; height: table.headingHeight
            leftPadding: 6
            key: "name"; label: table.goalies ? qsTr("GARDIEN") : qsTr("JOUEUR"); tip: qsTr("Trier par nom")
        }
        Item { width: 1; height: table.headerHeight - table.headingHeight }
        Repeater {
            model: table.sortedRows
            delegate: Rectangle {
                required property var modelData
                required property int index
                width: playerColumn.width; height: table.rowHeight
                color: table.rowColor(index)
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 4; spacing: 4
                    Item {
                        visible: table.showHeadshots
                        Layout.preferredWidth: Theme.px(24); Layout.preferredHeight: Theme.px(24)
                        Rectangle { anchors.fill: parent; radius: width / 2; color: Theme.surfaceAlt }
                        Image { anchors.fill: parent; source: modelData.headshot || ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 64 }
                    }
                    Text { visible: (modelData.number ?? "") !== ""; text: "#" + modelData.number; color: Theme.textMuted; font.pixelSize: Theme.px(9); Layout.preferredWidth: Theme.px(22) }
                    Text { text: modelData.name; color: Theme.text; font.pixelSize: Theme.px(10); font.weight: Font.Bold; Layout.fillWidth: true; elide: Text.ElideRight }
                    Text { visible: !table.goalies; text: modelData.position || ""; color: Theme.textMuted; font.pixelSize: Theme.px(9) }
                }
                HoverHandler {
                    cursorShape: Qt.PointingHandCursor
                    onHoveredChanged: if (hovered) table.hoveredRow = index; else if (table.hoveredRow === index) table.hoveredRow = -1
                }
                TapHandler { onTapped: if (modelData.id) table.playerSelected(modelData.id) }
            }
        }
    }

    // Statistics, scrolled sideways with the scroll bar, a horizontal wheel
    // or Shift + wheel; the vertical wheel keeps scrolling the page.
    Flickable {
        id: statsFlick
        anchors.left: playerColumn.right; anchors.right: parent.right
        anchors.top: parent.top; anchors.bottom: parent.bottom
        clip: true
        interactive: false
        contentWidth: Math.max(width, table.statsWidth)
        contentHeight: height
        boundsBehavior: Flickable.StopAtBounds
        // Under the headings rather than under the last row, where it would
        // be out of sight on a long roster.
        ScrollBar.horizontal: ScrollBar {
            parent: table
            x: statsFlick.x; y: table.headerHeight - height; width: statsFlick.width
            height: Theme.px(4)
            policy: statsFlick.contentWidth > statsFlick.width ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
        }
        function scrollBy(delta) {
            contentX = Math.max(0, Math.min(contentWidth - width, contentX - delta))
        }
        // Two handlers, so that a plain vertical wheel matches neither and
        // still reaches the page: one for horizontal wheels (touchpads, and
        // Shift + wheel when the platform turns it horizontal), one for
        // Shift + vertical wheel. Each ignores events without its own axis,
        // so no event scrolls twice.
        WheelHandler {
            orientation: Qt.Horizontal
            enabled: statsFlick.contentWidth > statsFlick.width
            onWheel: event => statsFlick.scrollBy(event.angleDelta.x)
        }
        WheelHandler {
            acceptedModifiers: Qt.ShiftModifier
            enabled: statsFlick.contentWidth > statsFlick.width
            onWheel: event => statsFlick.scrollBy(event.angleDelta.y)
        }

        Column {
            width: statsFlick.contentWidth
            Row {
                height: table.headerHeight
                spacing: Theme.px(4)
                Repeater {
                    model: table.columns
                    delegate: Heading {
                        required property var modelData
                        width: Theme.px(modelData.width); height: table.headingHeight
                        horizontalAlignment: Text.AlignRight
                        key: modelData.key; label: modelData.label; tip: modelData.tip; low: !!modelData.low
                    }
                }
            }
            Repeater {
                model: table.sortedRows
                delegate: Rectangle {
                    id: statsRow
                    required property var modelData
                    required property int index
                    width: statsFlick.contentWidth; height: table.rowHeight
                    color: table.rowColor(index)
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Theme.px(4)
                        Repeater {
                            model: table.columns
                            delegate: Text {
                                required property var modelData
                                width: Theme.px(modelData.width)
                                horizontalAlignment: Text.AlignRight
                                text: table.cell(statsRow.modelData, modelData)
                                color: modelData.strong || table.sortKey === modelData.key ? Theme.text : Theme.textSecondary
                                font.pixelSize: Theme.px(modelData.strong ? 11 : 10)
                                font.weight: modelData.strong ? Font.Black : table.sortKey === modelData.key ? Font.Bold : Font.Medium
                                font.family: Theme.scoreFont
                            }
                        }
                    }
                    HoverHandler {
                        cursorShape: Qt.PointingHandCursor
                        onHoveredChanged: if (hovered) table.hoveredRow = statsRow.index; else if (table.hoveredRow === statsRow.index) table.hoveredRow = -1
                    }
                    TapHandler { onTapped: if (statsRow.modelData.id) table.playerSelected(statsRow.modelData.id) }
                }
            }
        }
    }

    // Fade on the right while columns remain hidden.
    Rectangle {
        anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
        width: Theme.px(18)
        visible: statsFlick.contentX < statsFlick.contentWidth - statsFlick.width - 1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 1; color: Theme.bg }
        }
    }
}
