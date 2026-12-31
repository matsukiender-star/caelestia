import QtQuick
import Quickshell.Io
import qs.utils
import "claudecode.js" as ClaudeCode
import "cliagents.js" as CliAgents

Process {
    id: root

    property string chatId
    property string msgId
    // A provider from cliagents.js, or empty for Claude Code.
    property string agent
    property bool stopped: false
    // The ClaudeLive that reads for this reply; without one it runs its own process.
    property var live: null
    // The folder and account its session belongs to.
    property string place
    readonly property var stream: ClaudeCode.createState(CliAgents.agents[agent])
    readonly property var agentState: CliAgents.createState()
    property real startedAt: 0
    property int outputTokens: 0
    property bool toolRunning: false

    signal textUpdated(text: string)
    signal thoughtUpdated(text: string)
    signal toolsUpdated(tools: var)
    signal toolStarted(name: string)
    signal toolsDone
    signal progressed(text: string)
    signal outputTokensUpdated(count: int)
    signal usageUpdated(usage: string)
    signal completed(reply: var)
    signal ended

    function stop(): void {
        stopped = true;
        if (live) {
            live.interrupt();
            close(0);
        } else {
            running = false;
        }
    }

    function read(line: string): void {
        const lines = root.agent === "" ? [line] : CliAgents.translate(root.agent, root.agentState, line).map(e => JSON.stringify(e));
        for (let i = 0; i < lines.length; i++)
            root.dispatch(ClaudeCode.handleLine(root.stream, lines[i]));
        if (root.live && root.stream.done)
            root.ended();
    }

    function close(code: int): void {
        const reply = ClaudeCode.handleExit(root.stream, code, root.stopped);
        if (reply)
            completed(reply);
        ended();
    }

    function dispatch(updates: var): void {
        for (let i = 0; i < updates.length; i++) {
            const u = updates[i];
            switch (u.type) {
            case "text": textUpdated(u.text); break;
            case "thought": thoughtUpdated(u.text); break;
            case "tools": toolsUpdated(u.tools); break;
            case "toolStarted": toolStarted(u.name); break;
            case "toolsDone": toolsDone(); break;
            case "progress": progressed(u.text); break;
            case "tokens": outputTokensUpdated(u.count); break;
            case "usage": usageUpdated(u.text); break;
            case "finished": completed(u.reply); break;
            }
        }
    }

    stdout: SplitParser {
        onRead: line => root.read(line)
    }
    stderr: SplitParser {
        onRead: line => {
            const t = (line || "").trim();
            if (t === "")
                return;
            root.stream.errAcc += t + "\n";
            Logger.log("[" + (root.agent || "ClaudeCode") + "] " + t);
        }
    }

    onExited: code => root.close(code)
}
