import QtQuick
import Quickshell.Io
import qs.utils
import "claudelive.js" as Live

// A Claude Code process that stays open between replies, so that Remote Control
// has something to connect to. Messages go in through its stdin.
Process {
    id: root

    required property string chatId
    required property string title
    // The ClaudeCodeSession writing the reply under way.
    property var turn: null
    property bool connected: false
    property bool closing: false
    // An interrupted reply still ends with a result, which nobody waits for.
    property bool skipping: false
    // Whether the model is at it, as opposed to waiting for a background task.
    property bool answering: false
    // The message that says how Remote Control is doing.
    property string noteId

    property var dirs: []
    property var sent: ({})
    property var waiting: ({})
    property int serial: 0

    signal opened(url: string)
    signal failed(reason: string)
    signal remoteMessage(text: string)
    signal answerStarted
    signal ended(code: int)

    function ask(body: var, answered: var): void {
        const id = "panel-" + ++root.serial;
        if (answered)
            root.waiting[id] = answered;
        root.write(Live.request(id, body));
    }

    // Brings the session in step with the selectors, then sends.
    function say(text: string, dirs: var, model: string, effort: string, mode: string): void {
        const turn = root.turn;
        root.ask({ subtype: "set_model", model });
        root.ask({ subtype: "apply_flag_settings", settings: { effortLevel: effort === "default" ? null : effort, permissions: { additionalDirectories: dirs } } });
        root.setMode(mode, () => {
            if (root.turn !== turn)
                return;
            const uuid = Live.newUuid();
            root.sent[uuid] = true;
            root.answering = true;
            root.write(Live.userMessage(text, uuid));
        });
    }

    // A session that kept freer permissions than the ones shown must not go on.
    function setMode(mode: string, done: var): void {
        root.ask({ subtype: "set_permission_mode", mode }, answer => {
            if (answer.error)
                root.failed(answer.error);
            else if (done)
                done();
        });
    }

    function interrupt(): void {
        if (root.closing) {
            root.running = false;
            return;
        }
        root.skipping = root.answering;
        root.ask({ subtype: "interrupt" });
    }

    // A reply under way is still finished.
    function close(): void {
        root.closing = true;
        root.ask({ subtype: "remote_control", enabled: false });
        root.stdinEnabled = false;
    }

    function read(line: string): void {
        const evt = Live.parse(line);
        if (!evt)
            return;
        const answer = Live.answerOf(evt);
        if (answer) {
            const answered = root.waiting[answer.id];
            delete root.waiting[answer.id];
            if (answered)
                answered(answer);
            else if (answer.error)
                Logger.log("[ClaudeCode] " + answer.error);
            return;
        }
        const text = Live.remoteText(evt, root.sent);
        if (text !== "")
            root.remoteMessage(text);
        if (evt.type === "result")
            root.answering = false;
        else if (Live.isAnswer(evt))
            root.answering = true;
        if (root.skipping) {
            root.skipping = evt.type !== "result";
            return;
        }
        if (!root.turn && Live.isAnswer(evt))
            root.answerStarted();
        root.turn?.read(line);
    }

    stdinEnabled: true
    stdout: SplitParser {
        onRead: line => root.read(line)
    }
    stderr: SplitParser {
        onRead: line => {
            if (line.trim() !== "")
                Logger.log("[ClaudeCode] " + line);
        }
    }

    onStarted: {
        root.ask({ subtype: "initialize" });
        root.ask({ subtype: "remote_control", enabled: true, name: root.title }, answer => {
            if (answer.error) {
                root.failed(answer.error);
                return;
            }
            root.connected = true;
            root.opened(answer.body.session_url || "https://claude.ai/code");
        });
    }
    onExited: code => root.ended(code)
}
