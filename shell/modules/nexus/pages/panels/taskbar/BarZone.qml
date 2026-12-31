pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import qs.components
import qs.services

// One end of the bar, or its middle: the components in it, and where to drop more.
StyledRect {
    id: root

    required property var page
    required property string zone
    required property string title
    required property ListModel model
    readonly property alias list: list

    implicitHeight: Math.max(72, list.contentHeight + Tokens.padding.medium * 2)
    color: Colours.palette.m3surfaceContainer
    radius: Tokens.rounding.large

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: Tokens.padding.small
        text: root.title
        font: Tokens.font.label.large
        color: Colours.palette.m3onSurfaceVariant
        visible: root.model.count === 0 || (root.model.count === 1 && root.model.get(0).isPlaceholder)
    }

    DropArea {
        anchors.fill: parent
        keys: ["component"]
        onEntered: drag => root.page.hoverList(root.zone, drag.source)
    }

    ListView {
        id: list

        objectName: root.zone
        anchors.fill: parent
        anchors.margins: Tokens.padding.medium
        orientation: ListView.Vertical
        spacing: Tokens.spacing.small
        model: root.model
        clip: true
        interactive: contentHeight > height
        move: Transition { Anim { properties: "y"; type: Anim.FastSpatial } }
        moveDisplaced: Transition { Anim { properties: "y"; type: Anim.FastSpatial } }
        delegate: root.page.panelDelegate
    }
}
