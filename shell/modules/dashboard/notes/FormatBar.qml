pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import qs.components
import qs.services

// The markdown buttons over the editor.
StyledRect {
    id: root

    required property LiveEdit editor

    readonly property var actions: [
        ["format_bold", () => root.editor.mdFormat("bold")],
        ["format_italic", () => root.editor.mdFormat("italic")],
        ["format_strikethrough", () => root.editor.mdFormat("strike")],
        ["code", () => root.editor.mdFormat("code")],
        ["title", () => root.editor.mdHeading()],
        ["format_list_bulleted", () => root.editor.mdLines("bullet")],
        ["format_list_numbered", () => root.editor.mdLines("numbered")],
        ["checklist", () => root.editor.mdLines("task")],
        ["format_quote", () => root.editor.mdLines("quote")],
        ["link", () => root.editor.mdLink()]
    ]

    implicitWidth: row.implicitWidth + Tokens.padding.small * 2
    implicitHeight: row.implicitHeight + Tokens.padding.extraSmall * 2
    radius: Tokens.rounding.full
    color: Colours.tPalette.m3surfaceContainer

    Row {
        id: row

        anchors.centerIn: parent

        Repeater {
            model: root.actions

            Item {
                id: button

                required property var modelData

                implicitWidth: 36
                implicitHeight: 36

                StateLayer {
                    id: layer

                    // Squares up a little while pressed.
                    radius: pressed ? Tokens.rounding.small : button.height / 2
                    color: Colours.palette.m3onSurface
                    onClicked: button.modelData[1]()

                    Behavior on radius {
                        Anim {
                            type: Anim.FastSpatial
                        }
                    }
                }

                MaterialIcon {
                    anchors.centerIn: parent
                    text: button.modelData[0]
                    color: layer.containsMouse ? Colours.palette.m3onSurface : Colours.palette.m3onSurfaceVariant
                    fontStyle: Tokens.font.icon.medium
                }
            }
        }
    }
}
