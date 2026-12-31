import QtQuick
import QtQuick.Controls
import Caelestia.Config
import qs.components
import qs.services
import qs.modules.bar

// While a panel holds the attention, losing the keyboard to another window closes it.
// Also dims the screen behind the session menu and detached popouts.
StyledRect {
    id: root

    required property var win
    required property BarWrapper bar
    required property Panels panels
    required property DrawerVisibilities visibilities

    readonly property bool active: (visibilities.launcher && Config.launcher.enabled) || (visibilities.session && Config.session.enabled) || (visibilities.sidebar && Config.sidebar.enabled) || (!Config.dashboard.showOnHover && visibilities.dashboard && Config.dashboard.enabled) || (!Config.utilities.showOnHover && visibilities.utilities && Config.utilities.enabled) || (TrayRegistry.isTrayPopout(panels.popouts.currentName) && (panels.popouts.current as StackView)?.depth > 1)
    // A dialog of ours takes the keyboard without that being a loss.
    readonly property bool watching: (active || panels.popouts.isDetached) && Visibilities.openDialogs === 0
    readonly property bool focused: win.active || win.activeFocusItem !== null
    // Whether the panel got the keyboard since it opened: it cannot lose it before.
    property bool hadFocus: false

    function clear(forceSidebar = false): void {
        visibilities.launcher = false;
        visibilities.session = false;

        if (forceSidebar)
            GlobalConfig.sidebar.pinned = false;
        if (forceSidebar || !Visibilities.sidebarPinned)
            visibilities.sidebar = false;
        visibilities.dashboard = false;
        visibilities.utilities = false;
        Visibilities.setOverview(false);
        Visibilities.closeContextPopouts();
        panels.popouts.close();
        bar.closeTray();
    }

    onWatchingChanged: hadFocus = watching && focused
    onFocusedChanged: {
        if (focused && watching)
            hadFocus = true;
        else if (hadFocus)
            lostTimer.restart();
    }

    anchors.fill: parent
    opacity: (visibilities.session && Config.session.enabled) || panels.popouts.detachedMode !== "" ? 0.5 : 0
    color: Colours.palette.m3scrim

    // Focus blinks when it moves between two of our own surfaces.
    Timer {
        id: lostTimer

        interval: 100
        onTriggered: {
            if (root.focused || !root.hadFocus)
                return;
            root.hadFocus = false;
            root.clear();
        }
    }
    Behavior on opacity {
        Anim {
            type: Anim.SlowEffects
        }
    }
}
