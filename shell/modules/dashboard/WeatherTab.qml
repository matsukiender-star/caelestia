pragma ComponentBehavior: Bound

import "./weather"
import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services
import qs.utils

Item {
    id: root

    readonly property real nowMinute: Math.floor(Time.date.getTime() / 60000)
    readonly property int hourNow: Time.hours
    readonly property string dateKey: Time.format("yyyyMMdd")

    readonly property var allHourly: {
        const now = nowMinute * 60000;
        return (Weather.hourlyForecast ?? []).filter(h => parseTime(h.timestamp).getTime() >= now - 30 * 60000);
    }
    readonly property bool firstIsNow: allHourly.length > 0 && parseTime(allHourly[0].timestamp).getTime() - nowMinute * 60000 < 60 * 60000

    readonly property int windowSize: 12
    readonly property int step: 6
    readonly property int rainHours: 3
    readonly property int maxOffset: Math.max(0, allHourly.length - windowSize)

    property int hourOffset: 0
    property real scrollPos: hourOffset
    readonly property bool startCollapsed: true

    property bool hourlyExpanded: !startCollapsed

    function parseTime(ts: string): var {
        return new Date(ts.replace("T", " ").replace(/-/g, "/"));
    }

    function useImperial(): bool {
        return Math.round(Units.toTemperature(0, GlobalConfig.services.weatherUnit)) === 32;
    }

    function windValue(): string {
        if (!Weather.cc)
            return "--";
        if (useImperial())
            return qsTr("%1 mph").arg(Math.round(Weather.windSpeed * 0.621371));
        return qsTr("%1 km/h").arg(Math.round(Weather.windSpeed));
    }

    function humidityNote(): string {
        if (!Weather.cc)
            return "";
        const h = Weather.humidity;
        if (h < 30)
            return qsTr("Dry");
        if (h < 60)
            return qsTr("Comfortable");
        if (h < 80)
            return qsTr("Humid");
        return qsTr("Very humid");
    }

    function feelsLikeNote(): string {
        if (!Weather.cc)
            return "";
        const unit = GlobalConfig.services.weatherUnit;
        const shown = t => Math.round(Units.toTemperature(t, unit));
        const d = shown(Weather.cc.feelsLikeC) - shown(Weather.cc.tempC);
        if (d === 0)
            return qsTr("Same as the air");
        return (d < 0 ? qsTr("%1° colder") : qsTr("%1° warmer")).arg(Math.abs(d));
    }

    function windNote(): string {
        if (!Weather.cc)
            return "";
        const names = [qsTr("Calm"), qsTr("Light air"), qsTr("Light breeze"), qsTr("Gentle breeze"), qsTr("Moderate breeze"), qsTr("Fresh breeze"), qsTr("Strong breeze"), qsTr("Near gale"), qsTr("Gale"), qsTr("Strong gale"), qsTr("Storm"), qsTr("Violent storm"), qsTr("Hurricane force")];
        const limits = [1, 5, 11, 19, 28, 38, 49, 61, 74, 88, 102, 117];
        const v = Math.round(Weather.windSpeed);
        const i = limits.findIndex(l => v <= l);
        return names[i < 0 ? names.length - 1 : i];
    }

    function rainChance(): int {
        const hours = allHourly.slice(0, rainHours);
        return hours.reduce((m, h) => Math.max(m, h.precipChance), 0);
    }

    function summary(): string {
        const today = Weather.forecast && Weather.forecast.length > 0 ? Weather.forecast[0] : null;
        const hours = allHourly.slice(0, 12);
        if (!Weather.cc || !today || hours.length === 0)
            return "";

        const snowCodes = [71, 73, 75, 77, 85, 86];
        const wetCodes = [51, 53, 55, 56, 57, 61, 63, 65, 66, 67, 80, 81, 82, 95, 96, 99].concat(snowCodes);
        const timeOf = h => parseTime(h.timestamp).toLocaleString(Time.locale, Units.twelveHourClock ? "h A" : "HH:mm");

        const parts = [qsTr("%1 now").arg(Weather.description)];

        if (wetCodes.includes(Weather.cc.weatherCode)) {
            const dry = hours.slice(1).find(h => h.precipChance < 30);
            parts.push(dry ? qsTr("easing around %1").arg(timeOf(dry)) : qsTr("staying wet for hours"));
        } else {
            const wet = hours.find(h => h.precipChance >= 50);
            if (wet)
                parts.push((snowCodes.includes(wet.weatherCode) ? qsTr("snow from %1") : qsTr("rain from %1")).arg(timeOf(wet)));
            else
                parts.push(qsTr("staying dry"));
        }

        if (hourNow < 17)
            parts.push(qsTr("high of %1").arg(Weather.formatTemp(today.maxTempC)));
        else
            parts.push(qsTr("down to %1 overnight").arg(Weather.formatTemp(Math.min(...hours.map(h => h.tempC)))));

        return parts.join(", ") + ".";
    }

    onMaxOffsetChanged: {
        if (hourOffset > maxOffset)
            hourOffset = maxOffset;
    }

    implicitWidth: Math.max(840, layout.implicitWidth)
    implicitHeight: layout.implicitHeight
    Component.onCompleted: Weather.reload()

    Behavior on scrollPos {
        Anim {
            type: Anim.EmphasizedLarge
        }
    }

    ColumnLayout {
        id: layout

        anchors.fill: parent
        spacing: Tokens.spacing.medium

        RowLayout {
            Layout.leftMargin: Tokens.padding.large
            Layout.rightMargin: Tokens.padding.large
            Layout.fillWidth: true

            Column {
                spacing: Tokens.spacing.extraSmall

                StyledText {
                    text: Weather.city || qsTr("Loading...")
                    font: Tokens.font.body.builders.large.size(28).weight(Font.DemiBold).build()
                    color: Colours.palette.m3onSurface
                }

                StyledText {
                    text: {
                        root.dateKey;
                        return new Date().toLocaleDateString(Time.locale, Time.longDateFormat);
                    }
                    font: Tokens.font.body.small
                    color: Colours.palette.m3onSurfaceVariant
                }
            }

            Item {
                Layout.fillWidth: true
            }

            Row {
                spacing: Tokens.spacing.largeIncreased

                WeatherStat {
                    icon: "wb_twilight"
                    label: qsTr("Sunrise")
                    value: Weather.sunrise
                    colour: Colours.palette.m3tertiary
                }

                WeatherStat {
                    icon: "bedtime"
                    label: qsTr("Sunset")
                    value: Weather.sunset
                    colour: Colours.palette.m3tertiary
                }
            }
        }

        StyledRect {
            Layout.fillWidth: true
            implicitHeight: bigInfoRow.implicitHeight + Tokens.padding.small

            radius: Tokens.rounding.extraLarge * 2
            color: Colours.tPalette.m3surfaceContainer

            RowLayout {
                id: bigInfoRow

                anchors.centerIn: parent
                spacing: Tokens.spacing.largeIncreased

                MaterialIcon {
                    Layout.alignment: Qt.AlignVCenter
                    text: Weather.icon
                    fontStyle: Tokens.font.icon.builders.extraLarge.scale(3).build()
                    color: Colours.palette.m3secondary
                    animate: true
                }

                ColumnLayout {
                    Layout.alignment: Qt.AlignVCenter
                    spacing: -Tokens.spacing.small

                    StyledText {
                        text: Weather.temp
                        font: Tokens.font.body.builders.large.size(28 * 2).weight(Font.Medium).build()
                        color: Colours.palette.m3primary
                    }

                    StyledText {
                        Layout.leftMargin: Tokens.padding.extraSmall
                        text: Weather.description
                        font: Tokens.font.body.medium
                        color: Colours.palette.m3onSurfaceVariant
                    }
                }
            }
        }

        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.large
            Layout.rightMargin: Tokens.padding.large
            visible: text.length > 0
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: root.summary()
            font: Tokens.font.body.medium
            color: Colours.palette.m3onSurfaceVariant
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.medium

            DetailCard {
                icon: "umbrella"
                label: qsTr("Rain chance")
                value: root.allHourly.length > 0 ? Strings.percent(root.rainChance()) : "--"
                note: qsTr("Next %1 hours").arg(root.rainHours)
                colour: Colours.palette.m3primary
            }
            DetailCard {
                icon: "water_drop"
                label: qsTr("Humidity")
                value: Weather.cc ? Strings.percent(Weather.humidity) : "--"
                note: root.humidityNote()
                colour: Colours.palette.m3secondary
            }
            DetailCard {
                icon: "thermostat"
                label: qsTr("Feels like", "apparent temperature")
                value: Weather.feelsLike
                note: root.feelsLikeNote()
                colour: Colours.palette.m3primary
            }
            DetailCard {
                icon: "air"
                label: qsTr("Wind")
                value: root.windValue()
                note: root.windNote()
                colour: Colours.palette.m3tertiary
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.medium
            Layout.leftMargin: Tokens.padding.medium
            Layout.rightMargin: Tokens.padding.medium
            visible: root.allHourly.length > 0
            spacing: Tokens.spacing.small

            StyledText {
                Layout.fillWidth: true
                text: qsTr("Hourly forecast")
                font: Tokens.font.body.builders.medium.weight(Font.DemiBold).build()
                color: Colours.palette.m3onSurface
            }

            IconButton {
                icon: "chevron_left"
                shown: root.hourlyExpanded
                active: root.hourOffset > 0
                onClicked: root.hourOffset = Math.max(0, root.hourOffset - root.step)
            }

            IconButton {
                icon: "chevron_right"
                shown: root.hourlyExpanded
                active: root.hourOffset < root.maxOffset
                onClicked: root.hourOffset = Math.min(root.maxOffset, root.hourOffset + root.step)
            }

            IconButton {
                icon: root.hourlyExpanded ? "expand_less" : "expand_more"
                onClicked: root.hourlyExpanded = !root.hourlyExpanded
            }
        }

        StyledClippingRect {
            id: hourlyCard

            Layout.fillWidth: true
            visible: root.allHourly.length > 0 && (root.hourlyExpanded || height > 0)
            implicitHeight: root.hourlyExpanded ? hourStrip.implicitHeight + Tokens.padding.medium * 2 : 0

            radius: Math.min(Tokens.rounding.large, height / 2)
            color: Colours.tPalette.m3surfaceContainer
            opacity: Math.min(1, height / 12)

            Behavior on implicitHeight {
                Anim {
                    type: Anim.EmphasizedLarge
                }
            }

            HourStrip {
                id: hourStrip

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Tokens.padding.medium
                opacity: root.hourlyExpanded ? 1 : 0
                entries: root.allHourly
                scrollPos: root.scrollPos
                restPos: root.hourOffset
                nowIndex: root.firstIsNow ? 0 : -1
                windowSize: root.windowSize

                Behavior on opacity {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }
            }
        }

        StyledText {
            Layout.topMargin: Tokens.spacing.medium
            Layout.leftMargin: Tokens.padding.medium
            visible: forecastRepeater.count > 0
            text: qsTr("7-day forecast")
            font: Tokens.font.body.builders.medium.weight(Font.DemiBold).build()
            color: Colours.palette.m3onSurface
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.medium

            Repeater {
                id: forecastRepeater

                model: Weather.forecast

                StyledRect {
                    id: forecastItem

                    required property int index
                    required property var modelData

                    Layout.fillWidth: true
                    implicitHeight: forecastItemColumn.implicitHeight + Tokens.padding.medium * 2

                    radius: Tokens.rounding.large
                    color: Colours.tPalette.m3surfaceContainer

                    ColumnLayout {
                        id: forecastItemColumn

                        anchors.centerIn: parent
                        spacing: Tokens.spacing.small

                        StyledText {
                            Layout.alignment: Qt.AlignHCenter
                            text: forecastItem.index === 0 ? qsTr("Today", "forecast column") : new Date(forecastItem.modelData.date).toLocaleDateString(Time.locale, "ddd")
                            font: Tokens.font.body.builders.medium.weight(Font.DemiBold).build()
                            color: Colours.palette.m3primary
                        }

                        StyledText {
                            Layout.topMargin: -Tokens.spacing.extraSmall
                            Layout.alignment: Qt.AlignHCenter
                            text: new Date(forecastItem.modelData.date).toLocaleDateString(Time.locale, Time.dayMonthFormat)
                            font: Tokens.font.body.small
                            opacity: 0.7
                            color: Colours.palette.m3onSurfaceVariant
                        }

                        MaterialIcon {
                            Layout.alignment: Qt.AlignHCenter
                            text: forecastItem.modelData.icon
                            fontStyle: Tokens.font.icon.extraLarge
                            color: Colours.palette.m3secondary
                        }

                        StyledText {
                            Layout.alignment: Qt.AlignHCenter
                            text: {
                                const min = Weather.formatTemp(forecastItem.modelData.minTempC, true);
                                const max = Weather.formatTemp(forecastItem.modelData.maxTempC, true);
                                return qsTr("%1 / %2", "min/max temperature").arg(min).arg(max);
                            }
                            font: Tokens.font.body.builders.small.weight(Font.DemiBold).build()
                            color: Colours.palette.m3tertiary
                        }
                    }
                }
            }
        }
    }

    component IconButton: StyledRect {
        id: arrow

        required property string icon
        property bool active: true
        property bool shown: true

        signal clicked

        implicitWidth: 36
        implicitHeight: 36
        radius: Tokens.rounding.full
        color: Colours.tPalette.m3surfaceContainerHigh
        opacity: shown ? (active ? 1 : 0.38) : 0

        Behavior on opacity {
            Anim {
                type: Anim.FastEffects
            }
        }

        StateLayer {
            radius: Tokens.rounding.full
            disabled: !arrow.active || !arrow.shown
            color: Colours.palette.m3onSurface
            onClicked: arrow.clicked()
        }

        MaterialIcon {
            anchors.centerIn: parent
            text: arrow.icon
            color: Colours.palette.m3onSurface
            fontStyle: Tokens.font.icon.medium
        }
    }
}
