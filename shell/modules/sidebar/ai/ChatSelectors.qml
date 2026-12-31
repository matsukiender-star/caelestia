pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.components.filedialog
import qs.services
import "claudecode.js" as ClaudeCode
import "cliagents.js" as CliAgents
import "providers.js" as Providers

// Who answers and how: provider, model, permissions, working directory and how
// much of the limits is used.
Flow {
    id: root

    required property Assistant assistant

    readonly property ChatState chat: root.assistant.chat
    readonly property ModelCatalog models: root.assistant.models
    readonly property CliRuns cli: root.assistant.cli
    readonly property real buttonHeight: modelButton.height

    function modeLabel(mode: string): string {
        switch (mode) {
        case "bypassPermissions":
            return qsTr("Bypass");
        case "acceptEdits":
            return qsTr("Accept edits");
        case "auto":
            return qsTr("Auto");
        case "plan":
            return qsTr("Plan");
        case "default":
            return root.chat.isCliAgent ? qsTr("Read-only") : qsTr("Default");
        }
        return mode;
    }

    spacing: Tokens.spacing.small
    onVisibleChanged: {
        if (visible)
            usageRing.refresh();
    }

    ChoiceButton {
        visible: root.chat.providers.length > 1
        choices: root.chat.providers
        current: root.chat.provider
        labelOf: id => Providers.get(id).name
        fallbackIcon: "cloud"
        fallbackText: qsTr("Provider")
        onChosen: id => GlobalConfig.ai.defaultProvider = id
    }

    ChoiceButton {
        id: modelButton

        choices: root.models.available
        current: root.models.current
        labelOf: id => root.models.label(id)
        fallbackIcon: "smart_toy"
        fallbackText: qsTr("Select Model")
        onChosen: id => root.models.choose(id)
    }

    Repeater {
        model: root.models.usesOrchestrator ? ["planner", "executor"] : []

        ChoiceButton {
            required property string modelData

            choices: root.models.roleModels(modelData)
            current: root.models.roleModel(modelData)
            labelOf: id => root.models.label(id)
            choiceIcon: fallbackIcon
            fallbackIcon: modelData === "planner" ? "architecture" : "construction"
            fallbackText: modelData === "planner" ? qsTr("Planner") : qsTr("Executor")
            onChosen: id => root.models.chooseFor(root.chat.provider + ":" + modelData, id)
        }
    }

    ChoiceButton {
        visible: root.models.efforts.length > 0
        choices: root.models.efforts
        current: GlobalConfig.ai.claudeCodeEffort || "default"
        fallbackIcon: "neurology"
        fallbackText: qsTr("Effort")
        onChosen: id => GlobalConfig.ai.claudeCodeEffort = id
    }

    ChoiceButton {
        visible: root.chat.isClaudeCode && root.assistant.accounts.ids.length > 1
        choices: root.assistant.accounts.ids
        current: root.assistant.accounts.active
        labelOf: id => root.assistant.accounts.label(id)
        fallbackIcon: "person"
        fallbackText: qsTr("Account")
        onChosen: id => GlobalConfig.ai.activeClaudeAccount = id
    }

    ChoiceButton {
        visible: root.chat.usesCli
        choices: root.cli.modes
        current: root.cli.mode
        labelOf: mode => root.modeLabel(mode)
        fallbackIcon: "shield"
        fallbackText: qsTr("Permissions")
        onChosen: mode => root.cli.setMode(mode)
    }

    IconTextButton {
        visible: root.chat.usesCli
        implicitHeight: root.buttonHeight
        type: IconTextButton.Tonal
        isToggle: true
        checked: root.cli.mode === root.cli.autoMode
        icon: "bolt"
        text: qsTr("Auto")
        accessibleName: qsTr("Auto mode: edit files and run commands without asking")
        onClicked: root.cli.setMode(checked ? "default" : root.cli.autoMode)
    }

    RoundButton {
        visible: root.chat.usesCli
        implicitWidth: Math.min(folder.implicitWidth + Tokens.padding.medium * 2, 220)
        onClicked: folderDialog.open()

        RowLayout {
            id: folder

            anchors.fill: parent
            anchors.leftMargin: Tokens.padding.medium
            anchors.rightMargin: Tokens.padding.medium
            spacing: Tokens.spacing.small

            MaterialIcon {
                text: "folder"
                color: Colours.palette.m3onSecondaryContainer
                font: Tokens.font.icon.small
            }

            StyledText {
                Layout.fillWidth: true
                text: root.cli.workingDirectory === root.cli.home ? "~" : ClaudeCode.shortPaths(root.cli.workingDirectory, root.cli.home)
                color: Colours.palette.m3onSecondaryContainer
                font: Tokens.font.label.medium
                elide: Text.ElideMiddle
            }
        }

        FileDialog {
            id: folderDialog

            selectFolder: true
            title: qsTr("Working directory")
            onAccepted: path => root.cli.setWorkingDirectory(path)
        }
    }

    RoundButton {
        visible: root.chat.isClaudeCode
        onClicked: root.cli.openInTerminal()

        MaterialIcon {
            anchors.centerIn: parent
            text: "terminal"
            color: Colours.palette.m3onSecondaryContainer
            font: Tokens.font.icon.small
        }
    }

    RoundButton {
        visible: root.chat.isClaudeCode
        color: root.cli.currentLive?.connected ? Colours.palette.m3primary : Colours.tPalette.m3secondaryContainer
        opacity: root.cli.currentLive || !root.chat.typing ? 1 : 0.5
        Accessible.role: Accessible.Button
        Accessible.name: qsTr("Remote Control")
        onClicked: root.cli.toggleRemote()

        MaterialIcon {
            anchors.centerIn: parent
            text: root.cli.currentLive ? "phonelink_ring" : "smartphone"
            color: root.cli.currentLive?.connected ? Colours.palette.m3onPrimary : Colours.palette.m3onSecondaryContainer
            font: Tokens.font.icon.small
        }
    }

    UsageRing {
        id: usageRing

        readonly property var saved: root.chat.store.currentProp("contextUsage")
        readonly property var session: root.chat.store.currentProp("cliSession")

        visible: root.chat.usesCli
        implicitHeight: root.buttonHeight
        provider: root.chat.provider
        options: ({
                bin: root.assistant.accounts.bin,
                launcher: CliAgents.launcher,
                sessionId: session?.provider === root.chat.provider ? session.id : ""
            })
        environment: root.chat.isClaudeCode ? root.assistant.accounts.environment : ({})
        chatContext: saved?.provider === root.chat.provider ? saved : null
    }

    UsageCard {
        ring: usageRing
        visible: usageRing.visible && usageRing.open
        width: root.width
    }

    Connections {
        function onUsageChanged(): void {
            usageRing.refresh();
        }

        target: root.cli
    }

    // A round button beside the menus.
    component RoundButton: StyledRect {
        id: button

        signal clicked

        implicitWidth: root.buttonHeight
        implicitHeight: root.buttonHeight
        radius: Tokens.rounding.full
        color: Colours.tPalette.m3secondaryContainer

        StateLayer {
            radius: Tokens.rounding.full
            color: Colours.palette.m3onSecondaryContainer
            onClicked: button.clicked()
        }
    }
}
