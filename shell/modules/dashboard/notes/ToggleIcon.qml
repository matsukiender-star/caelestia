import QtQuick
import Caelestia.Config
import qs.components
import qs.services

// A round icon button that fills in and takes the primary colour while on.
Item {
    id: root

    required property string icon
    property bool on: false

    signal clicked

    implicitWidth: 36
    implicitHeight: 36

    StyledRect {
        anchors.fill: parent
        radius: root.on ? Tokens.rounding.medium : height / 2
        color: root.on ? Colours.palette.m3primaryContainer : "transparent"

        Behavior on radius {
            Anim {
                type: Anim.FastSpatial
            }
        }
    }

    StateLayer {
        radius: root.on ? Tokens.rounding.medium : root.height / 2
        color: root.on ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface
        onClicked: root.clicked()
    }

    MaterialIcon {
        anchors.centerIn: parent
        text: root.icon
        fill: root.on ? 1 : 0
        color: root.on ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurfaceVariant
        fontStyle: Tokens.font.icon.medium
    }
}
