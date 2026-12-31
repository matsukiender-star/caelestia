pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Caelestia.Config
import Caelestia.Port
import qs.components
import qs.components.images
import qs.services

StyledRect {
    id: root

    required property var grid
    required property int wsId
    // Whether this card is on the page being shown, or next to it.
    required property bool current
    required property bool near
    required property var slot
    required property var modelData
    required property int index
    readonly property string clientAddress: root.modelData.address
    readonly property real windowAspect: {
        const w = root.modelData.width;
        const h = root.modelData.height;
        return (w > 0 && h > 0) ? (w / h) : (16.0 / 10.0);
    }
    readonly property bool isSelected: current && index === root.grid.selectedIndex && !root.grid.activeInfoClient
    readonly property bool showCaption: height > 96 && (hover.hovered || isSelected)

    property bool closing: false
    // A grab URL is temporary. Keep the result while details are open,
    // even if closing Overview unloads the Image that displays it.
    property var infoScreenshot: null
    readonly property bool showingInfo: root.grid.activeInfoClient?.address === clientAddress
    property real dropTargetScale: 0
    readonly property bool morphed: dragHandler.active && root.dropTargetScale > 0

    function publishDrag(): void {
        if (!dragHandler.active)
            return;
        const p = dragHandler.centroid.scenePosition;
        Visibilities.setDrag(root.clientAddress, root.grid.screen.x + p.x, root.grid.screen.y + p.y, root.width, root.height, root.grid.screen.name);
    }

    x: dragHandler.active ? x : slot.x
    y: dragHandler.active ? y : slot.y
    width: slot.width
    height: slot.height
    color: root.morphed ? "transparent" : Colours.palette.m3surfaceContainer
    radius: Tokens.rounding.large
    scale: {
        if (closing)
            return 0;
        if (dragHandler.active && root.dropTargetScale > 0)
            return root.dropTargetScale;
        return root.isSelected && !dragHandler.active ? root.grid.hoverScale : 1;
    }
    // Once the drag is over another screen that screen
    // draws it, and the half still poking out here would
    // otherwise sit there as a stream-less icon.
    opacity: closing || Visibilities.streamClaim === root.clientAddress ? 0 : 1
    border.width: root.isSelected && !root.morphed ? 2 : 0
    border.color: Colours.palette.m3primary

    onShowingInfoChanged: {
        if (!showingInfo)
            infoScreenshot = null;
    }
    onXChanged: root.publishDrag()
    onYChanged: root.publishDrag()

    Component.onCompleted: {
        root.grid.cardItems = [...root.grid.cardItems, root];
        const win = root.modelData;
        if (win && !DesktopEntries.heuristicLookup(win.iconName || win.class || ""))
            WinIcons.request(win.class, win.title, win.pid ?? 0, win.address ? String(win.address) : "");
    }
    Component.onDestruction: {
        root.grid.cardItems = root.grid.cardItems.filter(x => x !== root);
    }
    states: [
        State {
            when: dragHandler.active

            ParentChange {
                target: root
                parent: root.grid
            }
            PropertyChanges {
                target: root
                opacity: Visibilities.streamClaim === root.clientAddress ? 0 : 0.8
            }
        }
    ]

    DragHandler {
        id: dragHandler

        onActiveChanged: {
            root.grid.isDragging = active;
            if (!active) {
                const dropWsId = Visibilities.dragTargetWorkspace;
                root.dropTargetScale = 0;
                Visibilities.clearDrag();
                root.grid.followPage();

                const target = Visibilities.screenAtGlobal(Visibilities.dragX, Visibilities.dragY);
                if (target && target.name !== root.grid.screen.name) {
                    const addr = root.clientAddress;
                    root.Drag.cancel();
                    root.visible = false;
                    Qt.callLater(() => Visibilities.moveWindowToScreen(addr, target.name, dropWsId));
                    return;
                }

                let dropAction = root.Drag.drop();
                if (dropAction !== Qt.IgnoreAction) {
                    return;
                }

                const targetWsId = root.grid.pageWorkspace();
                if (targetWsId !== root.wsId) {
                    root.visible = false;
                    const addr = root.clientAddress;
                    Qt.callLater(() => {
                        DesktopPort.windows.setWindowDesktop(addr, targetWsId);
                    });
                }
            }
        }
    }
    Behavior on scale {
        Anim {
            type: dragHandler.active ? Anim.SlowSpatial : Anim.DefaultSpatial
        }
    }
    Behavior on opacity {
        enabled: Visibilities.streamClaim !== root.clientAddress

        Anim {
            type: Anim.DefaultEffects
            // Closing fades the card out first, then asks the window to close.
            onRunningChanged: {
                if (!running && root.closing)
                    DesktopPort.windows.closeWindow(root.modelData.address);
            }
        }
    }
    Behavior on x {
        enabled: !dragHandler.active && root.grid.opacity > 0.5

        Anim { type: Anim.FastSpatial }
    }
    Behavior on y {
        enabled: !dragHandler.active && root.grid.opacity > 0.5

        Anim { type: Anim.FastSpatial }
    }
    HoverHandler {
        id: hover

        onHoveredChanged: {
            if (root.current) {
                if (hovered) {
                    root.grid.selectedIndex = root.index;
                } else if (root.grid.selectedIndex === root.index) {
                    root.grid.selectedIndex = -1;
                }
            }
        }
    }

    CachingIconImage {
        anchors.centerIn: parent
        implicitSize: Math.round(Math.min(root.width, root.height) * 0.62)
        opacity: root.morphed ? 1 : 0
        source: WinIcons.sourceForClient(root.modelData)
        visible: opacity > 0.01
        z: 10

        Behavior on opacity {
            Anim {
                type: Anim.SlowEffects
            }
        }
    }

    Item {
        id: cardLayout

        anchors.fill: parent
        anchors.margins: Tokens.padding.small
        opacity: root.morphed ? 0 : 1
        visible: opacity > 0.01

        Behavior on opacity {
            Anim {
                type: Anim.SlowEffects
            }
        }

        Loader {
            id: thumb

            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: parent.height - (caption.opacity * (caption.implicitHeight + Tokens.padding.extraSmall * 2))
            // Keep card geometry warm without retaining the last frame
            // or its clipping texture after the grid fades out.
            active: root.grid.opacity > 0
            sourceComponent: StyledClippingRect {
                color: Colours.tPalette.m3surfaceContainerHighest
                radius: Tokens.rounding.medium

                WindowPreview {
                    active: root.grid.opacity > 0
                        && (dragHandler.active || root.near)
                        && !root.showingInfo
                        && Visibilities.streamClaim !== root.clientAddress
                    address: root.modelData.address ?? ""
                    width: {
                        const wAspect = root.windowAspect;
                        const containerAspect = thumb.width / Math.max(1, thumb.height);
                        return (wAspect > containerAspect) ? thumb.height * wAspect : thumb.width;
                    }
                    height: {
                        const wAspect = root.windowAspect;
                        const containerAspect = thumb.width / Math.max(1, thumb.height);
                        return (wAspect > containerAspect) ? thumb.height : thumb.width / wAspect;
                    }
                    anchors.centerIn: parent
                    fallbackIcon: WinIcons.sourceForClient(root.modelData)
                    sourceAspect: root.windowAspect
                }

                Image {
                    anchors.fill: parent
                    source: root.infoScreenshot?.url ?? ""
                    visible: root.showingInfo && root.infoScreenshot !== null
                    fillMode: Image.PreserveAspectCrop
                }
            }
        }
        RowLayout {
            id: caption

            spacing: Tokens.spacing.small
            opacity: root.showCaption ? 1 : 0
            visible: opacity > 0.01
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: Tokens.padding.extraSmall
            anchors.rightMargin: Tokens.padding.extraSmall
            anchors.bottomMargin: Tokens.padding.extraSmall

            Behavior on opacity { Anim {} }

            IconImage {
                implicitSize: Math.round(titleText.implicitHeight * 1.1)
                asynchronous: true
                source: WinIcons.sourceForClient(root.modelData)
            }
            StyledText {
                id: titleText

                text: root.modelData.title || root.modelData.class || ""
                color: Colours.palette.m3primary
                font: Tokens.font.body.small
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }
    }

    StateLayer {
        anchors.fill: parent
        radius: Tokens.rounding.large
        stateOpacity: containsMouse || manualHoverOverride ? 0.02 : 0
        onClicked: {
            if (root.modelData.address) {
                DesktopPort.windows.focusWindow(root.modelData.address);
                DesktopPort.workspaces.switchTo(root.wsId, root.grid.screen.name);
            }
            Visibilities.setOverview(false);
        }
    }

    RowLayout {
        anchors.top: cardLayout.top
        anchors.right: cardLayout.right
        anchors.margins: Tokens.padding.small
        spacing: Tokens.spacing.small
        opacity: hover.hovered && !dragHandler.active ? 1 : 0
        visible: opacity > 0.01

        Behavior on opacity { Anim {} }
        StyledRect {
            implicitWidth: infoIcon.implicitHeight + Tokens.padding.small * 2
            implicitHeight: infoIcon.implicitHeight + Tokens.padding.small * 2
            radius: Tokens.rounding.small
            color: Colours.palette.m3secondaryContainer

            StateLayer {
                anchors.fill: parent
                radius: Tokens.rounding.small

                onClicked: {
                    thumb.grabToImage(function(result) {
                        if (!result)
                            return;
                        root.infoScreenshot = result;
                        root.grid.requestWindowInfo(root.modelData);
                    });
                }
            }
            MaterialIcon {
                id: infoIcon

                anchors.centerIn: parent
                text: "chevron_right"
                color: Colours.palette.m3onSecondaryContainer
                fontStyle.pointSize: Tokens.font.body.medium.pointSize
            }
        }
        StyledRect {
            implicitWidth: closeIcon.implicitHeight + Tokens.padding.small * 2
            implicitHeight: closeIcon.implicitHeight + Tokens.padding.small * 2
            radius: Tokens.rounding.small
            color: Colours.palette.m3errorContainer

            StateLayer {
                anchors.fill: parent
                radius: Tokens.rounding.small
                onClicked: {
                    if (root.modelData.address) {
                        root.closing = true;
                        root.grid.closingWindows = root.grid.closingWindows.concat([root.modelData.address]);
                    }
                }
            }
            MaterialIcon {
                id: closeIcon

                anchors.centerIn: parent
                text: "close"
                color: Colours.palette.m3onErrorContainer
                fontStyle.pointSize: Tokens.font.body.medium.pointSize
            }
        }
    }

    Drag.active: dragHandler.active
    Drag.source: root
    Drag.hotSpot: dragHandler.centroid.position
}
