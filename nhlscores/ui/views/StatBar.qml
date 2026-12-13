import QtQuick
import QtQuick.Layouts

// Head-to-head statistic: values on both sides and proportional team bars.
ColumnLayout {
    id: stat
    property string label: ""
    property string awayText: ""
    property string homeText: ""
    property real awayValue: 0
    property real homeValue: 0
    property bool lowerIsBetter: false
    property color awayColor: Theme.textMuted
    property color homeColor: Theme.textMuted
    Layout.fillWidth: true
    spacing: 4
    readonly property real total: Math.max(0.0001, Math.abs(awayValue) + Math.abs(homeValue))
    readonly property bool awayLeads: lowerIsBetter ? awayValue < homeValue : awayValue > homeValue
    readonly property bool homeLeads: lowerIsBetter ? homeValue < awayValue : homeValue > awayValue
    RowLayout {
        Layout.fillWidth: true
        Text { text: stat.awayText; color: Theme.text; font.pixelSize: Theme.px(12); font.weight: stat.awayLeads ? Font.Black : Font.Medium; font.family: Theme.scoreFont }
        Text { Layout.fillWidth: true; text: stat.label; color: Theme.textMuted; font.pixelSize: Theme.px(9); font.weight: Font.Bold; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight }
        Text { text: stat.homeText; color: Theme.text; font.pixelSize: Theme.px(12); font.weight: stat.homeLeads ? Font.Black : Font.Medium; font.family: Theme.scoreFont }
    }
    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: 6
        Rectangle { anchors.fill: parent; radius: 3; color: Theme.surfaceAlt }
        Rectangle {
            anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
            width: Math.max(0, parent.width / 2 - 1) * Math.abs(stat.awayValue) / Math.max(Math.abs(stat.awayValue), Math.abs(stat.homeValue), 0.0001)
            anchors.leftMargin: parent.width / 2 - 1 - width
            radius: 3; color: stat.awayColor; opacity: stat.awayLeads || stat.awayValue === stat.homeValue ? 1 : 0.45
        }
        Rectangle {
            anchors.top: parent.top; anchors.bottom: parent.bottom
            x: parent.width / 2 + 1
            width: Math.max(0, parent.width / 2 - 1) * Math.abs(stat.homeValue) / Math.max(Math.abs(stat.awayValue), Math.abs(stat.homeValue), 0.0001)
            radius: 3; color: stat.homeColor; opacity: stat.homeLeads || stat.awayValue === stat.homeValue ? 1 : 0.45
        }
    }
}
