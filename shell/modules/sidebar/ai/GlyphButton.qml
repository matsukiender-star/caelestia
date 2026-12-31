import QtQuick
import Caelestia.Config
import qs.components
import qs.services

// A bare icon to click.
Item {
    id: root

    required property string icon
    property real size: 32
    property color color: Colours.palette.m3onSurfaceVariant
    property color hoverColour: Colours.palette.m3onSurface

    signal clicked

    implicitWidth: root.size
    implicitHeight: root.size

    MaterialIcon {
        anchors.centerIn: parent
        text: root.icon
        color: mouse.containsMouse ? root.hoverColour : root.color
        font: Tokens.font.icon.small
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
