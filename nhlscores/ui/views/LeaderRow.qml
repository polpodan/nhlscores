import QtQuick
import QtQuick.Layouts

// One line of a ranking (Stats and Records tabs). The leader's line is
// taller, with its rank in gold.
Rectangle {
    id: row
    property int rank: 1
    property string name: ""
    property string team: ""
    property string details: ""
    property string value: ""
    property bool active: false
    signal clicked()

    readonly property bool leader: rank === 1
    implicitHeight: Theme.px(leader ? 40 : 30)
    color: rowHover.hovered ? Theme.surfaceHover : (rank % 2 ? Theme.surface : Theme.surfaceAlt)
    RowLayout {
        anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 10
        spacing: 8
        Text { text: String(row.rank); color: row.leader ? Theme.gold : Theme.textMuted; font.pixelSize: Theme.px(10); font.weight: Font.Black; Layout.preferredWidth: Theme.px(20) }
        TeamLogo { visible: row.team.length > 0; code: row.team; size: Theme.px(row.leader ? 26 : 20) }
        Text {
            Layout.fillWidth: true
            text: row.name
            color: Theme.text
            font.pixelSize: Theme.px(row.leader ? 12 : 10); font.weight: Font.Bold
            elide: Text.ElideRight
        }
        Rectangle {
            visible: row.active
            radius: 3; color: Theme.accent
            implicitWidth: activeLabel.implicitWidth + 10; implicitHeight: activeLabel.implicitHeight + 4
            Text { id: activeLabel; anchors.centerIn: parent; text: qsTr("ACTIF"); color: Theme.accentText; font.pixelSize: Theme.px(7); font.weight: Font.Black }
        }
        Text { text: row.details; color: Theme.textMuted; font.pixelSize: Theme.px(9) }
        Text {
            text: row.value
            color: Theme.text
            font.pixelSize: Theme.px(row.leader ? 16 : 12); font.weight: Font.Black; font.family: Theme.scoreFont
            horizontalAlignment: Text.AlignRight; Layout.preferredWidth: Theme.px(48)
        }
    }
    HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: row.clicked() }
}
