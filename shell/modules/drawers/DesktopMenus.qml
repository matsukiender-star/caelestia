import QtQuick
import Caelestia.Config
import qs.services
import qs.modules.background
import qs.modules.background.desktopicons

// The desktop's own menus and panels on one screen, opened by the services that ask
// for them.
Item {
    id: root

    required property string screenName
    readonly property alias contextMenu: desktopContextMenu
    readonly property bool menuOpen: [desktopContextMenu, desktopIconContextMenu, dropMenu].some(menu => menu.expanded)
    readonly property bool popupOpen: [viewOptions, widgetGallery, widgetSettings].some(popup => popup.open)
    readonly property bool wantsKeyboard: widgetSettings.open
    readonly property var controller: DesktopLayout.controllerFor(screenName)

    Connections {
        function onOpenDesktopContextMenu(x, y, screenName) {
            if (ContextMenuStore.editMode || Config.background.disableQuickshellDesktop)
                return;
            if (root.screenName === screenName) {
                desktopContextMenuAnchor.x = x;
                desktopContextMenuAnchor.y = y;
                if (desktopContextMenu.expanded)
                    desktopContextMenu.reopen();
                else
                    desktopContextMenu.expanded = true;
            }
        }

        target: ContextMenuStore
    }
    Connections {
        function onOpenIconContextMenu(screenName: string, x: real, y: real, keys: var, inGroup: string): void {
            if (root.screenName === screenName) {
                desktopIconContextMenu.openAt(x, y, keys, inGroup);
            }
        }

        function onOpenDropMenu(screenName: string, x: real, y: real, urls: var, target: string, cell: var): void {
            if (root.screenName === screenName) {
                dropMenu.openAt(x, y, urls, target, cell);
            }
        }

        function onViewOptionsRequested(screenName: string, x: real, y: real): void {
            if (root.screenName === screenName) {
                viewOptions.openAt(x, y);
            }
        }

        function onAddWidgetRequested(screenName: string, x: real, y: real): void {
            if (root.screenName === screenName) {
                const ctrl = DesktopLayout.controllerFor(screenName);
                widgetGallery.openAt(x, y, ctrl ? ctrl.cellAt(x, y) : null);
            }
        }

        function onWidgetSettingsRequested(screenName: string, rect: var, id: string): void {
            if (root.screenName === screenName)
                widgetSettings.openAt(rect, id);
        }

        target: DesktopLayout
    }
    Item {
        id: desktopContextMenuAnchor
    }
    DesktopContextMenu {
        id: desktopContextMenu

        attachTo: desktopContextMenuAnchor
        screenName: root.screenName
    }
    // These two hang from an anchor of their own, so looking for a parent through it
    // would go round in circles.
    DesktopIconContextMenu {
        id: desktopIconContextMenu

        parent: root
        controller: root.controller
    }
    DropMenu {
        id: dropMenu

        parent: root
        controller: root.controller
    }
    ViewOptions {
        id: viewOptions

        controller: root.controller
        screenName: root.screenName
    }
    WidgetGallery {
        id: widgetGallery

        controller: root.controller
    }
    WidgetSettings {
        id: widgetSettings

        controller: root.controller
    }
}
