pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.components.effects
import qs.services
import qs.modules.bar
import qs.modules.nexus.common

// A component in one of the bar's lists: drag it, fold it out if it holds others,
// or move it to and from the library.
Item {
    id: root

    required property var page

    property bool allowSublist: true

    required property int index
    required property string compId
    required property bool isPlaceholder

    readonly property var meta: root.page.metaFor(root.compId)
    readonly property bool isAvailable: (meta?.available ?? true)
    // Each list goes by the name of the zone it holds.
    readonly property string sourceList: ListView.view?.objectName || "library"
    readonly property bool isContainerRow: root.compId === "tray" || root.compId === "statusIcons"
    readonly property bool containerExpanded: root.compId === "tray" ? root.page.trayExpanded : root.page.statusExpanded
    readonly property int subCount: isContainerRow ? root.page.lists[root.compId].count : 0
    readonly property bool dragEligible: root.page.isGlobalDragging && root.page.globalDragSourceList !== root.compId && BarWidgets.isContainerAllowed(root.page.globalDragCompId)
    readonly property bool dragRejected: root.page.isGlobalDragging && isContainerRow && root.page.globalDragSourceList !== root.compId && !BarWidgets.isContainerAllowed(root.page.globalDragCompId)
    property bool rejectedMsgActive: false
    property int rejectedCount: 0
    readonly property bool showSublist: allowSublist && isContainerRow && root.sourceList !== "library" && !root.isPlaceholder && ((containerExpanded && subCount > 0 && !dragRejected) || dragEligible)
    readonly property real subListHeight: showSublist && subLoader.item ? subLoader.item.height + Tokens.spacing.small : 0
    readonly property bool isDraggingThis: activeDragArea.drag.active
    property real dragStartX: 0
    property real dragStartY: 0

    width: ListView.view ? ListView.view.width : 0
    height: (root.page.isGlobalDragging && root.page.globalDragSourceList === root.sourceList && root.page.globalDragCompId === root.compId && root.page.globalDragHoveredList !== root.sourceList) ? 0 : (50 + subListHeight)
    visible: height > 0
    z: root.isDraggingThis ? 100 : 1

    Behavior on height { Anim { type: Anim.FastSpatial } }

    Timer {
        id: rejectedTimer

        interval: 3000
        onTriggered: root.rejectedMsgActive = false
    }

    Timer {
        id: rejectedWindowTimer

        interval: 5000
        onTriggered: root.rejectedCount = 0
    }

    DropArea {
        id: rowDropArea

        function handleDrag(drag): void {
            const sourceItem = drag.source;
            if (!sourceItem) return;
            if ((root.sourceList === "tray" || root.sourceList === "statusIcons") && !BarWidgets.isContainerAllowed(sourceItem.compId)) return;

            root.page.globalDragHoveredList = root.sourceList;

            const to = root.index;
            const targetModel = root.page.getModel(root.sourceList);
            if (!targetModel) return;

            if (sourceItem.sourceList === root.sourceList) {
                const from = root.page.findItemIndex(targetModel, root.page.globalDragCompId);
                if (from === -1) return;

                const belowMiddle = drag.y > root.height / 2;
                const insertAt = to + (belowMiddle ? 1 : 0);
                let target = from < insertAt ? insertAt - 1 : insertAt;
                target = Math.max(0, Math.min(targetModel.count - 1, target));
                if (target !== from) targetModel.move(from, target, 1);
            } else {
                const phIndex = root.page.placeholderIndex(targetModel);
                if (phIndex !== -1 && to !== -1 && phIndex !== to)
                    targetModel.move(phIndex, to, 1);
            }
        }

        anchors.fill: parent
        keys: ["component"]

        onEntered: drag => {
            if (root.dragRejected && !rejectedTimer.running) {
                root.rejectedCount++;
                rejectedWindowTimer.restart();
                if (root.rejectedCount >= 3) {
                    root.rejectedCount = 0;
                    rejectedWindowTimer.stop();
                    root.rejectedMsgActive = true;
                    rejectedTimer.start();
                }
            }
            handleDrag(drag);
        }
        onPositionChanged: drag => handleDrag(drag)
    }

    Item {
        id: activeDelegate

        readonly property bool morphToLibrary: root.isDraggingThis && root.page.globalDragHoveredList === "library"

        width: root.width
        height: 50
        scale: 1.0
        Drag.active: activeDragArea.drag.active
        Drag.source: root
        Drag.hotSpot.x: width / 2
        Drag.hotSpot.y: height / 2
        Drag.keys: ["component"]
        states: State {
            when: activeDragArea.drag.active

            ParentChange {
                target: activeDelegate
                parent: root.page.flickable.contentItem
                x: root.dragStartX
                y: root.dragStartY
            }
            PropertyChanges { target: activeDelegate; scale: NexusStyle.dragScale }
        }

        Behavior on scale { Anim { type: Anim.FastSpatial } }

        ToolTip.visible: root.rejectedMsgActive
        ToolTip.text: qsTr("Non supported item")

        ConnectedRect {
            id: activeVisual

            anchors.centerIn: parent
            width: activeDelegate.morphToLibrary ? root.page.libraryCardWidth : activeDelegate.width
            height: activeDelegate.morphToLibrary ? 54 : activeDelegate.height
            radius: activeDelegate.morphToLibrary ? Tokens.rounding.large : Tokens.rounding.medium
            color: root.isPlaceholder ? "transparent" : (root.sourceList !== "library" ? Colours.palette.m3surfaceContainerHigh : Colours.palette.m3surfaceContainerLowest)
            border.width: root.isPlaceholder ? 1 : 0
            border.color: Colours.palette.m3outline
            opacity: root.isPlaceholder ? 0.2 : (root.isAvailable ? 1.0 : 0.6)

            Behavior on width { Anim { type: Anim.FastSpatial } }
            Behavior on height { Anim { type: Anim.FastSpatial } }
            Behavior on radius { Anim { type: Anim.FastSpatial } }
        }

        MouseArea {
            id: activeDragArea

            anchors.fill: parent
            hoverEnabled: true
            drag.target: activeDelegate
            drag.axis: Drag.XAndYAxis
            cursorShape: Qt.PointingHandCursor
            enabled: !root.isPlaceholder

            onPressed: {
                const start = activeDelegate.mapToItem(root.page.flickable.contentItem, 0, 0);
                root.dragStartX = start.x;
                root.dragStartY = start.y;
                root.page.globalDragStartY = start.y;
                root.page.globalDragCompId = root.compId;
                root.page.globalDragSourceList = root.sourceList;
                root.page.globalDragHoveredList = root.sourceList;
            }

            onPositionChanged: {
                if (activeDragArea.drag.active && !root.page.isGlobalDragging) {
                    root.page.isGlobalDragging = true;
                }
            }

            onReleased: root.page.finishDrag(activeDelegate)

            onCanceled: root.page.endDrag(activeDelegate)
        }

        StateLayer {
            anchors.fill: activeVisual
            radius: activeVisual.radius
            acceptedButtons: Qt.NoButton
            color: Colours.palette.m3onSurface
            opacity: activeDragArea.containsMouse && !root.isPlaceholder && !root.isDraggingThis ? 0.08 : 0

            Behavior on opacity { Anim { type: Anim.FastEffects } }
        }

        RowLayout {
            anchors.fill: activeVisual
            anchors.margins: Tokens.padding.medium
            spacing: Tokens.spacing.small
            visible: !root.isPlaceholder

            MaterialIcon {
                text: root.meta?.icon ?? "widgets"
                color: root.sourceList !== "library" ? Colours.palette.m3onSurface : Colours.palette.m3onSurfaceVariant
            }

            Text {
                Layout.fillWidth: true
                text: {
                    const base = root.meta?.name ?? root.compId;
                    if (root.isAvailable)
                        return base;
                    const reason = root.meta?.unavailableText ?? qsTr("Not detected");
                    return `${base} (${reason})`;
                }
                font: Tokens.font.body.small
                color: root.sourceList !== "library" ? Colours.palette.m3onSurface : Colours.palette.m3onSurfaceVariant
                elide: Text.ElideRight
            }

            IconButton {
                visible: root.isContainerRow && root.sourceList !== "library" && !root.isPlaceholder && root.subCount > 0
                icon: root.containerExpanded ? "expand_less" : "expand_more"
                type: IconButton.Text
                ToolTip.text: root.containerExpanded ? qsTr("Collapse items") : qsTr("Expand items")
                ToolTip.visible: hovered
                onClicked: {
                    if (root.compId === "tray")
                        root.page.trayExpanded = !root.page.trayExpanded;
                    else
                        root.page.statusExpanded = !root.page.statusExpanded;
                }
            }

            IconButton {
                visible: root.sourceList === "library"
                icon: "add"
                type: IconButton.Text
                ToolTip.text: qsTr("Add to right zone")
                ToolTip.visible: hovered
                onClicked: root.page.moveItemToZone(root.compId, "right")
            }

            IconButton {
                visible: root.sourceList !== "library"
                icon: "close"
                type: IconButton.Text
                ToolTip.text: qsTr("Disable component")
                ToolTip.visible: hovered
                onClicked: root.page.moveItemToZone(root.compId, "library")
            }

            MaterialIcon {
                text: "drag_indicator"
                color: Colours.palette.m3onSurfaceVariant
            }
        }
    }

    Loader {
        id: subLoader

        anchors.top: activeDelegate.bottom
        anchors.topMargin: Tokens.spacing.small
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: Tokens.padding.large
        active: root.showSublist
        visible: active

        sourceComponent: Component {
            StyledRect {
                readonly property string containerKey: root.compId
                readonly property var subModel: root.page.lists[containerKey]
                readonly property bool dragActive: root.page.isGlobalDragging && root.page.globalDragSourceList !== containerKey
                readonly property bool dragAllowed: dragActive && BarWidgets.isContainerAllowed(root.page.globalDragCompId)
                readonly property bool dragHovered: subDropArea.containsDrag || root.page.globalDragHoveredList === containerKey

                width: subLoader.width
                height: Math.max(56, subListView.contentHeight + Tokens.padding.small * 2)
                radius: Tokens.rounding.medium
                color: dragAllowed && dragHovered ? Qt.alpha(Colours.palette.m3primaryContainer, 0.25) : Colours.palette.m3surfaceContainerLowest
                border.width: dragAllowed ? (dragHovered ? 2 : 1) : 1
                border.color: dragAllowed ? (dragHovered ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3primary, 0.45)) : Qt.alpha(Colours.palette.m3outlineVariant, 0.25)

                Behavior on border.color { Anim { type: Anim.FastEffects } }
                Behavior on color { Anim { type: Anim.FastEffects } }

                Text {
                    anchors.centerIn: parent
                    text: containerKey === "tray" ? qsTr("Drop here for System tray") : qsTr("Drop here for Status icons")
                    font: Tokens.font.label.small
                    color: dragAllowed ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                    visible: subModel.count === 0 || (subModel.count === 1 && subModel.get(0).isPlaceholder)
                }

                DropArea {
                    id: subDropArea

                    anchors.fill: parent
                    keys: ["component"]
                    onEntered: drag => {
                        if (drag.source && BarWidgets.isContainerAllowed(drag.source.compId))
                            root.page.hoverList(containerKey, drag.source);
                    }
                }

                ListView {
                    id: subListView

                    objectName: containerKey
                    anchors.fill: parent
                    anchors.margins: Tokens.padding.small
                    orientation: ListView.Vertical
                    spacing: Tokens.spacing.small
                    model: subModel
                    clip: true
                    interactive: false
                    move: Transition { Anim { properties: "y"; type: Anim.FastSpatial } }
                    moveDisplaced: Transition { Anim { properties: "y"; type: Anim.FastSpatial } }
                    delegate: root.page.childDelegate
                }
            }
        }
    }
}
