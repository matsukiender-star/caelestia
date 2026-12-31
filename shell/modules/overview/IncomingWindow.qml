pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Port
import Caelestia.Config
import qs.components
import qs.components.images
import qs.services

Item {
    id: root

    required property var grid
    required property ShellScreen screen
    required property WorkspaceIndicator indicator

    readonly property var window: {
        const addr = Visibilities.dragAddress;
        if (!addr)
            return null;
        const all = DesktopPort.windows.windowList || [];
        for (let i = 0; i < all.length; ++i)
            if (all[i].address === addr)
                return all[i];
        return null;
    }
    readonly property bool arriving: Visibilities.dragAddress !== ""
        && Visibilities.dragOriginScreen !== root.screen.name
        && Visibilities.dragX >= root.screen.x
        && Visibilities.dragX < root.screen.x + root.screen.width
        && Visibilities.dragY >= root.screen.y
        && Visibilities.dragY < root.screen.y + root.screen.height
    readonly property real aspect: {
        const w = root.window;
        if (w && w.width > 0 && w.height > 0)
            return w.width / w.height;
        return 16 / 9;
    }

    property real dropTargetScale: 0
    property var hoveredWorkspace: null
    readonly property bool morphed: dropTargetScale > 0

    function clearStreamClaim(): void {
        Visibilities.clearStreamClaim(root.screen.name);
    }

    function clearHoveredWorkspace(): void {
        if (root.hoveredWorkspace) {
            const wsId = root.hoveredWorkspace.ws;
            root.hoveredWorkspace.incomingHover = false;
            root.hoveredWorkspace = null;
            if (Visibilities.dragTargetWorkspace === wsId)
                Visibilities.dragTargetWorkspace = -1;
        }
    }

    function updateDropTarget(): void {
        if (!root.arriving) {
            root.clearHoveredWorkspace();
            return;
        }
        const targetWs = indicator.workspaceAt(Visibilities.dragX - root.screen.x, Visibilities.dragY - root.screen.y);
        if (root.hoveredWorkspace !== targetWs) {
            root.clearHoveredWorkspace();
            root.hoveredWorkspace = targetWs;
            if (targetWs) {
                targetWs.incomingHover = true;
                Visibilities.dragTargetWorkspace = targetWs.ws;
            }
        }
        root.dropTargetScale = targetWs ? targetWs.dropScaleFor(root.width, root.height) : 0;
    }

    height: Visibilities.dragHeight > 0 ? Visibilities.dragHeight : Math.round(width / Math.max(0.2, root.aspect))
    opacity: arriving ? 0.8 : 0
    scale: root.morphed ? root.dropTargetScale : 1
    visible: opacity > 0.01
    width: Visibilities.dragWidth > 0 ? Visibilities.dragWidth : Math.round(Math.min(root.grid.width, root.grid.height) * 0.32)
    x: Visibilities.dragX - root.screen.x - width / 2
    y: Visibilities.dragY - root.screen.y - height / 2
    z: 1000

    Component.onDestruction: {
        root.clearHoveredWorkspace();
        root.clearStreamClaim();
    }
    onArrivingChanged: {
        root.updateDropTarget();
        if (root.arriving)
            Visibilities.claimStream(root.screen.name, Visibilities.dragAddress);
        else
            root.clearStreamClaim();
    }
    onOpacityChanged: {
        if (!root.arriving && root.opacity <= 0.01)
            root.dropTargetScale = 0;
    }
    onXChanged: root.updateDropTarget()
    onYChanged: root.updateDropTarget()

    Behavior on opacity {
        Anim {
            type: Anim.DefaultEffects
        }
    }
    Behavior on scale {
        Anim {
            type: Anim.SlowSpatial
        }
    }

    CachingIconImage {
        anchors.centerIn: parent
        implicitSize: Math.round(Math.min(root.width, root.height) * 0.62)
        opacity: root.morphed ? 1 : 0
        source: root.window ? WinIcons.sourceForClient(root.window) : ""
        visible: opacity > 0.01
        z: 10

        Behavior on opacity {
            Anim {
                type: Anim.SlowEffects
            }
        }
    }

    StyledClippingRect {
        anchors.fill: parent
        color: Colours.palette.m3surfaceContainer
        opacity: root.morphed ? 0 : 1
        radius: Tokens.rounding.large
        visible: opacity > 0.01

        Behavior on opacity {
            Anim {
                type: Anim.SlowEffects
            }
        }

        WindowPreview {
            active: root.arriving && !root.morphed
            address: Visibilities.dragAddress
            anchors.fill: parent
            fallbackIcon: root.window ? WinIcons.sourceForClient(root.window) : ""
            sourceAspect: root.aspect
        }
    }
}
