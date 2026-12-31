import QtQuick
import Quickshell.Io
import "claudelive.js" as Live

// The slash commands of Claude Code, asked of the CLI itself so that skills and
// plugins are there. Asking does not reach the model.
Process {
    id: root

    required property ClaudeAccounts accounts
    required property CliRuns cli

    readonly property var own: [
        { name: "remote-control", aliases: ["rc"], hint: "", description: qsTr("Go on with this chat from your phone or the browser") },
        { name: "model", hint: qsTr("<model>"), description: qsTr("Change the model") },
        { name: "effort", hint: qsTr("<level>"), description: qsTr("Change how much the model thinks") },
        { name: "clear", aliases: ["new", "reset"], hint: "", description: qsTr("Start a new chat") }
    ]
    property var offered: []
    readonly property var list: Live.commandList(root.own, root.offered)

    // Skills depend on the folder and the account.
    readonly property string place: root.accounts.active + "\n" + root.cli.workingDirectory
    property string loadedPlace
    property string askedPlace

    function load(): void {
        if (root.running || root.loadedPlace === root.place)
            return;
        root.askedPlace = root.place;
        root.workingDirectory = root.cli.workingDirectory;
        root.stdinEnabled = true;
        root.running = true;
    }

    command: [root.accounts.bin, "-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose", "--no-session-persistence", "--settings", '{"disableAllHooks":true}']
    environment: root.accounts.environment
    stdout: SplitParser {
        onRead: line => {
            const answer = Live.answerOf(Live.parse(line) || {});
            if (!answer)
                return;
            if (!answer.error) {
                root.offered = answer.body.commands || [];
                root.loadedPlace = root.askedPlace;
            }
            root.stdinEnabled = false;
        }
    }

    onStarted: root.write(Live.request("commands", { subtype: "initialize" }))
}
