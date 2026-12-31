import QtQuick
import Caelestia.Config
import "cliagents.js" as CliAgents
import "providers.js" as Providers

// What the open chat is doing, shared by whatever answers it and whatever draws
// it: the provider in use, the reply under way and the status line.
QtObject {
    id: root

    readonly property string provider: GlobalConfig.ai.defaultProvider || "ollama"
    readonly property var providers: Providers.enabled(GlobalConfig.ai)
    readonly property string api: Providers.get(root.provider).api
    readonly property bool isClaudeCode: root.provider === "claude-code"
    // Another command-line agent; its runs share Claude Code's machinery.
    readonly property bool isCliAgent: CliAgents.isAgent(root.provider)
    readonly property bool usesCli: root.api === "cli"

    property bool typing
    property bool thinking
    // Set from the first request until the last tool result is answered.
    property bool working
    property string action: "Thinking..."
    property string thought
    property bool thoughtExpanded
    // The reply being written: { chatId, msgId }.
    property var reply: null

    readonly property ChatStore store: ChatStore {
        provider: root.provider
    }
    readonly property string chatId: root.store.currentChatId

    readonly property var verbs: ["Thinking", "Pondering", "Musing", "Mulling", "Cogitating", "Ruminating", "Brewing", "Simmering", "Percolating", "Noodling", "Tinkering", "Puzzling", "Untangling", "Connecting dots", "Crunching", "Sketching", "Weaving", "Conjuring", "Scheming", "Distilling", "Assembling", "Wrangling", "Spelunking", "Unravelling", "Contemplating", "Deliberating", "Figuring"]

    signal scrollToEnd

    function begin(action: string): void {
        root.typing = true;
        root.thinking = true;
        root.working = true;
        root.thought = "";
        root.thoughtExpanded = false;
        root.action = action;
    }

    function settle(): void {
        root.typing = false;
        root.thinking = false;
        root.working = false;
        root.action = "Thinking...";
    }

    function randomVerb(): string {
        const others = root.verbs.filter(v => v + "…" !== root.action);
        return others[Math.floor(Math.random() * others.length)] + "…";
    }

    // Opens the message the answer goes in, dropping any that never got one.
    function startReply(): var {
        const chat = root.store.current();
        for (const m of chat.messages.filter(m => !m.isUser && !m.isFinished && m.text === "" && m.toolsJson === ""))
            root.store.remove(root.chatId, m.msgId);
        root.reply = {
            chatId: root.chatId,
            msgId: root.store.append(root.chatId, { isFinished: false })
        };
        root.scrollToEnd();
        return root.reply;
    }

    function note(text: string): void {
        root.store.append(root.chatId, { text, isNote: true });
        root.scrollToEnd();
    }

    function setTitle(chatId: string, raw: string): void {
        const title = (raw || "").trim().replace(/^"|"$/g, "").replace(/\n/g, " ");
        if (title !== "" && chatId)
            root.store.setTitle(chatId, title.length > 40 ? title.substring(0, 40) + "..." : title);
    }

    onTypingChanged: {
        if (root.typing)
            root.scrollToEnd();
    }
}
