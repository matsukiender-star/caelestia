pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services

StyledRect {
    id: root

    required property var page

    readonly property real pad: Tokens.padding.extraSmall
    readonly property real gap: Tokens.spacing.extraSmall

    function edge(trailing: bool): real {
        void tabRepeater.count;
        let x = pad;
        for (let i = 0; i < root.page.page; i++)
            x += (tabRepeater.itemAt(i)?.compactWidth ?? 0) + gap;
        return trailing ? x + (tabRepeater.itemAt(root.page.page)?.expandedWidth ?? 0) : x;
    }

    implicitWidth: tabRow.implicitWidth + pad * 2
    implicitHeight: tabRow.implicitHeight + pad * 2
    radius: Tokens.rounding.full
    color: Colours.tPalette.m3surfaceContainerHigh

    StyledRect {
        id: indicator

        property real leadingEdge: root.edge(false)
        property real trailingEdge: root.edge(true)

        x: leadingEdge
        y: root.pad
        width: trailingEdge - leadingEdge
        height: tabRow.height
        radius: Tokens.rounding.full
        color: Colours.palette.m3secondaryContainer

        Behavior on leadingEdge {
            Anim {
                type: root.page.direction > 0 ? Anim.DefaultSpatial : Anim.FastSpatial
            }
        }

        Behavior on trailingEdge {
            Anim {
                type: root.page.direction > 0 ? Anim.FastSpatial : Anim.DefaultSpatial
            }
        }
    }

    RowLayout {
        id: tabRow

        anchors.fill: parent
        anchors.margins: root.pad
        spacing: root.gap

        Repeater {
            id: tabRepeater

            model: root.page.tabs

            Item {
                id: tab

                required property var modelData
                required property int index
                readonly property bool selected: root.page.page === index
                readonly property bool busy: (index === 1 && (Chrono.timerRunning || Chrono.timerFinished || Chrono.pomoActive)) || (index === 2 && Chrono.swRunning)

                readonly property real hPad: Tokens.padding.large
                readonly property real nudge: Tokens.padding.medium
                readonly property real compactWidth: tabIcon.implicitWidth + hPad * 2
                readonly property real expandedWidth: compactWidth + Tokens.spacing.small + labelMetrics.advanceWidth
                property real reveal: selected ? 1 : 0

                implicitWidth: compactWidth + (expandedWidth - compactWidth) * Math.max(0, reveal)
                implicitHeight: tabIcon.implicitHeight + Tokens.padding.medium * 2
                clip: true

                onSelectedChanged: {
                    if (selected)
                        iconPop.restart();
                }

                Behavior on reveal {
                    Anim {
                        type: Anim.DefaultSpatial
                    }
                }

                TextMetrics {
                    id: labelMetrics

                    font: label.font
                    text: tab.modelData.label
                }

                StateLayer {
                    radius: Tokens.rounding.full
                    color: tab.selected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                    onClicked: root.page.select(tab.index)
                }

                MaterialIcon {
                    id: tabIcon

                    x: tab.hPad
                    anchors.verticalCenter: parent.verticalCenter
                    text: tab.modelData.icon
                    fill: tab.selected && tab.modelData.fillable !== false ? 1 : 0
                    color: tab.selected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurfaceVariant
                    fontStyle.pointSize: Tokens.font.icon.small.pointSize * root.page.fontScale

                    Behavior on fill {
                        Anim {
                            type: Anim.DefaultEffects
                        }
                    }

                    Anim {
                        id: iconPop

                        target: tabIcon
                        property: "scale"
                        from: 0.6
                        to: 1
                        type: Anim.FastSpatial
                    }

                    StyledRect {
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.rightMargin: -2
                        implicitWidth: 6
                        implicitHeight: 6
                        radius: Tokens.rounding.full
                        color: Chrono.timerFinished && tab.index === 1 ? Colours.palette.m3error : Colours.palette.m3primary
                        scale: tab.busy && !tab.selected ? 1 : 0
                        opacity: scale > 0 ? 1 : 0

                        Behavior on scale {
                            Anim {
                                type: Anim.FastSpatial
                            }
                        }
                    }
                }

                StyledText {
                    id: label

                    x: tabIcon.x + tabIcon.implicitWidth + Tokens.spacing.small
                    anchors.verticalCenter: parent.verticalCenter
                    text: tab.modelData.label
                    color: Colours.palette.m3onSecondaryContainer
                    font: Tokens.font.label.builders.large.size(Tokens.font.label.large.pointSize * root.page.fontScale).weight(Font.Bold).build()
                    opacity: Math.max(0, Math.min(1, tab.reveal * 1.5 - 0.5))
                    transform: Translate {
                        x: -tab.nudge * (1 - Math.max(0, Math.min(1, tab.reveal)))
                    }
                }
            }
        }
    }
}
