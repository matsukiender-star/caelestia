import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils
import "notefiles.js" as NoteFiles
import "notetext.js" as NoteText

// The notes and their files, one markdown file each. Edits are written shortly
// after they stop, and a deleted note keeps its file while it can be undone.
Scope {
    id: root

    property var notes: []
    property int selectedIndex: -1
    readonly property var selected: root.notes[root.selectedIndex] ?? null

    property string query: ""
    readonly property var queryWords: NoteText.words(root.query)
    readonly property var visibleIdx: NoteText.matching(root.notes, root.queryWords)

    // { note, index } of the note that can still be brought back.
    property var pendingDelete: null
    property var dirty: ({})

    readonly property string stateDir: decodeURIComponent(String(Paths.state).replace(/^file:\/\//, ""))
    readonly property string notesDir: `${root.stateDir}/notes`
    readonly property string legacyFile: `${root.stateDir}/notes_tab.json`

    function notePath(id: string): string {
        return `${root.notesDir}/${id}.md`;
    }

    // Re-reads the folder, unless there are unsaved edits that a reload would clobber.
    function reload(): void {
        if (!loader.running && !root.pendingDelete && Object.keys(root.dirty).length === 0)
            loader.running = true;
    }

    function loaded(out: string): void {
        const read = NoteFiles.parseDump(out);
        if (read.legacy && read.notes.length > 0) {
            read.notes.forEach(root.write);
            Quickshell.execDetached(["mv", "-n", root.legacyFile, `${root.legacyFile}.bak`]);
        }
        const id = root.selected?.id;
        root.notes = read.notes;
        root.selectedIndex = id === undefined ? Math.min(0, read.notes.length - 1) : read.notes.findIndex(n => n.id === id);
    }

    function write(note: var): void {
        const file = writerComponent.createObject(root, {
            path: root.notePath(note.id)
        });
        file.setText(NoteFiles.serialise(note));
        file.destroy();
    }

    function markDirty(id: string): void {
        root.dirty[id] = true;
        saveTimer.restart();
    }

    function flush(): void {
        saveTimer.stop();
        const ids = Object.keys(root.dirty);
        root.dirty = {};
        root.notes.filter(n => ids.includes(n.id)).forEach(root.write);
    }

    function insert(index: int, note: var): void {
        const list = root.notes.slice();
        list.splice(index, 0, note);
        root.notes = list;
        root.selectedIndex = index;
        root.markDirty(note.id);
    }

    function add(): void {
        const now = Date.now();
        root.query = "";
        root.insert(0, NoteFiles.newNote(String(now), qsTr("Untitled"), "", now, now));
    }

    // Changes fields of the selected note.
    function edit(patch: var): void {
        const note = root.selected;
        if (!note)
            return;
        const list = root.notes.slice();
        list[root.selectedIndex] = Object.assign({}, note, patch);
        root.notes = list;
        root.markDirty(note.id);
    }

    function type(field: string, text: string): void {
        root.edit({
            [field]: text,
            updated: Date.now()
        });
    }

    function remove(index: int): void {
        const note = root.notes[index];
        if (!note)
            return;
        root.finishDelete();
        const list = root.notes.filter(n => n !== note);
        root.notes = list;
        root.selectedIndex = Math.min(index, list.length - 1);
        delete root.dirty[note.id];
        root.pendingDelete = {
            note,
            index
        };
        deleteTimer.restart();
    }

    function finishDelete(): void {
        deleteTimer.stop();
        if (root.pendingDelete)
            Quickshell.execDetached(["rm", "-f", root.notePath(root.pendingDelete.note.id)]);
        root.pendingDelete = null;
    }

    function undoDelete(): void {
        deleteTimer.stop();
        const deleted = root.pendingDelete;
        root.pendingDelete = null;
        if (deleted)
            root.insert(Math.min(deleted.index, root.notes.length), deleted.note);
    }

    Component.onDestruction: {
        root.flush();
        root.finishDelete();
    }

    Process {
        id: loader

        command: ["sh", "-c", NoteFiles.dumpScript, "sh", root.notesDir, root.legacyFile]
        stdout: StdioCollector {
            onStreamFinished: root.loaded(text)
        }
    }

    Component {
        id: writerComponent

        FileView {
            preload: false
            blockWrites: true
            printErrors: false
        }
    }

    Timer {
        id: saveTimer

        interval: 400
        onTriggered: root.flush()
    }

    Timer {
        id: deleteTimer

        interval: 5000
        onTriggered: root.finishDelete()
    }
}
