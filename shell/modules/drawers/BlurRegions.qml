pragma ComponentBehavior: Bound

import "blur"
import QtQuick
import Quickshell
import Caelestia.Config
import qs.components
import qs.utils
import qs.modules.bar

// What the compositor blurs behind the shell: the frame around the screen and every
// panel that is showing.
Region {
    id: root

    required property var win
    required property BarWrapper bar
    required property var dockPanel
    required property Panels panels
    required property DrawerVisibilities visibilities
    required property PanelBackgrounds backgrounds
    required property OverviewWallpaper overviewWallpaper
    required property var contextMenu

    readonly property real fillet: bar.isIsland ? 0 : Config.border.smoothing
    readonly property bool framed: !bar.isIsland && !visibilities.overview && !overviewWallpaper.visible
    readonly property bool frameBlurred: framed && GlobalConfig.appearance.blur
    readonly property real cornerSize: frameBlurred && GlobalConfig.appearance.blurMask ? win.borderRounding : 0
    // Cut 2px into the border at each corner so the arc's anti-aliased edge
    // blends against the unblurred backdrop instead of tracing the blur
    // region's whole-pixel steps. The bands follow so the cut cannot notch them.
    readonly property real cutRadius: framed ? win.borderRounding + 2 : 0

    // The opening inside the frame.
    readonly property real innerLeft: win.edgeThicknessLeft
    readonly property real innerRight: win.width - win.edgeThicknessRight
    readonly property real innerTop: win.edgeThicknessTop
    readonly property real innerBottom: win.height - win.edgeThicknessBottom

    Config.screen: win.screen.name
    Tokens.screen: win.screen.name

    // An empty region would blur the whole window.
    Region { x: -10; y: -10; width: 1; height: 1 }

    Corner { x: root.innerLeft; y: root.innerTop }
    Corner { x: root.innerRight - root.win.borderRounding; y: root.innerTop }
    Corner { x: root.innerLeft; y: root.innerBottom - root.win.borderRounding }
    Corner { x: root.innerRight - root.win.borderRounding; y: root.innerBottom - root.win.borderRounding }
    RoundedRegion {
        intersection: Intersection.Subtract
        active: GlobalConfig.appearance.blurMask
        inLeft: root.innerLeft + root.win.borderRounding
        inRight: root.innerRight - root.win.borderRounding
        inTop: root.innerTop + root.win.borderRounding
        inBottom: root.innerBottom - root.win.borderRounding
        rTop: root.cutRadius
        rBottom: root.cutRadius
        rLeft: root.cutRadius
        rRight: root.cutRadius
    }

    Region {
        width: root.frameBlurred ? root.win.edgeThicknessLeft : 0
        height: root.win.height
    }
    Region {
        x: root.innerRight
        width: root.frameBlurred ? root.win.edgeThicknessRight : 0
        height: root.win.height
    }
    Region {
        width: root.win.width
        height: root.frameBlurred ? root.win.edgeThicknessTop : 0
    }
    Region {
        y: root.innerBottom
        width: root.win.width
        height: root.frameBlurred ? root.win.edgeThicknessBottom : 0
    }

    PanelMask {
        target: root.bar
        vAnchor: root.bar.vAnchor
        hAnchor: root.bar.hAnchor
    }
    PanelMask {
        target: root.dockPanel
        vAnchor: root.dockPanel.vAnchor
        hAnchor: root.dockPanel.hAnchor
        invertedRadius: root.fillet
    }
    PanelMask {
        target: root.panels.sidebar
        vAnchor: root.panels.sidebar.vAnchor
        hAnchor: root.panels.sidebar.hAnchor
        offsetScale: root.panels.sidebar.offsetScale
        invertedRadius: root.fillet
        deformMatrix: root.backgrounds.sidebar.deformMatrix
    }
    PanelMask {
        target: root.panels.notifications
        vAnchor: root.panels.notifications.popoutInset > 0 ? "none" : root.panels.notifications.vAnchor
        hAnchor: root.panels.notifications.hAnchor
        invertedRadius: root.fillet
        deformMatrix: root.backgrounds.notifs.deformMatrix
    }
    PanelMask {
        target: root.panels.osdWrapper
        vAnchor: root.panels.osdWrapper.vAnchor
        hAnchor: root.panels.osdWrapper.hAnchor
        offsetScale: root.panels.osd.offsetScale
        invertedRadius: root.fillet
        deformMatrix: root.backgrounds.osd.deformMatrix
    }
    PanelMask {
        target: root.panels.sessionWrapper
        vAnchor: root.panels.sessionWrapper.vAnchor
        hAnchor: root.panels.sessionWrapper.hAnchor
        offsetScale: root.panels.session.offsetScale
        invertedRadius: root.fillet
        deformMatrix: root.backgrounds.session.deformMatrix
    }
    PanelMask {
        target: root.panels.launcher
        vAnchor: root.panels.launcher.vAnchor
        hAnchor: root.panels.launcher.hAnchor
        offsetScale: root.panels.launcher.offsetScale
        invertedRadius: root.fillet
        deformMatrix: root.backgrounds.launcher.deformMatrix
    }
    PanelMask {
        target: root.panels.dashboard
        vAnchor: root.panels.dashboard.vAnchor
        hAnchor: root.panels.dashboard.hAnchor
        offsetScale: root.panels.dashboard.offsetScale
        invertedRadius: root.fillet
        deformMatrix: root.backgrounds.dash.deformMatrix
    }
    PanelMask {
        readonly property real trayInset: root.backgrounds.popout.isFloatingTray ? (root.panels.popouts.currentMargin * (root.panels.popouts.current?.scaleOffset ?? 1)) : 0
        readonly property real trayAnimScale: Math.max(0.01, 1 - root.panels.popoutsWrapper.offsetScale)
        readonly property real trayHInset: root.backgrounds.popout.isFloatingTray ? (root.panels.popoutsWrapper.isHorizontal ? trayInset / trayAnimScale : trayInset) : 0
        readonly property real trayVInset: root.backgrounds.popout.isFloatingTray ? (root.panels.popoutsWrapper.isHorizontal ? trayInset : trayInset / trayAnimScale) : 0

        target: root.panels.popoutsWrapper
        live: root.backgrounds.popout.shown
        blurOffsetTop: trayVInset - (root.backgrounds.popout.connectedToSidebar ? root.Tokens.spacing.extraLarge + 10 + root.Tokens.rounding.extraLarge : 0)
        blurOffsetBottom: trayVInset
        blurOffsetLeft: trayHInset
        blurOffsetRight: trayHInset
        tuckX: root.panels.popoutsWrapper.activePanel.position === "left" ? -root.backgrounds.popout.closeTuck : (root.panels.popoutsWrapper.activePanel.position === "right" ? root.backgrounds.popout.closeTuck : 0)
        tuckY: root.panels.popoutsWrapper.activePanel.position === "top" ? -root.backgrounds.popout.closeTuck : (root.panels.popoutsWrapper.activePanel.position === "bottom" ? root.backgrounds.popout.closeTuck : 0)
        vAnchor: root.backgrounds.popout.isFloatingTray ? "none" : root.panels.popoutsWrapper.vAnchor
        hAnchor: root.backgrounds.popout.isFloatingTray ? "none" : root.panels.popoutsWrapper.hAnchor
        offsetScale: root.panels.popoutsWrapper.offsetScale
        radius: Surface.panelRounding
        invertedRadius: root.backgrounds.popout.activePanel.isIsland ? 0 : root.Config.border.smoothing
        filletClipLeft: root.backgrounds.popout.activePanel === root.dockPanel ? root.dockPanel.x : -1e9
        filletClipRight: root.backgrounds.popout.activePanel === root.dockPanel ? root.dockPanel.x + root.dockPanel.width : 1e9
        filletClipTop: root.backgrounds.popout.activePanel === root.dockPanel ? root.dockPanel.y : -1e9
        filletClipBottom: root.backgrounds.popout.activePanel === root.dockPanel ? root.dockPanel.y + root.dockPanel.height : 1e9
        deformMatrix: root.backgrounds.popout.deformMatrix
    }
    PanelMask {
        target: root.panels.utilities
        vAnchor: root.panels.utilities.vAnchor
        hAnchor: root.panels.utilities.hAnchor
        offsetScale: root.panels.utilities.offsetScale
        invertedRadius: root.fillet
        deformMatrix: root.backgrounds.utils.deformMatrix
    }
    PanelMask {
        target: root.contextMenu.visible ? root.contextMenu.backgroundItem : null
        blurOffsetLeft: 1
        vAnchor: root.contextMenu.backgroundItem.vAnchor
        hAnchor: root.contextMenu.backgroundItem.hAnchor
        offsetScale: root.contextMenu.backgroundItem.offsetScale
        radius: Surface.panelRounding
        deformMatrix: root.backgrounds.context.deformMatrix
    }
    PanelMask {
        target: (root.visibilities.overview && !root.Config.overview.disableWallpaperBlur && root.overviewWallpaper.opacity <= 0.01 && !root.overviewWallpaper.loaded) ? root.panels.overview : null
        vAnchor: "both"
        hAnchor: "both"
    }
    PanelMask {
        target: root.contextMenu.visible && (root.contextMenu.submenuOpen || root.contextMenu.submenuPanel.hScale > 0) ? root.contextMenu.submenuPanel : null
        vAnchor: root.contextMenu.submenuPanel.vAnchor
        hAnchor: root.contextMenu.submenuPanel.hAnchor
        radius: Surface.panelRounding
        deformMatrix: root.backgrounds.contextSubmenu.deformMatrix
    }
    PanelMask {
        target: (root.panels.floatingOsd.active && root.panels.floatingOsd.contentLoader.item && root.panels.floatingOsd.contentLoader.scale > 0.001) ? root.panels.floatingOsd.panelItem : null
        vAnchor: "none"
        hAnchor: "none"
        offsetScale: root.panels.floatingOsd.offsetScale
    }

    component Corner: Region {
        width: root.cornerSize
        height: root.cornerSize
    }

    component PanelMask: BlurMask {
        contentItem: root.win.contentItem
    }
}
