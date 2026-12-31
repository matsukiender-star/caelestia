import QtQuick
import Caelestia.Config
import qs.services
import qs.utils
import "chatapi.js" as ChatApi
import "providers.js" as Providers

// The replies that come over HTTP: one request at a time, streamed into the open
// chat, tried again when the provider asks to wait.
QtObject {
    id: root

    required property ChatState chat
    required property ModelCatalog models
    required property ApiKeys keys
    required property ToolRunner tools

    property var request: null
    // The send that waits for a rate limit to pass: { model, toolResult }.
    property var waiting: null
    property int retries: 0
    readonly property int maxRetries: 3
    property int secondsLeft: 0

    readonly property string systemPrompt: "You are a helpful AI assistant integrated into the user's desktop OS shell (Caelestia, running on KDE Plasma/Wayland)."

    readonly property Timer countdown: Timer {
        interval: 1000
        repeat: true
        onTriggered: root.countDown()
    }

    function cancelRetry(): void {
        root.countdown.stop();
        root.retries = 0;
        if (root.waiting) {
            root.waiting = null;
            root.chat.settle();
        }
    }

    function cancel(): void {
        root.cancelRetry();
        root.tools.cancel();
        const xhr = root.request;
        root.request = null;
        if (xhr)
            xhr.abort();
    }

    // `toolResult` is { text, image } when the tools answer, null for the user.
    function send(toolResult: var): void {
        const provider = root.chat.provider;
        const key = root.keys.keyFor(provider);
        if (Providers.needsKey(provider) && key === "") {
            root.chat.note("⚠️ No " + Providers.get(provider).name + " API key configured. Set the " + Providers.get(provider).env + " environment variable, or add a key in the AI settings.");
            root.chat.settle();
            return;
        }

        root.chat.begin("Thinking...");
        const reply = root.chat.startReply();
        const model = root.models.current;
        const wire = root.models.wire;
        const stream = ChatApi.createStream(wire);
        const xhr = root.post(provider, key, model, "chat", reply.chatId);
        root.request = xhr;

        xhr.onreadystatechange = () => {
            if (xhr.readyState < XMLHttpRequest.LOADING || !root)
                return;
            const done = xhr.readyState === XMLHttpRequest.DONE;
            if (xhr.status === 200 && ChatApi.feed(stream, xhr.responseText, done))
                root.show(reply, stream);
            if (!done)
                return;

            const canceled = root.request !== xhr;
            if (!canceled)
                root.request = null;
            for (const error of stream.errors)
                Logger.log("[AI] " + Providers.get(provider).name + " stream error: " + error);
            if (canceled)
                root.fail(reply, "Generation canceled");
            else if (xhr.status === 200)
                root.finish(reply, stream);
            else
                root.refused(xhr, reply, provider, { model, toolResult });
        };

        const system = root.systemPrompt + (GlobalConfig.ai.enableCelestialMode ? AiToolCalls.toolsPrompt() : "");
        const history = root.chat.store.session(reply.chatId).messages.filter(m => m.msgId !== reply.msgId);
        xhr.send(JSON.stringify(ChatApi.chatBody(wire, model, system, history, toolResult)));
    }

    function requestTitle(chatId: string, firstMessage: string): void {
        const provider = root.chat.provider;
        const key = root.keys.keyFor(provider);
        if (Providers.needsKey(provider) && key === "")
            return;
        const wire = root.models.wire;
        const model = root.models.current;
        const xhr = root.post(provider, key, model, "generate", chatId);
        xhr.onreadystatechange = () => {
            if (xhr.readyState !== XMLHttpRequest.DONE || xhr.status !== 200 || !root)
                return;
            try {
                root.chat.setTitle(chatId, ChatApi.titleFrom(wire, JSON.parse(xhr.responseText)));
            } catch (e) {
                Logger.log("[AI] unreadable title: " + e.message);
            }
        };
        xhr.send(JSON.stringify(ChatApi.titleBody(wire, model, firstMessage)));
    }

    function post(provider: string, key: string, model: string, path: string, chatId: string): var {
        const target = Providers.endpoint(provider, GlobalConfig.ai, key, model, path, chatId);
        const xhr = new XMLHttpRequest();
        xhr.open("POST", target.url);
        for (const name in target.headers)
            xhr.setRequestHeader(name, target.headers[name]);
        return xhr;
    }

    function show(reply: var, stream: var): void {
        const shown = ChatApi.splitThought(AiToolCalls.stripToolCalls(stream.raw), stream.thought);
        root.chat.store.update(reply.chatId, reply.msgId, { text: shown.text, thoughtText: shown.thought });
        // The user may have moved on to another chat.
        if (reply.chatId !== root.chat.chatId)
            return;
        root.chat.thought = shown.thought;
        if (shown.text !== "")
            root.chat.thinking = false;
        root.chat.scrollToEnd();
    }

    function finish(reply: var, stream: var): void {
        root.retries = 0;
        root.chat.store.update(reply.chatId, reply.msgId, { isFinished: true });
        const calls = GlobalConfig.ai.enableCelestialMode ? AiToolCalls.parseTextToolCalls(stream.raw) : [];
        if (calls.length === 0) {
            root.chat.settle();
            return;
        }
        root.chat.action = "Using tools...";
        if (!root.tools.runAll(calls))
            root.chat.settle();
    }

    function refused(xhr: var, reply: var, provider: string, sent: var): void {
        const body = xhr.responseText || "";
        const limited = xhr.status === 429;
        const daily = limited && ChatApi.isDailyQuota(body);
        if (limited && !daily && root.retries < root.maxRetries) {
            root.retries++;
            root.secondsLeft = ChatApi.retryDelaySeconds(xhr.getResponseHeader("Retry-After"), body);
            root.waiting = sent;
            root.announceWait();
            root.countdown.restart();
            return;
        }

        const name = Providers.get(provider).name;
        let hint = "";
        if (daily)
            hint = " This model's daily free quota is used up - it resets tomorrow. Pick another model, or use Claude Code, which is not on this quota.";
        else if (limited)
            hint = " Rate limit reached and still limited after " + root.maxRetries + " retries - wait a minute and try again.";
        else if (Providers.needsKey(provider) && (xhr.status === 401 || xhr.status === 403))
            hint = " Check your API key.";
        root.cancelRetry();
        root.fail(reply, xhr.status === 0 ? "Could not reach " + name + " - check your connection and try again." : name + " request failed (status " + xhr.status + ")." + hint + " " + ChatApi.errorDetail(body));
        root.chat.settle();
    }

    function fail(reply: var, reason: string): void {
        const text = (root.chat.store.message(reply.chatId, reply.msgId)?.text ?? "").trim();
        root.chat.store.update(reply.chatId, reply.msgId, {
            text: text === "" ? reason.trim() : text + "\n\n*[" + reason.trim() + "]*",
            isFinished: true
        });
    }

    function announceWait(): void {
        root.chat.action = qsTr("Rate limited - retrying in %1s…").arg(root.secondsLeft);
    }

    function countDown(): void {
        root.secondsLeft--;
        if (root.secondsLeft > 0) {
            root.announceWait();
            return;
        }
        root.countdown.stop();
        const sent = root.waiting;
        root.waiting = null;
        // Another model was picked meanwhile: its limits are not these.
        if (sent.model === root.models.current)
            root.send(sent.toolResult);
        else
            root.chat.settle();
    }
}
