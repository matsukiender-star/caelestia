pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

StyledRect {
    id: root

    required property var menu
    // What it hangs from, and the card it is drawn in.
    required property Item button
    required property Item card

    readonly property real entryHeight: Math.round(32 * root.menu.scaleOffset)
    readonly property real entrySpacing: Tokens.spacing.extraSmall * root.menu.scaleOffset
    readonly property int maxVisibleEntries: 3
    readonly property int entryCount: root.menu.workspacesList.length
    readonly property int visibleEntries: Math.min(entryCount, maxVisibleEntries)
    readonly property real visibleListHeight: entryCount > 0 ? (visibleEntries * entryHeight + (visibleEntries - 1) * entrySpacing) : 0

    visible: root.menu.wsMenuOpen
    z: 999
    x: {
        watcher.transform;
        const pt = root.button.mapToItem(root.card, root.button.width, 0);
        return Math.max(0, (pt ? pt.x : 0) - width);
    }
    y: {
        watcher.transform;
        const pt = root.button.mapToItem(root.card, 0, root.button.height);
        return (pt ? pt.y : 0) + Tokens.spacing.extraSmall * root.menu.scaleOffset;
    }
    implicitWidth: Math.max(
        160 * root.menu.scaleOffset,
        root.button.implicitWidth + 36 * root.menu.scaleOffset
    )
    implicitHeight: visibleListHeight + Tokens.padding.small * 2 * root.menu.scaleOffset
    radius: Tokens.rounding.medium * root.menu.scaleOffset
    color: Colours.tPalette.m3surfaceContainerHighest
    border.color: Colours.palette.m3outlineVariant
    border.width: 1

    TransformWatcher {
        id: watcher

        a: root.card
        b: root.button
    }

    Connections {
        function onWsMenuOpenChanged(): void {
            if (root.menu.wsMenuOpen && root.entryCount > root.maxVisibleEntries) {
                Qt.callLater(() => {
                    const list = root.menu.workspacesList || [];
                    const idx = list.findIndex((w, i) => (w.index ?? (i + 1)) === root.menu.currentWsId);
                    if (idx > 0) {
                        const targetY = Math.max(0, Math.min(
                            wsFlickable.contentHeight - wsFlickable.height,
                            idx * (root.entryHeight + root.entrySpacing)
                        ));
                        wsFlickable.contentY = targetY;
                    } else {
                        wsFlickable.contentY = 0;
                    }
                });
            }
        }

        target: root.menu
    }

    Flickable {
        id: wsFlickable

        anchors.fill: parent
        anchors.margins: Tokens.padding.small * root.menu.scaleOffset
        contentWidth: width
        contentHeight: wsItemsCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        WheelHandler {
            acceptedModifiers: Qt.NoModifier
            onWheel: event => {
                if (wsFlickable.contentHeight > wsFlickable.height) {
                    wsFlickable.contentY = Math.max(0, Math.min(wsFlickable.contentHeight - wsFlickable.height, wsFlickable.contentY - event.angleDelta.y));
                }
            }
        }

        ScrollBar.vertical: StyledScrollBar {
            flickable: wsFlickable
        }

        Column {
            id: wsItemsCol

            width: wsFlickable.width - (root.entryCount > root.maxVisibleEntries ? (Tokens.padding.small * root.menu.scaleOffset) : 0)
            spacing: root.entrySpacing

            Repeater {
                model: root.menu.workspacesList

                StyledRect {
                    id: wsItemPill

                    required property var modelData
                    required property int index

                    readonly property int wsId: modelData.index ?? (index + 1)
                    readonly property bool isSelected: root.menu.currentWsId === wsId

                    width: parent.width
                    height: root.entryHeight
                    implicitHeight: root.entryHeight
                    radius: Tokens.rounding.full
                    color: isSelected ? Colours.palette.m3primary : Colours.tPalette.m3surfaceContainerHigh

                    RowLayout {
                        id: wsItemContent

                        anchors.fill: parent
                        anchors.leftMargin: Tokens.padding.medium * root.menu.scaleOffset
                        anchors.rightMargin: Tokens.padding.medium * root.menu.scaleOffset
                        spacing: Tokens.spacing.extraSmall * root.menu.scaleOffset

                        StyledText {
                            id: wsItemText

                            Layout.alignment: Qt.AlignVCenter
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: root.menu.workspaceName(wsItemPill.modelData, wsItemPill.wsId)
                            font: Tokens.font.label.builders.small.size(Tokens.font.label.small.pointSize * root.menu.fontScale).build()
                            color: wsItemPill.isSelected ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                        }

                        MaterialIcon {
                            visible: wsItemPill.isSelected
                            Layout.alignment: Qt.AlignVCenter
                            text: "check"
                            fontStyle: Tokens.font.icon.builders.small.size(14 * root.menu.scaleOffset).build()
                            color: Colours.palette.m3onPrimary
                        }
                    }

                    StateLayer {
                        anchors.fill: parent
                        radius: wsItemPill.radius
                        onClicked: root.menu.selectWorkspace(wsItemPill.wsId)
                    }
                }
            }
        }
    }
}
