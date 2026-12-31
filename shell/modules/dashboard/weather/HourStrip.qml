pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Caelestia.Config
import qs.components
import qs.services

ColumnLayout {
    id: root

    required property var entries
    required property real scrollPos
    required property int restPos
    required property int nowIndex
    required property int windowSize

    readonly property real colW: chart.width / windowSize
    readonly property int firstIdx: Math.max(0, Math.floor(scrollPos) - 1)
    readonly property int slotCount: Math.max(0, Math.min(windowSize + 3, entries.length - firstIdx))

    // The hours on show pick the highlighted dots. The scale takes in the pages around
    // them, so it does not jump while the strip scrolls.
    readonly property var visibleRange: rangeOf(restPos, restPos + windowSize - 1)
    readonly property var scaleRange: rangeOf(Math.floor(scrollPos) - windowSize, Math.ceil(scrollPos) + windowSize * 2 - 1)

    property real viewMin: scaleRange.lo
    property real viewMax: scaleRange.hi

    function rangeOf(first: int, last: int): var {
        const clamp = i => Math.max(0, Math.min(entries.length - 1, i));
        const temps = entries.slice(clamp(first), clamp(last) + 1).map(entry => entry.tempC);
        return temps.length === 0 ? { lo: 0, hi: 0 } : { lo: Math.min(...temps), hi: Math.max(...temps) };
    }

    function xAt(i: int): real {
        return colW * (i + 0.5);
    }

    function yAt(temp: real): real {
        const range = viewMax - viewMin;
        const t = range > 0 ? (temp - viewMin) / range : 0.5;
        return chart.padTop + chart.plotH * (1 - t);
    }

    function formatHour(h: int): string {
        if (Units.twelveHourClock) {
            const suffix = h >= 12 ? "PM" : "AM";
            const hr = h % 12 === 0 ? 12 : h % 12;
            return `${hr}${suffix}`;
        }
        return `${String(h).padStart(2, "0")}:00`;
    }

    function hourLabel(entry: var): string {
        if (entry.hour === 0)
            return new Date(entry.timestamp.replace("T", " ").replace(/-/g, "/")).toLocaleDateString(Time.locale, "ddd");
        return formatHour(entry.hour);
    }

    spacing: 0

    Behavior on viewMin {
        Anim {
            type: Anim.SlowEffects
        }
    }

    Behavior on viewMax {
        Anim {
            type: Anim.SlowEffects
        }
    }

    Item {
        id: chart

        readonly property real padTop: 26
        readonly property real padBottom: 12
        readonly property real plotH: height - padTop - padBottom

        readonly property string curvePath: {
            const n = root.slotCount;
            if (n < 2)
                return "";
            const first = root.firstIdx;
            let d = `M ${root.xAt(first)} ${root.yAt(root.entries[first].tempC)}`;
            for (let i = first + 1; i < first + n; i++) {
                const x0 = root.xAt(i - 1);
                const y0 = root.yAt(root.entries[i - 1].tempC);
                const x1 = root.xAt(i);
                const y1 = root.yAt(root.entries[i].tempC);
                const cx = (x0 + x1) / 2;
                d += ` C ${cx} ${y0}, ${cx} ${y1}, ${x1} ${y1}`;
            }
            return d;
        }
        readonly property real firstX: root.xAt(root.firstIdx)
        readonly property real lastX: root.xAt(root.firstIdx + root.slotCount - 1)

        Layout.fillWidth: true
        Layout.preferredHeight: 120

        Item {
            id: chartContent

            x: -root.scrollPos * root.colW
            width: root.entries.length * root.colW
            height: chart.height

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeWidth: 0
                    fillGradient: LinearGradient {
                        x1: 0
                        y1: 0
                        x2: 0
                        y2: chart.height

                        GradientStop {
                            position: 0
                            color: Qt.alpha(Colours.palette.m3primary, 0.28)
                        }
                        GradientStop {
                            position: 1
                            color: Qt.alpha(Colours.palette.m3primary, 0)
                        }
                    }

                    PathSvg {
                        path: chart.curvePath ? `${chart.curvePath} L ${chart.lastX} ${chart.height} L ${chart.firstX} ${chart.height} Z` : ""
                    }
                }
            }

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeWidth: 3
                    strokeColor: Colours.palette.m3primary
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin

                    PathSvg {
                        path: chart.curvePath
                    }
                }
            }

            Repeater {
                model: root.slotCount

                Item {
                    id: dot

                    required property int index

                    readonly property int dataIndex: root.firstIdx + index
                    readonly property var entry: root.entries[dataIndex]
                    readonly property bool isNow: dataIndex === root.nowIndex
                    readonly property bool isExtreme: (entry?.tempC ?? 0) === root.visibleRange.hi || (entry?.tempC ?? 0) === root.visibleRange.lo

                    visible: entry !== undefined
                    x: root.xAt(dataIndex)
                    y: root.yAt(entry?.tempC ?? 0)

                    StyledRect {
                        anchors.centerIn: parent
                        implicitWidth: dot.isExtreme ? 12 : 8
                        implicitHeight: implicitWidth
                        radius: Tokens.rounding.full
                        color: dot.isNow ? Colours.palette.m3tertiary : Colours.palette.m3primary
                    }

                    StyledText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: -height - 8
                        text: Weather.formatTemp(dot.entry?.tempC, true)
                        font: Tokens.font.body.builders.small.weight(Font.DemiBold).build()
                        color: dot.isNow ? Colours.palette.m3tertiary : Colours.palette.m3onSurface
                    }
                }
            }
        }
    }

    Item {
        id: hourRow

        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.small
        implicitHeight: sizer.implicitHeight

        HourCell {
            id: sizer

            opacity: 0
            enabled: false
            label: "00:00"
            icon: "cloud"
            precip: 100
        }

        Item {
            x: -root.scrollPos * root.colW

            Repeater {
                model: root.slotCount

                HourCell {
                    id: cell

                    required property int index

                    readonly property int dataIndex: root.firstIdx + index
                    readonly property var entry: root.entries[dataIndex]
                    readonly property bool isNow: dataIndex === root.nowIndex

                    x: root.xAt(dataIndex) - width / 2
                    width: root.colW

                    now: isNow
                    midnight: (entry?.hour ?? -1) === 0 && !isNow
                    label: isNow ? qsTr("Now", "hourly forecast, current hour") : (entry ? root.hourLabel(entry) : "")
                    icon: entry?.icon ?? ""
                    precip: entry?.precipChance ?? 0
                }
            }
        }
    }
}
