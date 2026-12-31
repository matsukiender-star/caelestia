pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import "notefiles.js" as NoteFiles

// When the note was edited, its colour and its pin.
RowLayout {
    id: root

    required property NoteStore store

    readonly property var note: root.store.selected
    property bool picking: false

    spacing: Tokens.spacing.extraSmall

    StyledText {
        Layout.fillWidth: true
        elide: Text.ElideRight
        text: root.note ? qsTr("Edited %1").arg(NoteTones.stamp(root.note.updated)) : ""
        font: Tokens.font.label.builders.large.weight(Font.Bold).capitalisation(Font.AllUppercase).letterSpacing(1).build()
        color: Colours.palette.m3tertiary
    }

    Row {
        spacing: Tokens.spacing.extraSmall
        visible: opacity > 0
        opacity: root.picking ? 1 : 0
        scale: root.picking ? 1 : 0.8
        transformOrigin: Item.Right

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

        Repeater {
            model: NoteFiles.colours

            delegate: Item {
                id: swatch

                required property string modelData
                readonly property bool current: root.note?.colour === modelData

                implicitWidth: 28
                implicitHeight: 28

                StyledRect {
                    anchors.centerIn: parent
                    width: swatchArea.containsMouse ? 26 : 22
                    height: width
                    radius: swatch.current ? Tokens.rounding.small : width / 2
                    color: NoteTones.accent(swatch.modelData)
                    border.width: swatch.modelData && !swatch.current ? 0 : 2
                    border.color: swatch.current ? Colours.palette.m3onSurface : Colours.palette.m3outline

                    Behavior on width {
                        Anim {
                            type: Anim.FastSpatial
                        }
                    }

                    Behavior on radius {
                        Anim {
                            type: Anim.FastSpatial
                        }
                    }

                    MaterialIcon {
                        anchors.centerIn: parent
                        visible: swatch.modelData === ""
                        text: "format_color_reset"
                        fontStyle: Tokens.font.icon.small
                        color: Colours.palette.m3onSurfaceVariant
                    }
                }

                CustomMouseArea {
                    id: swatchArea

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.store.edit({
                            colour: swatch.modelData
                        });
                        root.picking = false;
                    }
                }
            }
        }
    }

    ToggleIcon {
        icon: "palette"
        on: root.picking
        onClicked: root.picking = !root.picking
    }

    ToggleIcon {
        icon: "push_pin"
        on: root.note?.pinned ?? false
        onClicked: root.store.edit({
            pinned: !on
        })
    }
}
