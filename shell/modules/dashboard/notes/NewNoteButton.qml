import QtQuick
import Caelestia.Config
import qs.components
import qs.components.effects
import qs.services

// Primary FAB: 56dp, large corners, elevation 3 (4 on hover). Squares up when
// pressed and the + turns a quarter on each new note.
StyledRect {
    id: root

    property bool shown: false
    property real spin: 0

    signal clicked

    implicitWidth: 56
    implicitHeight: 56
    radius: area.pressed ? Tokens.rounding.medium : Tokens.rounding.large
    color: Colours.palette.m3primary
    scale: !shown ? 0 : area.pressed ? 0.92 : 1

    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: qsTr("New note")
    Keys.onReturnPressed: area.activate()
    Keys.onSpacePressed: area.activate()

    Component.onCompleted: shown = true

    Behavior on radius {
        Anim {
            type: Anim.FastSpatial
        }
    }

    Behavior on scale {
        Anim {
            type: Anim.DefaultSpatial
        }
    }

    Elevation {
        anchors.fill: parent
        radius: root.radius
        z: -1
        level: area.containsMouse ? 4 : 3
    }

    StateLayer {
        id: area

        function activate(): void {
            root.spin += 90;
            root.clicked();
        }

        color: Colours.palette.m3onPrimary
        stateOpacity: root.activeFocus ? 0.1 : containsMouse ? 0.08 : 0
        onClicked: activate()
    }

    MaterialIcon {
        anchors.centerIn: parent
        text: "add"
        fill: 1
        rotation: root.spin
        color: Colours.palette.m3onPrimary
        fontStyle: Tokens.font.icon.builders.large.weight(Font.DemiBold).build()

        Behavior on rotation {
            Anim {
                type: Anim.DefaultSpatial
            }
        }
    }
}
