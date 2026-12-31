pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services

// It's a toggle, so it changes shape with its state: fully round on the week,
// squarer on the countdown, squarer still while pressed. The days left sit in
// a nested badge whose corners follow the chip's (inner = outer - inset).
StyledRect {
    id: root

    required property real fontScale
    required property int week

    readonly property var next: Countdowns.upcoming[0] ?? null
    readonly property bool showCountdown: Chrono.chipCountdown && next !== null
    readonly property int daysLeft: next ? Countdowns.daysUntil(next.date) : 0
    readonly property bool today: showCountdown && daysLeft === 0
    readonly property real inset: Tokens.padding.extraSmall
    readonly property real weekWidth: weekLabel.implicitWidth + Tokens.padding.medium * 2
    readonly property real cdFixed: Tokens.padding.small + cdIcon.implicitWidth + Tokens.spacing.small * 2 + cdBadge.implicitWidth + inset
    // The chip asks for its natural width but may shrink (the date column
    // can't), so a long countdown name is cut to whatever width it gets
    // instead of pushing the popout wider.
    readonly property real naturalWidth: weekWidth + (cdFixed + nameMetrics.advanceWidth - weekWidth) * f
    readonly property real maxText: Math.max(0, width - cdFixed)
    property real face: showCountdown ? 1 : 0
    readonly property real f: Math.max(0, Math.min(1, face))

    Layout.fillWidth: true
    Layout.preferredWidth: naturalWidth
    Layout.maximumWidth: naturalWidth
    Layout.minimumWidth: weekWidth
    implicitWidth: naturalWidth
    implicitHeight: weekLabel.implicitHeight + Tokens.padding.small * 2
    radius: chipArea.pressed ? Tokens.rounding.small : showCountdown ? Tokens.rounding.medium : height / 2
    color: showCountdown ? Colours.palette.m3primaryContainer : Colours.palette.m3tertiaryContainer
    clip: true

    Behavior on face {
        Anim {
            type: Anim.DefaultSpatial
        }
    }

    Behavior on radius {
        Anim {
            type: Anim.FastSpatial
        }
    }

    SequentialAnimation {
        id: shrug

        Anim {
            target: root
            property: "scale"
            to: 0.9
            type: Anim.FastSpatial
        }
        Anim {
            target: root
            property: "scale"
            to: 1
            type: Anim.DefaultSpatial
        }
    }

    StateLayer {
        id: chipArea

        radius: root.radius
        color: root.showCountdown ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onTertiaryContainer
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (!root.next) {
                shrug.restart();
                return;
            }
            Chrono.chipCountdown = !Chrono.chipCountdown;
            Chrono.save();
        }
    }

    StyledText {
        id: weekLabel

        anchors.horizontalCenter: parent.horizontalCenter
        y: (parent.height - height) / 2 - root.face * parent.height
        opacity: 1 - root.f
        text: qsTr("Week %1").arg(root.week)
        color: Colours.palette.m3onTertiaryContainer
        font: Tokens.font.label.builders.large.size(Tokens.font.label.large.pointSize * root.fontScale).weight(Font.Bold).build()
    }

    Item {
        id: countdownFace

        width: parent.width
        height: parent.height
        y: (1 - root.face) * parent.height
        opacity: root.f

        MaterialIcon {
            id: cdIcon

            x: Tokens.padding.small
            anchors.verticalCenter: parent.verticalCenter
            text: root.today ? "celebration" : "event"
            fill: 1
            color: Colours.palette.m3onPrimaryContainer
            fontStyle.pointSize: Tokens.font.icon.small.pointSize * root.fontScale
        }

        StyledText {
            x: cdIcon.x + cdIcon.implicitWidth + Tokens.spacing.small
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(nameMetrics.advanceWidth + 1, root.maxText)
            elide: Text.ElideRight
            text: root.next?.name ?? ""
            color: Colours.palette.m3onPrimaryContainer
            font.pointSize: Tokens.font.label.large.pointSize * root.fontScale

            TextMetrics {
                id: nameMetrics

                font.pointSize: Tokens.font.label.large.pointSize * root.fontScale
                text: root.next?.name ?? ""
            }
        }

        StyledRect {
            id: cdBadge

            anchors.right: parent.right
            anchors.rightMargin: root.inset
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: Math.max(implicitHeight, cdDays.implicitWidth + Tokens.padding.small * 2)
            implicitHeight: root.height - root.inset * 2
            radius: Math.max(0, root.radius - root.inset)
            color: root.today ? Colours.palette.m3tertiary : Colours.palette.m3primary

            StyledText {
                id: cdDays

                anchors.centerIn: parent
                text: !root.next ? "" : root.daysLeft === 0 ? qsTr("Today") : root.daysLeft === 1 ? qsTr("1 day") : qsTr("%1d").arg(root.daysLeft)
                color: root.today ? Colours.palette.m3onTertiary : Colours.palette.m3onPrimary
                font: Tokens.font.label.builders.large.size(Tokens.font.label.large.pointSize * root.fontScale).weight(Font.Bold).build()
            }
        }
    }
}
