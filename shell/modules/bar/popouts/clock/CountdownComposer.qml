pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

Item {
    id: root

    required property real fontScale
    property date date: new Date()
    property real reveal: Countdowns.adding ? 1 : 0

    function begin(d: date): void {
        date = d;
        nameInput.text = "";
        Countdowns.adding = true;
        focusDelay.restart();
    }

    function commit(): void {
        Countdowns.add(nameInput.text, Qt.formatDate(date, "yyyy-MM-dd"));
        cancel();
    }

    function cancel(): void {
        Countdowns.adding = false;
        nameInput.text = "";
    }

    implicitHeight: composerCard.implicitHeight * Math.max(0, reveal)
    visible: reveal > 0
    clip: true

    Behavior on reveal {
        Anim {
            type: Anim.DefaultSpatial
        }
    }

    Timer {
        id: focusDelay

        interval: 60
        onTriggered: nameInput.forceActiveFocus()
    }

    StyledRect {
        id: composerCard

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        implicitHeight: composerRow.implicitHeight + Tokens.padding.small * 2
        radius: Tokens.rounding.large
        color: Colours.palette.m3primaryContainer
        scale: 0.94 + 0.06 * Math.min(1, root.reveal)

        RowLayout {
            id: composerRow

            anchors.fill: parent
            anchors.margins: Tokens.padding.small
            spacing: Tokens.spacing.small

            DateBadge {
                fontScale: root.fontScale
                dateKey: Qt.formatDate(root.date, "yyyy-MM-dd")
                fill: Colours.palette.m3primary
                ink: Colours.palette.m3onPrimary
                showDays: false
            }

            Item {
                Layout.fillWidth: true
                implicitHeight: nameInput.implicitHeight

                TextInput {
                    id: nameInput

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    color: Colours.palette.m3onPrimaryContainer
                    selectionColor: Colours.palette.m3primary
                    selectedTextColor: Colours.palette.m3onPrimary
                    font: Tokens.font.body.builders.medium.size(Tokens.font.body.medium.pointSize * root.fontScale).weight(Font.Medium).build()
                    maximumLength: 40
                    clip: true
                    onAccepted: {
                        if (nameInput.text.trim())
                            root.commit();
                    }
                    Keys.onEscapePressed: event => {
                        root.cancel();
                        event.accepted = true;
                    }
                }

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !nameInput.text
                    text: qsTr("What's on %1?").arg(Time.locale.toString(root.date, "ddd d MMM"))
                    color: Qt.alpha(Colours.palette.m3onPrimaryContainer, 0.6)
                    font.pointSize: Tokens.font.body.medium.pointSize * root.fontScale
                }
            }

            IconButton {
                type: IconButton.Text
                isRound: true
                icon: "close"
                padding: Tokens.padding.extraSmall
                onClicked: root.cancel()
            }

            IconButton {
                type: IconButton.Filled
                isRound: true
                icon: "check"
                padding: Tokens.padding.extraSmall
                disabled: !nameInput.text.trim()
                onClicked: root.commit()
            }
        }
    }
}
