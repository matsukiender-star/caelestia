pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services

StyledRect {
    id: root

    required property var pane

    implicitHeight: undoLayout.implicitHeight + Tokens.padding.small * 2
    radius: Tokens.rounding.medium
    color: Colours.palette.m3inverseSurface
    opacity: root.pane.undo ? 1 : 0
    visible: opacity > 0

    Behavior on opacity { Anim { type: Anim.DefaultEffects } }

    RowLayout {
        id: undoLayout

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Tokens.padding.large
        anchors.rightMargin: Tokens.padding.small
        spacing: Tokens.spacing.small

        StyledText {
            Layout.fillWidth: true
            text: root.pane.undo ? root.pane.undo.label : ""
            color: Colours.palette.m3inverseOnSurface
            font: Tokens.font.body.small
            elide: Text.ElideRight
        }

        StyledRect {
            Layout.preferredWidth: undoText.implicitWidth + Tokens.padding.large * 2
            Layout.preferredHeight: 28
            radius: Tokens.rounding.full

            StateLayer {
                radius: 14
                color: Colours.palette.m3inversePrimary
                onClicked: root.pane.undoRemoval()
            }

            StyledText {
                id: undoText

                anchors.centerIn: parent
                text: qsTr("Undo")
                color: Colours.palette.m3inversePrimary
                font: Tokens.font.label.large
            }
        }
    }
}
