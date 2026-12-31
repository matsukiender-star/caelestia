import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

// An invisible strip at the edge of the bar or the dock, where windows minimise to.
PanelWindow {
    id: root

    required property string source
    required property string position
    required property bool active

    visible: root.active
    WlrLayershell.namespace: "dock"
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    color: "transparent"
    mask: Region {}
    implicitWidth: 1
    implicitHeight: 1

    anchors {
        left: root.position === "left" || root.position === "top" || root.position === "bottom"
        right: root.position === "right" || root.position === "top" || root.position === "bottom"
        top: root.position === "top" || root.position === "left" || root.position === "right"
        bottom: root.position === "bottom" || root.position === "left" || root.position === "right"
    }

    onVisibleChanged: {
        if (root.visible)
            DockManager.minimizeGeometriesDirty(root.screen.name, root.source);
    }

    Component.onCompleted: DockManager.registerMinimizeAnchor(root.screen.name, root.source, anchorItem)
    Component.onDestruction: DockManager.registerMinimizeAnchor(root.screen.name, root.source, null)

    Item {
        id: anchorItem

        anchors.fill: parent
    }
}
