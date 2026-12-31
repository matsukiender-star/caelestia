import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import "notes"

// The notes tab of the dashboard: the list on the left, the note on the right.
Item {
    id: root

    onVisibleChanged: {
        if (visible)
            store.reload();
    }

    implicitWidth: 940
    implicitHeight: 630

    Component.onCompleted: store.reload()

    NoteStore {
        id: store
    }

    Shortcut {
        sequence: StandardKey.Find
        onActivated: list.focusSearch()
    }

    RowLayout {
        anchors.fill: parent
        spacing: Tokens.spacing.medium

        NoteList {
            id: list

            Layout.preferredWidth: 300
            Layout.fillHeight: true
            store: store
            onOpened: editor.focusBody()
        }

        NoteEditor {
            id: editor

            Layout.fillWidth: true
            Layout.fillHeight: true
            store: store
        }
    }

    DeletedSnackbar {
        shown: store.pendingDelete !== null
        onUndone: store.undoDelete()
    }
}
