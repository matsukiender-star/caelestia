import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services

// What the editor shows without a note.
ColumnLayout {
    id: root

    readonly property real restingRadius: Tokens.rounding.extraLarge

    spacing: Tokens.spacing.large

    StyledRect {
        id: shape

        Layout.alignment: Qt.AlignHCenter
        implicitWidth: 112
        implicitHeight: 112
        radius: Tokens.rounding.full
        color: Colours.palette.m3secondaryContainer

        SequentialAnimation {
            loops: Animation.Infinite
            running: root.visible && Tokens.anim.enabled

            ParallelAnimation {
                Anim {
                    target: shape
                    property: "radius"
                    to: root.restingRadius
                    type: Anim.SlowSpatial
                }
                Anim {
                    target: shape
                    property: "rotation"
                    to: 45
                    type: Anim.SlowSpatial
                }
            }
            PauseAnimation {
                duration: Tokens.anim.durations.expressiveSlowEffects
            }
            ParallelAnimation {
                Anim {
                    target: shape
                    property: "radius"
                    to: shape.width / 2
                    type: Anim.SlowSpatial
                }
                Anim {
                    target: shape
                    property: "rotation"
                    to: 0
                    type: Anim.SlowSpatial
                }
            }
            PauseAnimation {
                duration: Tokens.anim.durations.expressiveSlowEffects
            }
        }

        MaterialIcon {
            anchors.centerIn: parent
            rotation: -shape.rotation
            text: "sticky_note_2"
            fill: 1
            fontStyle: Tokens.font.icon.builders.extraLarge.scale(1.5).build()
            color: Colours.palette.m3onSecondaryContainer
        }
    }

    StyledText {
        Layout.alignment: Qt.AlignHCenter
        text: qsTr("Select a note or create one")
        font: Tokens.font.title.builders.medium.weight(Font.DemiBold).build()
        color: Colours.palette.m3onSurface
    }

    StyledText {
        Layout.alignment: Qt.AlignHCenter
        text: qsTr("Your notes are saved as markdown files")
        font: Tokens.font.body.medium
        color: Colours.palette.m3onSurfaceVariant
    }
}
