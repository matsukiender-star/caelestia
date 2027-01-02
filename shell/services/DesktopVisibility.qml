pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.Port
import qs.services

Singleton {
    id: root

    function interactive(screenName: string): bool {
        if (ContextMenuStore.editMode || WidgetEditor.active)
            return true;
        const vis = Visibilities.screens.get(screenName);
        if (vis?.overview)
            return true;
        return DesktopLayout.controllerFor(screenName)?.renameActive === true;
    }

    function hiddenByWindows(screenName: string, hideOnAll: bool): bool {
        void DesktopPort.windows.windowList;
        void DesktopPort.workspaces.list;
        void DesktopPort.workspaces.activeId;
        void DesktopPort.workspaces.activeByOutput;
        return DesktopPort.windows.windowHidesDesktopWidgets(screenName ?? "", hideOnAll);
    }

    // The widgets on their own: turning them off leaves the visualizer alone, and the widget
    // editor brings them back while it is open.
    function desktopWidgetsActive(screenName: string): bool {
        const shown = GlobalConfig.forScreen(screenName).background.desktopWidgetsEnabled;
        return (shown || WidgetEditor.active) && root.widgetsActive(screenName);
    }

    function widgetsActive(screenName: string): bool {
        if (GameMode.enabled && !root.interactive(screenName))
            return false;
        const background = GlobalConfig.forScreen(screenName).background;
        if (!background.onlyRunWidgetsWhenVisible)
            return true;
        void DesktopPort.windows.windowList;
        void DesktopPort.workspaces.list;
        void DesktopPort.workspaces.activeId;
        void DesktopPort.workspaces.activeByOutput;
        return root.interactive(screenName) || !DesktopPort.windows.windowHidesDesktopWidgets(screenName, false);
    }
}
