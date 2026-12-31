import QtQuick
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import "claudecode.js" as ClaudeCode

// The bubble that says what the assistant is up to while its reply is written.
Item {
    id: root

    required property ChatState chat
    required property CliRuns cli

    readonly property bool shown: root.chat.thinking || (root.chat.usesCli && root.chat.typing)
    // Only then is there anyone to animate for.
    readonly property bool animating: root.shown && root.visible
    readonly property real maxBubbleWidth: width * 0.85
    readonly property real naturalWidth: content.implicitWidth + Tokens.padding.medium * 2 + 8
    // The bubble grows with its text but does not shrink back at every change.
    property real stableWidth: 0

    onNaturalWidthChanged: {
        if (shown)
            stableWidth = Math.max(stableWidth, naturalWidth);
    }
    onShownChanged: stableWidth = shown ? naturalWidth : 0

    height: shown ? bubble.height + Tokens.spacing.medium : 0
    visible: opacity > 0
    opacity: shown ? 1 : 0

    Behavior on height {
        Anim {
            type: Anim.DefaultSpatial
        }
    }
    Behavior on opacity {
        Anim {
            type: Anim.DefaultSpatial
        }
    }

    StyledRect {
        id: bubble

        y: Tokens.spacing.medium / 2
        width: Math.min(root.maxBubbleWidth, Math.max(root.stableWidth, root.naturalWidth))
        height: content.implicitHeight + Tokens.padding.medium * 2
        radius: Tokens.rounding.large
        bottomLeftRadius: 4
        color: Colours.tPalette.m3surfaceContainer

        Column {
            id: content

            anchors.fill: parent
            anchors.margins: Tokens.padding.medium
            spacing: Tokens.spacing.small

            Row {
                spacing: Tokens.spacing.small

                LoadingIndicator {
                    visible: !root.chat.usesCli
                    width: 20
                    height: 20
                    color: Colours.palette.m3primary
                }

                StyledText {
                    id: star

                    readonly property string frames: "·✢✳✶✻✽✻✶✳✢"
                    property int frame: 0

                    visible: root.chat.usesCli
                    anchors.verticalCenter: parent.verticalCenter
                    width: 20
                    height: 20
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: frames[frame]
                    color: root.cli.currentRun?.toolRunning ? Colours.palette.m3tertiary : Colours.palette.m3primary
                    font.family: Tokens.font.body.small.family
                    font.pointSize: Tokens.font.body.small.pointSize * 1.2

                    Behavior on color {
                        CAnim {}
                    }

                    Timer {
                        interval: 120
                        repeat: true
                        running: root.chat.usesCli && root.animating
                        onTriggered: star.frame = (star.frame + 1) % star.frames.length
                    }
                }

                Item {
                    width: action.implicitWidth
                    height: action.implicitHeight

                    Behavior on width {
                        Anim {
                            type: Anim.FastSpatial
                        }
                    }

                    StyledText {
                        id: action

                        animate: true
                        text: root.chat.action
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.body.small
                    }
                }

                MaterialIcon {
                    visible: root.chat.thought !== ""
                    leftPadding: Tokens.spacing.medium
                    text: "expand_more"
                    color: Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.icon.small

                    transform: Scale {
                        origin.y: height / 2
                        yScale: root.chat.thoughtExpanded ? -1 : 1
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -10
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.chat.thoughtExpanded = !root.chat.thoughtExpanded
                    }
                }
            }

            StyledText {
                readonly property int tokens: root.cli.currentRun?.outputTokens ?? 0
                readonly property int seconds: root.cli.elapsed
                readonly property string time: seconds < 60 ? seconds + "s" : Math.floor(seconds / 60) + "m " + seconds % 60 + "s"

                visible: root.chat.usesCli && root.chat.typing
                width: Math.min(implicitWidth, root.maxBubbleWidth - Tokens.padding.medium * 2 - 8)
                leftPadding: 20 + Tokens.spacing.small
                text: time + (tokens > 0 ? " · ↓ " + ClaudeCode.formatTokens(tokens) + " tokens" : "")
                color: Colours.palette.m3outline
                font.family: Tokens.font.mono.small.family
                font.pointSize: Tokens.font.label.small.pointSize
                elide: Text.ElideRight
            }

            Item {
                width: root.chat.thoughtExpanded ? thought.width : 0
                height: root.chat.thoughtExpanded ? thought.implicitHeight : 0
                clip: true

                Behavior on height {
                    Anim {
                        type: Anim.FastSpatial
                    }
                }

                TextEdit {
                    id: thought

                    width: Math.min(implicitWidth, root.maxBubbleWidth - Tokens.padding.medium * 2)
                    textFormat: Text.MarkdownText
                    // Folded, there is no point in laying the text out at every word.
                    text: root.chat.thoughtExpanded ? root.chat.thought : ""
                    color: Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.body.small
                    wrapMode: Text.Wrap
                    readOnly: true
                    selectByMouse: true
                    selectionColor: Colours.palette.m3primary
                    selectedTextColor: Colours.palette.m3onPrimary
                }
            }
        }
    }
}
