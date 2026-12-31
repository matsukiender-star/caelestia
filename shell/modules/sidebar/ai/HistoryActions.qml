pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

RowLayout {
    id: root

    required property var pane

    readonly property int clearableCount: root.pane.total - root.pane.pinnedCount
    readonly property string clearIdleLabel: root.pane.pinnedCount > 0 ? qsTr("Clear unpinned") : qsTr("Clear all")
    readonly property string clearHoldLabel: qsTr("Hold to clear")
    readonly property real newChatWidth: newChatLayout.implicitWidth + Tokens.padding.large * 2
    readonly property real buttonWidth: Math.max(clearAllIcon.implicitWidth + Tokens.spacing.small + Math.max(idleLabelMetrics.advanceWidth, holdLabelMetrics.advanceWidth) + Tokens.padding.large * 2, newChatWidth)
    // Long translations must not push the second button past the edge.
    readonly property real clearWidth: Math.min(buttonWidth, width - newChatWidth - spacing * 2)

    spacing: Tokens.spacing.small

    TextMetrics {
        id: idleLabelMetrics

        font: Tokens.font.body.small
        text: root.clearIdleLabel
    }

    TextMetrics {
        id: holdLabelMetrics

        font: Tokens.font.body.small
        text: root.clearHoldLabel
    }

    // Press and hold to clear, so a stray click does nothing.
    StyledClippingRect {
        id: clearAllButton

        readonly property bool holding: clearLayer.pressed
        readonly property bool hovered: clearLayer.containsMouse
        property real holdProgress: 0
        property bool showHoldHint: false

        Layout.preferredWidth: root.clearWidth
        Layout.preferredHeight: 32
        radius: Tokens.rounding.full
        visible: root.clearableCount > 0
        color: "transparent"
        border.width: 1
        border.color: holding ? Colours.palette.m3error : Colours.palette.m3outlineVariant

        onHoldingChanged: {
            if (holding) {
                holdAnim.restart();
            } else {
                if (holdProgress > 0 && holdProgress < 1) {
                    showHoldHint = true;
                    holdHintReset.restart();
                }
                holdAnim.stop();
                holdProgress = 0;
            }
        }

        Timer {
            id: holdHintReset

            interval: 2000
            onTriggered: clearAllButton.showHoldHint = false
        }

        NumberAnimation {
            id: holdAnim

            target: clearAllButton
            property: "holdProgress"
            from: 0
            to: 1
            duration: 1200
            onFinished: {
                if (clearAllButton.holding) {
                    clearAllButton.holdProgress = 0;
                    root.pane.clearUnpinned();
                }
            }
        }

        Rectangle {
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            width: parent.width * clearAllButton.holdProgress
            color: Colours.palette.m3errorContainer
        }

        StateLayer {
            id: clearLayer

            radius: Tokens.rounding.full
        }

        RowLayout {
            id: clearAllLayout

            anchors.centerIn: parent
            spacing: Tokens.spacing.small

            MaterialIcon {
                id: clearAllIcon

                text: "delete_sweep"
                color: clearAllButton.holding ? Colours.palette.m3onErrorContainer : Colours.palette.m3error
                font: Tokens.font.icon.small
            }
            Text {
                text: clearAllButton.holding || clearAllButton.showHoldHint ? root.clearHoldLabel : root.clearIdleLabel
                color: clearAllButton.holding ? Colours.palette.m3onErrorContainer : Colours.palette.m3error
                font: Tokens.font.body.small
                elide: Text.ElideRight
                Layout.maximumWidth: clearAllButton.width - clearAllIcon.implicitWidth - Tokens.spacing.small - Tokens.padding.medium * 2
            }
        }

        Tooltip {
            target: clearAllButton
            text: qsTr("Press and hold to delete %1 chats").arg(root.clearableCount)
        }
    }

    Item {
        Layout.fillWidth: true
    }

    StyledRect {
        id: newChatButton

        Layout.preferredWidth: clearAllButton.visible ? Math.min(root.buttonWidth, root.width - root.clearWidth - root.spacing * 2) : root.buttonWidth
        Layout.preferredHeight: 32
        radius: Tokens.rounding.full
        color: Colours.palette.m3primaryContainer

        StateLayer {
            radius: 16
            onClicked: root.pane.newChatRequested()
        }

        RowLayout {
            id: newChatLayout

            anchors.centerIn: parent
            spacing: Tokens.spacing.small

            MaterialIcon {
                text: "add"
                color: Colours.palette.m3onPrimaryContainer
                font: Tokens.font.icon.small
            }
            Text {
                text: qsTr("New Chat")
                color: Colours.palette.m3onPrimaryContainer
                font: Tokens.font.body.small
            }
        }
    }
}
