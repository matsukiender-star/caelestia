pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.Port
import qs.components
import qs.services

StyledRect {
    id: root

    required property var menu

    Layout.fillWidth: true
    implicitHeight: winSwitcherLayout.implicitHeight + Tokens.padding.medium * 2 * root.menu.scaleOffset
    radius: Tokens.rounding.medium * root.menu.scaleOffset
    color: Colours.tPalette.m3surfaceContainer
    clip: true

    ColumnLayout {
        id: winSwitcherLayout

        width: parent.width - Tokens.padding.medium * 2 * root.menu.scaleOffset
        x: Tokens.padding.medium * root.menu.scaleOffset
        y: Tokens.padding.medium * root.menu.scaleOffset
        spacing: Tokens.spacing.extraSmall * root.menu.scaleOffset

        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.extraSmall * root.menu.scaleOffset
            elide: Text.ElideRight
            text: qsTr("Windows (%1)").arg(root.menu.allAppWindows.length)
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.label.builders.medium.size(Tokens.font.label.medium.pointSize * root.menu.fontScale).build()
        }

        Repeater {
            model: ScriptModel {
                values: [...root.menu.allAppWindows]
            }

            delegate: StyledRect {
                id: winRow

                required property var modelData

                readonly property bool isCurrent: root.menu.hasActiveWindow && modelData?.address === root.menu.activeWindow.address

                Layout.fillWidth: true
                implicitHeight: 36 * root.menu.scaleOffset
                radius: Tokens.rounding.small * root.menu.scaleOffset
                color: winRow.isCurrent ? Colours.tPalette.m3surfaceContainerHigh : "transparent"

                StateLayer {
                    anchors.fill: parent
                    radius: winRow.radius
                    onClicked: {
                        DesktopPort.windows.focusWindow(winRow.modelData.address);
                        root.menu.close();
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Tokens.padding.small * root.menu.scaleOffset
                    anchors.rightMargin: Tokens.padding.small * root.menu.scaleOffset
                    spacing: Tokens.spacing.small * root.menu.scaleOffset

                    MaterialIcon {
                        text: winRow.isCurrent ? "radio_button_checked" : "radio_button_unchecked"
                        color: winRow.isCurrent ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                        fontStyle: Tokens.font.icon.builders.small.size(16 * root.menu.scaleOffset).build()
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: (winRow.modelData?.title && winRow.modelData.title.length > 0) ? winRow.modelData.title : root.menu.appName
                        font: Tokens.font.body.builders.small.size(Tokens.font.body.small.pointSize * root.menu.fontScale).build()
                        color: winRow.isCurrent ? Colours.palette.m3primary : Colours.palette.m3onSurface
                        elide: Text.ElideRight
                    }

                    StyledText {
                        visible: winRow.modelData?.workspace?.id !== undefined && winRow.modelData?.workspace?.id !== -1
                        text: qsTr("W%1").arg(winRow.modelData?.workspace?.id ?? "")
                        font: Tokens.font.label.builders.small.size(Tokens.font.label.small.pointSize * root.menu.fontScale).build()
                        color: Colours.palette.m3onSurfaceVariant
                    }

                    MaterialIcon {
                        text: "close"
                        color: Colours.palette.m3onSurfaceVariant
                        fontStyle: Tokens.font.icon.builders.small.size(16 * root.menu.scaleOffset).build()

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => {
                                mouse.accepted = true;
                                DesktopPort.windows.closeWindow(winRow.modelData.address);
                            }
                        }
                    }
                }
            }
        }
    }
}
