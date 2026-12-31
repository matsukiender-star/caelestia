pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

StyledRect {
    id: root

    required property var page
    required property var modelData
    readonly property bool mine: modelData.kind === "countdown"
    readonly property int idx: root.page.gridIndexOf(modelData.key)
    readonly property real progress: {
        void Time.minutes;
        return root.mine ? Countdowns.progress({ date: root.modelData.key, created: root.modelData.created }) : 0;
    }

    Layout.fillWidth: true
    implicitHeight: rowContent.implicitHeight + Tokens.padding.small * 2
    radius: Tokens.rounding.large
    color: rowHover.hovered || (idx >= 0 && root.page.hovered === idx) ? Colours.tPalette.m3surfaceContainerHighest : mine ? Colours.tPalette.m3surfaceContainerHigh : "transparent"

    HoverHandler {
        id: rowHover

        onHoveredChanged: {
            if (hovered && root.idx >= 0)
                root.page.hovered = root.idx;
            else if (!hovered && root.page.hovered === root.idx)
                root.page.hovered = -1;
        }
    }

    RowLayout {
        id: rowContent

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.margins: Tokens.padding.small
        spacing: Tokens.spacing.medium

        DateBadge {
            fontScale: root.page.fontScale
            dateKey: root.modelData.key
            fill: root.mine ? Colours.palette.m3primaryContainer : Colours.palette.m3tertiaryContainer
            ink: root.mine ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onTertiaryContainer
            showDays: true
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: root.modelData.name
                color: Colours.palette.m3onSurface
                font: Tokens.font.body.builders.medium.size(Tokens.font.body.medium.pointSize * root.page.fontScale).weight(Font.Medium).build()
            }

            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: {
                    const d = new Date(root.modelData.key + "T00:00:00");
                    const when = Time.locale.toString(d, "dddd d MMMM");
                    return root.mine ? when : qsTr("%1 · Public holiday").arg(when);
                }
                color: Colours.palette.m3onSurfaceVariant
                font.pointSize: Tokens.font.body.small.pointSize * root.page.fontScale
            }

            // Progress since it was added, as a short pill.
            StyledRect {
                Layout.fillWidth: true
                Layout.topMargin: Tokens.padding.extraSmall
                visible: root.mine
                implicitHeight: 3
                radius: Tokens.rounding.full
                color: Qt.alpha(Colours.palette.m3primary, 0.18)

                StyledRect {
                    width: parent.width * root.progress
                    height: parent.height
                    radius: Tokens.rounding.full
                    color: Colours.palette.m3primary
                }
            }
        }

        IconButton {
            visible: root.mine
            opacity: rowHover.hovered ? 1 : 0
            type: IconButton.Text
            isRound: true
            icon: "close"
            padding: Tokens.padding.extraSmall
            onClicked: Countdowns.remove(root.modelData.id)

            Behavior on opacity {
                Anim {
                    type: Anim.FastEffects
                }
            }
        }
    }
}
