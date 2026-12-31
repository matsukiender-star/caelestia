pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import qs.components
import qs.services

// The notes, with their search and the button for a new one.
StyledRect {
    id: root

    required property NoteStore store

    readonly property real groupRadius: Math.max(Tokens.rounding.extraSmall, radius - Tokens.padding.large)

    // The first match of a search was accepted.
    signal opened

    function focusSearch(): void {
        search.focusAll();
    }

    radius: Tokens.rounding.extraLarge
    color: Colours.tPalette.m3surfaceContainer

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium

        ColumnLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.small
            Layout.topMargin: Tokens.padding.small
            spacing: 0

            StyledText {
                Layout.fillWidth: true
                text: qsTr("Notes")
                font: Tokens.font.headline.builders.medium.weight(Font.DemiBold).build()
                color: Colours.palette.m3onSurface
            }

            StyledText {
                readonly property int total: root.store.notes.length

                Layout.fillWidth: true
                text: root.store.query.length > 0 ? qsTr("%1 of %2").arg(root.store.visibleIdx.length).arg(total) : total === 1 ? qsTr("1 note") : qsTr("%1 notes").arg(total)
                font: Tokens.font.label.large
                color: Colours.palette.m3onSurfaceVariant
            }
        }

        NoteSearch {
            id: search

            Layout.fillWidth: true
            store: root.store
            onAccepted: root.opened()
        }

        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: list.implicitHeight + newNote.height + Tokens.padding.large
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: list

                width: parent.width
                spacing: Tokens.spacing.extraSmall

                Repeater {
                    // Compared by value: typing in a note must not rebuild the list.
                    model: ScriptModel {
                        values: root.store.visibleIdx
                    }

                    NoteListItem {
                        Layout.fillWidth: true
                        store: root.store
                        groupRadius: root.groupRadius
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: Tokens.spacing.extraLarge
                    visible: root.store.notes.length === 0
                    spacing: Tokens.spacing.small

                    MaterialIcon {
                        Layout.alignment: Qt.AlignHCenter
                        text: "note_add"
                        fontStyle: Tokens.font.icon.extraLarge
                        color: Colours.palette.m3onSurfaceVariant
                    }

                    StyledText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        text: qsTr("No notes yet. Tap + to add one.")
                        font: Tokens.font.body.medium
                        color: Colours.palette.m3onSurfaceVariant
                    }
                }

                StyledText {
                    Layout.fillWidth: true
                    Layout.topMargin: Tokens.spacing.extraLarge
                    visible: root.store.notes.length > 0 && root.store.visibleIdx.length === 0
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: qsTr("Nothing matches \u201c%1\u201d").arg(root.store.query)
                    font: Tokens.font.body.medium
                    color: Colours.palette.m3onSurfaceVariant
                }
            }
        }
    }

    NewNoteButton {
        id: newNote

        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: Tokens.padding.large
        onClicked: root.store.add()
    }
}
