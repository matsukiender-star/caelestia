pragma ComponentBehavior: Bound

import QtQuick
import M3Shapes
import Caelestia.Config
import qs.components
import qs.services

StyledRect {
    id: root

    required property var page
    // What slides and fades when the month changes.
    readonly property alias days: grid
    readonly property real pad: Tokens.padding.small
    readonly property real gap: 2
    readonly property real cellWidth: Math.floor((width - pad * 2 - gap * 6) / 7)
    readonly property real stepX: cellWidth + gap
    readonly property real stepY: page.cellSize + gap

    function cellAt(p: point): int {
        const col = Math.floor(p.x / stepX);
        const row = Math.floor(p.y / stepY);
        if (col < 0 || col > 6 || row < 0 || row >= page.rows)
            return -1;
        return row * 7 + col;
    }

    implicitHeight: body.implicitHeight + pad * 2
    radius: Tokens.rounding.large
    color: Colours.tPalette.m3surfaceContainer

    Column {
        id: body

        anchors.centerIn: parent
        spacing: root.gap

        Row {
            spacing: root.gap

            Repeater {
                model: 7

                StyledText {
                    required property int index
                    readonly property int day: ((root.page.firstDay + index - 1) % 7) + 1

                    width: root.cellWidth
                    height: root.page.cellSize * 0.7
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: Time.locale.dayName(day, Locale.NarrowFormat)
                    color: day === 6 || day === 7 ? Colours.palette.m3tertiary : Colours.palette.m3onSurface
                    font: Tokens.font.body.builders.small.size(Tokens.font.body.small.pointSize * root.page.fontScale).weight(Font.Bold).build()
                }
            }
        }

        Item {
            id: grid

            implicitWidth: root.stepX * 7 - root.gap
            implicitHeight: root.stepY * root.page.rows - root.gap

            HoverHandler {
                id: gridHover

                cursorShape: root.page.hovered >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                onPointChanged: {
                    if (hovered)
                        root.page.hovered = root.cellAt(point.position);
                }
                onHoveredChanged: {
                    if (!hovered)
                        root.page.hovered = -1;
                }
            }

            TapHandler {
                onTapped: eventPoint => {
                    const i = root.cellAt(eventPoint.position);
                    if (i >= 0)
                        root.page.select(root.page.cells[i].day);
                }
            }

            StyledRect {
                id: hoverBlob

                readonly property int target: Math.max(0, root.page.hovered)

                x: root.stepX * (target % 7) + root.page.slide
                y: root.stepY * Math.floor(target / 7)
                width: root.cellWidth
                height: root.page.cellSize
                radius: Tokens.rounding.full
                color: Colours.palette.m3secondaryContainer
                opacity: root.page.hovered >= 0 ? 1 : 0
                scale: root.page.hovered >= 0 ? 1 : 0.5

                Behavior on x {
                    enabled: hoverBlob.opacity > 0

                    Anim {
                        type: Anim.FastSpatial
                    }
                }

                Behavior on y {
                    enabled: hoverBlob.opacity > 0

                    Anim {
                        type: Anim.FastSpatial
                    }
                }

                Behavior on opacity {
                    Anim {
                        type: Anim.FastEffects
                    }
                }

                Behavior on scale {
                    Anim {
                        type: Anim.FastSpatial
                    }
                }
            }

            // The rotation goes on a plain wrapper Item rather than the MaterialShape
            // itself: spinning the shape directly made the GUI thread rebuild it every
            // frame. Turning a parent is just a transform, so no layer is needed.
            Item {
                id: todayShape

                readonly property int index: Math.max(0, root.page.todayIndex)
                readonly property int row: Math.floor(index / 7)

                x: root.stepX * (index % 7) + (root.cellWidth - root.page.cellSize) / 2 + root.page.slide * (1 + row * 0.18)
                y: root.stepY * row
                width: root.page.cellSize
                height: root.page.cellSize
                scale: root.page.todayIndex >= 0 ? 1 : 0
                visible: scale > 0

                Behavior on scale {
                    Anim {
                        type: Anim.DefaultSpatial
                    }
                }

                RotationAnimation on rotation {
                    from: 0
                    to: 360
                    duration: 24000
                    loops: Animation.Infinite
                    running: todayShape.visible && root.page.visible && Tokens.anim.enabled
                    paused: running && !root.page.settled
                }

                MaterialShape {
                    anchors.centerIn: parent
                    implicitSize: root.page.cellSize
                    shape: root.page.hovered === root.page.todayIndex ? MaterialShape.SoftBurst : MaterialShape.Sunny
                    color: Colours.palette.m3primary
                    animationEasing: Tokens.anim.expressiveFastSpatial
                    animationDuration: Tokens.anim.durations.expressiveFastSpatial
                }
            }

            Column {
                spacing: root.gap

                Repeater {
                    model: root.page.rows

                    Row {
                        id: week

                        required property int index

                        spacing: root.gap
                        transform: Translate {
                            x: root.page.slide * (1 + week.index * 0.18)
                        }

                        Repeater {
                            model: 7

                            Item {
                                id: cell

                                required property int index
                                readonly property int gridIndex: week.index * 7 + index
                                readonly property var c: root.page.cells[gridIndex] ?? ({})
                                readonly property bool inMonth: c.inMonth ?? false
                                readonly property bool today: c.today ?? false
                                readonly property bool weekend: c.weekend ?? false
                                readonly property bool holiday: c.holiday ?? false
                                readonly property bool counted: c.counted ?? false

                                width: root.cellWidth
                                height: root.page.cellSize

                                StyledText {
                                    anchors.centerIn: parent
                                    text: cell.c.num ?? ""
                                    color: cell.today ? Colours.palette.m3onPrimary : root.page.hovered === cell.gridIndex ? Colours.palette.m3onSecondaryContainer : cell.weekend || cell.holiday ? Colours.palette.m3tertiary : Colours.palette.m3onSurfaceVariant
                                    opacity: cell.inMonth || cell.today ? 1 : 0.38
                                    font: cell.today || cell.holiday ? Tokens.font.body.builders.medium.size(Tokens.font.body.medium.pointSize * root.page.fontScale).weight(Font.Bold).build() : Tokens.font.body.builders.medium.size(Tokens.font.body.medium.pointSize * root.page.fontScale).build()
                                }

                                // Markers under the number: primary for your countdowns,
                                // tertiary for holidays.
                                Row {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: Tokens.padding.extraSmall
                                    spacing: 2
                                    opacity: cell.inMonth || cell.today ? 1 : 0.38

                                    StyledRect {
                                        implicitWidth: 4
                                        implicitHeight: 4
                                        radius: Tokens.rounding.full
                                        visible: cell.counted
                                        color: cell.today ? Colours.palette.m3onPrimary : Colours.palette.m3primary
                                    }

                                    StyledRect {
                                        implicitWidth: 4
                                        implicitHeight: 4
                                        radius: Tokens.rounding.full
                                        visible: cell.holiday
                                        color: cell.today ? Colours.palette.m3onPrimary : Colours.palette.m3tertiary
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
