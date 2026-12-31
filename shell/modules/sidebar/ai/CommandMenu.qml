pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import qs.components
import qs.services
import "claudelive.js" as Live

// The slash commands that fit what is being typed, above the input.
StyledRect {
    id: root

    required property SlashCommands commands
    required property string typed
    property bool enabledHere: true

    // What was typed when the menu was closed with Escape.
    property string dismissed
    readonly property var matches: root.enabledHere && root.typed !== root.dismissed ? Live.matching(root.commands.list, root.typed) : []
    readonly property var selected: root.matches[list.currentIndex] ?? null

    signal picked(command: var)

    function move(by: int): void {
        list.currentIndex = (list.currentIndex + by + list.count) % list.count;
    }

    onTypedChanged: {
        if (root.enabledHere && root.typed.startsWith("/"))
            root.commands.load();
        if (root.typed === "")
            root.dismissed = "";
    }
    onMatchesChanged: list.currentIndex = 0

    visible: root.matches.length > 0
    implicitHeight: Math.min(list.contentHeight, 260) + Tokens.padding.small * 2
    radius: Tokens.rounding.large
    color: Colours.tPalette.m3surfaceContainer

    ListView {
        id: list

        anchors.fill: parent
        anchors.margins: Tokens.padding.small
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.matches

        delegate: StyledRect {
            id: row

            required property var modelData
            required property int index

            width: list.width
            implicitHeight: texts.implicitHeight + Tokens.padding.small * 2
            radius: Tokens.rounding.medium
            color: ListView.isCurrentItem ? Colours.palette.m3secondaryContainer : "transparent"

            StateLayer {
                radius: row.radius
                Accessible.role: Accessible.Button
                Accessible.name: "/" + row.modelData.name
                onClicked: root.picked(row.modelData)
            }

            Column {
                id: texts

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: Tokens.padding.medium

                StyledText {
                    width: parent.width
                    text: "/" + row.modelData.name + (row.modelData.hint ? " " + row.modelData.hint : "")
                    textFormat: Text.PlainText
                    color: Colours.palette.m3onSurface
                    font: Tokens.font.label.medium
                    elide: Text.ElideRight
                }

                StyledText {
                    width: parent.width
                    visible: text !== ""
                    text: row.modelData.description.split("\n")[0]
                    textFormat: Text.PlainText
                    color: Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.label.small
                    elide: Text.ElideRight
                }
            }
        }
    }
}
