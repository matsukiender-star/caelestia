pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import qs.components
import qs.services

Item {
    id: root

    required property real fontScale

    // The header time without the suffix the row adds separately. Built rather than
    // formatted because a Qt pattern's `h` follows the locale, not the shell's 12/24-hour
    // switch, and the two would disagree.
    readonly property string clockHead: {
        const h = Units.twelveHourClock ? (Time.hours % 12 === 0 ? 12 : Time.hours % 12) : String(Time.hours).padStart(2, "0");
        return h + ":" + String(Time.minutes).padStart(2, "0");
    }

    property real secs: Chrono.headerSeconds ? 1 : 0
    readonly property real sf: Math.max(0, Math.min(1, secs))

    implicitWidth: clockRow.implicitWidth
    implicitHeight: clockRow.implicitHeight

    Behavior on secs {
        Anim {
            type: Anim.DefaultSpatial
        }
    }

    TapHandler {
        onDoubleTapped: {
            Chrono.headerSeconds = !Chrono.headerSeconds;
            Chrono.save();
        }
    }

    HoverHandler {
        id: clockHover
    }

    StyledRect {
        anchors.fill: parent
        anchors.leftMargin: -Tokens.padding.small
        anchors.rightMargin: -Tokens.padding.small
        radius: Tokens.rounding.full
        color: Qt.alpha(Colours.palette.m3tertiary, clockHover.hovered ? 0.08 : 0)
    }

    Row {
        id: clockRow

        spacing: Tokens.spacing.extraSmall / 2

        Digits {
            id: hoursDigits

            animate: true
            text: root.clockHead
            font: Tokens.font.clock.size(34 * root.fontScale).weight(Font.Bold).build()
            colour: Colours.palette.m3tertiary
        }

        Item {
            anchors.verticalCenter: hoursDigits.verticalCenter
            implicitWidth: (secChip.implicitWidth + Tokens.spacing.small) * root.secs
            implicitHeight: secChip.implicitHeight
            visible: root.secs > 0.01
            clip: true

            StyledRect {
                id: secChip

                x: Tokens.spacing.small
                implicitWidth: secDigits.implicitWidth + Tokens.padding.small * 2
                implicitHeight: secDigits.implicitHeight + Tokens.padding.extraSmall
                radius: Tokens.rounding.full
                color: Colours.palette.m3tertiaryContainer
                opacity: root.sf
                scale: 0.6 + 0.4 * root.sf

                Digits {
                    id: secDigits

                    anchors.centerIn: parent
                    animate: Chrono.headerSeconds
                    text: Time.format("ss")
                    font: Tokens.font.clock.size(16 * root.fontScale).weight(Font.Bold).build()
                    colour: Colours.palette.m3onTertiaryContainer
                }
            }
        }

        StyledText {
            anchors.baseline: hoursDigits.baseline
            leftPadding: Tokens.spacing.extraSmall
            visible: Units.twelveHourClock
            text: Time.amPmStr.toLowerCase()
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.label.builders.large.size(Tokens.font.label.large.pointSize * root.fontScale).weight(Font.Bold).build()
        }
    }
}
