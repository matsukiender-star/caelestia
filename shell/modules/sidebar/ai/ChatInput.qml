import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import M3Shapes
import Caelestia.Config
import qs.components
import qs.components.filedialog
import qs.services

// Where the next message is written, with the buttons that act on it.
StyledRect {
    id: root

    required property Assistant assistant
    required property CommandMenu menu
    readonly property alias text: input.text

    readonly property ChatState chat: root.assistant.chat
    readonly property Attachments attachments: root.assistant.attachments
    readonly property bool canSend: input.text.length > 0 || root.attachments.pending.length > 0

    function write(text: string): void {
        input.text = text;
        input.cursorPosition = text.length;
        input.forceActiveFocus();
    }

    function submit(): void {
        if (root.chat.typing || !root.canSend)
            return;
        const text = input.text;
        input.clear();
        root.assistant.send(text);
    }

    // Runs the command, or leaves it ready for what it needs to be told.
    function run(command: var): void {
        root.write("/" + command.name + (command.hint ? " " : ""));
        if (!command.hint)
            root.submit();
    }

    // Whether the open menu took the key.
    function menuKey(event: var): bool {
        if (!root.menu.visible)
            return false;
        switch (event.key) {
        case Qt.Key_Up:
            root.menu.move(-1);
            return true;
        case Qt.Key_Down:
            root.menu.move(1);
            return true;
        case Qt.Key_Tab:
            root.write("/" + root.menu.selected.name + " ");
            return true;
        case Qt.Key_Escape:
            root.menu.dismissed = root.text;
            return true;
        case Qt.Key_Return:
            if (event.modifiers & Qt.ShiftModifier)
                return false;
            root.run(root.menu.selected);
            return true;
        }
        return false;
    }

    implicitHeight: Math.max(48, input.implicitHeight + Tokens.padding.medium * 2)
    radius: Tokens.rounding.extraLarge
    color: Colours.tPalette.m3surfaceContainer

    Connections {
        function onPasteText(): void {
            // Another screen shows the same chat.
            if (input.activeFocus)
                input.paste();
        }

        target: root.attachments
    }

    FileDialog {
        id: attachDialog

        title: qsTr("Attach a file")
        onAccepted: path => root.attachments.add(path)
    }

    StateLayer {
        id: ripple

        anchors.fill: parent
        radius: root.radius
        hoverEnabled: false
        cursorShape: Qt.IBeamCursor
        onClicked: input.forceActiveFocus()
    }

    DropArea {
        anchors.fill: parent
        enabled: root.chat.isClaudeCode
        onDropped: drop => {
            if (!drop.hasUrls)
                return;
            for (const url of drop.urls)
                root.attachments.add(url.toString());
            drop.acceptProposedAction();
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Tokens.padding.large
        anchors.rightMargin: Tokens.padding.small
        spacing: Tokens.spacing.small

        ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true

            TextArea {
                id: input

                verticalAlignment: TextInput.AlignVCenter
                placeholderText: qsTr("Ask assistant...")
                placeholderTextColor: Colours.palette.m3outline
                color: Colours.palette.m3onSurface
                font: Tokens.font.body.small
                wrapMode: Text.Wrap
                selectByMouse: true
                background: null

                Keys.onPressed: event => {
                    if (root.menuKey(event)) {
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Return && !(event.modifiers & Qt.ShiftModifier)) {
                        event.accepted = true;
                        root.submit();
                    } else if (root.chat.isClaudeCode && event.matches(StandardKey.Paste)) {
                        event.accepted = true;
                        root.attachments.pasteImage();
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.IBeamCursor
                    onPressed: mouse => {
                        const at = mapToItem(ripple, mouse.x, mouse.y);
                        ripple.press(at.x, at.y);
                        mouse.accepted = false;
                    }
                }
            }
        }

        GlyphButton {
            visible: root.chat.isClaudeCode
            icon: "attach_file"
            hoverColour: Colours.palette.m3primary
            onClicked: attachDialog.open()
        }

        GlyphButton {
            visible: root.chat.isClaudeCode
            icon: root.assistant.suggester.loading ? "hourglass_empty" : "lightbulb"
            hoverColour: Colours.palette.m3primary
            onClicked: root.assistant.suggester.suggest(input.text)
        }

        MaterialShape {
            readonly property bool idle: !root.canSend && !root.chat.typing

            Layout.preferredWidth: 36
            Layout.preferredHeight: 36
            color: root.chat.typing ? Colours.palette.m3error : root.canSend ? Colours.palette.m3primary : Colours.layer(Colours.tPalette.m3surfaceContainerHigh, 2)
            shape: root.chat.typing ? MaterialShape.Cookie4Sided : root.canSend ? MaterialShape.Arrow : MaterialShape.Circle
            scale: idle ? 1 : sendMouse.pressed ? 0.6 : sendMouse.containsMouse ? 0.8 : 0.7

            Behavior on scale {
                Anim {
                    type: Anim.FastSpatial
                }
            }
            Behavior on color {
                CAnim {}
            }

            MouseArea {
                id: sendMouse

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: parent.idle ? Qt.ArrowCursor : Qt.PointingHandCursor
                onClicked: root.chat.typing ? root.assistant.stop() : root.submit()
            }

            MaterialIcon {
                anchors.centerIn: parent
                text: "arrow_upward"
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.icon.small
                opacity: parent.idle ? 1 : 0

                Behavior on opacity {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }
            }
        }
    }
}
