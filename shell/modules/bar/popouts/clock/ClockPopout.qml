pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services

Item {
    id: root

    // Bound by the bar's popout wrapper: the popout scales with the bar preview scale.
    property real scaleOffset: 1.0

    property real fontScale: 1.0

    property bool _isSidebarOpen: false

    property int page: Chrono.timerActive || Chrono.timerFinished || Chrono.pomoActive ? 1 : Chrono.swRunning ? 2 : 0

    property int direction: 1

    // Read here because Tokens needs an Item (for its screen) and Translate isn't one.
    readonly property real slideDistance: Tokens.padding.extraLarge * 2

    readonly property real popoutWidth: 400 * root.scaleOffset

    readonly property real cellSize: Math.ceil(cellMetrics.height) + (Tokens.padding.small * 2 + Tokens.padding.extraSmall) * root.scaleOffset

    readonly property list<var> tabs: [
        {
            icon: "calendar_month",
            label: qsTr("Calendar")
        },
        {
            icon: "hourglass_top",
            label: qsTr("Timer")
        },
        {
            icon: "timer",
            label: qsTr("Stopwatch"),
            fillable: false
        },
        {
            icon: "public",
            label: qsTr("World")
        }
    ]

    property bool statsOpen: false

    property bool settled: false

    property bool warm: false

    function unsettle(): void {
        settled = false;
        settleTimer.restart();
    }

    function select(index: int): void {
        if (index === page)
            return;
        direction = index > page ? 1 : -1;
        page = index;
    }

    onPageChanged: {
        Chrono.popoutPage = page;
        statsOpen = false;
        unsettle();
    }

    onStatsOpenChanged: unsettle()

    // Break the binding so switching tabs sticks while the popout is open. A shortcut
    // can ask for a particular page.
    Component.onCompleted: {
        if (Chrono.requestedPage >= 0) {
            page = Chrono.requestedPage;
            Chrono.requestedPage = -1;
        } else {
            page = page;
        }
        Chrono.popoutPage = page;
    }

    Component.onDestruction: {
        Chrono.popoutPage = -1;
        Chrono.popoutPinned = false;
    }

    implicitWidth: Math.max(popoutWidth, layout.implicitWidth)

    implicitHeight: layout.implicitHeight

    Timer {
        id: settleTimer

        running: true
        interval: 550
        onTriggered: root.settled = true
    }

    Timer {
        running: true
        interval: 400
        onTriggered: root.warm = true
    }

    // A shortcut pressed while the popout is already open just switches page.
    Connections {
        function onOpenRequested(page: int): void {
            if (Chrono.requestedPage < 0)
                return;
            root.select(Chrono.requestedPage);
            Chrono.requestedPage = -1;
        }

        target: Chrono
    }

    TextMetrics {
        id: cellMetrics

        font: Tokens.font.body.builders.medium.size(Tokens.font.body.medium.pointSize * root.fontScale).weight(Font.Bold).build()
        text: "00"
    }

    ColumnLayout {
        id: layout

        anchors.left: parent.left
        anchors.right: parent.right
        spacing: Tokens.spacing.large * root.scaleOffset

        RowLayout {
            id: headerRow

            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.extraSmall * root.scaleOffset
            Layout.rightMargin: Tokens.padding.small * root.scaleOffset
            Layout.topMargin: Tokens.padding.extraSmall * root.scaleOffset
            spacing: Tokens.spacing.medium * root.scaleOffset

            DayBadge {
                fontScale: root.fontScale
                onClicked: {
                    root.select(0);
                    calendar.goToday();
                }
            }

            ColumnLayout {
                id: dateCol

                Layout.fillWidth: true
                Layout.minimumWidth: implicitWidth
                spacing: 0

                HeaderClock {
                    fontScale: root.fontScale
                }

                StyledText {
                    text: Time.format("dddd")
                    color: Colours.palette.m3primary
                    font: Tokens.font.title.builders.medium.size(Tokens.font.title.medium.pointSize * root.fontScale).weight(Font.Bold).build()
                }

                StyledText {
                    text: Time.format("MMMM yyyy")
                    color: Colours.palette.m3onSurfaceVariant
                    font.pointSize: Tokens.font.body.medium.pointSize * root.fontScale
                }
            }

            CountdownChip {
                fontScale: root.fontScale
                week: calendar.isoWeek(Time.date)
            }
        }

        ClockTabs {
            Layout.alignment: Qt.AlignHCenter
            page: root
        }

        Item {
            id: pages

            readonly property list<Item> items: [calendar, timer, stopwatch, world]

            Layout.fillWidth: true
            implicitHeight: root.statsOpen ? stats.implicitHeight : items[root.page].implicitHeight

            CalendarPage {
                id: calendar

                anchors.left: parent.left
                anchors.right: parent.right
                cellSize: root.cellSize
                fontScale: root.fontScale
                scaleOffset: root.scaleOffset
                settled: root.settled
                opacity: root.page === 0 ? 1 : 0
                visible: opacity > 0
                transform: PageSlide {
                    index: 0
                }

                Behavior on opacity {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }
            }

            Loader {
                id: timer

                anchors.left: parent.left
                anchors.right: parent.right
                active: root.page === 1 || root.warm
                asynchronous: root.page !== 1
                opacity: root.page === 1 && !root.statsOpen ? 1 : 0
                visible: opacity > 0

                sourceComponent: TimerPage {
                    settled: root.settled
                    fontScale: root.fontScale
                    scaleOffset: root.scaleOffset
                    onStatsRequested: root.statsOpen = true
                }

                transform: [
                    PageSlide {
                        index: 1
                    },
                    Translate {
                        x: root.statsOpen ? -root.slideDistance : 0

                        Behavior on x {
                            Anim {
                                type: Anim.DefaultSpatial
                            }
                        }
                    }
                ]

                Behavior on opacity {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }
            }

            Loader {
                id: stats

                anchors.left: parent.left
                anchors.right: parent.right
                active: root.statsOpen || root.warm
                asynchronous: !root.statsOpen
                opacity: root.statsOpen ? 1 : 0
                visible: opacity > 0
                transform: Translate {
                    x: root.statsOpen ? 0 : root.slideDistance

                    Behavior on x {
                        Anim {
                            type: Anim.DefaultSpatial
                        }
                    }
                }

                sourceComponent: StatsPage {
                    active: root.statsOpen
                    fontScale: root.fontScale
                    scaleOffset: root.scaleOffset
                    onBack: root.statsOpen = false
                }

                Behavior on opacity {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }
            }

            Loader {
                id: stopwatch

                anchors.left: parent.left
                anchors.right: parent.right
                active: root.page === 2 || root.warm
                asynchronous: root.page !== 2
                opacity: root.page === 2 ? 1 : 0
                visible: opacity > 0
                transform: PageSlide {
                    index: 2
                }

                sourceComponent: StopwatchPage {
                    fontScale: root.fontScale
                    scaleOffset: root.scaleOffset
                }

                Behavior on opacity {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }
            }

            Loader {
                id: world

                anchors.left: parent.left
                anchors.right: parent.right
                active: root.page === 3 || root.warm
                asynchronous: root.page !== 3
                opacity: root.page === 3 ? 1 : 0
                visible: opacity > 0
                transform: PageSlide {
                    index: 3
                }

                sourceComponent: WorldPage {
                    fontScale: root.fontScale
                    scaleOffset: root.scaleOffset
                }

                Behavior on opacity {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }
            }
        }
    }

    component PageSlide: Translate {
        required property int index

        x: Math.sign(index - root.page) * root.slideDistance

        Behavior on x {
            Anim {
                type: Anim.DefaultSpatial
            }
        }
    }
}
