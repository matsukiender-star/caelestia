.pragma library

// How much of each CLI's quota is left. Only asks for what the CLI already
// knows; none of these commands spends tokens.

// opts: { bin, sessionId, launcher }. Null for a provider without usage.
function command(provider, opts) {
    if (provider === "claude-code")
        return [opts.bin, "-p", "/usage", "--no-session-persistence", "--output-format", "json"];
    if (provider === "antigravity-cli")
        return opts.launcher.concat(["agy", "usage", "--json"]);
    if (provider === "opencode-cli")
        return opts.launcher.concat(["opencode", "stats", "--days", "0", "--cost"]);
    if (provider === "codex-cli")
        // Codex only learns its limits from a reply and logs them in the session.
        return ["sh", "-c",
            "cd \"$HOME/.codex/sessions\" || exit; "
            + "f=$(find . -name '*.jsonl' -printf '%T@ %p\\n' | sort -rn | head -1 | cut -d' ' -f2-); "
            + "grep '\"rate_limits\":{' \"$f\" | tail -1; "
            + "[ -n \"$1\" ] && find . -name \"*$1.jsonl\" -exec grep '\"last_token_usage\":{' {} + | tail -1",
            "sh", opts.sessionId || ""];
    return null;
}

// { limits: [{ window, detail, used, resets }], notes: [string], asOf, context }.
// window is "5h", "week" or a number of days; used goes from 0 to 1; resets is
// a time in ms or the CLI's own wording.
function parse(provider, text, now) {
    var out = { limits: [], notes: [], asOf: 0, context: null };
    try {
        if (provider === "claude-code")
            parseClaude(JSON.parse(text).result || "", out);
        else if (provider === "antigravity-cli")
            parseAntigravity(JSON.parse(text).response || "", out);
        else if (provider === "codex-cli")
            parseCodex(text, out, now);
        else if (provider === "opencode-cli")
            parseOpencode(text, out);
    } catch (e) {}
    return out;
}

function parseClaude(text, out) {
    var re = /^Current (session|week)(?: \(([^)]*)\))?: (\d+)% used.*?(?:resets (.+?)(?: \([^)]*\))?)?$/gm;
    var m;
    while ((m = re.exec(text)) !== null)
        out.limits.push({
            window: m[1] === "session" ? "5h" : "week",
            detail: !m[2] || m[2] === "all models" ? "" : m[2],
            used: Number(m[3]) / 100,
            resets: m[4] || ""
        });
}

function parseAntigravity(text, out) {
    text.split("\n").forEach(line => {
        var p = line.split("\t");
        if (p.length < 3)
            return;
        out.limits.push({
            window: p[1].indexOf("Five Hour") === 0 ? "5h" : "week",
            detail: p[0].replace(/ [Mm]odels$/, ""),
            used: 1 - parseInt(p[2]) / 100,
            resets: Date.parse(p[3]) || ""
        });
    });
}

function parseCodex(text, out, now) {
    text.split("\n").forEach((line, i) => {
        var at = line.indexOf("{");
        if (at === -1)
            return;
        var evt = JSON.parse(line.substring(at));
        var info = evt.payload.info;
        // The second line belongs to this chat's own session.
        if (i > 0) {
            if (info)
                out.context = { used: info.last_token_usage.total_tokens, max: info.model_context_window };
            return;
        }
        out.asOf = Date.parse(evt.timestamp) || 0;
        var limits = evt.payload.rate_limits || {};
        [limits.primary, limits.secondary].forEach(l => {
            if (!l)
                return;
            var days = Math.round(l.window_minutes / 1440);
            var resets = l.resets_at * 1000;
            out.limits.push({
                window: l.window_minutes <= 300 ? "5h" : days === 7 ? "week" : days,
                detail: "",
                used: resets < now ? 0 : l.used_percent / 100,
                resets: resets < now ? "" : resets
            });
        });
    });
}

function parseOpencode(text, out) {
    var plain = text.replace(/\x1b\[[0-9;]*m/g, "");
    ["cost", "input", "output"].forEach(k => {
        var m = plain.match(new RegExp("^\\s*" + k + "\\s+(\\S+)\\s*$", "m"));
        if (m)
            out.notes.push(k + " " + m[1]);
    });
}

// What the ring shows: the limit closest to running out, else the context.
function headline(limits, context) {
    if (limits.length > 0)
        return Math.max.apply(null, limits.map(l => l.used));
    return context && context.max ? context.used / context.max : 0;
}
