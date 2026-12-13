import QtQuick
import QtQuick.Layouts

// Text tabs with an underline indicator, as on NHL.com Gamecenter.
Item {
    id: bar
    property var model: []          // [{id, label}]
    property string current: ""
    property bool onHeader: false
    property int fontSize: 10
    signal selected(string id)

    // Labels get longer in some languages: the tabs first lose padding, then
    // the text shrinks a little (down to 80 %); past that the bar scrolls
    // with the wheel and keeps the current tab in view.
    readonly property int count: model ? model.length : 0
    readonly property real labelsWidth: {
        let total = 0
        for (let i = 0; i < count; ++i) total += measure.advanceWidth(model[i].label) + 0.4 * String(model[i].label).length
        return total
    }
    readonly property real gaps: Math.max(0, count - 1) * 2
    readonly property real textScale: count === 0 || width <= 0 ? 1
        : Math.max(0.8, Math.min(1, (width - gaps - count * 8) / labelsWidth))
    readonly property real pad: count === 0 ? 16
        : Math.max(8, Math.min(16, (width - gaps - labelsWidth * textScale) / count))
    FontMetrics { id: measure; font.pixelSize: Theme.px(bar.fontSize); font.weight: Font.Black; font.letterSpacing: 0.4 }
    implicitHeight: Theme.px(fontSize) + 18
    Layout.fillWidth: true

    Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 1; color: bar.onHeader ? "#26262b" : Theme.line }
    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: row.implicitWidth
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        Row {
            id: row
            height: parent.height
            spacing: 2
            Repeater {
                model: bar.model
                delegate: Item {
                    required property var modelData
                    readonly property bool active: bar.current === modelData.id
                    width: label.implicitWidth + bar.pad
                    onActiveChanged: if (active) Qt.callLater(ensureVisible)
                    Component.onCompleted: if (active) Qt.callLater(ensureVisible)
                    function ensureVisible() {
                        if (x < flick.contentX) flick.contentX = x
                        else if (x + width > flick.contentX + flick.width) flick.contentX = x + width - flick.width
                    }
                    height: row.height
                    Text {
                        id: label
                        anchors.centerIn: parent
                        text: modelData.label
                        color: parent.active ? (bar.onHeader ? Theme.headerText : Theme.text)
                                             : (tabHover.hovered ? (bar.onHeader ? "#e0e0e4" : Theme.textSecondary) : (bar.onHeader ? Theme.headerMuted : Theme.textMuted))
                        font.pixelSize: Theme.px(bar.fontSize) * bar.textScale
                        font.weight: parent.active ? Font.Black : Font.Bold
                        font.letterSpacing: 0.4
                    }
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width - 8
                        height: 3
                        radius: 1
                        visible: parent.active
                        color: bar.onHeader ? Theme.headerText : Theme.accent
                    }
                    HoverHandler { id: tabHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: bar.selected(modelData.id) }
                }
            }
        }
    }
    WheelHandler {
        enabled: flick.contentWidth > flick.width
        orientation: Qt.Vertical | Qt.Horizontal
        onWheel: event => {
            const delta = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x
            flick.contentX = Math.max(0, Math.min(flick.contentWidth - flick.width, flick.contentX - delta / 2))
        }
    }
}
