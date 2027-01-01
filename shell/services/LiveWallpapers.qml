pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.utils

// Wallpapers drawn by another program on Plasma's desktop, below the shell. Each one is an
// ordinary picture in the wallpaper folder, so colours, the lock screen and the other
// screens need nothing special. A bridge outside the shell watches the selected picture,
// drives the renderer, and writes these two files.
Singleton {
    id: root

    /// Pictures that stand for a live wallpaper, keyed by path.
    property var catalog: ({})
    /// Picture whose live version each screen is showing right now, keyed by output name.
    property var active: ({})

    readonly property bool running: Object.keys(root.active).length > 0

    function isLive(path: string): bool {
        return root.catalog[path] !== undefined;
    }

    /// True once the renderer really shows `path` there. Until then, and if it dies, the
    /// shell keeps painting the picture, so the screen is never left empty.
    function covers(screenName: string, path: string): bool {
        return path !== "" && root.active[screenName] === path;
    }

    function parse(text: string): var {
        try {
            const data = JSON.parse(text || "{}");
            return data && typeof data === "object" && !Array.isArray(data) ? data : {};
        } catch (e) {
            return {};
        }
    }

    Connections {
        function onEnabledChanged(): void {
            if (root.running)
                Quickshell.execDetached(["busctl", "--user", "call", "org.waywallen.waywallen.Daemon", "/org/waywallen/waywallen/Daemon", "org.waywallen.waywallen.Daemon1", GameMode.enabled ? "Pause" : "Resume"]);
        }

        target: GameMode
    }

    FileView {
        path: `${Paths.state}/wallpaper/live-catalog.json`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.catalog = root.parse(text())
        onLoadFailed: root.catalog = ({})
    }

    FileView {
        path: `${Paths.state}/wallpaper/live-active.json`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.active = root.parse(text())
        onLoadFailed: root.active = ({})
    }
}
