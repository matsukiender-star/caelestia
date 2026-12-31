pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import qs.components
import qs.services

// Chat or history: the one in use is reduced to its icon.
StyledRect {
    id: root

    property bool history

    implicitWidth: tabs.width
    implicitHeight: 32
    radius: Tokens.rounding.full
    color: Colours.tPalette.m3surfaceContainer

    StyledRect {
        readonly property Item target: root.history ? historyTab : chatTab

        x: target.x
        width: target.width
        height: parent.height
        radius: Tokens.rounding.full
        color: Colours.palette.m3primary

        Behavior on x {
            Anim {
                type: Anim.FastEffects
            }
        }
        Behavior on width {
            Anim {
                type: Anim.FastEffects
            }
        }
    }

    Row {
        id: tabs

        height: parent.height

        Tab {
            id: chatTab

            icon: "chat"
            label: qsTr("Chat")
            selected: !root.history
            onClicked: root.history = false
        }

        Tab {
            id: historyTab

            icon: "history"
            label: qsTr("History")
            selected: root.history
            onClicked: root.history = true
        }
    }

    component Tab: Item {
        id: tab

        required property string icon
        required property string label
        required property bool selected

        signal clicked

        width: tab.selected ? 40 : content.implicitWidth + Tokens.padding.medium * 2
        height: root.height

        Behavior on width {
            Anim {
                type: Anim.FastEffects
            }
        }

        StateLayer {
            radius: Tokens.rounding.full
            onClicked: tab.clicked()
        }

        Row {
            id: content

            anchors.centerIn: parent
            spacing: Tokens.spacing.small

            MaterialIcon {
                anchors.verticalCenter: parent.verticalCenter
                text: tab.icon
                color: tab.selected ? Colours.palette.m3onPrimary : Colours.palette.m3onSurfaceVariant
                font: Tokens.font.icon.small
            }

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: !tab.selected
                text: tab.label
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.small
            }
        }
    }
}
