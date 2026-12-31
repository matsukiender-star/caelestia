import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.effects
import qs.services

// Says a note was deleted and offers to bring it back.
StyledRect {
    id: root

    required property bool shown

    signal undone

    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: shown ? Tokens.padding.large : -height
    z: 10
    visible: opacity > 0
    opacity: shown ? 1 : 0

    implicitWidth: row.implicitWidth + Tokens.padding.large + Tokens.padding.small
    implicitHeight: 48
    radius: Tokens.rounding.medium
    color: Colours.palette.m3inverseSurface

    Behavior on anchors.bottomMargin {
        Anim {
            type: Anim.DefaultSpatial
        }
    }

    Behavior on opacity {
        Anim {
            type: Anim.FastEffects
        }
    }

    Elevation {
        anchors.fill: parent
        radius: root.radius
        z: -1
        level: 3
    }

    RowLayout {
        id: row

        anchors.left: parent.left
        anchors.leftMargin: Tokens.padding.large
        anchors.verticalCenter: parent.verticalCenter
        spacing: Tokens.spacing.large

        StyledText {
            text: qsTr("Note deleted")
            font: Tokens.font.body.medium
            color: Colours.palette.m3inverseOnSurface
        }

        Item {
            implicitWidth: undoLabel.implicitWidth + Tokens.padding.medium * 2
            implicitHeight: 36

            StateLayer {
                radius: Tokens.rounding.full
                color: Colours.palette.m3inversePrimary
                onClicked: root.undone()
            }

            StyledText {
                id: undoLabel

                anchors.centerIn: parent
                text: qsTr("Undo")
                font: Tokens.font.label.builders.large.weight(Font.DemiBold).build()
                color: Colours.palette.m3inversePrimary
            }
        }
    }
}
