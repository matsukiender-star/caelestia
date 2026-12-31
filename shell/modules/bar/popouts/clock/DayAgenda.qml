pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus

ColumnLayout {
    id: root

    required property real fontScale
    required property string label
    required property var events
    required property bool canAdd

    signal addRequested

    function eventTime(event: var): string {
        if (event.allDay)
            return qsTr("All day");
        return Time.clockTime(event.start);
    }

    function agendaHint(): string {
        if (!CalendarEvents.configured)
            return qsTr("No calendars yet - click to add one");
        if (CalendarEvents.errors.length > 0)
            return qsTr("Could not read %1 - click to check the address").arg(CalendarEvents.errors[0].source);

        return qsTr("No events");
    }

    function openCalendarSettings(): void {
        const pageIdx = PageCompRegistry.categoryIdxForKey("services");
        if (pageIdx < 0)
            return;

        Countdowns.adding = false;
        WindowFactory.create(null, {
            initialPageIdx: pageIdx,
            initialSubPage: "calendar"
        });
    }

    spacing: Tokens.spacing.extraSmall

    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: Tokens.padding.small
        Layout.rightMargin: Tokens.padding.extraSmall
        spacing: Tokens.spacing.small

        StyledText {
            Layout.fillWidth: true
            text: root.label
            color: Colours.palette.m3primary
            font: Tokens.font.label.builders.medium.size(Tokens.font.label.medium.pointSize * root.fontScale).weight(Font.Bold).build()
            elide: Text.ElideRight
        }

        IconButton {
            isRound: true
            icon: "add"
            type: IconButton.Text
            font: Tokens.font.icon.builders.small.size(Tokens.font.icon.small.pointSize * root.fontScale).build()
            padding: Tokens.padding.extraSmall
            disabled: !root.canAdd
            onClicked: root.addRequested()
        }
    }

    Repeater {
        model: root.events.length > 0 ? root.events : [null]

        delegate: Item {
            id: eventRow

            required property var modelData

            Layout.fillWidth: true
            implicitHeight: eventRow.modelData ? eventText.implicitHeight : hint.implicitHeight

            Column {
                id: eventText

                width: parent.width
                spacing: 0
                visible: eventRow.modelData !== null

                Row {
                    width: parent.width
                    spacing: Tokens.spacing.small

                    StyledText {
                        width: 74
                        text: eventRow.modelData ? root.eventTime(eventRow.modelData) : ""
                        color: Colours.palette.m3primary
                        font.pointSize: Tokens.font.label.small.pointSize * root.fontScale
                        elide: Text.ElideRight
                    }

                    StyledText {
                        width: parent.width - 74 - parent.spacing
                        text: eventRow.modelData?.summary ?? ""
                        color: Colours.palette.m3onSurface
                        font.pointSize: Tokens.font.body.small.pointSize * root.fontScale
                        elide: Text.ElideRight
                    }
                }

                StyledText {
                    width: parent.width - 74 - Tokens.spacing.small
                    x: 74 + Tokens.spacing.small
                    text: eventRow.modelData?.location ?? ""
                    color: Colours.palette.m3onSurfaceVariant
                    font.pointSize: Tokens.font.label.small.pointSize * root.fontScale
                    elide: Text.ElideRight
                    visible: text.length > 0
                }
            }

            StyledText {
                id: hint

                width: parent.width
                visible: eventRow.modelData === null
                text: root.agendaHint()
                color: Colours.palette.m3onSurfaceVariant
                font.pointSize: Tokens.font.body.small.pointSize * root.fontScale
                wrapMode: Text.Wrap
            }

            StateLayer {
                anchors.fill: parent
                radius: Tokens.rounding.medium
                disabled: eventRow.modelData !== null || CalendarEvents.configured
                onClicked: root.openCalendarSettings()
            }
        }
    }
}
