pragma ComponentBehavior: Bound

import "./appmenu"
import "appmenu/openApps.js" as OpenApps
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Caelestia
import Caelestia.Config
import Caelestia.Port
import qs.components
import qs.components.controls
import qs.components.images
import qs.services
import qs.utils
import qs.modules.nexus

ColumnLayout {
    id: root

    required property PopoutState popouts

    property real scaleOffset: 1.0
    property real fontScale: 1.0
    property bool _isSidebarOpen: false
    property bool wsMenuOpen: false

    readonly property string targetAddress: root.popouts?.selectedClientAddress ?? ""
    readonly property var activeWindow: {
        void DesktopPort.windows.activeWindow;
        void DesktopPort.windows.lastActiveWindow;
        void DesktopPort.windows.windowList;
        void DesktopPort.workspaces.list;
        void DesktopPort.workspaces.activeId;
        void DesktopPort.workspaces.activeByOutput;
        void DesktopPort.workspaces.showingDesktop;
        if (root.targetAddress) {
            const found = (DesktopPort.windows.windowList || []).find(w => w.address === root.targetAddress);
            if (found && !found.minimized)
                return found;
        }
        return DesktopPort.windows.openedApp(DesktopPort.monitors.activeOutputName || "");
    }
    readonly property bool hasActiveWindow: Boolean(activeWindow && activeWindow.address)
    readonly property string appClass: activeWindow?.class || ""
    readonly property string windowTitle: activeWindow?.title || ""
    readonly property var desktopEntry: DockManager.desktopEntry(root.appClass)
    readonly property string appName: {
        if (!root.hasActiveWindow)
            return qsTr("Desktop");
        return DockManager.appDisplayName(root.appClass) || qsTr("App Menu");
    }
    readonly property string iconSource: root.hasActiveWindow ? DockManager.appIconSource(root.appClass, root.activeWindow) : ""
    readonly property var appNames: [root.appClass, root.desktopEntry?.id, activeWindow?.class].filter(name => typeof name === "string" && name.length > 0)
    readonly property var allAppWindows: {
        if (!root.hasActiveWindow || !root.appClass)
            return [];
        return (DesktopPort.windows.windowList || []).filter(w => w && (w.class === root.appClass || (root.desktopEntry && DesktopPort.windows.windowMatchesApp(w, [root.desktopEntry.id]))));
    }
    readonly property bool hasMultipleWindows: allAppWindows.length > 1
    readonly property var openApps: OpenApps.build(
        DesktopPort.windows.windowList,
        (appClass, window) => DockManager.appDescriptor(appClass, window),
        root.hasActiveWindow ? DockManager.appDescriptor(root.appClass, root.activeWindow).key : ""
    )
    readonly property bool hasNativeMenu: Boolean(activeWindow?.menuService && activeWindow?.menuObject)
    readonly property int currentWsId: {
        if (root.activeWindow?.workspace?.id !== undefined && root.activeWindow.workspace.id !== -1)
            return root.activeWindow.workspace.id;
        return DesktopPort.workspaces.activeId;
    }
    readonly property string workspaceLabel: {
        const id = root.currentWsId;
        const ws = (DesktopPort.workspaces.list || []).find(w => w.index === id || w.id === id);
        return root.workspaceName(ws, id > 0 ? id : 1);
    }
    readonly property var workspacesList: (DesktopPort.workspaces.list && DesktopPort.workspaces.list.length > 0) ? DesktopPort.workspaces.list : [{ id: "1", name: "1", index: 1, active: true }]

    function close(): void {
        root.popouts.hasCurrent = false;
    }

    function workspaceName(ws: var, id: int): string {
        return ws?.name && isNaN(ws.name) ? ws.name : qsTr("Workspace %1").arg(id);
    }

    function requestIcon(): void {
        if (root.activeWindow && root.activeWindow.address)
            WinIcons.request(root.appClass, root.windowTitle, root.activeWindow.pid ?? 0, String(root.activeWindow.address));
    }

    function loadRecents(): void {
        Recents.load(root.appNames);
    }

    function openRecent(entry: var): void {
        Launch.exec(["xdg-open", entry.path]);
        root.close();
    }

    function triggerNativeMenu(): void {
        const center = root.popouts.currentCenter;
        const x = root.popouts.isHorizontal ? Math.round(center) : Math.round(root.width);
        const y = root.popouts.isHorizontal ? Math.round(Tokens.sizes.bar.innerWidth) : Math.round(center);
        DesktopPort.windows.showAppMenu(root.activeWindow?.menuService ?? "", root.activeWindow?.menuObject ?? "", x, y, 0);
        root.close();
    }

    function selectWorkspace(wsId: int): void {
        if (root.hasActiveWindow) {
            DesktopPort.windows.setWindowDesktop(root.activeWindow.address, wsId);
        }
        DesktopPort.workspaces.setDesktop(wsId);
        root.wsMenuOpen = false;
        root.close();
    }

    onActiveWindowChanged: root.requestIcon()

    onAppNamesChanged: root.loadRecents()

    onVisibleChanged: {
        if (!visible)
            root.wsMenuOpen = false;
    }

    Component.onCompleted: {
        root.loadRecents();
        root.requestIcon();
    }

    width: Math.max(300 * scaleOffset, _isSidebarOpen ? (Visibilities.sidebarWidthFor(Tokens.sizes.sidebar.width) * scaleOffset) - Tokens.padding.extraLargeIncreased : 0)
    spacing: Tokens.spacing.medium * scaleOffset

    StyledRect {
        id: headerCard

        Layout.fillWidth: true
        implicitHeight: headerLayout.implicitHeight + Tokens.padding.medium * 2 * root.scaleOffset
        radius: Tokens.rounding.medium * root.scaleOffset
        color: Colours.tPalette.m3surfaceContainer
        clip: !root.wsMenuOpen
        z: root.wsMenuOpen ? 200 : 1

        ColumnLayout {
            id: headerLayout

            width: parent.width - Tokens.padding.medium * 2 * root.scaleOffset
            x: Tokens.padding.medium * root.scaleOffset
            y: Tokens.padding.medium * root.scaleOffset
            spacing: Tokens.spacing.small * root.scaleOffset

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.medium * root.scaleOffset

                Item {
                    implicitWidth: 44 * root.scaleOffset
                    implicitHeight: 44 * root.scaleOffset

                    MaterialIcon {
                        visible: !root.hasActiveWindow
                        anchors.centerIn: parent
                        text: "monitor"
                        color: Colours.palette.m3primary
                        fontStyle: Tokens.font.icon.builders.small.size(36 * root.scaleOffset).build()
                    }

                    CachingIconImage {
                        visible: root.hasActiveWindow && root.iconSource.length > 0
                        anchors.centerIn: parent
                        source: root.iconSource
                        implicitSize: 44 * root.scaleOffset
                        width: 44 * root.scaleOffset
                        height: 44 * root.scaleOffset
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.extraSmall

                        StyledText {
                            Layout.fillWidth: true
                            text: root.appName
                            font: Tokens.font.title.builders.small.size(Tokens.font.title.small.pointSize * root.fontScale).build()
                            color: Colours.palette.m3onSurface
                            elide: Text.ElideRight
                        }

                        Item {
                            id: wsSelectorContainer

                            implicitWidth: wsSelectorBtn.implicitWidth
                            implicitHeight: wsSelectorBtn.implicitHeight

                            StyledRect {
                                id: wsSelectorBtn

                                implicitWidth: wsTriggerRow.implicitWidth + Tokens.padding.small * 2 * root.scaleOffset
                                implicitHeight: wsTriggerRow.implicitHeight + Tokens.padding.extraSmall * 2 * root.scaleOffset
                                radius: Tokens.rounding.full
                                color: root.wsMenuOpen ? Colours.palette.m3primary : Colours.tPalette.m3surfaceContainerHigh

                                RowLayout {
                                    id: wsTriggerRow

                                    anchors.centerIn: parent
                                    spacing: Tokens.spacing.extraSmall * root.scaleOffset

                                    StyledText {
                                        id: wsText

                                        Layout.maximumWidth: 140 * root.scaleOffset
                                        elide: Text.ElideRight
                                        text: root.workspaceLabel
                                        font: Tokens.font.label.builders.small.size(Tokens.font.label.small.pointSize * root.fontScale).build()
                                        color: root.wsMenuOpen ? Colours.palette.m3onPrimary : Colours.palette.m3primary
                                    }

                                    MaterialIcon {
                                        text: "expand_more"
                                        fontStyle: Tokens.font.icon.builders.small.size(14 * root.scaleOffset).build()
                                        color: root.wsMenuOpen ? Colours.palette.m3onPrimary : Colours.palette.m3primary
                                        rotation: root.wsMenuOpen ? 180 : 0

                                        Behavior on rotation {
                                            Anim {
                                                type: Anim.DefaultEffects
                                            }
                                        }
                                    }
                                }

                                StateLayer {
                                    anchors.fill: parent
                                    radius: wsSelectorBtn.radius
                                    onClicked: root.wsMenuOpen = !root.wsMenuOpen
                                }
                            }
                        }
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: root.hasActiveWindow ? (root.windowTitle.length > 0 ? root.windowTitle : root.appName) : qsTr("Active desktop workspace")
                        font: Tokens.font.body.builders.small.size(Tokens.font.body.small.pointSize * root.fontScale).build()
                        color: Colours.palette.m3onSurfaceVariant
                        elide: Text.ElideRight
                    }
                }
            }

            RowLayout {
                visible: root.hasActiveWindow
                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall * root.scaleOffset

                WindowButton {
                    icon: "minimize"
                    onClicked: {
                        DesktopPort.windows.minimizeWindow(root.activeWindow.address);
                        root.close();
                    }
                }

                WindowButton {
                    icon: root.activeWindow?.maximized ? "fullscreen_exit" : "crop_square"
                    onClicked: {
                        const maximize = !root.activeWindow.maximized;
                        DesktopPort.windows.maximizeWindow(root.activeWindow.address, maximize, maximize);
                        root.close();
                    }
                }

                WindowButton {
                    icon: root.activeWindow?.fullscreen ? "close_fullscreen" : "fullscreen"
                    onClicked: {
                        DesktopPort.windows.setFullscreen(root.activeWindow.address, !root.activeWindow.fullscreen);
                        root.close();
                    }
                }

                WindowButton {
                    color: Qt.alpha(Colours.palette.m3error, 0.15)
                    ink: Colours.palette.m3error
                    icon: "close"
                    onClicked: {
                        DesktopPort.windows.closeWindow(root.activeWindow.address);
                        root.close();
                    }
                }
            }
        }

        MouseArea {
            id: wsMenuDismissArea

            visible: root.wsMenuOpen
            z: 998
            width: root.width
            height: root.height
            x: -headerCard.x
            y: -headerCard.y
            onClicked: root.wsMenuOpen = false
        }

        WorkspaceMenu {
            menu: root
            button: wsSelectorBtn
            card: headerCard
        }
    }

    StyledRect {
        visible: root.hasActiveWindow
        Layout.fillWidth: true
        implicitHeight: actionsLayout.implicitHeight + Tokens.padding.medium * 2 * root.scaleOffset
        radius: Tokens.rounding.medium * root.scaleOffset
        color: Colours.tPalette.m3surfaceContainer
        clip: true

        ColumnLayout {
            id: actionsLayout

            width: parent.width - Tokens.padding.medium * 2 * root.scaleOffset
            x: Tokens.padding.medium * root.scaleOffset
            y: Tokens.padding.medium * root.scaleOffset
            spacing: Tokens.spacing.extraSmall * root.scaleOffset

            MenuAction {
                visible: root.hasNativeMenu
                opensMenu: true
                iconColor: Colours.palette.m3primary
                labelColor: Colours.palette.m3primary
                icon: "menu"
                label: qsTr("Open application menu")
                onClicked: root.triggerNativeMenu()
            }

            MenuAction {
                icon: "add_box"
                label: qsTr("Open new window")
                onClicked: {
                    if (root.desktopEntry)
                        Launch.launchEntry(root.desktopEntry);
                    else if (root.appClass)
                        Launch.exec([root.appClass.split(".").pop() || root.appClass]);
                    root.close();
                }
            }

            MenuAction {
                visible: root.allAppWindows.length > 0
                icon: "view_quilt"
                label: qsTr("Show all windows")
                onClicked: {
                    Visibilities.showAppWindows(root.appNames);
                    root.close();
                }
            }
        }
    }

    WindowsSection {
        visible: root.hasMultipleWindows
        menu: root
    }

    OpenAppsSection {
        visible: root.openApps.length > (root.hasActiveWindow ? 1 : 0)
        apps: root.openApps
        scaleOffset: root.scaleOffset
        fontScale: root.fontScale
        onAppChosen: address => {
            DesktopPort.windows.focusWindow(address);
            root.close();
        }
        onLaunchRequested: entry => {
            Launch.launchEntry(entry);
            root.close();
        }
    }

    RecentFilesSection {
        visible: Recents.entries.length > 0 && root.hasActiveWindow
        entries: Recents.entries
        scaleOffset: root.scaleOffset
        fontScale: root.fontScale
        onOpenRequested: entry => root.openRecent(entry)
    }

    StyledRect {
        visible: !root.hasActiveWindow
        Layout.fillWidth: true
        implicitHeight: desktopLayout.implicitHeight + Tokens.padding.medium * 2 * root.scaleOffset
        radius: Tokens.rounding.medium * root.scaleOffset
        color: Colours.tPalette.m3surfaceContainer
        clip: true

        ColumnLayout {
            id: desktopLayout

            width: parent.width - Tokens.padding.medium * 2 * root.scaleOffset
            x: Tokens.padding.medium * root.scaleOffset
            y: Tokens.padding.medium * root.scaleOffset
            spacing: Tokens.spacing.extraSmall * root.scaleOffset

            StyledText {
                Layout.fillWidth: true
                Layout.leftMargin: Tokens.padding.extraSmall * root.scaleOffset
                elide: Text.ElideRight
                text: qsTr("Quick actions")
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.label.builders.medium.size(Tokens.font.label.medium.pointSize * root.fontScale).build()
            }

            MenuAction {
                iconColor: Colours.palette.m3primary
                icon: "apps"
                label: qsTr("Open applications launcher")
                onClicked: {
                    Visibilities.toggleLauncher("");
                    root.close();
                }
            }

            MenuAction {
                iconColor: Colours.palette.m3primary
                icon: "settings"
                label: qsTr("System settings")
                onClicked: {
                    WindowFactory.create();
                    root.close();
                }
            }

            MenuAction {
                iconColor: Colours.palette.m3primary
                icon: "wallpaper"
                label: qsTr("Change wallpaper")
                onClicked: {
                    Visibilities.toggleLauncher("wallpaper");
                    root.close();
                }
            }
        }
    }

    component MenuAction: ActionRow {
        scaleOffset: root.scaleOffset
        fontScale: root.fontScale
    }

    component WindowButton: StyledRect {
        id: button

        required property string icon
        property color ink: Colours.palette.m3onSurface

        signal clicked

        Layout.fillWidth: true
        implicitHeight: 32 * root.scaleOffset
        radius: Tokens.rounding.small * root.scaleOffset
        color: Colours.tPalette.m3surfaceContainerHigh

        StateLayer {
            anchors.fill: parent
            radius: button.radius
            onClicked: button.clicked()
        }

        MaterialIcon {
            anchors.centerIn: parent
            text: button.icon
            color: button.ink
            fontStyle: Tokens.font.icon.builders.small.size(18 * root.scaleOffset).build()
        }
    }
}
