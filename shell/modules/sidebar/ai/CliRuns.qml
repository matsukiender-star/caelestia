pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import qs.utils
import "claudecode.js" as ClaudeCode
import "claudelive.js" as Live
import "cliagents.js" as CliAgents
import "providers.js" as Providers

// The replies written by a command-line agent, Claude Code included. A run
// belongs to its chat and goes on while another one is open.
Scope {
    id: root

    required property ChatState chat
    required property ModelCatalog models
    required property ClaudeAccounts accounts

    property var runs: ({})
    readonly property var currentRun: runs[chat.chatId] ?? null
    // The chats on Remote Control, each with a Claude Code of its own that stays open.
    property var lives: ({})
    readonly property var currentLive: lives[chat.chatId] ?? null

    property int elapsed: 0

    readonly property string home: Quickshell.env("HOME") || "."
    readonly property string workingDirectory: root.chat.store.currentProp("claudeCodeCwd") || root.home
    readonly property bool bypassAllowed: GlobalConfig.ai.claudeCodeSkipPermissions
    readonly property string claudeMode: root.chat.store.currentProp("claudeCodePermissionMode") || (root.bypassAllowed ? "bypassPermissions" : "default")
    // The other agents' modes in this chat, by provider.
    readonly property var agentModes: root.chat.store.currentProp("cliModes") || ({})
    readonly property var agent: root.chat.isCliAgent ? CliAgents.agents[root.chat.provider] : null

    readonly property var modes: root.agent?.modes ?? (root.bypassAllowed ? ["bypassPermissions"] : []).concat("acceptEdits", "auto", "plan", "default")
    readonly property string mode: root.agent ? root.agentModes[root.chat.provider] || "default" : ClaudeCode.effectivePermissionMode(root.claudeMode, root.bypassAllowed)
    // What the Auto button turns on.
    readonly property string autoMode: root.agent?.autoMode ?? "auto"

    signal usageChanged

    // What a new chat takes over from the open one.
    function chatDefaults(): var {
        return {
            claudeCodeCwd: root.workingDirectory,
            claudeCodePermissionMode: root.claudeMode,
            cliModes: root.agentModes
        };
    }

    function modeOf(chatId: string): string {
        return ClaudeCode.effectivePermissionMode(root.chat.store.session(chatId)?.claudeCodePermissionMode, root.bypassAllowed);
    }

    // The open sessions follow at once: they can be written to from elsewhere.
    function syncModes(): void {
        for (const id in root.lives)
            root.lives[id].setMode(root.modeOf(id));
    }

    function placeOf(chatId: string): string {
        return (root.chat.store.session(chatId)?.claudeCodeCwd || root.home) + "\n" + root.accounts.active;
    }

    function setMode(mode: string): void {
        root.chat.store.setChatProps(root.chat.chatId, root.agent ? { cliModes: Object.assign({}, root.agentModes, { [root.chat.provider]: mode }) } : { claudeCodePermissionMode: mode });
        root.syncModes();
    }

    function setWorkingDirectory(path: string): void {
        const dir = (path || "").replace(/\/+$/, "") || "/";
        // The old session lives under the previous directory's project, so --resume
        // would fail; the next send seeds a fresh session with the transcript instead.
        if (dir === root.workingDirectory)
            return;
        root.hangUp([root.chat.chatId]);
        root.chat.store.setChatProps(root.chat.chatId, { claudeCodeCwd: dir, claudeCodeSessionId: "", cliSession: null, contextUsage: null });
    }

    function claudeSession(chatId: string): string {
        const s = root.chat.store.session(chatId);
        return s && (s.claudeCodeSessionAccount || "") === root.accounts.active ? s.claudeCodeSessionId || "" : "";
    }

    function openInTerminal(): void {
        const session = root.claudeSession(root.chat.chatId);
        const env = root.accounts.configDir ? ["env", "CLAUDE_CONFIG_DIR=" + root.accounts.configDir] : [];
        Launch.exec([GlobalConfig.ai.loginTerminal || "konsole", "-e", "sh", "-lc", 'cd "$1" && shift && exec "$@"', "sh", root.workingDirectory].concat(env, root.accounts.bin, session ? ["--resume", session] : []));
    }

    // slash: the prompt is one of the agent's commands.
    function send(prompt: string, attachments: var, slash: bool): void {
        root.elapsed = 0;
        root.chat.action = root.chat.randomVerb();
        const reply = root.chat.startReply();
        const chat = root.chat.store.session(reply.chatId);
        const provider = root.chat.provider;

        // Another provider's session cannot be resumed.
        const session = root.chat.isClaudeCode ? root.claudeSession(reply.chatId) : chat.cliSession?.provider === provider ? chat.cliSession.id : "";
        // A fresh session is seeded with the transcript, so the conversation carries over.
        const text = session === "" ? ClaudeCode.transcript(chat.messages) || prompt : prompt;

        const live = root.chat.isClaudeCode ? root.currentLive : null;
        if (live) {
            root.follow(live, reply);
            // Added to what the session may read, never taken away while it is open.
            live.dirs = Array.from(new Set(live.dirs.concat(attachments.map(a => a.replace(/\/[^\/]*$/, "") || "/"))));
            live.say(text, live.dirs, GlobalConfig.ai.defaultClaudeCodeModel || "default", GlobalConfig.ai.claudeCodeEffort || "default", root.mode);
            return;
        }

        const command = root.chat.isClaudeCode ? ClaudeCode.replyCommand(Object.assign(root.claudeOptions(session), {
            prompt: text,
            attachments,
            allowedTools: ["Bash", "WebFetch", "WebSearch", "Read"]
        })) : CliAgents.replyCommand(provider, text, session, root.models.current, {
            mode: root.mode,
            orchestrator: root.models.orchestrator,
            slash: slash && text === prompt
        });

        const run = sessionComponent.createObject(root, {
            chatId: reply.chatId,
            msgId: reply.msgId,
            agent: root.chat.isClaudeCode ? "" : provider,
            workingDirectory: root.workingDirectory,
            environment: root.chat.isClaudeCode ? root.accounts.environment : {},
            startedAt: Date.now(),
            place: root.placeOf(reply.chatId),
            command
        });
        if (!run) {
            root.chat.store.update(reply.chatId, reply.msgId, {
                text: "⚠️ Failed to launch " + Providers.get(provider).name + ": " + sessionComponent.errorString(),
                isFinished: true
            });
            root.chat.settle();
            return;
        }
        root.setRun(reply.chatId, run);
        run.running = true;
    }

    function claudeOptions(session: string): var {
        return {
            bin: root.accounts.bin,
            permissionMode: root.claudeMode,
            bypassAllowed: root.bypassAllowed,
            model: GlobalConfig.ai.defaultClaudeCodeModel,
            effort: GlobalConfig.ai.claudeCodeEffort,
            sessionId: session
        };
    }

    // Opens the open chat to the user's other devices, or closes it to them.
    function toggleRemote(): void {
        const chatId = root.chat.chatId;
        if (root.currentLive) {
            root.hangUp([chatId]);
            root.note(chatId, qsTr("Remote Control is off."));
            return;
        }
        if (root.currentRun)
            return;
        const live = liveComponent.createObject(root, {
            chatId,
            title: root.chat.store.session(chatId).title,
            noteId: root.note(chatId, qsTr("Turning on Remote Control…")),
            workingDirectory: root.workingDirectory,
            environment: root.accounts.environment,
            command: ClaudeCode.liveCommand(root.claudeOptions(root.claudeSession(chatId)))
        });
        root.lives = root.withEntry(root.lives, chatId, live);
        live.running = true;
    }

    function hangUp(chatIds: var): void {
        for (const id of chatIds) {
            root.lives[id]?.close();
            root.lives = root.withEntry(root.lives, id, null);
        }
    }

    function note(chatId: string, text: string): string {
        const id = root.chat.store.append(chatId, { text, isNote: true });
        if (chatId === root.chat.chatId)
            root.chat.scrollToEnd();
        return id;
    }

    // Has a reply written from what a session on Remote Control says next.
    function follow(live: var, reply: var): void {
        root.setRun(reply.chatId, sessionComponent.createObject(root, {
            chatId: reply.chatId,
            msgId: reply.msgId,
            agent: "",
            live,
            place: root.placeOf(reply.chatId),
            startedAt: Date.now()
        }));
    }

    // The same for an answer nobody asked for in this panel.
    function followRemote(live: var): void {
        if (live.chatId !== root.chat.chatId) {
            root.follow(live, { chatId: live.chatId, msgId: root.chat.store.append(live.chatId, { isFinished: false }) });
            return;
        }
        root.elapsed = 0;
        root.chat.begin(root.chat.randomVerb());
        root.follow(live, root.chat.startReply());
    }

    // Picks up the status line of a chat whose reply is still being written.
    function resume(): void {
        const run = root.currentRun;
        if (!run)
            return;
        root.chat.begin(root.chat.randomVerb());
        root.chat.thinking = false;
        root.chat.reply = { chatId: run.chatId, msgId: run.msgId };
        root.tick();
    }

    function stop(chatIds: var): void {
        for (const id of chatIds)
            root.runs[id]?.stop();
    }

    function setRun(chatId: string, run: var): void {
        root.runs = root.withEntry(root.runs, chatId, run);
    }

    function withEntry(map: var, key: string, value: var): var {
        const copy = Object.assign({}, map);
        if (value)
            copy[key] = value;
        else
            delete copy[key];
        return copy;
    }

    function tick(): void {
        root.elapsed = Math.floor((Date.now() - root.currentRun.startedAt) / 1000);
    }

    function complete(run: var, reply: var): void {
        const store = root.chat.store;
        const provider = run.agent || "claude-code";
        const props = {};
        // The chat moved to another folder or account meanwhile; the session did not.
        const moved = run.place !== root.placeOf(run.chatId);
        if (moved)
            reply.sessionId = "";
        if (reply.sessionId && run.agent)
            props.cliSession = { provider, id: reply.sessionId };
        else if (reply.sessionId)
            Object.assign(props, { claudeCodeSessionId: reply.sessionId, claudeCodeSessionAccount: root.accounts.active });
        if (reply.context && !moved)
            props.contextUsage = Object.assign({ provider }, reply.context);
        store.setChatProps(run.chatId, props);
        const refused = run.agent ? "" : Live.refusedCommand(reply.text);
        store.update(run.chatId, run.msgId, {
            text: refused ? qsTr("%1 only works in a terminal. The terminal button above opens this chat there.").arg("`" + refused + "`") : reply.text || (reply.tools.length > 0 ? "" : run.stopped ? qsTr("(stopped)") : "(no output)"),
            toolsJson: reply.tools.length > 0 ? JSON.stringify(reply.tools) : "",
            usageText: reply.usage,
            isFinished: true
        });
        run.toolRunning = false;
        root.usageChanged();
        if (run.chatId === root.chat.chatId) {
            root.chat.settle();
            root.chat.scrollToEnd();
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.chat.typing && root.currentRun !== null
        onTriggered: root.tick()
    }

    Timer {
        interval: 4000
        repeat: true
        running: root.chat.usesCli && root.chat.typing && !(root.currentRun?.toolRunning ?? false)
        onTriggered: root.chat.action = root.chat.randomVerb()
    }

    Connections {
        function onActiveChanged(): void {
            root.hangUp(Object.keys(root.lives));
        }

        target: root.accounts
    }

    onBypassAllowedChanged: root.syncModes()

    Component {
        id: liveComponent

        ClaudeLive {
            id: live

            turn: root.runs[chatId]?.live === live ? root.runs[chatId] : null

            onOpened: url => root.chat.store.update(chatId, noteId, { text: qsTr("Remote Control is on. Go on with this chat in the Claude app, under Code, or here: %1").arg(url), isFinished: true })
            onFailed: reason => {
                root.hangUp([chatId]);
                running = false;
                root.note(chatId, "⚠️ " + qsTr("Remote Control stopped: %1").arg(reason));
            }
            onRemoteMessage: text => {
                root.chat.store.append(chatId, { isUser: true, text });
                root.chat.store.setChatProps(chatId, { provider: "claude-code" });
                if (!turn)
                    root.followRemote(live);
            }
            onAnswerStarted: root.followRemote(live)
            onEnded: code => {
                turn?.close(code);
                if (!closing) {
                    root.lives = root.withEntry(root.lives, chatId, null);
                    root.note(chatId, "⚠️ " + qsTr("Remote Control was cut off. Turn it on again with /rc."));
                }
                destroy();
            }
        }
    }

    Component {
        id: sessionComponent

        ClaudeCodeSession {
            id: session

            readonly property bool onScreen: chatId === root.chat.chatId

            function write(patch: var): void {
                root.chat.store.update(chatId, msgId, patch);
            }

            onTextUpdated: text => {
                write({ text });
                if (onScreen) {
                    root.chat.thinking = false;
                    root.chat.scrollToEnd();
                }
            }
            onThoughtUpdated: text => {
                write({ thoughtText: text });
                if (onScreen)
                    root.chat.thought = text;
            }
            onToolsUpdated: tools => {
                write({ toolsJson: tools.length > 0 ? JSON.stringify(tools) : "" });
                if (onScreen)
                    root.chat.scrollToEnd();
            }
            onToolStarted: name => {
                toolRunning = true;
                if (onScreen) {
                    root.chat.action = "Running " + name + "…";
                    root.chat.thinking = true;
                }
            }
            onToolsDone: {
                toolRunning = false;
                if (onScreen)
                    root.chat.action = root.chat.randomVerb();
            }
            onProgressed: text => {
                const shown = ClaudeCode.shortPaths(text, root.home);
                if (onScreen)
                    root.chat.action = shown.length > 40 ? shown.substring(0, 40) + "…" : shown;
            }
            onOutputTokensUpdated: count => outputTokens = count
            onUsageUpdated: usage => write({ usageText: usage })
            onCompleted: reply => root.complete(session, reply)
            onEnded: {
                if (root.runs[chatId] === session)
                    root.setRun(chatId, null);
                destroy();
            }
        }
    }
}
