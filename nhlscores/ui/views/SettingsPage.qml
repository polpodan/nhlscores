import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: page
    required property var engine
    required property var screens

    function selectedScreenIndex() {
        for (let i = 0; i < screens.length; ++i)
            if (screens[i].name === engine.screenName) return i
        return 0
    }
    readonly property bool horizontal: engine.ribbonOrientation === "horizontal"
    component SettingRow: RowLayout {
        id: settingRow
        property string label: ""
        default property alias content: holder.data
        Layout.fillWidth: true
        spacing: 6
        Text { text: settingRow.label; color: Theme.text; font.pixelSize: Theme.px(10); Layout.preferredWidth: 130; wrapMode: Text.WordWrap }
        Row { id: holder; spacing: 6; Layout.fillWidth: true }
    }
    // One line of the "Couleurs" setting: a name, a preview of the text it
    // colours and colour swatches. An empty value means the theme's colour.
    component ColorChoice: RowLayout {
        id: choice
        property string label: ""
        property string sample: ""
        property string value: ""
        property color themeColor: Theme.text
        property bool allowTheme: true
        signal picked(string value)
        readonly property var swatches: [
            {color: "#ef3340", name: qsTr("Rouge LNH")}, {color: "#ff8a00", name: qsTr("Orange")},
            {color: "#f2c14e", name: qsTr("Or")}, {color: "#3ecf72", name: qsTr("Vert")},
            {color: "#4da3ff", name: qsTr("Bleu")}, {color: "#b388ff", name: qsTr("Violet")},
            {color: "#ffffff", name: qsTr("Blanc")}, {color: "#9a9aa2", name: qsTr("Gris")},
            {color: "#000000", name: qsTr("Noir")}
        ]
        // A colour chosen before (typed by hand) stays shown and selected.
        readonly property var shown: value !== "" && !swatches.some(item => item.color.toLowerCase() === value.toLowerCase())
            ? swatches.concat([{color: value, name: value}]) : swatches
        Layout.fillWidth: true
        spacing: 8
        ColumnLayout {
            Layout.preferredWidth: 130
            spacing: 1
            Text { text: choice.label; color: Theme.text; font.pixelSize: Theme.px(10) }
            Text {
                text: choice.sample
                color: choice.value !== "" ? choice.value : choice.themeColor
                font.pixelSize: Theme.px(10); font.weight: Font.Black; font.family: Theme.scoreFont
            }
        }
        Flow {
            Layout.fillWidth: true
            spacing: 5
            Chip { visible: choice.allowTheme; text: qsTr("Thème"); checked: choice.value === ""; onClicked: choice.picked("") }
            Repeater {
                model: choice.shown
                delegate: Rectangle {
                    id: swatch
                    required property var modelData
                    readonly property bool selected: choice.value.toLowerCase() === String(modelData.color).toLowerCase()
                    width: 22; height: 22; radius: 11
                    color: modelData.color
                    border.width: selected ? 2 : 1
                    border.color: selected ? Theme.text : Theme.lineStrong
                    // Ring around the selected colour, visible on any colour.
                    Rectangle {
                        visible: swatch.selected
                        anchors.centerIn: parent
                        width: 8; height: 8; radius: 4
                        color: Theme.luminance(String(swatch.modelData.color)) > 0.5 ? "#000000" : "#ffffff"
                    }
                    HoverHandler { id: swatchHover; cursorShape: Qt.PointingHandCursor }
                    ToolTip.visible: swatchHover.hovered; ToolTip.text: modelData.name; ToolTip.delay: 400
                    TapHandler { onTapped: choice.picked(swatch.modelData.color) }
                }
            }
        }
    }
    function screenSize() {
        const screen = screens.length ? screens[selectedScreenIndex()] : null
        return screen ? (horizontal ? screen.width : screen.height) : 0
    }
    function toggleSoundTeam(code) {
        let selected = engine.soundTeams.slice()
        const position = selected.indexOf(code)
        if (position >= 0) selected.splice(position, 1)
        else selected.push(code)
        engine.setSoundTeams(selected)
    }

    ScrollView {
        id: settingsScroll
        anchors.fill: parent
        clip: true
        contentWidth: availableWidth
      ColumnLayout {
        width: settingsScroll.availableWidth - 4
        spacing: 12
        Rectangle {
            Layout.fillWidth: true; Layout.preferredHeight: 68; radius: Theme.radius; color: Theme.surface
            RowLayout {
                anchors.fill: parent; anchors.margins: 13
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 2
                    Text { text: qsTr("Thème"); color: Theme.text; font.pixelSize: Theme.px(11); font.weight: Font.DemiBold }
                    Text { text: qsTr("Inspiré de NHL.com, en mode sombre ou clair"); color: Theme.textMuted; font.pixelSize: Theme.px(9) }
                }
                Chip { text: qsTr("Sombre"); checked: engine.themeMode !== "light"; onClicked: engine.setThemeMode("dark") }
                Chip { text: qsTr("Clair"); checked: engine.themeMode === "light"; onClicked: engine.setThemeMode("light") }
            }
        }
        Rectangle {
            Layout.fillWidth: true; Layout.preferredHeight: 68; radius: Theme.radius; color: Theme.surface
            RowLayout {
                anchors.fill: parent; anchors.margins: 13
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 2
                    Text { text: qsTr("Langue"); color: Theme.text; font.pixelSize: Theme.px(11); font.weight: Font.DemiBold }
                    Text { Layout.fillWidth: true; text: qsTr("Langue de l’interface ; les noms d’équipes viennent de la LNH"); color: Theme.textMuted; font.pixelSize: Theme.px(9); elide: Text.ElideRight }
                }
                ComboBox {
                    Layout.preferredWidth: 200
                    model: engine.languages; textRole: "name"
                    currentIndex: { for (let i = 0; i < model.length; ++i) if (model[i].code === engine.language) return i; return 0 }
                    // Applied once the list has closed: the window is rebuilt.
                    onActivated: index => Qt.callLater(engine.setLanguage, model[index].code)
                }
            }
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: ribbonColumn.implicitHeight + 26
            radius: Theme.radius; color: Theme.surface
            ColumnLayout {
                id: ribbonColumn
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                anchors.margins: 13
                spacing: 10
                ColumnLayout {
                    spacing: 2
                    Text { text: qsTr("Bandeau"); color: Theme.text; font.pixelSize: Theme.px(11); font.weight: Font.DemiBold }
                    Text {
                        Layout.fillWidth: true; wrapMode: Text.WordWrap
                        text: page.horizontal
                            ? (engine.ribbonEdge === "top" ? qsTr("Barre de scores collée en haut ou en bas de l’écran. Les fenêtres d’information s’ouvrent sous la barre.")
                                                           : qsTr("Barre de scores collée en haut ou en bas de l’écran. Les fenêtres d’information s’ouvrent au-dessus de la barre."))
                            : (engine.ribbonEdge === "left" ? qsTr("Colonne de scores collée à gauche ou à droite de l’écran. Les fenêtres d’information s’ouvrent à sa droite.")
                                                            : qsTr("Colonne de scores collée à gauche ou à droite de l’écran. Les fenêtres d’information s’ouvrent à sa gauche."))
                        color: Theme.textMuted; font.pixelSize: Theme.px(9)
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Text { text: qsTr("Style d’affichage"); color: Theme.text; font.pixelSize: Theme.px(10); Layout.preferredWidth: 130; wrapMode: Text.WordWrap }
                    Flow {
                        Layout.fillWidth: true
                        spacing: 6
                        Repeater {
                            model: [{label: qsTr("Original"), value: "original"}, {label: "RDS", value: "rds"}, {label: "NHL.com", value: "nhl"},
                                    {label: "ESPN", value: "espn"}, {label: "Sportsnet", value: "sportsnet"}]
                            delegate: Chip { required property var modelData; text: modelData.label; checked: engine.ribbonStyle === modelData.value; onClicked: engine.setRibbonStyle(modelData.value) }
                        }
                    }
                }
                SettingRow {
                    label: qsTr("Type")
                    Chip { text: qsTr("Horizontal"); checked: page.horizontal; onClicked: engine.setRibbonOrientation("horizontal") }
                    Chip { text: qsTr("Vertical"); checked: !page.horizontal; onClicked: engine.setRibbonOrientation("vertical") }
                }
                SettingRow {
                    label: qsTr("Bord de l’écran")
                    Chip { text: page.horizontal ? qsTr("Haut") : qsTr("Gauche"); checked: engine.ribbonEdge === (page.horizontal ? "top" : "left"); onClicked: engine.setRibbonEdge(page.horizontal ? "top" : "left") }
                    Chip { text: page.horizontal ? qsTr("Bas") : qsTr("Droite"); checked: engine.ribbonEdge === (page.horizontal ? "bottom" : "right"); onClicked: engine.setRibbonEdge(page.horizontal ? "bottom" : "right") }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    RowLayout {
                        Layout.fillWidth: true
                        Text { text: page.horizontal ? qsTr("Largeur") : qsTr("Hauteur"); color: Theme.text; font.pixelSize: Theme.px(10); Layout.fillWidth: true }
                        Text {
                            text: qsTr("%1 % de l’écran").arg(Math.round(lengthSlider.value)) + (page.screenSize() ? " · " + Math.round(page.screenSize() * lengthSlider.value / 100) + " px" : "")
                            color: Theme.text; font.pixelSize: Theme.px(9); font.weight: Font.Bold
                        }
                    }
                    Slider {
                        id: lengthSlider
                        Layout.fillWidth: true; from: 30; to: 100; stepSize: 5
                        value: engine.ribbonLength
                        onMoved: engine.setRibbonLength(Math.round(value))
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    RowLayout {
                        Layout.fillWidth: true
                        Text { text: page.horizontal ? qsTr("Hauteur") : qsTr("Largeur"); color: Theme.text; font.pixelSize: Theme.px(10); Layout.fillWidth: true }
                        Text {
                            text: Math.round(thicknessSlider.value) + " px"
                                + " · " + (page.horizontal ? (thicknessSlider.value < 56 ? qsTr("une ligne par match") : qsTr("deux lignes par match"))
                                                   : (thicknessSlider.value < 64 ? qsTr("logos seulement") : thicknessSlider.value < 96 ? qsTr("logos et scores") : qsTr("logos, équipes et scores")))
                            color: Theme.text; font.pixelSize: Theme.px(9); font.weight: Font.Bold
                        }
                    }
                    Slider {
                        id: thicknessSlider
                        Layout.fillWidth: true; from: 24; to: 144; stepSize: 4
                        value: engine.ribbonThickness
                        onMoved: engine.setRibbonThickness(Math.round(value))
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    RowLayout {
                        Layout.fillWidth: true
                        Text { text: page.horizontal ? qsTr("Largeur d’un match") : qsTr("Hauteur d’un match"); color: Theme.text; font.pixelSize: Theme.px(10); Layout.fillWidth: true }
                        Text { text: Math.round(gameSizeSlider.value) + " px"; color: Theme.text; font.pixelSize: Theme.px(9); font.weight: Font.Bold }
                    }
                    Slider {
                        id: gameSizeSlider
                        Layout.fillWidth: true
                        from: page.horizontal ? 80 : 40; to: page.horizontal ? 320 : 200; stepSize: 5
                        value: page.horizontal ? engine.ribbonGameWidth : engine.ribbonGameHeight
                        onMoved: page.horizontal ? engine.setRibbonGameWidth(Math.round(value)) : engine.setRibbonGameHeight(Math.round(value))
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2
                        Text { text: qsTr("Réserver l’espace du bandeau"); color: Theme.text; font.pixelSize: Theme.px(10) }
                        Text {
                            Layout.fillWidth: true; wrapMode: Text.WordWrap
                            text: engine.ribbonReserveSpace
                                ? qsTr("Les fenêtres ne peuvent pas recouvrir le bandeau : il reste au premier plan et les fenêtres agrandies s’arrêtent à son bord.")
                                : qsTr("Le bandeau reste sous les fenêtres, comme un élément du fond d’écran.")
                            color: Theme.textMuted; font.pixelSize: Theme.px(9)
                        }
                    }
                    Switch { checked: engine.ribbonReserveSpace; onToggled: engine.setRibbonReserveSpace(checked) }
                }
                SettingRow {
                    visible: engine.ribbonLength < 100
                    label: qsTr("Position le long du bord")
                    Chip { text: page.horizontal ? qsTr("Gauche") : qsTr("Haut"); checked: engine.ribbonAlign === "start"; onClicked: engine.setRibbonAlign("start") }
                    Chip { text: qsTr("Centre"); checked: engine.ribbonAlign === "center"; onClicked: engine.setRibbonAlign("center") }
                    Chip { text: page.horizontal ? qsTr("Droite") : qsTr("Bas"); checked: engine.ribbonAlign === "end"; onClicked: engine.setRibbonAlign("end") }
                }
            }
        }
        Rectangle {
            Layout.fillWidth: true; Layout.preferredHeight: cardColumn1.implicitHeight + 26; radius: Theme.radius; color: Theme.surface
            ColumnLayout {
                id: cardColumn1
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 13
                RowLayout {
                    Layout.fillWidth: true
                    ColumnLayout { Layout.fillWidth: true; spacing: 2
                        Text { text: qsTr("Logos officiels"); color: Theme.text; font.pixelSize: Theme.px(11); font.weight: Font.DemiBold }
                        Text { text: qsTr("Afficher les logos des équipes plutôt que des pastilles de couleur"); color: Theme.textMuted; font.pixelSize: Theme.px(9) }
                    }
                    Switch { checked: engine.showLogos; onToggled: engine.setShowLogos(checked) }
                }
                RowLayout { Layout.fillWidth: true
                    Text { text: qsTr("Heure des matchs à venir"); color: Theme.text; font.pixelSize: Theme.px(10); Layout.fillWidth: true }
                    Switch { checked: engine.showUpcomingTime; onToggled: engine.setShowUpcomingTime(checked) }
                }
                RowLayout { Layout.fillWidth: true
                    Text { text: qsTr("Suffixe prolongation / tirs de barrage"); color: Theme.text; font.pixelSize: Theme.px(10); Layout.fillWidth: true }
                    Switch { checked: engine.showOvertimeSuffix; onToggled: engine.setShowOvertimeSuffix(checked) }
                }
                RowLayout { Layout.fillWidth:true
                    Text { text:qsTr("Taille du texte des fenêtres d’information"); color:Theme.text; font.pixelSize: Theme.px(10); Layout.fillWidth:true }
                    SpinBox { from:8; to:24; value:engine.desktopFontSize; editable:true; onValueModified:engine.setDesktopFontSize(value) }
                }
                RowLayout { Layout.fillWidth:true
                    Text { text:qsTr("Police des scores"); color:Theme.text; font.pixelSize: Theme.px(10); Layout.fillWidth:true }
                    ComboBox {
                        id: scoreFontChoice
                        // A Qt model: list items are only created when the list is opened.
                        model: engine.fontFamilyModel
                        textRole: "display"
                        currentIndex: engine.scoreFontIndex
                        onActivated: engine.setScoreFontFamily(currentIndex === 0 ? "" : currentText)
                    }
                }
                RowLayout { Layout.fillWidth:true
                    Text { text:qsTr("Échelle des fenêtres d’information"); color:Theme.text; font.pixelSize: Theme.px(10); Layout.fillWidth:true }
                    Text { text:engine.popupInfoScale+" %"; color:Theme.text; font.pixelSize: Theme.px(9); font.weight:Font.Bold }
                }
                Slider { Layout.fillWidth:true; from:60; to:120; stepSize:5; value:engine.popupInfoScale; onPressedChanged:if(!pressed)engine.setPopupInfoScale(Math.round(value)) }
                RowLayout { Layout.fillWidth:true
                    Text {
                        Layout.fillWidth: true; wrapMode: Text.WordWrap
                        text: qsTr("Taille des fenêtres : tire leur coin ou leur bord libre. Elle est retenue pour chaque fenêtre.")
                        color: Theme.textMuted; font.pixelSize: Theme.px(9)
                    }
                    Chip { text: qsTr("Taille par défaut"); onClicked: engine.resetPopupSizes() }
                }
                RowLayout { Layout.fillWidth: true
                    Text { text: qsTr("Heure affichée"); color: Theme.text; font.pixelSize: Theme.px(10); Layout.fillWidth: true }
                    ComboBox { model: [{label:qsTr("Mon fuseau horaire"),value:"local"},{label:qsTr("Ville de l’équipe à domicile"),value:"home"}]; textRole:"label"; currentIndex:engine.dateMode==="home"?1:0; onActivated:engine.setDateMode(model[currentIndex].value) }
                }
                Text {
                    Layout.topMargin: 6
                    text: qsTr("Couleurs de l’état des matchs")
                    color: Theme.text; font.pixelSize: Theme.px(10); font.weight: Font.DemiBold
                }
                Text {
                    Layout.fillWidth: true; wrapMode: Text.WordWrap
                    text: qsTr("Période et temps des matchs en cours, heure des matchs à venir et mention « FINAL », dans le bandeau et les calendriers.")
                    color: Theme.textMuted; font.pixelSize: Theme.px(9)
                }
                Text {
                    visible: engine.ribbonStyle !== "original"
                    Layout.fillWidth: true; wrapMode: Text.WordWrap
                    text: qsTr("Le style d’affichage choisi a ses propres couleurs dans le bandeau ; celles-ci s’appliquent ailleurs.")
                    color: Theme.warning; font.pixelSize: Theme.px(9)
                }
                ColorChoice {
                    label: qsTr("Matchs en direct"); sample: qsTr("2e pér. · 12:34")
                    value: engine.liveColor; allowTheme: false
                    onPicked: value => engine.setGameColors(value, engine.upcomingColor, engine.finalColor)
                }
                ColorChoice {
                    label: qsTr("Matchs à venir"); sample: "19:00"
                    value: engine.upcomingColor; themeColor: Theme.textSecondary
                    onPicked: value => engine.setGameColors(engine.liveColor, value, engine.finalColor)
                }
                ColorChoice {
                    label: qsTr("Matchs terminés"); sample: qsTr("FINAL")
                    value: engine.finalColor; themeColor: Theme.text
                    onPicked: value => engine.setGameColors(engine.liveColor, engine.upcomingColor, value)
                }
            }
        }
        Rectangle {
            Layout.fillWidth: true; Layout.preferredHeight: 66; radius: Theme.radius; color: Theme.surface
            RowLayout {
                anchors.fill: parent; anchors.margins: 13
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 2
                    Text { text: qsTr("Écran"); color: Theme.text; font.pixelSize: Theme.px(11); font.weight: Font.DemiBold }
                    Text { text: qsTr("Écran où afficher le bandeau"); color: Theme.textMuted; font.pixelSize: Theme.px(8) }
                }
                ComboBox {
                    model: page.screens
                    textRole: "name"
                    currentIndex: page.selectedScreenIndex()
                    enabled: page.screens.length > 0
                    onActivated: engine.setScreenName(page.screens[currentIndex].name)
                }
            }
        }
        Rectangle {
            Layout.fillWidth: true; Layout.preferredHeight: cardColumn2.implicitHeight + 26; radius: Theme.radius; color: Theme.surface
            ColumnLayout {
                id: cardColumn2
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 13; spacing: 7
                RowLayout {
                    Layout.fillWidth: true
                    ColumnLayout { Layout.fillWidth: true; spacing: 2
                        Text { text: qsTr("Limiter aux équipes favorites"); color: Theme.text; font.pixelSize: Theme.px(11); font.weight: Font.DemiBold }
                        Text { text: qsTr("Filtrer les scores sur les équipes étoilées ci-dessous"); color: Theme.textMuted; font.pixelSize: Theme.px(9) }
                    }
                    Switch { checked: engine.favoritesOnly; onToggled: engine.setFavoritesOnly(checked) }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: qsTr("Matchs maximum"); color: Theme.text; font.pixelSize: Theme.px(10); Layout.fillWidth: true }
                    SpinBox { from: 1; to: 32; value: engine.maxGames; editable: true; onValueModified: engine.setMaxGames(value) }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: qsTr("Actualisation (secondes)"); color: Theme.text; font.pixelSize: Theme.px(10); Layout.fillWidth: true }
                    SpinBox { from: 20; to: 300; stepSize: 10; value: engine.pollInterval; editable: true; onValueModified: engine.setPollInterval(value) }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: qsTr("Inclure les matchs terminés depuis (heures)"); color: Theme.text; font.pixelSize: Theme.px(9); Layout.fillWidth: true }
                    SpinBox { from: 0; to: 60; stepSize: 6; value: engine.pastHours; editable: true; onValueModified: engine.setPastHours(value) }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: qsTr("Inclure les matchs à venir (heures)"); color: Theme.text; font.pixelSize: Theme.px(9); Layout.fillWidth: true }
                    SpinBox { from: 0; to: 120; stepSize: 6; value: engine.upcomingHours; editable: true; onValueModified: engine.setUpcomingHours(value) }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: qsTr("Meneurs de la ligue"); color: Theme.text; font.pixelSize: Theme.px(10); Layout.fillWidth: true }
                    SpinBox { from: 5; to: 50; stepSize: 5; value: engine.leadersLimit; editable: true; onValueModified: engine.setLeadersLimit(value) }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: qsTr("Records de franchise"); color: Theme.text; font.pixelSize: Theme.px(10); Layout.fillWidth: true }
                    SpinBox { from: 5; to: 50; stepSize: 5; value: engine.franchiseLeadersLimit; editable: true; onValueModified: engine.setFranchiseLeadersLimit(value) }
                }
            }
        }
        Rectangle {
            Layout.fillWidth: true; Layout.preferredHeight: cardColumn3.implicitHeight + 26; radius: Theme.radius; color: Theme.surface
            ColumnLayout {
                id: cardColumn3
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 13; spacing: 5
                RowLayout {
                    Layout.fillWidth: true
                    ColumnLayout { Layout.fillWidth: true; spacing: 2
                        Text { text: qsTr("Notifications de buts"); color: Theme.text; font.pixelSize: Theme.px(11); font.weight: Font.DemiBold }
                        Text { text: qsTr("Notification de bureau via le service Freedesktop"); color: Theme.textMuted; font.pixelSize: Theme.px(9) }
                    }
                    Switch { checked: engine.goalNotifications; onToggled: engine.setGoalNotifications(checked) }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: qsTr("Notifier pour toutes les équipes"); color: Theme.textSecondary; font.pixelSize: Theme.px(9); Layout.fillWidth: true }
                    Switch { checked: engine.notificationsAllTeams; onToggled: engine.setNotificationsAllTeams(checked) }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: qsTr("Volume des sons de buts"); color: Theme.textSecondary; font.pixelSize: Theme.px(9); Layout.fillWidth: true }
                    Slider { Layout.preferredWidth: 150; from: 0; to: 1; value: engine.soundVolume; onMoved: engine.setSoundVolume(value) }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: qsTr("Clignotement après un but (secondes)"); color: Theme.textSecondary; font.pixelSize: Theme.px(9); Layout.fillWidth: true }
                    SpinBox { from: 0; to: 30; value: engine.blinkDuration; editable: true; onValueModified: engine.setBlinkDuration(value) }
                }
                RowLayout { Layout.fillWidth:true
                    Text { text: qsTr("SONS PAR ÉQUIPE"); color: Theme.textMuted; font.pixelSize: Theme.px(8); font.weight: Font.Bold; Layout.fillWidth:true }
                    Chip { text:qsTr("Tester"); onClicked:engine.previewGoalSound() }
                }
                GridView {
                    Layout.fillWidth: true; Layout.fillHeight: true
                    cellWidth: Math.max(44, width / 8); cellHeight: 34; clip: true; interactive: true; model: engine.teams
                    delegate: Rectangle {
                        required property string code
                        width: GridView.view.cellWidth - 3; height: 30; radius: 7
                        property bool active: engine.soundTeams.indexOf(code) >= 0
                        color: active ? Theme.accent : Theme.surfaceHover
                        Text { anchors.centerIn: parent; text: parent.code; color: parent.active ? Theme.accentText : Theme.textMuted; font.pixelSize: Theme.px(8); font.bold: true }
                        TapHandler { onTapped: page.toggleSoundTeam(parent.code) }
                    }
                }
            }
        }
        Text { text: qsTr("ÉQUIPES FAVORITES"); color: Theme.textMuted; font.pixelSize: Theme.px(9); font.weight: Font.Bold; font.letterSpacing: 0.9 }
        Text { text: qsTr("Les équipes favorites sont conservées dans les préférences locales."); color: Theme.textMuted; font.pixelSize: Theme.px(9); wrapMode: Text.WordWrap; Layout.fillWidth: true }
        GridLayout {
            Layout.fillWidth: true
            columns: 4
            rowSpacing: 5; columnSpacing: 5
            Repeater {
            model: engine.teams
            delegate: Rectangle {
                id: favoriteRow
                required property string code; required property string name
                Layout.fillWidth: true; Layout.preferredHeight: 36; radius: Theme.radius
                property bool favorite: engine.favoriteTeams.indexOf(code) >= 0
                color: favorite ? Theme.surfaceHover : Theme.surface
                border.color: favorite ? Theme.gold : Theme.line
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 7; anchors.rightMargin: 6; spacing: 4
                    TeamLogo { code: favoriteRow.code; size: 22 }
                    Text { text: favoriteRow.code; color: Theme.text; font.pixelSize: Theme.px(8); font.weight: Font.Bold; Layout.fillWidth: true }
                    Text { text: favoriteRow.favorite ? "★" : "☆"; color: Theme.gold; font.pixelSize: Theme.px(12) }
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: engine.setFavorite(favoriteRow.code, !favoriteRow.favorite) }
            }
            }
        }
        Text { text: qsTr("Les préférences et le cache restent sur cet ordinateur."); color: Theme.textMuted; font.pixelSize: Theme.px(8) }
      }
    }
}
