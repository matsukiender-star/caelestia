pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services

// One action of the app menu: an icon, what it does, and a chevron when it opens a menu.
StyledRect {
    id: root

    required property string icon
    required property string label
    property color iconColor: Colours.palette.m3onSurface
    property color labelColor: Colours.palette.m3onSurface
    property bool opensMenu: false
    property real scaleOffset: 1.0
    property real fontScale: 1.0

    signal clicked

    Layout.fillWidth: true
    implicitHeight: 36 * root.scaleOffset
    radius: Tokens.rounding.small * root.scaleOffset
    color: "transparent"

    StateLayer {
        anchors.fill: parent
        radius: root.radius
        onClicked: root.clicked()
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Tokens.padding.small * root.scaleOffset
        anchors.rightMargin: Tokens.padding.small * root.scaleOffset
        spacing: Tokens.spacing.small * root.scaleOffset

        MaterialIcon {
            text: root.icon
            color: root.iconColor
            fontStyle: Tokens.font.icon.builders.small.size(20 * root.scaleOffset).build()
        }

        StyledText {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: root.label
            font: Tokens.font.body.builders.medium.size(Tokens.font.body.medium.pointSize * root.fontScale).build()
            color: root.labelColor
        }

        MaterialIcon {
            visible: root.opensMenu
            text: "chevron_right"
            color: Colours.palette.m3onSurfaceVariant
            fontStyle: Tokens.font.icon.builders.small.size(18 * root.scaleOffset).build()
        }
    }
}
