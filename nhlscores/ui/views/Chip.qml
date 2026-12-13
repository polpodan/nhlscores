import QtQuick

// Filter pill: filled when selected, outlined otherwise (NHL.com filters).
Rectangle {
    id: chip
    property string text: ""
    property bool checked: false
    signal clicked()
    implicitWidth: label.implicitWidth + 20
    implicitHeight: Theme.px(10) + 14
    radius: height / 2
    color: checked ? Theme.accent : (chipHover.hovered ? Theme.surfaceHover : "transparent")
    border.color: checked ? Theme.accent : Theme.lineStrong
    border.width: 1
    Text {
        id: label
        anchors.centerIn: parent
        text: chip.text
        color: chip.checked ? Theme.accentText : Theme.textSecondary
        font.pixelSize: Theme.px(10)
        font.weight: Font.Bold
    }
    HoverHandler { id: chipHover; cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: chip.clicked() }
}
