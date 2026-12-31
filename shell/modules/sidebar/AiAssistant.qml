import QtQuick
import Caelestia.Config
import qs.components
import qs.modules.sidebar.ai

// The AI tab of the sidebar: the chat with its controls, and the history.
Item {
    id: root

    readonly property Assistant assistant: SharedAssistant.assistant

    onVisibleChanged: {
        if (visible)
            root.assistant.models.refresh();
    }

    Connections {
        function onChatShown(): void {
            modes.history = false;
        }

        target: root.assistant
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
            assistant: root.assistant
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
                    assistant: root.assistant
                }

                PromptSuggestions {
                    anchors.bottom: composer.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottomMargin: Tokens.spacing.small
                    suggester: root.assistant.suggester
                    onPicked: text => {
                        root.assistant.suggester.clear();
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
                        visible: root.assistant.chat.isClaudeCode && root.assistant.attachments.pending.length > 0
                        attachments: root.assistant.attachments
                    }

                    CommandMenu {
                        id: commandMenu

                        width: parent.width
                        commands: root.assistant.commands
                        typed: input.text
                        enabledHere: root.assistant.chat.usesCli
                        onPicked: command => input.run(command)
                    }

                    ChatInput {
                        id: input

                        width: parent.width
                        menu: commandMenu
                        assistant: root.assistant
                    }
                }
            }

            HistoryPane {
                anchors.fill: parent
                store: root.assistant.chat.store
                active: modes.history
                busy: root.assistant.chat.typing
                onChatOpened: chatId => root.assistant.openChat(chatId)
                onNewChatRequested: root.assistant.newChat()
                onRemoving: chatIds => {
                    root.assistant.api.cancelRetry();
                    root.assistant.cli.stop(chatIds);
                    root.assistant.cli.hangUp(chatIds);
                }
                onSwitchChat: chatId => {
                    root.assistant.openChat(chatId);
                    modes.history = true;
                }
            }
        }
    }
}
