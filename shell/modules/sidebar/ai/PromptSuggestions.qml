pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

// The suggested prompts, one per line; picking one writes it in the input.
ColumnLayout {
    id: root

    required property PromptSuggester suggester

    signal picked(text: string)

    spacing: Tokens.spacing.small
    visible: root.suggester.suggestions.length > 0

    RowLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.small

        StyledText {
            Layout.fillWidth: true
            text: qsTr("Suggestions")
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.label.small
        }

        GlyphButton {
            size: 24
            icon: "close"
            onClicked: root.suggester.clear()
        }
    }

    Repeater {
        model: root.suggester.suggestions

        StyledRect {
            id: chip

            required property string modelData

            Layout.fillWidth: true
            implicitHeight: label.implicitHeight + Tokens.padding.medium * 2
            radius: Tokens.rounding.large
            color: Colours.tPalette.m3surfaceContainerHigh

            StateLayer {
                radius: Tokens.rounding.large
                onClicked: root.picked(chip.modelData)
            }

            StyledText {
                id: label

                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                text: chip.modelData
                color: Colours.palette.m3onSurface
                font: Tokens.font.body.small
                wrapMode: Text.Wrap
            }
        }
    }
}
