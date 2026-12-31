pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Caelestia.Config
import qs.components
import qs.components.containers
import qs.components.controls
import qs.components.effects
import qs.services

// The messages of the open chat. It stays at the end while a reply grows, until
// the user scrolls away from it.
Item {
    id: root

    required property Assistant assistant

    readonly property ChatState chat: root.assistant.chat
    property bool pinnedToEnd: false
    property bool settingY: false
    // Hidden messages have no height, so the position is kept here meanwhile.
    property real savedY: -1

    function toEnd(): void {
        root.pinnedToEnd = true;
        Qt.callLater(root.snapToEnd);
    }

    function snapToEnd(): void {
        if (!root.pinnedToEnd)
            return;
        root.settingY = true;
        list.contentY = Math.max(0, list.contentHeight - list.height);
        root.settingY = false;
    }

    function restoreY(): void {
        if (root.savedY >= 0)
            list.contentY = root.savedY;
    }

    onVisibleChanged: {
        if (visible)
            Qt.callLater(root.restoreY);
        else
            root.savedY = list.contentY;
    }

    Connections {
        function onChatShown(): void {
            root.savedY = -1;
            root.toEnd();
        }

        target: root.assistant
    }

    Connections {
        function onScrollToEnd(): void {
            root.toEnd();
        }

        target: root.chat
    }

    VerticalFadeFlickable {
        id: list

        anchors.fill: parent
        contentWidth: width
        contentHeight: messages.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        onContentHeightChanged: root.snapToEnd()
        onHeightChanged: root.snapToEnd()
        onContentYChanged: {
            if (!root.settingY && contentY < contentHeight - height - 2)
                root.pinnedToEnd = false;
        }

        ScrollBar.vertical: StyledScrollBar {
            flickable: list
        }

        Column {
            id: messages

            width: list.width

            Column {
                width: parent.width
                spacing: Tokens.spacing.medium

                Repeater {
                    model: root.chat.store.messages

                    ChatMessage {
                        width: list.width - Tokens.padding.large
                        thinking: root.chat.thinking
                        onViewStateEdited: patch => root.chat.store.update(root.chat.chatId, msgId, patch)
                    }
                }
            }

            ChatStatus {
                width: list.width
                chat: root.chat
                cli: root.assistant.cli
            }
        }
    }

    EmptyChat {
        anchors.centerIn: parent
        maxWidth: root.width - Tokens.padding.large * 2
        shown: root.chat.store.messages.count === 0 && !root.chat.typing
    }

    StyledRect {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: Tokens.padding.large
        width: 36
        height: 36
        radius: Tokens.rounding.largeIncreased
        color: Colours.tPalette.m3surfaceContainerHigh
        opacity: !list.atYEnd && root.chat.store.messages.count > 0 ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        Elevation {
            anchors.fill: parent
            z: -1
            radius: parent.radius
            level: 2
        }

        StateLayer {
            radius: parent.radius
            onClicked: root.toEnd()
        }

        MaterialIcon {
            anchors.centerIn: parent
            text: "arrow_downward"
            color: Colours.palette.m3onSurface
            font: Tokens.font.icon.small
        }
    }
}
