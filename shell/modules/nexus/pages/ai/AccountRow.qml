pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common

ConnectedRect {
    id: root

    required property ClaudeAccounts accounts
    required property var modelData
    required property int index

    readonly property bool isActive: (GlobalConfig.ai.activeClaudeAccount || "") === modelData.id
    readonly property bool isDefault: modelData.id === ""

    Layout.fillWidth: true
    first: index === 0
    implicitHeight: accRow.implicitHeight + Tokens.padding.medium * 2

    StateLayer {
        onClicked: GlobalConfig.ai.activeClaudeAccount = root.modelData.id
    }

    RowLayout {
        id: accRow

        anchors.fill: parent
        anchors.margins: Tokens.padding.medium
        anchors.leftMargin: Tokens.padding.largeIncreased
        anchors.rightMargin: Tokens.padding.largeIncreased
        spacing: Tokens.spacing.medium

        MaterialIcon {
            text: root.isActive ? "check_circle" : "person"
            color: Colours.palette.m3onSurfaceVariant
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            StyledText {
                Layout.fillWidth: true
                text: root.accounts.names[root.modelData.id] || root.modelData.name
                font: Tokens.font.body.small
                elide: Text.ElideRight
            }
            StyledText {
                Layout.fillWidth: true
                text: root.isActive ? qsTr("Active") : qsTr("Tap to select")
                color: Colours.palette.m3onSurfaceVariant
                font: NexusStyle.secondaryFont
                elide: Text.ElideRight
            }
        }

        MaterialIcon {
            text: root.isDefault ? "logout" : "delete"
            color: delMouse.containsMouse ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant

            MouseArea {
                id: delMouse

                anchors.fill: parent
                anchors.margins: -8
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.isDefault ? root.accounts.logoutDefault() : root.accounts.removeAccount(root.modelData.id)
            }

            Behavior on color {
                CAnim {}
            }
        }
    }
}
