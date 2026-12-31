pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services

StyledRect {
    id: root

    property string icon
    property string label
    property string value
    property string note
    property color colour

    Layout.fillWidth: true
    Layout.preferredWidth: 1
    Layout.preferredHeight: Math.max(60, content.implicitHeight + Tokens.padding.medium * 2)
    radius: Tokens.rounding.medium
    color: Colours.tPalette.m3surfaceContainer

    Row {
        id: content

        anchors.centerIn: parent
        spacing: Tokens.spacing.medium

        MaterialIcon {
            text: root.icon
            color: root.colour
            fontStyle: Tokens.font.icon.large
            anchors.verticalCenter: parent.verticalCenter
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0

            StyledText {
                text: root.label
                font: Tokens.font.body.small
                opacity: 0.7
                horizontalAlignment: Text.AlignLeft
            }
            StyledText {
                text: root.value
                font: Tokens.font.body.builders.small.weight(Font.DemiBold).build()
                horizontalAlignment: Text.AlignLeft
            }
            StyledText {
                visible: root.note.length > 0
                text: root.note
                font: Tokens.font.label.small
                opacity: 0.55
                horizontalAlignment: Text.AlignLeft
            }
        }
    }
}
