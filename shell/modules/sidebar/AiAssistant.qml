import QtQuick
import Caelestia.Config
import qs.components
import "ai"

// The AI tab of the sidebar: the chat with its controls, and the history.
Item {
    id: root

    readonly property bool busy: assistant.busy

    onVisibleChanged: {
        if (visible)
            assistant.models.refresh();
    }

    Assistant {
        id: assistant

        onChatShown: modes.history = false
    }

    Item {
        anchors.fill: parent
        anchors.margins: Tokens.padding.medium

        ChatModeSwitcher {
            id: modes

            z: 10
        }

        ChatSelectors {
            id: selectors

            anchors.top: modes.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: Tokens.spacing.small
            z: 10
            assistant: assistant
        }

        Item {
            id: pages

            anchors.top: selectors.bottom
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: Tokens.spacing.medium

            Item {
                anchors.fill: parent
                opacity: modes.history ? 0 : 1
                visible: opacity > 0

                Behavior on opacity {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }

                ChatView {
                    anchors.top: parent.top
                    anchors.bottom: composer.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottomMargin: Tokens.spacing.medium
                    assistant: assistant
                }

                PromptSuggestions {
                    anchors.bottom: composer.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottomMargin: Tokens.spacing.small
                    suggester: assistant.suggester
                    onPicked: text => {
                        assistant.suggester.clear();
                        input.write(text);
                    }
                }

                Column {
                    id: composer

                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    spacing: Tokens.spacing.small

                    AttachmentStrip {
                        width: parent.width
                        visible: assistant.chat.isClaudeCode && assistant.attachments.pending.length > 0
                        attachments: assistant.attachments
                    }

                    CommandMenu {
                        id: commandMenu

                        width: parent.width
                        commands: assistant.commands
                        typed: input.text
                        enabledHere: assistant.chat.isClaudeCode
                        onPicked: command => input.run(command)
                    }

                    ChatInput {
                        id: input

                        width: parent.width
                        menu: commandMenu
                        assistant: assistant
                    }
                }
            }

            HistoryPane {
                anchors.fill: parent
                store: assistant.chat.store
                active: modes.history
                busy: assistant.chat.typing
                onChatOpened: chatId => assistant.openChat(chatId)
                onNewChatRequested: assistant.newChat()
                onRemoving: chatIds => {
                    assistant.api.cancelRetry();
                    assistant.cli.stop(chatIds);
                    assistant.cli.hangUp(chatIds);
                }
                onSwitchChat: chatId => {
                    assistant.openChat(chatId);
                    modes.history = true;
                }
            }
        }
    }
}
