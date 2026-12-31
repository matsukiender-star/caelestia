pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

Item {
    id: root

    required property var pane

    required property string chatId
    required property string title
    required property string preview
    required property bool pinned
    required property string timeText
    required property int msgCount
    required property bool isClaudeCode
    required property string cwd

    readonly property bool isCurrent: chatId === root.pane.store.currentChatId
    readonly property bool renaming: root.pane.renamingId === chatId
    property bool confirmDelete: false
    property bool copied: false
    readonly property bool showActions: (rowHover.hovered || confirmDelete) && !renaming

    implicitHeight: card.implicitHeight

    onShowActionsChanged: {
        if (!showActions)
            confirmDelete = false;
    }

    Timer {
        id: confirmDeleteReset

        interval: 3000
        onTriggered: root.confirmDelete = false
    }

    Timer {
        id: copiedReset

        interval: 1500
        onTriggered: root.copied = false
    }

    StyledRect {
        id: card

        anchors.left: parent.left
        anchors.right: parent.right
        implicitHeight: rowContent.implicitHeight + Tokens.padding.medium * 2
        radius: Tokens.rounding.medium
        color: root.isCurrent ? Colours.palette.m3secondaryContainer : Colours.tPalette.m3surfaceContainerHigh

        HoverHandler {
            id: rowHover
        }

        StateLayer {
            radius: Tokens.rounding.medium
            disabled: root.renaming
            onClicked: root.pane.chatOpened(root.chatId)
        }

        RowLayout {
            id: rowContent

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Tokens.padding.medium
            anchors.rightMargin: Tokens.padding.medium
            spacing: Tokens.spacing.medium

            StyledRect {
                Layout.alignment: Qt.AlignTop
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                radius: Tokens.rounding.full
                color: root.isCurrent ? Colours.palette.m3primary : Colours.tPalette.m3surfaceContainerHighest

                MaterialIcon {
                    anchors.centerIn: parent
                    text: root.isClaudeCode ? "terminal" : "chat"
                    color: root.isCurrent ? Colours.palette.m3onPrimary : Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.icon.small
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.max(titleText.implicitHeight, rowActions.implicitHeight)
                    spacing: Tokens.spacing.small

                    MaterialIcon {
                        visible: root.pinned && !root.renaming
                        text: "keep"
                        fill: 1
                        color: Colours.palette.m3primary
                        fontStyle: Tokens.font.icon.builders.small.scale(0.85).build()
                    }

                    StyledText {
                        id: titleText

                        Layout.fillWidth: true
                        visible: !root.renaming
                        text: root.pane.highlight(root.title)
                        textFormat: Text.StyledText
                        color: root.isCurrent ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                        font: Tokens.font.title.small
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }

                    TextFieldBase {
                        id: renameField

                        Layout.fillWidth: true
                        visible: root.renaming
                        leftPadding: Tokens.padding.small
                        rightPadding: Tokens.padding.small
                        topPadding: 2
                        bottomPadding: 2
                        font: Tokens.font.title.small

                        background: StyledRect {
                            radius: Tokens.rounding.small
                            color: Colours.tPalette.m3surfaceContainerHighest
                            border.width: 1
                            border.color: Colours.palette.m3primary
                        }

                        onVisibleChanged: {
                            if (visible) {
                                text = root.title;
                                forceActiveFocus();
                                selectAll();
                            }
                        }
                        onActiveFocusChanged: {
                            if (!activeFocus && root.renaming)
                                root.pane.rename(root.chatId, text);
                        }
                        Keys.onReturnPressed: root.pane.rename(root.chatId, text)
                        Keys.onEnterPressed: root.pane.rename(root.chatId, text)
                        Keys.onEscapePressed: {
                            root.pane.renamingId = "";
                            root.pane.markDirty();
                        }
                    }

                    Row {
                        id: rowActions

                        visible: root.showActions

                        IconButton {
                            id: pinButton

                            type: IconButton.Text
                            font: Tokens.font.icon.small
                            icon: root.pinned ? "keep_off" : "keep"
                            onClicked: root.pane.togglePin(root.chatId)

                            Tooltip {
                                target: pinButton
                                text: root.pinned ? qsTr("Unpin") : qsTr("Pin to top")
                            }
                        }

                        IconButton {
                            id: renameButton

                            type: IconButton.Text
                            font: Tokens.font.icon.small
                            icon: "edit"
                            onClicked: root.pane.renamingId = root.chatId

                            Tooltip {
                                target: renameButton
                                text: qsTr("Rename")
                            }
                        }

                        IconButton {
                            id: copyButton

                            type: IconButton.Text
                            font: Tokens.font.icon.small
                            icon: root.copied ? "check" : "content_copy"
                            onClicked: {
                                root.pane.copyAsMarkdown(root.chatId);
                                root.copied = true;
                                copiedReset.restart();
                            }

                            Tooltip {
                                target: copyButton
                                text: qsTr("Copy as Markdown")
                            }
                        }

                        IconButton {
                            id: deleteButton

                            type: IconButton.Text
                            font: Tokens.font.icon.small
                            icon: root.confirmDelete ? "delete_forever" : "delete"
                            inactiveOnColour: root.confirmDelete ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
                            onClicked: {
                                if (root.confirmDelete) {
                                    root.pane.deleteChat(root.chatId);
                                } else {
                                    root.confirmDelete = true;
                                    confirmDeleteReset.restart();
                                }
                            }

                            Tooltip {
                                target: deleteButton
                                text: root.confirmDelete ? qsTr("Click again to delete") : qsTr("Delete")
                            }
                        }
                    }
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: root.preview !== ""
                    text: root.pane.highlight(root.preview)
                    textFormat: Text.StyledText
                    color: root.isCurrent ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurfaceVariant
                    opacity: root.isCurrent ? 0.8 : 1
                    font: Tokens.font.body.small
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    spacing: Tokens.spacing.small

                    StyledText {
                        text: root.timeText
                        color: Colours.palette.m3outline
                        font: Tokens.font.label.small
                    }

                    StyledText {
                        text: "·"
                        color: Colours.palette.m3outline
                        font: Tokens.font.label.small
                    }

                    StyledText {
                        text: root.msgCount === 1 ? qsTr("1 message") : qsTr("%1 messages").arg(root.msgCount)
                        color: Colours.palette.m3outline
                        font: Tokens.font.label.small
                    }

                    MaterialIcon {
                        visible: root.cwd !== ""
                        Layout.leftMargin: Tokens.spacing.small
                        text: "folder"
                        color: Colours.palette.m3outline
                        fontStyle: Tokens.font.icon.builders.small.scale(0.8).build()
                    }

                    StyledText {
                        Layout.fillWidth: true
                        visible: root.cwd !== ""
                        text: root.cwd
                        color: Colours.palette.m3outline
                        font: Tokens.font.label.small
                        elide: Text.ElideMiddle
                    }

                    Item {
                        Layout.fillWidth: true
                        visible: root.cwd === ""
                    }
                }
            }
        }
    }
}
