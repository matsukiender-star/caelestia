pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services
import qs.utils

ColumnLayout {
    id: root

    property string label
    property string icon
    property int precip
    property bool now
    property bool midnight

    spacing: Tokens.spacing.extraSmall

    StyledText {
        Layout.alignment: Qt.AlignHCenter
        text: root.label
        font: Tokens.font.body.builders.small.weight(root.now || root.midnight ? Font.DemiBold : Font.Normal).build()
        color: root.now ? Colours.palette.m3tertiary : (root.midnight ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant)
    }

    MaterialIcon {
        Layout.alignment: Qt.AlignHCenter
        text: root.icon
        fontStyle: Tokens.font.icon.large
        color: Colours.palette.m3secondary
    }

    StyledRect {
        Layout.alignment: Qt.AlignHCenter
        implicitWidth: rainLabel.implicitWidth + Tokens.padding.small * 2
        implicitHeight: rainLabel.implicitHeight + Tokens.padding.extraSmall * 2
        radius: Tokens.rounding.full
        color: Qt.alpha(Colours.palette.m3secondary, 0.1 + 0.3 * (root.precip / 100))
        opacity: root.precip >= 20 ? 1 : 0

        StyledText {
            id: rainLabel

            anchors.centerIn: parent
            text: Strings.percent(root.precip)
            font: Tokens.font.body.builders.small.weight(Font.DemiBold).build()
            color: Colours.palette.m3secondary
        }
    }
}
