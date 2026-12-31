import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services
import "notetext.js" as NoteText

// The selected note: its header, title, format bar and text.
StyledRect {
    id: root

    required property NoteStore store

    readonly property var note: root.store.selected
    readonly property var noteId: root.note?.id ?? null
    readonly property real switchShift: Tokens.padding.medium

    function focusBody(): void {
        body.forceActiveFocus();
    }

    onNoteIdChanged: {
        switchAnim.restart();
        header.picking = false;
    }

    radius: Tokens.rounding.extraLarge
    color: root.note?.colour ? Qt.tint(Colours.tPalette.m3surfaceContainerLowest, Qt.alpha(NoteTones.container(root.note.colour), 0.3)) : Colours.tPalette.m3surfaceContainerLowest

    Behavior on color {
        CAnim {}
    }

    SequentialAnimation {
        id: switchAnim

        ParallelAnimation {
            Anim {
                target: page
                property: "opacity"
                to: 0.35
                type: Anim.FastEffects
            }
            Anim {
                target: shift
                property: "y"
                to: root.switchShift
                type: Anim.FastSpatial
            }
        }
        ParallelAnimation {
            Anim {
                target: page
                property: "opacity"
                to: 1
                type: Anim.DefaultEffects
            }
            Anim {
                target: shift
                property: "y"
                to: 0
                type: Anim.DefaultSpatial
            }
        }
    }

    NoNoteSelected {
        anchors.centerIn: parent
        visible: root.note === null
    }

    ColumnLayout {
        id: page

        anchors.fill: parent
        anchors.margins: Tokens.padding.extraLarge
        spacing: Tokens.spacing.medium
        visible: root.note !== null

        transform: Translate {
            id: shift
        }

        NoteHeader {
            id: header

            Layout.fillWidth: true
            store: root.store
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            TextInput {
                id: title

                Layout.fillWidth: true
                clip: true
                text: root.note?.title ?? ""
                font: Tokens.font.headline.builders.large.weight(Font.DemiBold).build()
                color: Colours.palette.m3onSurface
                selectByMouse: true
                selectionColor: Qt.alpha(Colours.palette.m3primary, 0.4)
                selectedTextColor: color
                renderType: TextInput.NativeRendering
                onTextEdited: root.store.type("title", text)

                Keys.onReturnPressed: root.focusBody()

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: title.text.length === 0
                    text: qsTr("Title")
                    font: title.font
                    color: Colours.palette.m3onSurfaceVariant
                }
            }

            // Editorial rule under the title. Grows to full width while the title has
            // focus, so it doubles as the focus indicator. The wrapper has no implicit
            // width, so the rule can't feed its own width back into the layout.
            Item {
                Layout.fillWidth: true
                implicitHeight: Tokens.padding.extraSmall

                StyledRect {
                    height: parent.height
                    width: title.activeFocus ? parent.width : Tokens.spacing.extraLarge * 2
                    radius: Tokens.rounding.full
                    color: title.activeFocus ? Colours.palette.m3primary : Colours.palette.m3outlineVariant

                    Behavior on width {
                        Anim {
                            type: Anim.DefaultSpatial
                        }
                    }
                }
            }
        }

        FormatBar {
            Layout.topMargin: Tokens.spacing.small
            editor: body
        }

        Flickable {
            id: flick

            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: body.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            LiveEdit {
                id: body

                width: parent.width
                source: root.note?.body ?? ""
                noteId: root.noteId
                dimColour: Colours.palette.m3outline
                accentColour: Colours.palette.m3primary
                codeColour: Colours.palette.m3surfaceContainerHigh
                wrapMode: TextEdit.Wrap
                font: Tokens.font.body.large
                color: Colours.palette.m3onSurface
                selectByMouse: true
                selectionColor: Qt.alpha(Colours.palette.m3primary, 0.4)
                selectedTextColor: color
                renderType: TextEdit.NativeRendering
                persistentSelection: true
                highlightWords: root.store.queryWords
                onEdited: text => root.store.type("body", text)

                onCursorRectangleChanged: {
                    const r = cursorRectangle;
                    if (r.y < flick.contentY)
                        flick.contentY = r.y;
                    else if (r.y + r.height > flick.contentY + flick.height)
                        flick.contentY = r.y + r.height - flick.height;
                }

                StyledText {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    visible: body.length === 0
                    text: qsTr("Start writing...")
                    font: body.font
                    color: Colours.palette.m3onSurfaceVariant
                }
            }
        }

        StyledText {
            readonly property int count: NoteText.wordCount(root.note?.body ?? "")

            Layout.alignment: Qt.AlignRight
            text: count === 1 ? qsTr("1 word") : qsTr("%1 words").arg(count)
            font: Tokens.font.label.medium
            color: Colours.palette.m3onSurfaceVariant
        }
    }
}
