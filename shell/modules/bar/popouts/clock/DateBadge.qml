pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services

StyledRect {
    id: root

    required property string dateKey
    required property real fontScale
    required property color fill
    required property color ink
    required property bool showDays
    readonly property int daysLeft: Countdowns.daysUntil(dateKey)
    readonly property date day: new Date(dateKey + "T00:00:00")

    implicitWidth: Tokens.padding.large * 3.5
    implicitHeight: implicitWidth
    radius: Tokens.rounding.large
    color: fill

    ColumnLayout {
        anchors.centerIn: parent
        spacing: -2
        visible: !(root.showDays && root.daysLeft === 0)

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: !root.showDays ? root.day.getDate() : root.daysLeft >= 1000 ? Math.round(root.daysLeft / 365) : root.daysLeft
            color: root.ink
            font: Tokens.font.title.builders.medium.size(Tokens.font.title.medium.pointSize * root.fontScale).weight(Font.Bold).build()
        }

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: !root.showDays ? Time.locale.toString(root.day, "MMM") : root.daysLeft >= 1000 ? qsTr("years") : root.daysLeft === 1 ? qsTr("day") : qsTr("days")
            color: root.ink
            font.pointSize: Tokens.font.label.small.pointSize * root.fontScale
        }
    }

    MaterialIcon {
        anchors.centerIn: parent
        visible: root.showDays && root.daysLeft === 0
        text: "celebration"
        color: root.ink
        fill: 1
        fontStyle.pointSize: Tokens.font.icon.medium.pointSize * root.fontScale
    }
}
