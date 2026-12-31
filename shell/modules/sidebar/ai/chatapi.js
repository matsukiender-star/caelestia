.pragma library

// The HTTP chat protocols the assistant speaks: what a request carries and how
// a streamed answer reads. `wire` is "anthropic", "openai" or "ollama". No QML
// types here, so this can be tested on its own; ApiChat.qml does the sending.

var titlePrompt = "You are a title generator. Output ONLY a 2-4 word title representing the user's message. NO quotes, NO explanation.";

function imagePart(wire, jpeg) {
    if (wire === "anthropic")
        return { type: "image", source: { type: "base64", media_type: "image/jpeg", data: jpeg } };
    return { type: "image_url", image_url: { url: "data:image/jpeg;base64," + jpeg } };
}

// `toolResult` is what the tools answered: { text, image }, or null.
function chatBody(wire, model, system, history, toolResult) {
    var messages = history.map(function (m) {
        return { role: m.isUser ? "user" : "assistant", content: m.text || "" };
    });
    if (wire === "anthropic")
        messages = messages.filter(function (m) { return m.content !== ""; });

    if (toolResult) {
        var message = { role: "user", content: toolResult.text };
        if (toolResult.image && wire === "ollama")
            message.images = [toolResult.image];
        else if (toolResult.image)
            message.content = [{ type: "text", text: toolResult.text }, imagePart(wire, toolResult.image)];
        messages.push(message);
    }

    if (wire === "anthropic")
        return { model: model, max_tokens: 4096, system: system, messages: messages, stream: true };
    return { model: model, messages: [{ role: "system", content: system }].concat(messages), stream: true };
}

function titleBody(wire, model, firstMessage) {
    var ask = "Message: " + firstMessage.substring(0, 200) + "\nTitle:";
    if (wire === "anthropic")
        return { model: model, max_tokens: 32, system: titlePrompt, messages: [{ role: "user", content: ask }] };
    if (wire === "ollama")
        return { model: model, system: titlePrompt, prompt: ask, stream: false };
    return { model: model, messages: [{ role: "system", content: titlePrompt }, { role: "user", content: ask }], stream: false };
}

function titleFrom(wire, json) {
    if (wire === "anthropic")
        return ((json.content || [])[0] || {}).text || "";
    if (wire === "ollama")
        return json.response || "";
    return (((json.choices || [])[0] || {}).message || {}).content || "";
}

function createStream(wire) {
    return { wire: wire, read: 0, raw: "", thought: "", errors: [] };
}

// Text and reasoning one event adds. Unknown events add nothing.
function delta(st, event) {
    if (st.wire === "ollama") {
        var message = event.message || {};
        return { text: message.content, thought: message.thinking || message.reasoning || message.reasoning_content };
    }
    if (event.error) {
        st.errors.push(JSON.stringify(event.error));
        return {};
    }
    if (st.wire === "anthropic") {
        var part = event.type === "content_block_delta" ? event.delta || {} : {};
        return { text: part.text, thought: part.thinking };
    }
    var choice = ((event.choices || [])[0] || {}).delta || {};
    return { text: choice.content, thought: choice.reasoning_content || choice.reasoning };
}

// Reads what `text`, everything received so far, holds beyond the last call.
// Returns whether the answer grew. A line that is not whole yet is left for the
// next call.
function feed(st, text, done) {
    var grew = false;
    while (st.read < text.length) {
        var end = text.indexOf("\n", st.read);
        if (end === -1 && !done)
            break;
        if (end === -1)
            end = text.length;

        var line = text.substring(st.read, end).trim();
        if (st.wire !== "ollama")
            line = line.indexOf("data:") === 0 ? line.substring(5).trim() : "";
        st.read = end + 1;
        if (line === "" || line === "[DONE]")
            continue;

        var event;
        try {
            event = JSON.parse(line);
        } catch (e) {
            st.errors.push("unreadable event");
            continue;
        }
        var added = delta(st, event);
        st.raw += added.text || "";
        st.thought += added.thought || "";
        grew = grew || !!added.text || !!added.thought;
    }
    return grew;
}

// Some models think out loud between tags inside the answer itself.
function splitThought(text, thought) {
    var open = thought === "" ? text.indexOf("<think>") : -1;
    if (open === -1)
        return { text: text.trim(), thought: thought.trim() };
    var close = text.indexOf("</think>", open);
    return {
        text: (text.substring(0, open) + (close === -1 ? "" : text.substring(close + 8))).trim(),
        thought: text.substring(open + 7, close === -1 ? text.length : close).trim()
    };
}

function isDailyQuota(body) {
    return /PerDay|per day/i.test(body || "");
}

function retryDelaySeconds(header, body) {
    var asked = parseFloat(header) || parseFloat((/retry in ([0-9.]+)\s*s/i.exec(body || "") || [])[1]);
    return asked ? Math.max(1, Math.round(asked + 0.5)) : 15;
}

// The first line of whatever explanation the provider sent with an error.
function errorDetail(body) {
    try {
        var json = JSON.parse(body);
        var error = (Array.isArray(json) ? json[0] || {} : json).error || {};
        var meta = error.metadata || {};
        var detail = meta.raw ? (meta.provider_name ? meta.provider_name + ": " : "") + meta.raw : error.message || (typeof error === "string" ? error : "");
        return String(detail).split("\n")[0];
    } catch (e) {
        return "";
    }
}
