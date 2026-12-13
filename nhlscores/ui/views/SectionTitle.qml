import QtQuick
import QtQuick.Layouts

// NHL.com style section heading: bold uppercase label with a rule.
RowLayout {
    id: section
    property string text: ""
    property string detail: ""
    Layout.fillWidth: true
    spacing: 8
    Text {
        text: section.text
        color: Theme.text
        font.pixelSize: Theme.px(11)
        font.weight: Font.Black
        font.letterSpacing: 0.6
    }
    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.line; Layout.alignment: Qt.AlignVCenter }
    Text {
        visible: section.detail !== ""
        text: section.detail
        color: Theme.textMuted
        font.pixelSize: Theme.px(9)
        font.weight: Font.DemiBold
    }
}
