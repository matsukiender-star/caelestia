pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

ColumnLayout {
    id: root

    required property real cellSize
    property real fontScale: 1.0
    property real scaleOffset: 1.0

    property bool settled: true

    property date shown: {
        const now = new Date();
        return new Date(now.getFullYear(), now.getMonth(), 1);
    }

    readonly property int month: shown.getMonth()

    readonly property int year: shown.getFullYear()

    readonly property string todayKey: Time.format("yyyy-MM-dd")

    readonly property bool onCurrentMonth: todayKey.startsWith(Qt.formatDate(shown, "yyyy-MM"))

    readonly property int firstDay: Time.locale.firstDayOfWeek

    readonly property int offset: (new Date(year, month, 1).getDay() - firstDay + 7) % 7

    readonly property int rows: Math.ceil((offset + new Date(year, month + 1, 0).getDate()) / 7)

    readonly property var days: {
        const out = [];
        for (let i = 0; i < 42; i++)
            out.push(new Date(year, month, 1 - root.offset + i));
        return out;
    }

    property real slide

    property date selectedDate: new Date()

    property date previousToday

    readonly property var selectedEvents: CalendarEvents.eventsOn(root.selectedDate)

    readonly property var upcomingRows: {
        const rows = Countdowns.upcoming.slice(0, 3).map(c => ({
                    kind: "countdown",
                    id: c.id,
                    name: c.name,
                    key: c.date,
                    created: c.created
                }));
        const h = footerHoliday;
        if (h) {
            const key = Qt.formatDate(h.date, "yyyy-MM-dd");
            if (!rows.some(x => x.key === key))
                rows.push({
                    kind: "holiday",
                    name: h.name,
                    key: key,
                    hovered: h.hovered
                });
        }
        return rows.sort((a, b) => a.key.localeCompare(b.key));
    }

    // The holiday under the pointer if there is one, otherwise the next one coming up.
    readonly property var footerHoliday: {
        const hov = hovered >= 0 ? Holidays.nameFor(days[hovered]) : "";
        if (hov)
            return {
                date: days[hovered],
                name: hov,
                hovered: true
            };
        void Holidays.byDate;
        void todayKey;
        return Holidays.next();
    }

    readonly property var cells: {
        const out = [];
        const hol = Holidays.byDate;
        const cd = Countdowns.byDate;
        for (let i = 0; i < rows * 7; i++) {
            const d = days[i];
            const key = Qt.formatDate(d, "yyyy-MM-dd");
            const dow = d.getDay();
            out.push({
                day: d,
                num: d.getDate(),
                key: key,
                inMonth: d.getMonth() === month,
                today: key === todayKey,
                weekend: dow === 0 || dow === 6,
                holiday: hol[key] !== undefined,
                counted: cd[key] !== undefined,
                addable: key >= todayKey
            });
        }
        return out;
    }

    readonly property int todayIndex: cells.findIndex(c => c.today)

    property int hovered: -1

    function sameDay(a: date, b: date): bool {
        return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate();
    }

    function isToday(d: date): bool {
        return root.sameDay(d, Time.date);
    }

    function select(d: date): void {
        root.selectedDate = new Date(d.getFullYear(), d.getMonth(), d.getDate());
        if (d.getMonth() !== root.month || d.getFullYear() !== root.year)
            shown = new Date(d.getFullYear(), d.getMonth(), 1);
    }

    function gridIndexOf(key: string): int {
        return cells.findIndex(c => c.key === key);
    }

    function isoWeek(d: date): int {
        const t = new Date(d.getFullYear(), d.getMonth(), d.getDate());
        t.setDate(t.getDate() + 3 - (t.getDay() + 6) % 7);
        const jan4 = new Date(t.getFullYear(), 0, 4);
        return 1 + Math.round(((t - jan4) / 86400000 - 3 + (jan4.getDay() + 6) % 7) / 7);
    }

    function go(delta: int): void {
        shown = new Date(year, month + delta, 1);
        slideIn.from = Tokens.padding.extraLarge * 1.5 * Math.sign(delta);
        slideIn.restart();
    }

    function goToday(): void {
        const now = new Date();
        const delta = (now.getFullYear() - year) * 12 + now.getMonth() - month;
        if (delta !== 0)
            go(delta);
    }

    onYearChanged: Holidays.ensureYear(year)

    Component.onCompleted: {
        Holidays.ensureYear(year);
        // Opening the calendar is the moment its contents matter, so that is when a
        // stale event list is re-read rather than only on the service's own timer.
        CalendarEvents.refresh();
        root.previousToday = Time.date;
    }

    Component.onDestruction: Countdowns.adding = false

    spacing: Tokens.spacing.small

    Connections {
        function onDateChanged(): void {
            const now = Time.date;
            const previous = root.previousToday;
            if (root.sameDay(now, previous))
                return;
            if (root.sameDay(root.selectedDate, previous))
                root.selectedDate = now;
            if (root.sameDay(composer.date, previous))
                composer.date = now;
            if (root.shown.getFullYear() === previous.getFullYear() && root.shown.getMonth() === previous.getMonth())
                root.shown = new Date(now.getFullYear(), now.getMonth(), 1);
            root.previousToday = now;
        }

        target: Time
    }

    ParallelAnimation {
        id: slideIn

        property alias from: slideAnim.from

        Anim {
            id: slideAnim

            target: root
            property: "slide"
            to: 0
            type: Anim.DefaultSpatial
        }
        Anim {
            target: grid.days
            property: "opacity"
            from: 0
            to: 1
            type: Anim.DefaultEffects
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.extraSmall

        IconButton {
            isRound: true
            icon: "chevron_left"
            type: IconButton.Text
            font: Tokens.font.icon.builders.small.size(Tokens.font.icon.small.pointSize * root.fontScale).weight(Font.Bold).build()
            padding: Tokens.padding.small
            onClicked: root.go(-1)
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            implicitHeight: title.implicitHeight + Tokens.padding.extraSmall * 2

            StateLayer {
                color: Colours.palette.m3primary
                radius: pressed ? Tokens.rounding.small : height / 2
                disabled: root.onCurrentMonth
                onClicked: root.goToday()

                Behavior on radius {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }
            }

            StyledText {
                id: title

                anchors.centerIn: parent
                anchors.horizontalCenterOffset: root.slide * 0.5
                animate: true
                text: `${Time.locale.standaloneMonthName(root.month)} ${root.year}`
                color: Colours.palette.m3primary
                font: Tokens.font.title.builders.small.size(Tokens.font.title.small.pointSize * root.fontScale).capitalisation(Font.Capitalize).weight(Font.DemiBold).build()
            }
        }

        Item {
            Layout.fillHeight: true
            implicitWidth: root.onCurrentMonth ? 0 : todayButton.implicitWidth
            clip: implicitWidth < todayButton.implicitWidth

            Behavior on implicitWidth {
                Anim {
                    type: Anim.FastSpatial
                }
            }

            IconButton {
                id: todayButton

                anchors.verticalCenter: parent.verticalCenter
                isRound: true
                icon: "today"
                type: IconButton.Tonal
                font: Tokens.font.icon.builders.small.size(Tokens.font.icon.small.pointSize * root.fontScale).build()
                padding: Tokens.padding.small
                scale: root.onCurrentMonth ? 0.4 : 1
                opacity: root.onCurrentMonth ? 0 : 1
                onClicked: root.goToday()

                Behavior on scale {
                    Anim {
                        type: Anim.FastSpatial
                    }
                }

                Behavior on opacity {
                    Anim {
                        type: Anim.FastEffects
                    }
                }
            }
        }

        IconButton {
            isRound: true
            icon: "chevron_right"
            type: IconButton.Text
            font: Tokens.font.icon.builders.small.size(Tokens.font.icon.small.pointSize * root.fontScale).weight(Font.Bold).build()
            padding: Tokens.padding.small
            onClicked: root.go(1)
        }
    }

    CalendarGrid {
        id: grid

        Layout.fillWidth: true
        page: root
    }

    DayAgenda {
        Layout.fillWidth: true
        fontScale: root.fontScale
        label: root.isToday(root.selectedDate) ? qsTr("Today") : Time.locale.toString(root.selectedDate, "ddd d MMM")
        events: root.selectedEvents
        canAdd: Qt.formatDate(root.selectedDate, "yyyy-MM-dd") >= root.todayKey
        onAddRequested: composer.begin(root.selectedDate)
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.extraSmall

        CountdownComposer {
            id: composer

            Layout.fillWidth: true
            fontScale: root.fontScale
        }

        Repeater {
            model: root.upcomingRows

            UpcomingRow {
                page: root
            }
        }

        StyledText {
            Layout.alignment: Qt.AlignLeft
            Layout.topMargin: Tokens.padding.extraSmall
            visible: !Chrono.dayHintSeen && Countdowns.upcoming.length === 0 && !Countdowns.adding
            text: qsTr("Tip: click a day to see its events")
            color: Colours.palette.m3outline
            font.pointSize: Tokens.font.label.medium.pointSize * root.fontScale
        }
    }

    WheelHandler {
        property real acc

        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad

        onWheel: event => {
            acc += event.angleDelta.y;
            if (Math.abs(acc) >= 120) {
                root.go(acc > 0 ? -1 : 1);
                acc = 0;
            }
        }
    }

    TapHandler {
        acceptedButtons: Qt.MiddleButton
        onTapped: root.goToday()
    }
}
