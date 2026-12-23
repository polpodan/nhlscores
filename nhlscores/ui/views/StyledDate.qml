import QtQuick

// Date block of a horizontal bar in the RDS, NHL.com, ESPN or Sportsnet look.
Item {
    id: block
    required property var look          // BarStyle
    property date day
    property string note: ""           // "3 EN DIRECT", "HORS LIGNE"…
    property color noteColor: look.colors.muted
    readonly property string kind: look.name
    readonly property var colors: look.colors
    function format(pattern) { return Qt.locale().toString(day, pattern).replace(/\./g, "") }

    implicitWidth: kind === "espn" ? 104 : kind === "nhl" ? 66 : 80

    Rectangle {
        anchors.fill: parent
        anchors.margins: block.kind === "rds" ? 2 : 0
        radius: block.kind === "rds" ? 4 : 0
        color: block.kind === "espn" ? block.colors.bg : block.colors.block
        // ESPN: the date in a pill.
        Rectangle {
            visible: block.kind === "espn"
            anchors.horizontalCenter: parent.horizontalCenter
            y: content.y + dayText.y + (dayText.height - height) / 2
            width: parent.width - 14; height: dayText.implicitHeight + 12; radius: height / 2
            color: block.colors.block; border.color: block.colors.line
        }
        Rectangle {
            visible: block.kind !== "rds"
            anchors.right: parent.right; width: 1; height: parent.height; color: block.colors.line
        }
        Column {
            id: content
            anchors.centerIn: parent
            spacing: block.kind === "espn" ? 9 : 1
            Text {
                id: dayText
                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                text: block.kind === "espn" ? block.format(qsTr("d MMM"))
                    : block.kind === "nhl" ? (block.format("MMM") + "\n" + block.format("d")).toUpperCase()
                    : block.kind === "rds" ? block.format("ddd").toUpperCase() : qsTr("LNH")
                color: block.colors.blockText
                font.pixelSize: block.kind === "nhl" ? 14 : 13; font.weight: Font.Bold
                lineHeight: 0.95
            }
            Text {
                visible: block.kind === "rds" || block.kind === "sportsnet"
                anchors.horizontalCenter: parent.horizontalCenter
                text: block.format(qsTr("d MMM")).toUpperCase()
                color: block.colors.blockText; font.pixelSize: 10
            }
            Text {
                visible: text !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                text: block.note; color: block.noteColor
                font.pixelSize: 8; font.weight: Font.Bold
            }
        }
    }
}
