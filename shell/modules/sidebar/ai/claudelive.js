.pragma library

// The messages exchanged with a Claude Code process that stays open, and the
// slash commands it offers. ClaudeLive.qml and SlashCommands.qml run it.

function request(id, body) {
    return JSON.stringify({ type: "control_request", request_id: id, request: body }) + "\n";
}

function userMessage(text, uuid) {
    return JSON.stringify({ type: "user", uuid: uuid, parent_tool_use_id: null, message: { role: "user", content: text } }) + "\n";
}

function newUuid() {
    return "xxxxxxxx-xxxx-4xxx-8xxx-xxxxxxxxxxxx".replace(/x/g, () => Math.floor(Math.random() * 16).toString(16));
}

function parse(line) {
    try {
        return JSON.parse(line) || null;
    } catch (e) {
        return null;
    }
}

// The answer to a request: { id, error, body }, or null for any other event.
function answerOf(evt) {
    var r = evt.type === "control_response" ? evt.response : null;
    return r ? { id: r.request_id, error: r.subtype === "error" ? r.error || "error" : "", body: r.response || {} } : null;
}

// What somebody wrote on another device. Our own messages come back too, by the
// uuids in sent, and so do notes the CLI writes for the model.
function remoteText(evt, sent) {
    if (evt.type !== "user" || evt.parent_tool_use_id || evt.isSynthetic || evt.isMeta || !evt.message || sent[evt.uuid])
        return "";
    var content = evt.message.content;
    if (Array.isArray(content)) {
        if (content.some(b => b.type === "tool_result"))
            return "";
        content = content.filter(b => b.type === "text").map(b => b.text).join("\n");
    }
    var text = String(content || "").trim();
    return /^(\[Request interrupted|<(local-command|command-|task-notification|system-reminder))/.test(text) ? "" : text;
}

// Whether the model is answering, which it also does unasked when a background
// task ends.
function isAnswer(evt) {
    return !evt.parent_tool_use_id && (evt.type === "stream_event" || evt.type === "assistant");
}

// The commands of an initialize answer behind the panel's own, which replace
// the ones of the same name.
function commandList(own, offered) {
    var taken = {};
    own.forEach(c => [c.name].concat(c.aliases || []).forEach(n => taken[n] = true));
    return own.concat((offered || []).filter(c => c.name.indexOf("__") !== 0 && !taken[c.name]).map(c => ({
        name: c.name,
        description: c.description || "",
        hint: c.argumentHint || "",
        aliases: c.aliases || []
    })));
}

// The commands that fit what is typed, best first; none once it is more than a
// command's name.
function matching(commands, typed) {
    var m = /^\/(\S*)$/.exec(typed);
    if (!m)
        return [];
    var q = m[1].toLowerCase();
    function rank(c) {
        var names = [c.name].concat(c.aliases || []).map(n => n.toLowerCase());
        if (names.indexOf(q) !== -1)
            return 0;
        if (names[0].indexOf(q) === 0)
            return 1;
        if (names.some(n => n.indexOf(q) === 0 || n.split(":").pop().indexOf(q) === 0))
            return 2;
        return names.some(n => n.indexOf(q) !== -1) ? 3 : 4;
    }
    return commands.map((c, i) => ({ c: c, i: i, r: rank(c) })).filter(x => x.r < 4)
        .sort((a, b) => a.r - b.r || a.i - b.i).map(x => x.c);
}

// "/model opus" as { name, arg }, or null when it is not a command.
function split(text) {
    var m = /^\/([^\s\/]+)(?:\s+([\s\S]*))?$/.exec(text.trim());
    return m ? { name: m[1].toLowerCase(), arg: (m[2] || "").trim() } : null;
}

// The option somebody means: the exact one, or the first that contains it.
function pick(options, arg) {
    var a = arg.toLowerCase();
    if (a === "")
        return "";
    return options.find(o => o.toLowerCase() === a) || options.find(o => o.toLowerCase().indexOf(a) !== -1) || "";
}

// The command a reply says cannot run here, or empty.
function refusedCommand(text) {
    var m = /^(\/\S+) isn't available in this environment\.?$/.exec(text.trim());
    return m ? m[1] : "";
}
