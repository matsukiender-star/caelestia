import QtQuick
import Quickshell.Io
import "claudelive.js" as Live
import "cliagents.js" as CliAgents

// The slash commands of the agent in use, asked of its CLI so that skills and
// plugins are there. Asking does not reach the model. The process is Claude
// Code's, which answers on its stdin.
Process {
    id: root

    required property ChatState chat
    required property ClaudeAccounts accounts
    required property CliRuns cli

    readonly property var own: (root.chat.isClaudeCode ? [
        { name: "remote-control", aliases: ["rc"], hint: "", description: qsTr("Go on with this chat from your phone or the browser") },
        { name: "effort", hint: qsTr("<level>"), description: qsTr("Change how much the model thinks") }
    ] : []).concat([
        { name: "model", hint: qsTr("<model>"), description: qsTr("Change the model") },
        { name: "clear", aliases: ["new", "reset"], hint: "", description: qsTr("Start a new chat") }
    ])
    // What each agent answered, by place.
    property var known: ({})
    property var asking: ({})
    readonly property var offered: root.known[root.place] ?? []
    readonly property var list: Live.commandList(root.own, root.offered)

    // Skills depend on the folder, and Claude Code's on the account.
    readonly property string place: [root.chat.provider, root.chat.isClaudeCode ? root.accounts.active : "", root.cli.workingDirectory].join("\n")
    property string askedPlace

    readonly property Component runner: Component {
        RunOnce {}
    }

    function learn(place: string, commands: var): void {
        root.known = Object.assign({}, root.known, { [place]: commands });
    }

    function load(): void {
        const place = root.place;
        if (root.known[place] || root.asking[place])
            return;
        if (!root.chat.isClaudeCode) {
            const provider = root.chat.provider;
            root.asking[place] = true;
            root.runner.createObject(root, {
                command: CliAgents.commandsCommand(provider),
                workingDirectory: root.cli.workingDirectory,
                running: true,
                finished: out => {
                    delete root.asking[place];
                    root.learn(place, CliAgents.parseCommands(provider, out));
                }
            });
            return;
        }
        if (root.running)
            return;
        root.askedPlace = place;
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
            if (!answer.error)
                root.learn(root.askedPlace, answer.body.commands || []);
            root.stdinEnabled = false;
        }
    }

    onStarted: root.write(Live.request("commands", { subtype: "initialize" }))
}
