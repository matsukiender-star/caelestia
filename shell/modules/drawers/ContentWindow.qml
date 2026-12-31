pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import Caelestia.Config
import Caelestia.Port
import Caelestia.Services
import qs.components
import qs.components.containers
import qs.services
import qs.modules.bar
import qs.modules.dock
import qs.modules.overview as Overview
import qs.modules.bar.components as BarComponents

StyledWindow {
    id: root

    property alias overviewAnimConfig: animConfig
    readonly property alias bar: bar
    readonly property alias dockPanel: dockPanel
    readonly property alias interactionWrapper: interactions
    readonly property alias visibilities: visibilities
    readonly property ScreenState screenState: ShellState.forScreen(screen)
    readonly property var monitor: {
        void DesktopPort.monitors.list;
        return DesktopPort.monitors.forScreen(screen?.name ?? "");
    }
    readonly property bool actualFullscreen: {
        void DesktopPort.monitors.fullscreenOutputs;
        return DesktopPort.monitors.hasFullscreenOn(screen?.name ?? "");
    }
    readonly property bool transientOverlayOpen: panels.popouts.isDetached || panels.popouts.isContextPopout || (panels.popouts.staysOpen && panels.popouts.hasCurrent) || (panels.popouts.hasCurrent && !panels.popouts.isDockPopout) || desktopMenus.menuOpen || desktopMenus.popupOpen || visibilities.overview || (Visibilities.launcherOpen && Config.launcher.enabled) || (Config.dashboard.enabled && visibilities.dashboard) || (Config.session.enabled && visibilities.session) || (Config.utilities.enabled && visibilities.utilities)
    readonly property bool hasOpenOverlay: focusGrab.active || transientOverlayOpen || (Config.sidebar.enabled && visibilities.sidebar)
    readonly property bool shellOwnsInput: Boolean(panels.popouts.hasCurrent && root.active)
    readonly property bool hasFullscreen: actualFullscreen && !hasOpenOverlay && !shellOwnsInput
    // The launcher is one panel across outputs: a screen that does not show it
    // still takes input, so that a press there dismisses it.
    readonly property bool foreignLauncherOpen: Visibilities.launcherOpen && !visibilities.launcher
    // A context menu on another screen still needs this layer to take the dismiss
    // click; it must not lift the fullscreen suppression above, which is per screen.
    readonly property bool capturesOverlayInput: hasOpenOverlay || Visibilities.contextPopoutOpen
    // The shell has to paint above a fullscreen window while any overlay, OSD or
    // fullscreen notification is showing, or the fullscreen transition is running.
    readonly property bool drawsOverFullscreen: capturesOverlayInput || panels.osdActive
        || (actualFullscreen && fsTransitionProg < 1)
        || (fsTransitionProg > 0 && Config.general.showOverFullscreen)
        || (panels.notifications.visible && panels.notifications.height > 0 && Config.notifs.fullscreen === "on")
    // Panels fading out still need the surface mapped until their animations finish.
    readonly property bool visibleOverFullscreen: drawsOverFullscreen || wantsKeyboard
        || panels.notifications.implicitHeight > 0 || panels.toasts.hasToasts

    readonly property bool sidebarPassthrough: visibilities.sidebar && (Visibilities.sidebarPinned || Visibilities.openDialogs > 0)
        && !(transientOverlayOpen || (TrayRegistry.isTrayPopout(panels.popouts.currentName) && (panels.popouts.current as StackView)?.depth > 1))
    property real fsTransitionProg: hasFullscreen ? 1 : 0
    readonly property real sdfBorderOffset: 2 * fsTransitionProg
    readonly property real overviewBorderThickness: Math.min(root.width, root.height) * 0.15
    property real dynamicBorderThickness: visibilities.overview ? overviewBorderThickness : Config.border.thickness
    property real overviewVerticalOffset: {
        if (!visibilities.overview) return 0;
        const grid = panels && panels.overview ? panels.overview.windowGrid : null;
        return grid ? grid.verticalOffset : 0;
    }
    readonly property real borderThickness: dynamicBorderThickness * (1 - fsTransitionProg)
    readonly property real borderRounding: Config.border.rounding * (1 - fsTransitionProg)
    readonly property real shadowOpacity: 0.7 * (1 - fsTransitionProg)
    readonly property real borderLayoutThickness: hasFullscreen ? 0 : dynamicBorderThickness
    readonly property real edgeThicknessLeft: Math.max(bar.position === "left" ? bar.implicitWidth : 0, root.borderThickness)
    readonly property real edgeThicknessRight: Math.max(bar.position === "right" ? bar.implicitWidth : 0, root.borderThickness)
    readonly property real edgeThicknessTop: Math.max(bar.position === "top" ? bar.implicitHeight : 0, root.borderThickness)
    readonly property real edgeThicknessBottom: Math.max(bar.position === "bottom" ? bar.implicitHeight : 0, root.borderThickness)
    property color surfaceColour: Colours.tPalette.m3surface
    readonly property int dragMaskPadding: {
        if (focusGrab.active || panels.popouts.isDetached)
            return 0;
        if (!monitor || !monitor.name)
            return 0;

        void DesktopPort.workspaces.list;
        void DesktopPort.workspaces.activeId;
        void DesktopPort.workspaces.activeByOutput;
        void DesktopPort.monitors.count;
        const wsId = DesktopPort.workspaces.activeWorkspaceFor(monitor.name);
        // Windows on every desktop have no workspace id. They still occupy this desktop.
        if (DesktopPort.windows.filterWindows(DesktopPort.windows.windowList, wsId, monitor.name, true).length > 0)
            return 0;

        const thresholds = [];
        for (const panel of ["dashboard", "launcher", "session", "sidebar"])
            if (Config[panel].enabled)
                thresholds.push(Config[panel].dragThreshold);
        if (thresholds.length === 0)
            return 0;
        return Math.max(...thresholds);
    }

    readonly property bool wantsKeyboard: panels.wantsKeyboard || desktopMenus.wantsKeyboard

    function commitLayerSurface(): void {
        if (root.actualFullscreen && root.visible)
            LayerSurface.commit(root.contentItem);
    }

    function queueLayerSurfaceCommit(): void {
        if (root.actualFullscreen && root.visible)
            Qt.callLater(root.commitLayerSurface);
    }

    onHasFullscreenChanged: {
        if (!hasFullscreen)
            return;
        visibilities.launcher = false;
        visibilities.session = false;
        visibilities.dashboard = false;
        panels.popouts.close();
    }

    name: "drawers"

    WlrLayershell.namespace: "dock"
    mask: {
        if (capturesOverlayInput && !sidebarPassthrough) return fullRegion;
        if (hasFullscreen) return emptyRegion;
        return regions;
    }
    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: !wantsKeyboard && drawsOverFullscreen ? WlrLayer.Overlay : WlrLayer.Top
    WlrLayershell.keyboardFocus: wantsKeyboard ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    // Let the keyboard and input mask bindings settle on both open and close.
    onWantsKeyboardChanged: root.queueLayerSurfaceCommit()
    onMaskChanged: root.queueLayerSurfaceCommit()

    onActualFullscreenChanged: {
        if (actualFullscreen) {
            if (visibilities.sidebar && Visibilities.sidebarPinned) {
                visibilities.sidebarSuspended = true;
                visibilities.sidebar = false;
            }
        } else if (visibilities.sidebarSuspended) {
            visibilities.sidebarSuspended = false;
            if (Visibilities.sidebarPinned)
                visibilities.sidebar = true;
        }
    }

    // Attaching the native window updates screen and focus synchronously.
    // Wait for those bindings to settle before mapping or unmapping it.
    Binding on visible {
        delayed: true
        value: !root.hasFullscreen || root.visibleOverFullscreen || !GameMode.releaseGraphicsOn(root.screen?.name ?? "")
    }

    Connections {
        function onActiveWindowChanged(): void {
            if (DesktopPort.windows.activeWindow?.fullscreen && panels.popouts.hasCurrent && !panels.popouts.isDockPopout) {
                Qt.callLater(() => {
                    if (!root.active && DesktopPort.windows.activeWindow?.fullscreen && panels.popouts.hasCurrent && !panels.popouts.isDockPopout)
                        panels.popouts.close();
                });
            }
        }

        target: DesktopPort.windows
    }
    FocusReturn {
        active: root.wantsKeyboard
    }
    Connections {
        function onLauncherChanged(): void {
            if (root.visibilities.launcher)
                Visibilities.closeTransients("launcher");
        }

        function onDashboardChanged(): void {
            if (root.visibilities.dashboard)
                Visibilities.closeTransients("dashboard");
        }

        function onUtilitiesChanged(): void {
            if (root.visibilities.utilities)
                Visibilities.closeTransients("utilities");
        }

        function onSessionChanged(): void {
            if (root.visibilities.session)
                Visibilities.closeTransients("session");
        }

        function onOverviewChanged(): void {
            if (root.visibilities.overview)
                Visibilities.closeTransients("overview");
        }

        target: root.visibilities
    }

    BarPlacement {
        bar: bar
    }

    Overview.Anim {
        id: animConfig
    }
    Behavior on dynamicBorderThickness { NumberAnimation { duration: animConfig.blobDuration; easing.type: animConfig.easingType } }
    Behavior on overviewVerticalOffset { NumberAnimation { duration: animConfig.blobDuration; easing.type: animConfig.easingType } }
    Behavior on fsTransitionProg {
        Anim {}
    }
    Behavior on surfaceColour {
        CAnim {}
    }
    Region {
        id: emptyRegion

        x: panels.notifications.x + panels.leftMargin
        y: panels.notifications.y + panels.topMargin
        width: panels.notifications.width
        height: panels.notifications.height

        Region {
            x: root.width - width
            y: panels.osdWrapper.y + panels.topMargin
            width: panels.osdWrapper.width * (1 - panels.osd.offsetScale) + panels.topMargin
            height: panels.osd.height
        }
    }
    Regions {
        id: regions

        bar: bar
        dockPanel: dockPanel
        panels: panels
        win: root
    }
    Region {
        id: fullRegion

        x: 0
        y: 0
        width: root.width
        height: root.height
    }
    FocusGrab {
        id: focusGrab

        win: root
        bar: bar
        panels: panels
        visibilities: visibilities
    }
    OverviewWallpaper {
        id: overviewWallpaper

        anchors.fill: parent
        win: root
        visibilities: visibilities
    }
    PanelBackgrounds {
        id: backgrounds

        anchors.fill: parent
        win: root
        bar: bar
        dockPanel: dockPanel
        panels: panels
        visibilities: visibilities
        contextMenu: desktopMenus.contextMenu
    }
    DrawerVisibilities {
        id: visibilities

        onOverviewChanged: {
            if (overview && !GlobalConfig.overview.enabled) {
                overview = false;
            }
        }
        Component.onCompleted: Visibilities.load(root.screen, this)
        Component.onDestruction: Visibilities.unload(this)
    }
    Interactions {
        id: interactions

        screen: root.screen
        popouts: panels.popouts
        visibilities: visibilities
        dismissLauncher: root.foreignLauncherOpen
        panels: panels
        bar: bar
        dockPanel: dockPanel
        borderThickness: root.borderLayoutThickness
        fullscreen: root.hasFullscreen
        capturesDismissClick: root.capturesOverlayInput
        focusGrab: focusGrab

        MouseArea {
            anchors.fill: parent
            visible: visibilities.overview
            onClicked: Visibilities.setOverview(false)
        }
        Panels {
            id: panels

            screen: root.screen
            screenState: root.screenState
            visibilities: visibilities
            bar: bar
            dockPanel: dockPanel
            borderThickness: root.borderThickness
            overviewBorderThickness: root.overviewBorderThickness
            overviewAnimConfig: root.overviewAnimConfig
            utilities.horizontalStretch: (backgrounds.sidebar.rawDeformMatrix.m11 - 1) / 2 + 1
            utilities.deformMatrix: backgrounds.utils.rawDeformMatrix
            dashboard.transform: Matrix4x4 {
                matrix: backgrounds.dash.deformMatrix
            }
            launcher.transform: Matrix4x4 {
                matrix: backgrounds.launcher.deformMatrix
            }
            session.transform: Matrix4x4 {
                matrix: backgrounds.session.deformMatrix
            }
            sidebar.transform: Matrix4x4 {
                matrix: backgrounds.sidebar.deformMatrix
            }
            osd.transform: Matrix4x4 {
                matrix: backgrounds.osd.deformMatrix
            }
            notifications.transform: Matrix4x4 {
                matrix: backgrounds.notifs.deformMatrix
            }
            utilities.transform: Matrix4x4 {
                matrix: backgrounds.utils.deformMatrix
            }
            popouts.transform: Matrix4x4 {
                matrix: backgrounds.popout.deformMatrix
            }
            cursorPos: Qt.point(interactions.mouseX, interactions.mouseY)
        }
        BarWrapper {
            id: bar

            property string vAnchor: (bar.position === "left" || bar.position === "right") ? "both" : (bar.position === "top" ? "top" : "bottom")
            property string hAnchor: (bar.position === "top" || bar.position === "bottom") ? "both" : (bar.position === "left" ? "left" : "right")
            readonly property real islandGap: isIsland ? Tokens.spacing.extraLarge : 0

            screen: root.screen
            visibilities: visibilities
            popouts: panels.popouts
            fullscreen: root.hasFullscreen
            anchors.leftMargin: position !== "right" ? islandGap : 0
            anchors.rightMargin: position !== "left" ? islandGap : 0
            anchors.topMargin: position !== "bottom" ? islandGap : 0
            anchors.bottomMargin: position !== "top" ? islandGap : 0
            Component.onCompleted: Visibilities.registerBar(root.screen, this)
        }
        DockWrapper {
            id: dockPanel

            readonly property bool horizontal: position === "top" || position === "bottom"
            property string vAnchor: (dockPanel.position === "left" || dockPanel.position === "right") ? "none" : (dockPanel.position === "top" ? "top" : "bottom")
            property string hAnchor: (dockPanel.position === "top" || dockPanel.position === "bottom") ? "none" : (dockPanel.position === "left" ? "left" : "right")

            // Where the dock starts along one axis, clear of the bar when it is on that side.
            function placed(align: string, startEdge: string, endEdge: string, barSize: real, available: real, size: real): real {
                if (align !== "start" && align !== "end")
                    return Math.round((available - size) / 2);
                const gap = isIsland ? Config.dockPanel.floatingMargin : 0;
                const taken = bar.position === (align === "start" ? startEdge : endEdge) ? barSize + bar.islandGap : 0;
                return align === "start" ? taken + gap : available - size - taken - gap;
            }

            x: placed(horizontal ? Config.dockPanel.alignment : (position === "left" ? "start" : "end"), "left", "right", bar.implicitWidth, parent.width, width)
            y: placed(!horizontal ? Config.dockPanel.alignment : (position === "top" ? "start" : "end"), "top", "bottom", bar.implicitHeight, parent.height, height)

            screen: root.screen
            visibilities: visibilities
            popouts: panels.popouts
            fullscreen: root.hasFullscreen
            Component.onCompleted: Visibilities.registerDockPanel(root.screen, this)
            Component.onDestruction: Visibilities.unregisterDockPanel(root.screen)
        }
        DesktopMenus {
            id: desktopMenus

            anchors.fill: parent
            z: 10000
            screenName: root.screen.name
        }
    }

    Config.screen: screen.name
    BackgroundEffect.blurRegion: BlurRegions {
        win: root
        bar: bar
        dockPanel: dockPanel
        panels: panels
        visibilities: visibilities
        backgrounds: backgrounds
        overviewWallpaper: overviewWallpaper
        contextMenu: desktopMenus.contextMenu
    }

    BarComponents.TrayDragGhost {}

    DockEdgeAnchor {
        screen: root.screen
        source: "bar"
        position: Config.bar.position
        active: bar.visible && DockManager.isShown("bar")
    }

    DockEdgeAnchor {
        screen: root.screen
        source: "dockPanel"
        position: Config.dockPanel.position
        active: DockManager.isShown("dockPanel")
    }
}
