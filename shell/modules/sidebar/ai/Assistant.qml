import QtQuick
import Quickshell
import Caelestia.Config
import qs.services
import "claudecode.js" as ClaudeCode
import "claudelive.js" as Live
import "cliagents.js" as CliAgents

// The assistant without its looks: the parts that answer a chat, and what
// sending, stopping and switching chats means for them.
Scope {
    id: root

    readonly property ChatState chat: ChatState {}
    readonly property ApiKeys keys: ApiKeys {}
    readonly property ClaudeAccounts accounts: ClaudeAccounts {}
    readonly property ModelCatalog models: ModelCatalog {
        chat: root.chat
        keys: root.keys
        accounts: root.accounts
    }
    readonly property CliRuns cli: CliRuns {
        chat: root.chat
        models: root.models
        accounts: root.accounts
    }
    readonly property ToolRunner tools: ToolRunner {
        chat: root.chat
    }
    readonly property ApiChat api: ApiChat {
        chat: root.chat
        models: root.models
        keys: root.keys
        tools: root.tools
    }
    readonly property PromptSuggester suggester: PromptSuggester {
        chat: root.chat
        accounts: root.accounts
        cli: root.cli
    }
    readonly property Attachments attachments: Attachments {}
    readonly property SlashCommands commands: SlashCommands {
        chat: root.chat
        accounts: root.accounts
        cli: root.cli
    }

    // Emitted when another chat is on screen.
    signal chatShown

    function send(text: string): void {
        const paths = root.chat.isClaudeCode ? root.attachments.pending.map(a => a.path) : [];
        if (text.trim() === "" && paths.length === 0)
            return;
        if (root.chat.usesCli && paths.length === 0 && root.runCommand(text))
            return;
        root.attachments.take();
        root.suggester.clear();
        root.api.cancelRetry();
        root.chat.store.append(root.chat.chatId, { isUser: true, text, attachments: paths.join("\n") });
        root.chat.scrollToEnd();

        if (!root.chat.usesCli) {
            root.api.send(null);
            return;
        }
        root.chat.begin("Thinking...");
        if (root.chat.isClaudeCode) {
            root.cli.send(ClaudeCode.withAttachmentList(text, paths), paths, false);
            return;
        }
        const typed = Live.split(text);
        const command = typed && root.commands.offered.find(c => c.name.toLowerCase() === typed.name);
        root.cli.send(command ? CliAgents.commandPrompt(root.chat.provider, command, typed.arg) : text, paths, !!command);
    }

    // The commands that act on the panel rather than on the session.
    function runCommand(text: string): bool {
        const typed = Live.split(text);
        const command = typed && root.commands.own.find(c => c.name === typed.name || c.aliases?.includes(typed.name));
        switch (command?.name) {
        case "remote-control":
            root.cli.toggleRemote();
            return true;
        case "clear":
            root.newChat();
            return true;
        case "model":
            root.choose(root.models.available, typed.arg, id => root.models.choose(id));
            return true;
        case "effort":
            root.choose(root.models.efforts, typed.arg, id => GlobalConfig.ai.claudeCodeEffort = id);
            return true;
        }
        return false;
    }

    function choose(options: var, arg: string, chosen: var): void {
        const id = Live.pick(options, arg);
        if (id !== "")
            chosen(id);
        root.chat.note(id !== "" ? qsTr("Now using %1.").arg("`" + id + "`") : qsTr("Choose one of: %1").arg(options.map(o => "`" + o + "`").join(", ")));
    }

    // Ends whatever the open chat is waiting for.
    function stop(): void {
        root.cli.stop([root.chat.chatId]);
        root.leave();
        const reply = root.chat.reply;
        if (reply)
            root.chat.store.update(reply.chatId, reply.msgId, { isFinished: true });
    }

    // A command-line agent goes on with its reply; a request ends here.
    function leave(): void {
        root.api.cancel();
        root.chat.settle();
        root.chat.thought = "";
    }

    function newChat(): void {
        root.leave();
        root.chat.store.newChat(root.cli.chatDefaults());
        root.attachments.take();
        root.chatShown();
    }

    function openChat(id: string): void {
        root.leave();
        if (!root.chat.store.open(id)) {
            root.newChat();
            return;
        }
        root.cli.resume();
        root.chatShown();
    }

    Component.onCompleted: {
        root.keys.load();
        root.models.refresh();
        root.chat.store.load();
        root.openChat(root.chat.store.sessions[0]?.id ?? "");
        AiToolCalls.onAllToolsFinished = (text, image) => root.api.send({ text, image });
    }

    Component.onDestruction: AiToolCalls.onAllToolsFinished = null

    Connections {
        function onTitleNeeded(chatId: string, firstMessage: string): void {
            if (firstMessage === "")
                return;
            if (root.chat.isClaudeCode)
                root.suggester.requestTitle(chatId, firstMessage);
            else if (root.chat.isCliAgent)
                // Asking these for a title would cost a whole agent run.
                root.chat.setTitle(chatId, firstMessage);
            else
                root.api.requestTitle(chatId, firstMessage);
        }

        target: root.chat.store
    }

    Connections {
        function onProviderChanged(): void {
            root.api.cancelRetry();
            root.suggester.clear();
        }

        target: root.chat
    }
}
