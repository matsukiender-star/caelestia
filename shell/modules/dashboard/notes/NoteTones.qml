pragma Singleton

import QtQuick
import Quickshell
import qs.services

// How the colour roles a note can take look, and the date beside it.
Singleton {
    id: root

    function container(role: string): color {
        switch (role) {
        case "primary":
            return Colours.palette.m3primaryContainer;
        case "secondary":
            return Colours.palette.m3secondaryContainer;
        case "tertiary":
            return Colours.palette.m3tertiaryContainer;
        case "error":
            return Colours.palette.m3errorContainer;
        }
        return Colours.tPalette.m3surfaceContainerHighest;
    }

    function onContainer(role: string): color {
        switch (role) {
        case "primary":
            return Colours.palette.m3onPrimaryContainer;
        case "secondary":
            return Colours.palette.m3onSecondaryContainer;
        case "tertiary":
            return Colours.palette.m3onTertiaryContainer;
        case "error":
            return Colours.palette.m3onErrorContainer;
        }
        return Colours.palette.m3onSurface;
    }

    function accent(role: string): color {
        switch (role) {
        case "primary":
            return Colours.palette.m3primary;
        case "secondary":
            return Colours.palette.m3secondary;
        case "tertiary":
            return Colours.palette.m3tertiary;
        case "error":
            return Colours.palette.m3error;
        }
        return "transparent";
    }

    function stamp(ms: real): string {
        const d = new Date(ms);
        const now = new Date();
        if (d.toDateString() === now.toDateString())
            return d.toLocaleTimeString(Time.locale, "hh:mm");
        return d.toLocaleDateString(Time.locale, d.getFullYear() === now.getFullYear() ? "d MMM" : "d MMM yyyy");
    }
}
