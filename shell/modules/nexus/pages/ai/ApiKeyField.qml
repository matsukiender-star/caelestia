pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common

ColumnLayout {
    id: root

    required property ApiKeys keys
    required property string provider
    required property string envName

    Layout.fillWidth: true
    spacing: Tokens.spacing.small

    ConnectedRect {
        Layout.fillWidth: true
        first: true
        last: true
        implicitHeight: keyRow.implicitHeight + Tokens.padding.medium * 2

        RowLayout {
            id: keyRow

            anchors.fill: parent
            anchors.margins: Tokens.padding.medium
            anchors.leftMargin: Tokens.padding.largeIncreased
            anchors.rightMargin: Tokens.padding.largeIncreased
            spacing: Tokens.spacing.medium

            StyledText {
                text: qsTr("API key")
                font: Tokens.font.body.small
                color: Colours.palette.m3onSurface
            }
            StyledTextField {
                id: keyInput

                type: StyledTextField.Boxed

                Layout.fillWidth: true
                horizontalAlignment: TextInput.AlignLeft
                text: root.keys.apiKeyFor(root.provider)
                onEditingFinished: root.keys.storeApiKey(root.provider, text)
            }
        }
    }

    StyledText {
        Layout.fillWidth: true
        Layout.leftMargin: Tokens.padding.largeIncreased
        text: qsTr("Stored in your session keyring. The %1 environment variable overrides it.").arg(root.envName)
        color: Colours.palette.m3onSurfaceVariant
        font: NexusStyle.secondaryFont
        wrapMode: Text.Wrap
    }

    Connections {
        function onKeyringRevisionChanged(): void {
            keyInput.text = root.keys.apiKeyFor(root.provider);
        }

        target: root.keys
    }
}
