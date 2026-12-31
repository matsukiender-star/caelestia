pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Caelestia.Blobs
import Caelestia.Config
import qs.components
import qs.services
import qs.utils
import qs.modules.bar

// The one surface behind every panel. The bar, the frame and the open panels are
// blobs of a group, so they melt into each other where they touch.
Item {
    id: root

    required property var win
    required property BarWrapper bar
    required property var dockPanel
    required property Panels panels
    required property DrawerVisibilities visibilities
    required property var contextMenu
    readonly property alias dash: dashBg
    readonly property alias launcher: launcherBg
    readonly property alias session: sessionBg
    readonly property alias sidebar: sidebarBg
    readonly property alias osd: osdBg
    readonly property alias notifs: notifsBg
    readonly property alias utils: utilsBg
    readonly property alias popout: popoutBg
    readonly property alias context: contextMenuBg
    readonly property alias contextSubmenu: contextSubmenuBg

    readonly property bool deforms: GlobalConfig.appearance.blurMask || !GlobalConfig.appearance.transparency.enabled
    // How far the sidebar is out, for the corners it shares with its neighbours.
    readonly property real sidebarCorner: Math.max(0, Math.min(1, panels.sidebar.offsetScale / 0.3))

    function deformFor(amount: real): real {
        return deforms ? amount * Config.appearance.deformScale / 10000 : 0;
    }

    opacity: GlobalConfig.appearance.pitchBlack ? 1 : (Colours.transparency.enabled ? Colours.transparency.base : 1.0)
    layer.enabled: root.win.shadowOpacity > 0.01
    layer.effect: MultiEffect {
        shadowEnabled: true
        blurMax: 15
        shadowColor: Qt.alpha(Colours.palette.m3shadow, Math.max(0, root.win.shadowOpacity))
    }

    BlobGroup {
        id: blobGroup

        color: GlobalConfig.appearance.pitchBlack ? "#000000" : root.win.surfaceColour
        smoothing: Config.border.smoothing
    }
    BlobInvertedRect {
        anchors.fill: parent
        anchors.margins: -50
        group: root.bar.isIsland ? null : blobGroup
        visible: !root.bar.isIsland
        radius: root.win.borderRounding
        borderLeft: root.win.edgeThicknessLeft - anchors.margins - root.win.sdfBorderOffset
        borderRight: root.win.edgeThicknessRight - anchors.margins - root.win.sdfBorderOffset
        borderTop: root.win.edgeThicknessTop - root.win.overviewVerticalOffset - anchors.margins - root.win.sdfBorderOffset
        borderBottom: root.win.edgeThicknessBottom + root.win.overviewVerticalOffset - anchors.margins - root.win.sdfBorderOffset
        Config.screen: root.win.screen.name
    }
    BlobRect {
        id: islandBarBg

        visible: root.bar.isIsland && !root.visibilities.overview
        group: (root.bar.isIsland && !root.visibilities.overview) ? blobGroup : null
        x: root.bar.x
        y: root.bar.y
        implicitWidth: root.bar.width
        implicitHeight: root.bar.height
        radius: Tokens.rounding.extraLarge
        deformScale: root.deformFor(0.1)
    }
    BlobRect {
        visible: root.dockPanel.visible && !root.visibilities.overview
        group: (!root.visibilities.overview && root.dockPanel.visible) ? blobGroup : null
        x: root.dockPanel.x
        y: root.dockPanel.y
        implicitWidth: root.dockPanel.width
        implicitHeight: root.dockPanel.height
        radius: Tokens.rounding.extraLarge
        deformScale: root.deformFor(0.1)
    }
    PanelBg {
        id: dashBg

        panel: root.panels.dashboard
        deformAmount: 0.1
        y: panel.y + root.panels.topMargin - (root.panels.dashboard.hasEdgePanelTop ? 5 * root.panels.dashboard.offsetScale : 0)
    }
    PanelBg {
        id: launcherBg

        panel: root.panels.launcher
        deformAmount: 0.1
        y: panel.y + root.panels.topMargin + (root.panels.launcher.vAnchor === "top" ? -5 : (root.panels.launcher.vAnchor === "bottom" ? 5 : 0)) * root.panels.launcher.offsetScale
    }
    PanelBg {
        id: sessionBg

        panel: root.panels.sessionWrapper
        deformAmount: 0.2
        x: root.panels.sessionWrapper.x + root.panels.leftMargin
        implicitWidth: root.panels.sessionWrapper.width
    }
    PanelBg {
        id: sidebarBg

        property bool connectedToPopout: (root.bar.position === "top" || root.bar.position === "bottom") && root.panels.popoutsWrapper.activePanel === root.bar && root.panels.popouts.sidebarOpen && root.panels.popouts.implicitWidth <= Visibilities.sidebarWidthFor(Tokens.sizes.sidebar.width) + 1 && !root.panels.popouts.isDockPopout

        panel: root.panels.sidebar
        deformAmount: Visibilities.sidebarResizing ? 0 : 0.03
        implicitHeight: panel.height * (1 / rawDeformMatrix.m22) + 2
        exclude: {
            let arr = [];
            if (root.panels.sidebar.offsetScale <= 0.08) arr.push(utilsBg);
            if (connectedToPopout) arr.push(popoutBg);
            return arr;
        }
        topLeftRadius: root.bar.isIsland ? radius : ((root.bar.position === "top" && connectedToPopout) ? 0 : (root.bar.position === "bottom" ? root.sidebarCorner * radius : radius))
        topRightRadius: root.bar.isIsland ? radius : ((root.bar.position === "top" && connectedToPopout) ? 0 : (root.bar.position === "bottom" ? root.sidebarCorner * radius : radius))
        bottomLeftRadius: root.bar.isIsland ? radius : ((root.bar.position === "bottom" && connectedToPopout) ? 0 : (root.bar.position === "right" ? radius : root.sidebarCorner * radius))
        bottomRightRadius: root.bar.isIsland ? radius : ((root.bar.position === "bottom" && connectedToPopout) ? 0 : (root.bar.position === "right" ? root.sidebarCorner * radius : radius))
    }
    PanelBg {
        id: osdBg

        panel: root.panels.osdWrapper
        deformAmount: 0.25
        x: root.panels.osdWrapper.x + root.panels.leftMargin
        implicitWidth: root.panels.osdWrapper.width
    }
    PanelBg {
        id: notifsBg

        panel: root.panels.notifications
        exclude: [utilsBg, popoutBg]
    }
    PanelBg {
        id: utilsBg

        panel: root.panels.utilities
        deformAmount: root.panels.sidebar.visible ? 0.1 : 0.15
        exclude: root.panels.sidebar.offsetScale > 0.08 ? [] : [sidebarBg]
        topLeftRadius: root.bar.isIsland ? radius : (root.bar.position === "right" ? radius : (root.bar.position === "bottom" ? radius : root.sidebarCorner * radius))
        topRightRadius: root.bar.isIsland ? radius : (root.bar.position === "right" ? root.sidebarCorner * radius : (root.bar.position === "bottom" ? radius : root.sidebarCorner * radius))
        bottomLeftRadius: root.bar.isIsland ? radius : (root.bar.position === "bottom" ? root.sidebarCorner * radius : radius)
        bottomRightRadius: root.bar.isIsland ? radius : (root.bar.position === "bottom" ? root.sidebarCorner * radius : radius)
    }
    PanelBg {
        id: contextMenuBg

        // Squared off while the panel beside it shares one of its edges, so that
        // the two meet on a single straight line instead of leaving a notch.
        readonly property bool attachedTop: contextSubmenuBg.attachedTop
        readonly property bool attachedBottom: contextSubmenuBg.attachedBottom

        panel: root.contextMenu.backgroundItem
        visible: root.contextMenu.visible && panel.width > 0
        x: panel.x
        y: panel.y
        // Held out of the fusion: blended together, the edges the two panels share
        // swell where they meet, which reads as a bump on an otherwise straight line.
        exclude: contextSubmenuBg.seamed ? [contextSubmenuBg] : []
        topRightRadius: attachedTop && contextSubmenuBg.opensRight ? 0 : radius
        topLeftRadius: attachedTop && !contextSubmenuBg.opensRight ? 0 : radius
        bottomRightRadius: attachedBottom && contextSubmenuBg.opensRight ? 0 : radius
        bottomLeftRadius: attachedBottom && !contextSubmenuBg.opensRight ? 0 : radius
    }
    PanelBg {
        id: contextSubmenuBg

        // qmllint disable missing-property
        readonly property bool attachedTop: seamed && root.contextMenu.submenuPanel.flushTop
        readonly property bool attachedBottom: seamed && root.contextMenu.submenuPanel.flushBottom
        readonly property bool opensRight: !seamed || root.contextMenu.submenuPanel.opensRight
        // qmllint enable missing-property
        // Stays on while the panel is still on screen, its closing animation
        // included: the corners flipping back mid-animation would show the two
        // fused again, with the bump that comes with it.
        readonly property bool seamed: root.contextMenu.submenuOpen || root.contextMenu.submenuPanel.hScale > 0

        panel: root.contextMenu.submenuPanel
        visible: root.contextMenu.visible && panel.width > 0
        x: panel.x
        y: panel.y
        exclude: seamed ? [contextMenuBg] : []
        excludeCorners: seamed ? [contextMenuBg] : []
        topLeftRadius: opensRight ? 0 : radius
        bottomLeftRadius: opensRight ? 0 : radius
        topRightRadius: opensRight ? radius : 0
        bottomRightRadius: opensRight ? radius : 0
    }
    PanelBg {
        id: popoutBg

        readonly property var activePanel: root.panels.popoutsWrapper.activePanel
        readonly property bool ownsSurface: root.panels.popouts.currentOwnsSurface
        readonly property bool isFloatingTray: root.panels.popouts.currentName === "trayOverflow"
        readonly property real trayMargin: isFloatingTray ? (root.panels.popouts.currentMargin * (root.panels.popouts.current?.scaleOffset ?? 1)) : 0
        readonly property real trayHInset: isFloatingTray ? (root.panels.popoutsWrapper.isHorizontal ? trayMargin : trayMargin * (1 - root.panels.popoutsWrapper.offsetScale)) : 0
        readonly property real trayVInset: isFloatingTray ? (root.panels.popoutsWrapper.isHorizontal ? trayMargin * (1 - root.panels.popoutsWrapper.offsetScale) : trayMargin) : 0
        property real extraShift: (root.panels.popouts.isDetached || activePanel.isIsland) ? 0 : 0.2
        property bool connectedToSidebar: activePanel === root.bar && (activePanel.position === "top" || activePanel.position === "bottom") && root.panels.popouts.sidebarOpen && root.panels.popouts.implicitWidth <= Visibilities.sidebarWidthFor(Tokens.sizes.sidebar.width) + 1 && !root.panels.popouts.isDockPopout

        readonly property bool shown: panel.visible && !popoutBg.ownsSurface
        readonly property real closeTuck: (root.panels.popouts.isDetached ? 0 : ((activePanel === root.dockPanel || activePanel.isIsland) ? Config.border.smoothing + 10 : Config.border.smoothing / 4)) * root.panels.popoutsWrapper.offsetScale

        visible: popoutBg.shown
        group: popoutBg.shown ? blobGroup : null

        panel: root.panels.popoutsWrapper
        deformAmount: connectedToSidebar ? 0.03 : (root.panels.popouts.isDetached ? 0.05 : 0.1)
        exclude: connectedToSidebar ? [sidebarBg] : (isFloatingTray && root.bar.isIsland && root.panels.popoutsWrapper.offsetScale <= 0.08 ? [islandBarBg] : [])
        x: {
            const shift = activePanel.isIsland ? 0 : (isFloatingTray ? extraShift * root.panels.popoutsWrapper.offsetScale : extraShift);
            const baseX = root.panels.popoutsWrapper.x + root.panels.leftMargin + trayHInset;
            const tuck = popoutBg.closeTuck;
            if (activePanel.position === "left")
                return baseX - root.panels.popoutsWrapper.width * shift - tuck;
            if (activePanel.position === "right")
                return baseX + tuck;
            return baseX;
        }
        implicitWidth: {
            const shift = activePanel.isIsland ? 0 : (isFloatingTray ? extraShift * root.panels.popoutsWrapper.offsetScale : extraShift);
            const baseW = Math.max(0, root.panels.popoutsWrapper.width - trayHInset * 2);
            if (activePanel.position === "left" || activePanel.position === "right")
                return baseW * (1 + shift);
            return baseW;
        }
        bottomLeftRadius: activePanel.isIsland ? radius : ((activePanel.position === "top" && connectedToSidebar) ? 0 : radius)
        bottomRightRadius: activePanel.isIsland ? radius : ((activePanel.position === "top" && connectedToSidebar) ? 0 : radius)
        topLeftRadius: activePanel.isIsland ? radius : ((activePanel.position === "bottom" && connectedToSidebar) ? 0 : radius)
        topRightRadius: activePanel.isIsland ? radius : ((activePanel.position === "bottom" && connectedToSidebar) ? 0 : radius)
        y: {
            const shift = activePanel.isIsland ? 0 : (isFloatingTray ? extraShift * root.panels.popoutsWrapper.offsetScale : extraShift);
            const baseY = root.panels.popoutsWrapper.y + root.panels.topMargin + trayVInset;
            const tuck = popoutBg.closeTuck;
            if (activePanel.position === "top")
                return baseY - root.panels.popoutsWrapper.height * shift - tuck;
            if (activePanel.position === "bottom")
                return (connectedToSidebar ? baseY - Tokens.spacing.extraLarge - 10 : baseY) + tuck;
            return baseY;
        }
        implicitHeight: {
            const shift = activePanel.isIsland ? 0 : (isFloatingTray ? extraShift * root.panels.popoutsWrapper.offsetScale : extraShift);
            const baseH = Math.max(0, root.panels.popoutsWrapper.height - trayVInset * 2);
            if (activePanel.position === "top" || activePanel.position === "bottom") {
                let h = baseH * (1 + shift);
                if (connectedToSidebar) h += Tokens.spacing.extraLarge + 10;
                return h;
            }
            return baseH;
        }

        Behavior on extraShift {
            Anim {
                type: Anim.DefaultSpatial
            }
        }
    }

    component PanelBg: BlobRect {
        required property Item panel
        property real deformAmount: 0.15

        group: panel.visible ? blobGroup : null
        visible: panel.visible
        x: panel.x + root.panels.leftMargin
        y: panel.y + root.panels.topMargin
        implicitWidth: panel.width
        implicitHeight: panel.height
        radius: Surface.panelRounding
        deformScale: root.deformFor(deformAmount)
        Config.screen: root.win.screen.name
    }
}
