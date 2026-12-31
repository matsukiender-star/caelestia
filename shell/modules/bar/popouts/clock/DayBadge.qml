pragma ComponentBehavior: Bound

import QtQuick
import M3Shapes
import Caelestia.Config
import qs.components
import qs.services

Item {
    id: root

    required property real fontScale

    readonly property real size: dayNum.implicitHeight + Tokens.padding.large * 2
    property real spin

    signal clicked

    Component.onCompleted: spin = Time.seconds * 6
    implicitWidth: size
    implicitHeight: size

    Connections {
        function onSecondsChanged(): void {
            root.spin += 6;
        }

        target: Time
    }

    Item {
        anchors.fill: parent
        rotation: root.spin
        scale: badgeArea.pressed ? 0.9 : 1

        Behavior on rotation {
            Anim {
                type: Anim.FastSpatial
            }
        }

        Behavior on scale {
            Anim {
                type: Anim.FastSpatial
            }
        }

        MaterialShape {
            anchors.centerIn: parent
            implicitSize: root.size
            shape: badgeArea.pressed ? MaterialShape.Sunny : badgeArea.containsMouse ? MaterialShape.SoftBurst : MaterialShape.Cookie12Sided
            color: Colours.palette.m3primaryContainer
            animationEasing: Tokens.anim.expressiveDefaultSpatial
            animationDuration: Tokens.anim.durations.expressiveDefaultSpatial
        }
    }

    Row {
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: suffix.text ? -1 : 0

        StyledText {
            id: dayNum

            animate: true
            text: Time.format("d")
            color: Colours.palette.m3onPrimaryContainer
            font: Tokens.font.title.builders.large.size(Tokens.font.title.large.pointSize * root.fontScale).weight(Font.Bold).build()
        }

        StyledText {
            id: suffix

            readonly property int day: Time.date.getDate()

            anchors.top: dayNum.top
            anchors.topMargin: Tokens.padding.extraSmall / 2
            text: {
                if (!Qt.locale().name.startsWith("en"))
                    return "";
                if (day % 100 >= 11 && day % 100 <= 13)
                    return "th";
                return ["th", "st", "nd", "rd"][day % 10] ?? "th";
            }
            color: Colours.palette.m3onPrimaryContainer
            font: Tokens.font.label.builders.medium.size(Tokens.font.label.medium.pointSize * root.fontScale).weight(Font.Bold).build()
        }
    }

    MouseArea {
        id: badgeArea

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
