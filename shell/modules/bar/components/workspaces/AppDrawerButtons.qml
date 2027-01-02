pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import qs.components
import qs.services

/// The app drawers, in a pill after the desktops.
StyledRect {
    id: root

    required property ShellScreen screen
    required property int thickness
    property bool horizontal: false
    readonly property int cellSize: thickness - Tokens.padding.extraSmall * 2

    implicitWidth: horizontal ? cells.implicitWidth + Tokens.padding.extraSmall * 2 : thickness
    implicitHeight: horizontal ? thickness : cells.implicitHeight + Tokens.padding.extraSmall * 2
    radius: Config.bar.roundedWidgets ? Tokens.rounding.small : Tokens.rounding.full
    color: Qt.alpha(Colours.tPalette.m3surfaceContainer, Config.bar.widgetBackgroundOpacity)

    Grid {
        id: cells

        anchors.centerIn: parent
        columns: root.horizontal ? AppDrawers.apps.length : 1
        spacing: Tokens.spacing.extraSmall

        Repeater {
            model: AppDrawers.apps

            StyledRect {
                id: cell

                required property var modelData
                readonly property var appWindow: AppDrawers.windowOf(modelData)
                readonly property bool open: !!appWindow && !appWindow.minimized && appWindow.output === root.screen.name

                implicitWidth: root.cellSize
                implicitHeight: root.cellSize
                radius: Tokens.rounding.full
                color: open ? Colours.palette.m3primary : "transparent"

                StateLayer {
                    radius: Tokens.rounding.full
                    Accessible.name: cell.modelData.name
                    Accessible.role: Accessible.Button
                    onClicked: AppDrawers.toggle(cell.modelData)
                }

                MaterialIcon {
                    anchors.centerIn: parent
                    text: cell.modelData.icon
                    fill: cell.open ? 1 : 0
                    color: cell.open ? Colours.palette.m3onPrimary : Colours.palette.m3onSurfaceVariant
                    opacity: cell.appWindow ? 1 : 0.5
                    fontStyle: Tokens.font.icon.builders.small.build()
                }
            }
        }
    }
}
