pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import "claudecode.js" as ClaudeCode

// The details behind a UsageRing: every limit, the chat's context and notes.
StyledRect {
    id: root

    required property UsageRing ring

    readonly property var rows: {
        const out = ring.usage.limits.map(l => ({
            "label": windowLabel(l.window) + (l.detail ? " · " + l.detail : ""),
            "status": qsTr("%1% left").arg(Math.round((1 - l.used) * 100)),
            "hint": l.resets ? qsTr("Resets %1").arg(when(l.resets)) : "",
            "used": l.used
        }));
        const c = ring.context;
        if (c)
            out.push({
                "label": qsTr("Context"),
                "status": ClaudeCode.formatTokens(c.used) + (c.max ? " / " + ClaudeCode.formatTokens(c.max) : ""),
                "hint": "",
                "used": c.max ? c.used / c.max : -1
            });
        return out;
    }

    readonly property string footer: {
        if (rows.length === 0 && ring.usage.notes.length === 0)
            return ring.loading ? qsTr("Checking usage…") : qsTr("No usage reported yet");
        if (ring.usage.asOf > 0)
            return qsTr("As of the last reply, %1").arg(when(ring.usage.asOf));
        return ring.usage.notes.length > 0 ? qsTr("Today: %1").arg(ring.usage.notes.join(" · ")) : "";
    }

    function windowLabel(w: var): string {
        if (w === "5h")
            return qsTr("5 hours");
        if (w === "week")
            return qsTr("Week");
        return qsTr("%1 days").arg(w);
    }

    function when(t: var): string {
        return typeof t === "number" ? new Date(t).toLocaleString(Qt.locale(), "d MMM, HH:mm") : t;
    }

    implicitHeight: column.implicitHeight + Tokens.padding.medium * 2
    radius: Tokens.rounding.medium
    color: Colours.tPalette.m3surfaceContainerHigh

    ColumnLayout {
        id: column

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Tokens.padding.medium
        spacing: Tokens.spacing.medium

        Repeater {
            model: root.rows

            ColumnLayout {
                id: row

                required property var modelData

                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                RowLayout {
                    Layout.fillWidth: true

                    StyledText {
                        Layout.fillWidth: true
                        text: row.modelData.label
                        font: Tokens.font.label.medium
                        elide: Text.ElideRight
                    }

                    StyledText {
                        text: row.modelData.status
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.label.medium
                    }
                }

                StyledRect {
                    Layout.fillWidth: true
                    visible: row.modelData.used >= 0
                    implicitHeight: 6
                    radius: Tokens.rounding.full
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.15)

                    StyledRect {
                        width: parent.width * Math.min(1, Math.max(0, row.modelData.used))
                        height: parent.height
                        radius: Tokens.rounding.full
                        color: row.modelData.used > 0.85 ? Colours.palette.m3error : Colours.palette.m3primary
                    }
                }

                StyledText {
                    visible: row.modelData.hint !== ""
                    text: row.modelData.hint
                    color: Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.label.small
                }
            }
        }

        StyledText {
            Layout.fillWidth: true
            visible: root.footer !== ""
            text: root.footer
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.label.small
            wrapMode: Text.WordWrap
        }
    }
}
