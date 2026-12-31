import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import "notetext.js" as NoteText

// A note in the list: title, date and the start of its text. Its corners round up
// while it is hovered or selected, as expressive lists do.
StyledRect {
    id: root

    required property NoteStore store
    required property int modelData
    required property int index
    // The corner radius that follows the pane around the list.
    required property real groupRadius

    readonly property var note: root.store.notes[root.modelData] ?? {}
    readonly property var words: root.store.queryWords
    readonly property bool searching: root.words.length > 0
    readonly property string title: root.note.title || qsTr("Untitled")
    readonly property bool selected: root.modelData === root.store.selectedIndex
    readonly property bool first: root.index === 0
    readonly property bool last: root.index === root.store.visibleIdx.length - 1
    readonly property bool active: itemArea.containsMouse || deleteArea.containsMouse
    readonly property string tone: note.colour || ""
    readonly property color fg: selected ? (tone ? NoteTones.onContainer(tone) : Colours.palette.m3onSecondaryContainer) : Colours.palette.m3onSurface
    readonly property color fgVariant: selected ? fg : Colours.palette.m3onSurfaceVariant

    // Expressive list shapes: extra small at rest, medium on hover,
    // large when pressed or selected.
    readonly property real shapeRadius: selected || itemArea.pressed ? Tokens.rounding.large : active ? Tokens.rounding.medium : Tokens.rounding.extraSmall
    readonly property real outerRadius: selected ? shapeRadius : Math.max(shapeRadius, groupRadius)

    Layout.fillWidth: true
    implicitHeight: itemCol.implicitHeight + Tokens.padding.medium * 2

    topLeftRadius: first ? outerRadius : shapeRadius
    topRightRadius: first ? outerRadius : shapeRadius
    bottomLeftRadius: last ? outerRadius : shapeRadius
    bottomRightRadius: last ? outerRadius : shapeRadius

    color: {
        const base = selected ? Colours.palette.m3secondaryContainer : active ? Colours.tPalette.m3surfaceContainerHighest : Colours.tPalette.m3surfaceContainerHigh;
        if (!tone)
            return base;
        return selected ? NoteTones.container(tone) : Qt.tint(base, Qt.alpha(NoteTones.container(tone), active ? 0.6 : 0.45));
    }
    scale: itemArea.pressed ? 0.97 : 1

    Behavior on color {
        CAnim {}
    }

    Behavior on topLeftRadius {
        Anim {
            type: Anim.FastSpatial
        }
    }

    Behavior on topRightRadius {
        Anim {
            type: Anim.FastSpatial
        }
    }

    Behavior on bottomLeftRadius {
        Anim {
            type: Anim.FastSpatial
        }
    }

    Behavior on bottomRightRadius {
        Anim {
            type: Anim.FastSpatial
        }
    }

    Behavior on scale {
        Anim {
            type: Anim.FastSpatial
        }
    }

    ColumnLayout {
        id: itemCol

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Tokens.padding.large
        anchors.rightMargin: Tokens.padding.medium
        spacing: Tokens.spacing.extraSmall

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            MaterialIcon {
                visible: root.note.pinned === true
                text: "push_pin"
                fill: 1
                fontStyle: Tokens.font.icon.small
                color: root.selected ? root.fg : Colours.palette.m3primary
            }

            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                textFormat: root.searching ? Text.StyledText : Text.PlainText
                text: root.searching ? NoteText.mark(root.title, root.words) : root.title
                font: Tokens.font.body.builders.large.weight(root.selected ? Font.DemiBold : Font.Normal).build()
                color: root.fg
            }

            Item {
                implicitWidth: Math.max(stamp.implicitWidth, deleteIcon.implicitWidth)
                implicitHeight: Math.max(stamp.implicitHeight, deleteIcon.implicitHeight)

                StyledText {
                    id: stamp

                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: NoteTones.stamp(root.note.updated ?? 0)
                    font: Tokens.font.label.medium
                    color: Colours.palette.m3onSurfaceVariant
                    opacity: root.active || root.selected ? 0 : 1

                    Behavior on opacity {
                        Anim {
                            type: Anim.FastEffects
                        }
                    }
                }

                MaterialIcon {
                    id: deleteIcon

                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: root.active || root.selected ? 1 : 0
                    scale: opacity === 1 ? 1 : 0.6
                    text: "close"
                    fontStyle: Tokens.font.icon.medium
                    color: deleteArea.containsMouse ? Colours.palette.m3error : root.fgVariant

                    Behavior on opacity {
                        Anim {
                            type: Anim.FastEffects
                        }
                    }

                    Behavior on scale {
                        Anim {
                            type: Anim.FastSpatial
                        }
                    }

                    Behavior on color {
                        CAnim {}
                    }

                    CustomMouseArea {
                        id: deleteArea

                        anchors.fill: parent
                        anchors.margins: -Tokens.padding.small
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.store.remove(root.modelData)
                    }
                }
            }
        }

        StyledText {
            Layout.fillWidth: true
            elide: Text.ElideRight
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            textFormat: root.searching ? Text.StyledText : Text.PlainText
            text: {
                if (!root.searching)
                    return NoteText.snippet(root.note.body ?? "") || qsTr("No additional text");
                const t = NoteText.searchSnippet(root.note.body ?? "", root.words);
                return t ? NoteText.mark(t, root.words) : qsTr("No additional text");
            }
            font: Tokens.font.body.small
            color: root.fgVariant
        }
    }

    CustomMouseArea {
        id: itemArea

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        z: -1
        onClicked: root.store.selectedIndex = root.modelData
    }
}
