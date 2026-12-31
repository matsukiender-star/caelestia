pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services

// The files that go with the next message.
Flow {
    id: root

    required property Attachments attachments

    spacing: Tokens.spacing.small

    Repeater {
        model: root.attachments.pending

        StyledRect {
            id: chip

            required property var modelData

            implicitWidth: Math.min(row.implicitWidth + Tokens.padding.medium * 2, root.width)
            implicitHeight: row.implicitHeight + Tokens.padding.small * 2
            radius: Tokens.rounding.full
            color: Colours.tPalette.m3secondaryContainer

            RowLayout {
                id: row

                anchors.fill: parent
                anchors.leftMargin: Tokens.padding.medium
                anchors.rightMargin: Tokens.padding.small
                spacing: Tokens.spacing.small

                MaterialIcon {
                    text: chip.modelData.isImage ? "image" : "attach_file"
                    color: Colours.palette.m3onSecondaryContainer
                    font: Tokens.font.icon.small
                }

                StyledText {
                    Layout.fillWidth: true
                    Layout.maximumWidth: 180
                    text: chip.modelData.path.replace(/^.*\//, "")
                    color: Colours.palette.m3onSecondaryContainer
                    font: Tokens.font.label.medium
                    elide: Text.ElideMiddle
                }

                GlyphButton {
                    size: 20
                    icon: "close"
                    color: Colours.palette.m3onSecondaryContainer
                    onClicked: root.attachments.remove(chip.modelData.path)
                }
            }
        }
    }
}
