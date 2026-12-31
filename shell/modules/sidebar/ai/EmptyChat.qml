import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import qs.components
import qs.components.effects
import qs.services

// What a chat without messages shows.
ColumnLayout {
    id: root

    required property bool shown
    required property real maxWidth

    readonly property var greetings: ["Ask away, %1!", "How can I help you today, %1?", "What's on your mind, %1?", "Ready when you are, %1!", "Let's get started, %1.", "What shall we explore today, %1?", "I'm all ears, %1!"]
    property string greeting

    Component.onCompleted: {
        const user = Quickshell.env("USER") || "user";
        root.greeting = root.greetings[Math.floor(Math.random() * root.greetings.length)].replace("%1", user.charAt(0).toUpperCase() + user.slice(1));
    }

    spacing: Tokens.spacing.large
    opacity: root.shown ? 1 : 0
    visible: opacity > 0

    Behavior on opacity {
        Anim {
            type: Anim.DefaultEffects
        }
    }

    Item {
        Layout.alignment: Qt.AlignHCenter
        implicitWidth: 72
        implicitHeight: 72

        Logo {
            id: logo

            anchors.fill: parent
            visible: false
        }

        MultiEffect {
            anchors.fill: parent
            source: logo
            colorization: 1
            colorizationColor: Colours.palette.m3primary
        }
    }

    StyledText {
        Layout.alignment: Qt.AlignHCenter
        Layout.maximumWidth: root.maxWidth
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        text: root.greeting
        color: Colours.palette.m3onSurfaceVariant
        font: Tokens.font.title.medium
    }
}
