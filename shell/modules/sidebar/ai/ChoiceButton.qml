import QtQuick
import Quickshell
import qs.components.controls

// A split button whose menu is a list of ids. It shows `current` wherever that
// changes from; `chosen` says what the user picked.
SplitButton {
    id: root

    required property var choices
    required property string current
    property var labelOf: id => id
    property string choiceIcon

    readonly property MenuItem currentItem: root.menuItems.find(m => m.modelData === root.current) ?? null

    signal chosen(id: string)

    type: SplitButton.Tonal
    verticalPadding: 4
    stateLayer.disabled: true
    menuItems: items.instances
    active: root.currentItem
    menu.onItemSelected: item => root.chosen(item.modelData)

    Variants {
        id: items

        model: root.choices

        delegate: MenuItem {
            required property string modelData

            icon: root.choiceIcon
            text: root.labelOf(modelData)
            // The menu assigns `active` just before this, which drops its binding.
            onClicked: root.active = Qt.binding(() => root.currentItem)
        }
    }
}
