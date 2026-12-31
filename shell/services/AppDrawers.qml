pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Port
import qs.utils

/// Apps that open over any desktop with their own key, through the suki-cajones
/// KWin script. Without the script there are no drawers.
Singleton {
    id: root

    readonly property bool available: script.loaded
    readonly property var apps: available ? [
        {
            windowClass: "vesktop",
            icon: "forum",
            shortcut: "SukiCajonVesktop",
            name: "Vesktop"
        },
        {
            windowClass: "spotify",
            icon: "music_cast",
            shortcut: "SukiCajonSpotify",
            name: "Spotify"
        }
    ] : []

    function windowOf(app: var): var {
        return (DesktopPort.windows.windowList || []).find(w => root._matches(w, app)) ?? null;
    }

    /// Whether a window belongs to a drawer, so the dock can leave it out.
    function owns(window: var): bool {
        return root.apps.some(app => root._matches(window, app));
    }

    function toggle(app: var): void {
        Quickshell.execDetached(["qdbus6", "org.kde.kglobalaccel", "/component/kwin", "org.kde.kglobalaccel.Component.invokeShortcut", app.shortcut]);
    }

    function _matches(window: var, app: var): bool {
        return String(window.class ?? "").toLowerCase().includes(app.windowClass);
    }

    FileView {
        id: script

        path: `${Quickshell.env("XDG_DATA_HOME") || Paths.home + "/.local/share"}/kwin/scripts/suki-cajones/metadata.json`
        printErrors: false
    }
}
