import QtQuick

// Team logo with fallbacks: downloaded SVG, NHL CDN, then a colour badge.
Item {
    id: logo
    property string code: ""
    property bool onDark: Theme.dark
    property int size: 32
    property bool badge: false
    implicitWidth: size
    implicitHeight: size

    property int attempt: 0
    onCodeChanged: attempt = 0
    onOnDarkChanged: attempt = 0
    // New logos on disk: try the local file again.
    Connections {
        target: Theme
        function onLogoRevisionChanged() { logo.attempt = 0 }
        function onLogoBaseChanged() { logo.attempt = 0 }
        function onLogosReadyChanged() { logo.attempt = 0 }
    }

    Image {
        id: image
        anchors.fill: parent
        visible: !logo.badge && logo.attempt < 2 && status !== Image.Error
        source: !logo.code || logo.badge ? ""
              : logo.attempt === 0 ? Theme.logo(logo.code, logo.onDark) : Theme.remoteLogo(logo.code, logo.onDark)
        sourceSize.width: Math.max(48, logo.size * 2)
        sourceSize.height: Math.max(32, logo.size * 4 / 3)
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        smooth: true
        onStatusChanged: if (status === Image.Error && logo.attempt < 2) logo.attempt += 1
    }
    Rectangle {
        anchors.centerIn: parent
        width: logo.size * 0.82
        height: width
        radius: width / 2
        visible: logo.code !== "" && (logo.badge || logo.attempt >= 2)
        color: Theme.teamColor(logo.code)
        Text {
            anchors.centerIn: parent
            text: logo.code
            color: Theme.badgeText(logo.code)
            font.pixelSize: Math.max(7, logo.size * 0.28)
            font.weight: Font.Black
        }
    }
}
