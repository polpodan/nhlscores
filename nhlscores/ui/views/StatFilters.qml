import QtQuick
import QtQuick.Layouts

// Filter buttons shared by the Stats and Records tabs, so both offer the
// same choices in the same place:
//   Saison | Séries   ·   Patineurs | Gardiens   ·   <toggle>
//   <categories>      ·   Tous | Attaquants | Défenseurs   (skaters only)
ColumnLayout {
    id: filters
    property int seasonType: 2
    property bool goalies: false
    property string category: ""
    property string position: "all"
    property var categories: []
    property string toggleText: ""
    property bool toggleChecked: false

    signal seasonTypeChosen(int value)
    signal goaliesChosen(bool value)
    signal categoryChosen(string value)
    signal positionChosen(string value)
    signal toggleClicked()

    spacing: 6
    Flow {
        Layout.fillWidth: true
        spacing: 6
        Chip { text: qsTr("Saison"); checked: filters.seasonType === 2; onClicked: filters.seasonTypeChosen(2) }
        Chip { text: qsTr("Séries"); checked: filters.seasonType === 3; onClicked: filters.seasonTypeChosen(3) }
        Item { width: 8; height: 1 }
        Chip { text: qsTr("Patineurs"); checked: !filters.goalies; onClicked: filters.goaliesChosen(false) }
        Chip { text: qsTr("Gardiens"); checked: filters.goalies; onClicked: filters.goaliesChosen(true) }
        Item { visible: filters.toggleText.length > 0; width: 8; height: 1 }
        Chip { visible: filters.toggleText.length > 0; text: filters.toggleText; checked: filters.toggleChecked; onClicked: filters.toggleClicked() }
    }
    Flow {
        Layout.fillWidth: true
        spacing: 6
        Repeater {
            model: filters.categories
            delegate: Chip { required property var modelData; text: modelData.label; checked: filters.category === modelData.value; onClicked: filters.categoryChosen(modelData.value) }
        }
        Item { visible: !filters.goalies; width: 8; height: 1 }
        Repeater {
            model: filters.goalies ? [] : [{label: qsTr("Toutes"), value: "all"}, {label: qsTr("Attaquants"), value: "F"}, {label: qsTr("Défenseurs"), value: "D"}]
            delegate: Chip { required property var modelData; text: modelData.label; checked: filters.position === modelData.value; onClicked: filters.positionChosen(modelData.value) }
        }
    }
}
