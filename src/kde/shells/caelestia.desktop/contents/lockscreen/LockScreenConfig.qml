
pragma Singleton

import QtQuick

QtObject {
    readonly property string fontHeading: "Google Sans Flex"
    readonly property string fontBody: "Google Sans Flex"
    readonly property string fontMono: "JetBrainsMono Nerd Font, monospace"
    readonly property string fontIcon: "Material Symbols Rounded"
    readonly property string fontMetrics: "Google Sans Flex"

    readonly property int sizeVerySmall: 14
    readonly property int sizeSmall: 16
    readonly property int sizeNormal: 17
    readonly property int sizeMedium: 18
    readonly property int sizeLarge: 20
    readonly property int sizeVeryLarge: 28

    readonly property int animFast: 150
    readonly property int animStandard: 250
    readonly property int animSlow: 500
}
