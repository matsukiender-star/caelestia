import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import qs.services

// What the desktop does to files: trash, copy, move, create and paste. Commands
// run one after another, and a failed one says so.
Scope {
    id: root

    required property var session

    property var cutUris: []
    property var pasteQueue: []
    property var fileOpQueue: []

    function runFileOp(command: var, failTitle: string, done: var): void {
        root.fileOpQueue = root.fileOpQueue.concat([{ command, failTitle, done }]);
        if (!fileOpProc.running)
            root.nextFileOp();
    }

    function nextFileOp(): void {
        if (root.fileOpQueue.length === 0)
            return;
        const op = root.fileOpQueue[0];
        root.fileOpQueue = root.fileOpQueue.slice(1);
        fileOpProc.current = op;
        fileOpProc.command = op.command;
        fileOpProc.running = true;
    }

    function trashKeys(keys: var): void {
        const urls = root.session.entriesFor(keys).map(e => e.url);
        if (urls.length > 0)
            root.runFileOp(["kioclient", "move", ...urls, "trash:/"], qsTr("File operation failed"), null);
    }

    function transfer(urls: var, dest: string, action: string, cell: var): void {
        const sources = urls.filter(u => {
            if (action !== "move")
                return true;
            const local = decodeURIComponent(u.replace(/^file:\/\//, ""));
            return local.substring(0, local.lastIndexOf("/")) !== dest;
        });
        if (sources.length === 0)
            return;
        if (cell && dest === root.session.desktopDir) {
            const placements = Object.assign({}, root.session.pendingPlacements);
            for (let i = 0; i < sources.length; i++) {
                const name = decodeURIComponent(sources[i].replace(/\/+$/, "").split("/").pop());
                placements[name] = cell;
            }
            root.session.pendingPlacements = placements;
        }
        if (action === "link") {
            const local = sources.filter(u => u.startsWith("file://")).map(u => decodeURIComponent(u.substring(7)));
            if (local.length > 0)
                root.runFileOp(["ln", "-s", "--", ...local, dest + "/"], qsTr("File operation failed"), null);
            return;
        }
        // Interactive so that name clashes bring up KIO's usual rename dialog.
        root.runFileOp(["kioclient", "--interactive", action === "copy" ? "copy" : "move", ...sources, "file://" + dest + "/"], qsTr("File operation failed"), null);
    }

    function copyKeys(keys: var, cut: bool): void {
        root.copyUrls(root.session.entriesFor(keys).map(e => e.url), cut);
    }

    function copyUrls(urls: var, cut: bool): void {
        if (urls.length === 0)
            return;
        root.cutUris = cut ? urls : [];
        Quickshell.execDetached(["wl-copy", "--type", "text/uri-list", urls.join("\r\n") + "\r\n"]);
    }

    function createNew(template: var, x: real, y: real): void {
        if (!template)
            return;
        const dot = template.kind === "folder" ? -1 : template.name.lastIndexOf(".");
        const base = dot > 0 ? template.name.substring(0, dot) : template.name;
        const ext = dot > 0 ? template.name.substring(dot) : "";
        let name = template.name;
        for (let i = 2; root.session.files[name]; i++)
            name = base + " " + i + ext;
        const placements = Object.assign({}, root.session.pendingPlacements);
        placements[name] = root.session.cellAt(x, y);
        root.session.pendingPlacements = placements;
        root.session.pendingNewName = name;
        const path = root.session.desktopDir + "/" + name;
        const cmd = template.kind === "folder"
            ? ["mkdir", "--", path]
            : template.source
                ? ["cp", "--no-clobber", "--", template.source, path]
                : ["sh", "-c", "set -C; : > \"$1\"", "sh", path];
        const failTitle = template.kind === "folder" ? qsTr("Could not create the folder") : qsTr("Could not create the file");
        root.runFileOp(cmd, failTitle, exitCode => {
            if (exitCode === 0)
                return;
            if (root.session.pendingNewName === name)
                root.session.pendingNewName = "";
            if (root.session.pendingPlacements[name]) {
                const next = Object.assign({}, root.session.pendingPlacements);
                delete next[name];
                root.session.pendingPlacements = next;
            }
        });
    }

    function paste(cell: var): void {
        root.pasteQueue = root.pasteQueue.concat([cell]);
        if (!pasteProc.running)
            root.nextPaste();
    }

    function nextPaste(): void {
        if (root.pasteQueue.length === 0)
            return;
        pasteProc.cell = root.pasteQueue[0];
        root.pasteQueue = root.pasteQueue.slice(1);
        pasteProc.running = true;
    }

    Process {
        id: fileOpProc

        property var current: null

        stderr: StdioCollector {
            id: fileOpErr
        }
        onExited: exitCode => {
            const op = current;
            if (exitCode !== 0 && op)
                Toaster.toast(op.failTitle, fileOpErr.text.trim().length > 0 ? fileOpErr.text.trim() : qsTr("%1 could not complete the request").arg(op.command[0]), "error");
            if (op?.done)
                op.done(exitCode);
            current = null;
            root.nextFileOp();
        }
    }

    Process {
        id: pasteProc

        property var cell: null

        command: ["sh", "-c", `types=$(wl-paste --list-types 2>/dev/null) || exit 3
printf '%s\\n' "$types" | grep -qx 'text/uri-list' || exit 3
cut=0
if printf '%s\\n' "$types" | grep -qx 'application/x-kde-cutselection' && [ "$(wl-paste --type application/x-kde-cutselection)" = 1 ]; then cut=1; fi
echo "CUT=$cut"
wl-paste --no-newline --type text/uri-list`]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split(/\r?\n/).map(l => l.trim()).filter(l => l.length > 0 && !l.startsWith("#"));
                if (lines.length === 0 || !lines[0].startsWith("CUT="))
                    return;
                const urls = lines.slice(1);
                const cut = lines[0] === "CUT=1" || (root.cutUris.length > 0 && urls.length === root.cutUris.length && urls.every(u => root.cutUris.indexOf(u) !== -1));
                root.transfer(urls, root.session.desktopDir, cut ? "move" : "copy", pasteProc.cell);
                if (cut)
                    root.cutUris = [];
            }
        }
        onExited: root.nextPaste()
    }
}
