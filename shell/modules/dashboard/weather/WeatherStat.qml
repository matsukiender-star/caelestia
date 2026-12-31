pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import qs.components
import qs.services

Row {
    id: root

    property string icon
    property string label
    property string value
    property color colour

    spacing: Tokens.spacing.small

    MaterialIcon {
        text: root.icon
        fontStyle: Tokens.font.icon.extraLarge
        color: root.colour
    }

    Column {
        StyledText {
            text: root.label
            font: Tokens.font.body.small
            color: Colours.palette.m3onSurfaceVariant
        }
        StyledText {
            text: root.value
            font: Tokens.font.body.builders.small.weight(Font.DemiBold).build()
            color: Colours.palette.m3onSurface
        }
    }
}
