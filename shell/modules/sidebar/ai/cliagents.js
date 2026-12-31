.pragma library

// Command-line agents other than Claude Code. Their JSON events are translated
// to Claude Code's stream-json, so claudecode.js handles the reply either way.

// Neither CLI can ask for permission without a terminal, and both run commands
// unasked by default (their plan modes only instruct the model). These rules
// are enforced by the CLI itself: read and search, nothing else. The
// modes after "plan" lift them in part or whole.
var opencodeConfig = {
    permission: {
        "*": "deny",
        read: "allow",
        grep: "allow",
        glob: "allow",
        list: "allow",
        webfetch: "allow",
        websearch: "allow"
    }
};
var antigravitySettings = {
    permissions: { deny: ["command(*)", "write_file(*)", "mcp(*)", "execute_url(*)"] }
};

var agents = {
    "opencode-cli": {
        name: "opencode CLI",
        bin: "opencode",
        modes: ["auto", "acceptEdits", "plan", "default"],
        autoMode: "auto",
        models: "opencode models",
        commands: "opencode api --standalone GET /api/command; echo; opencode api --standalone GET /api/skill"
    },
    "antigravity-cli": {
        name: "Antigravity CLI",
        bin: "agy",
        modes: ["bypassPermissions", "auto", "acceptEdits", "plan", "default"],
        autoMode: "bypassPermissions",
        models: "sed -n -e 's/^ *\"model\": *\"\\(.*\\)\".*/default\\t\\1/p' -e 's/^ *\"\\(planner\\|executor\\)\": *\"\\(.*\\)\".*/default:\\1\\t\\2/p' \"$HOME/.gemini/antigravity-cli/settings.json\"; agy models",
        commands: "agy --output-format json --print=/help; echo; agy --output-format json --print=/skills"
    },
    "codex-cli": {
        name: "Codex CLI",
        bin: "codex",
        modes: ["bypassPermissions", "auto", "plan", "default"],
        autoMode: "auto",
        models: "sed -n 's/^model *= *\"\\(.*\\)\"/default\\t\\1/p' \"$HOME/.codex/config.toml\"; cat \"$HOME/.codex/models_cache.json\"",
        commands: "codex debug prompt-input ."
    }
};

// Asks an agent for its commands and skills. None of them reaches the model.
function commandsCommand(provider) {
    return launcher.concat("sh", "-c", agents[provider].commands);
}

// Commands that need the agent's own screen, or that the panel's menus replace.
var hiddenCommands = {
    "opencode-cli": ["goal"],
    "antigravity-cli": ["help", "model", "effort", "config", "agents", "hooks", "permissions", "plugin"],
    "codex-cli": []
};

function parseCommands(provider, text) {
    var found = [];
    if (provider === "codex-cli") {
        // The skills as the model is told about them: "- name: what for (file: path)".
        var re = /(?:^|\\n)- ([\w.:-]+): ((?:(?!\\n).)*?)\(file: /g;
        for (var m = re.exec(text); m; m = re.exec(text))
            found.push({ name: m[1], description: m[2].trim() });
    } else {
        text.split("\n").forEach(line => {
            var d;
            try {
                d = JSON.parse(line);
            } catch (e) {
                return;
            }
            d = (d.command && d.command.data) || d;
            found = found.concat(d.commands || d.skills || d.data || (Array.isArray(d) ? d : []));
        });
    }
    var seen = {};
    return found.filter(c => {
        var ok = c && c.name && !seen[c.name] && hiddenCommands[provider].indexOf(c.name) === -1;
        if (ok)
            seen[c.name] = true;
        return ok;
    }).map(c => ({ name: c.name, description: c.description || "" }));
}

// What to send for a command. Only Antigravity runs them outside its own screen;
// Codex calls a skill by "$name", and opencode is told in words.
function commandPrompt(provider, command, arg) {
    if (provider === "codex-cli")
        return ("$" + command.name + " " + arg).trim();
    if (provider === "antigravity-cli")
        return ("/" + command.name + " " + arg).trim();
    return "Carry out opencode's /" + command.name + " command or skill" + (command.description ? " (" + command.description + ")" : "")
        + ". If it is defined in a file, follow that file." + (arg ? "\n\nArguments: " + arg : "");
}

function isAgent(provider) {
    return agents.hasOwnProperty(provider);
}

// Extends PATH: the session's often lacks the directories these CLIs
// install to. opencode waits for its input to end, so there is none.
var launcher = ["sh", "-c", "PATH=\"$HOME/.local/bin:$HOME/.opencode/bin:$PATH\"; exec \"$@\" </dev/null", "sh"];

function modelsCommand(provider) {
    return launcher.concat(["sh", "-c", agents[provider].models]);
}

// The output of modelsCommand(), one "id" or "id<tab>name" per line, as
// [{ id, label }]. "default" is the model the CLI is configured with.
function parseModels(text) {
    var models = [{ id: "default", label: "default" }];
    var json = (text || "").search(/^\{/m);
    if (json !== -1) {
        models = models.concat(codexModels(text.substring(json)));
        text = text.substring(0, json);
    }
    var lines = (text || "").split("\n");
    for (var i = 0; i < lines.length; i++) {
        var parts = lines[i].trim().split("\t");
        if (parts[0] === "default" && parts[1])
            models[0].label = "default (" + parts[1] + ")";
        else if (/^[^\s]+$/.test(parts[0]) && parts[0] !== "default")
            models.push({ id: parts[0], label: parts[1] || parts[0] });
    }
    return models;
}

// Codex keeps the effort apart from the model; one "model:effort" id per pair
// matches how the others list theirs.
function codexModels(json) {
    var out = [];
    try {
        JSON.parse(json).models.filter(m => m.visibility === "list").forEach(m => {
            (m.supported_reasoning_levels || []).forEach(l => out.push({
                id: m.slug + ":" + l.effort,
                label: m.display_name + " (" + l.effort + ")"
            }));
        });
    } catch (e) {}
    return out;
}

// Antigravity's Orchestrator is two models: one plans, the other carries the
// plan out. These are the families it accepts for each.
var orchestratorRoles = { planner: /neon|carbon|argon|opus/, executor: /helium|hydrogen|neon|sonnet/ };

function roleModels(models, role) {
    return models.filter(m => orchestratorRoles[role].test(m.id) && !/orchestrator/.test(m.id));
}

// The id of the model a role has in the CLI's own settings, or "".
function savedRoleModel(models, role) {
    var saved = models.find(m => m.id === "default:" + role);
    return (saved && roleModels(models, role).find(m => m.label === saved.label) || {}).id || "";
}

// The CLIs' own plan modes do not fit a chat: Antigravity's writes the plan to a
// file the read-only rules block, opencode's just refuses, Codex has none here.
var planPrompt = "Plan mode: change nothing. Study the request below and answer with a step-by-step plan for approval.\n\n";

// The command for one reply. opts: { mode, orchestrator: { planner, executor }, slash }.
// slash says that the prompt is a command to run, which has to come first in it.
// mode is one of the agent's modes, named as Claude Code's; "default" only reads.
// In "auto" Antigravity reviews the risky commands, Codex is confined to the
// working directory, and opencode allows all that its configuration does not deny.
function replyCommand(provider, prompt, sessionId, model, opts) {
    var mode = opts && agents[provider].modes.indexOf(opts.mode) !== -1 ? opts.mode : "default";
    var free = mode === "auto" || mode === "bypassPermissions";
    if (mode === "plan")
        prompt = opts.slash ? prompt + "\n\n" + planPrompt.trim() : planPrompt + prompt;
    var cmd = launcher.slice();
    var modelArgs = model && model !== "default" ? ["--model", model] : [];
    if (provider === "antigravity-cli") {
        var deny = antigravitySettings.permissions.deny;
        if (mode === "acceptEdits")
            deny = deny.filter(r => r !== "write_file(*)");
        var settings = free ? {} : { permissions: { deny: deny } };
        if (opts && opts.orchestrator)
            settings.orchestrator = opts.orchestrator;
        cmd.push("agy");
        if (!opts || !opts.slash)
            cmd.push("--disable-slash-commands");
        cmd.push("--settings", JSON.stringify(settings),
            "--output-format", "stream-json");
        if (mode === "bypassPermissions")
            cmd.push("--dangerously-skip-permissions");
        else if (mode === "auto")
            cmd.push("--mode", "auto");
        else if (mode === "acceptEdits")
            cmd.push("--mode", "accept-edits");
        cmd = cmd.concat(modelArgs);
        if (sessionId)
            cmd.push("--conversation", sessionId);
        cmd.push("--print=" + prompt);
        return cmd;
    }
    if (provider === "codex-cli") {
        cmd.push("codex", "exec");
        if (mode === "bypassPermissions")
            cmd.push("--dangerously-bypass-approvals-and-sandbox");
        else
            cmd.push("--sandbox", mode === "auto" ? "workspace-write" : "read-only");
        cmd.push("--skip-git-repo-check", "--json");
        if (modelArgs.length > 0) {
            var pair = model.split(":");
            cmd.push("--model", pair[0], "-c", "model_reasoning_effort=" + pair[1]);
        }
        if (sessionId) {
            cmd.push("resume", sessionId);
            // Resumed from an earlier run of the shell.
            if (!codexTotals[sessionId])
                codexTotals[sessionId] = null;
        }
        cmd.push("--", prompt);
        return cmd;
    }
    // A running opencode service would ignore the environment, hence --standalone.
    if (!free) {
        var rules = Object.assign({}, opencodeConfig.permission, mode === "acceptEdits" ? { edit: "allow", write: "allow" } : {});
        cmd.push("env", "OPENCODE_CONFIG_CONTENT=" + JSON.stringify({ permission: rules }));
    }
    cmd.push("opencode", "run", "--standalone", "--format", "json");
    if (free)
        cmd.push("--auto");
    cmd = cmd.concat(modelArgs);
    if (sessionId)
        cmd.push("--session", sessionId);
    cmd.push("--", prompt);
    return cmd;
}

function createState() {
    return { started: Date.now(), step: -1, input: 0, cached: 0, output: 0, cost: 0, turns: 0 };
}

// One line of the agent's output as a list of Claude Code events.
function translate(provider, st, line) {
    var evt;
    try {
        evt = JSON.parse(line);
    } catch (e) {
        return [];
    }
    if (!evt || typeof evt !== "object")
        return [];
    if (provider === "codex-cli")
        return fromCodex(st, evt);
    return provider === "antigravity-cli" ? fromAntigravity(st, evt) : fromOpencode(st, evt);
}

function messageStart() {
    return { type: "stream_event", event: { type: "message_start" } };
}

function textDelta(text) {
    return { type: "stream_event", event: { type: "content_block_delta", delta: { type: "text_delta", text: text } } };
}

// Carries only the usage of one request, for the context indicator.
function requestUsage(input, cached, output) {
    return { type: "assistant", message: { content: [], usage: {
        input_tokens: input, cache_read_input_tokens: cached, output_tokens: output
    } } };
}

function toolUse(id, name, input) {
    return { type: "assistant", message: { content: [{ type: "tool_use", id: id, name: name, input: input }] } };
}

function toolResult(id, content, isError) {
    return { type: "user", message: { content: [{ type: "tool_result", tool_use_id: id, content: content, is_error: isError }] } };
}

function errorResult(message) {
    return { type: "result", is_error: true, result: message || "Unknown error" };
}

function fromOpencode(st, evt) {
    var part = evt.part || {};
    var out = [{ type: "system", subtype: "init", session_id: evt.sessionID }];

    if (evt.type === "text") {
        out.push(messageStart(), textDelta(part.text || ""));
    } else if (evt.type === "tool_use") {
        var state = part.state || {};
        var input = state.input || {};
        var failed = state.status === "error";
        out.push(toolUse(part.id, part.tool, input.filePath ? { file_path: input.filePath } : input));
        out.push(toolResult(part.id, String((failed ? state.error : state.output) || ""), failed));
    } else if (evt.type === "step_finish") {
        var tokens = part.tokens || {};
        st.input += tokens.input || 0;
        st.cached += (tokens.cache || {}).read || 0;
        st.output += tokens.output || 0;
        st.cost += part.cost || 0;
        st.turns++;
        out.push(requestUsage(tokens.input, (tokens.cache || {}).read, tokens.output));
        if (part.reason !== "tool-calls") {
            var result = {
                type: "result",
                num_turns: st.turns,
                usage: { input_tokens: st.input, cache_read_input_tokens: st.cached, output_tokens: st.output }
            };
            if (st.cost > 0)
                result.total_cost_usd = st.cost;
            out.push(result);
        }
    } else if (evt.type === "error") {
        var err = evt.error || {};
        out.push(errorResult(err.message || (err.data || {}).message || err.name));
    }
    return out;
}

function fromAntigravity(st, evt) {
    if (evt.event === "init")
        return [{ type: "system", subtype: "init", session_id: evt.conversation_id }];

    if (evt.event === "result") {
        var r = evt.result || {};
        // Its own totals are those of the whole conversation.
        var usage = r.usage || {};
        if (st.turns > 0)
            usage = { input_tokens: st.input, cache_read_tokens: st.cached, output_tokens: st.output };
        if (r.status !== "SUCCESS")
            return [errorResult(r.error ? (r.error.message || String(r.error)) : r.response || r.status)];
        return [{
            type: "result",
            result: r.response || "",
            duration_ms: Date.now() - st.started,
            num_turns: 1,
            usage: {
                input_tokens: usage.input_tokens,
                cache_read_input_tokens: usage.cache_read_tokens,
                output_tokens: usage.output_tokens
            }
        }];
    }

    var step = evt.step_update || {};
    var out = [];
    if (step.step_type === "agent_response" && step.state === "DONE" && step.usage) {
        st.input += step.usage.input_tokens || 0;
        st.cached += step.usage.cache_read_tokens || 0;
        st.output += step.usage.output_tokens || 0;
        st.turns++;
    }
    if (step.step_type === "agent_response" && step.text_delta) {
        if (step.step_index !== st.step)
            out.push(messageStart());
        st.step = step.step_index;
        out.push(textDelta(step.text_delta));
        if (step.usage)
            out.push(requestUsage(step.usage.input_tokens, step.usage.cache_read_tokens, step.usage.output_tokens));
    } else if (step.step_type === "tool") {
        var info = step.tool_info || {};
        var params = info.parameters || {};
        var id = "step" + step.step_index;
        out.push(toolUse(id, step.tool_name, params.CommandLine ? { command: params.CommandLine } : params));
        if (step.state === "DONE" || step.state === "ERROR")
            out.push(toolResult(id, info.error ? info.error.message : String(info.output || ""), step.state === "ERROR"));
    }
    return out;
}

// Codex reports the totals of the whole conversation, so each reply takes away
// the ones before it: by session, null when they are not known.
var codexTotals = {};

function codexUsage(thread, usage) {
    var last = codexTotals[thread];
    codexTotals[thread] = usage;
    if (last === null)
        return undefined;
    // input_tokens already counts the cached ones.
    return {
        input_tokens: usage.input_tokens - (last ? last.input_tokens : 0),
        output_tokens: usage.output_tokens - (last ? last.output_tokens : 0)
    };
}

function fromCodex(st, evt) {
    if (evt.type === "thread.started") {
        st.thread = evt.thread_id;
        return [{ type: "system", subtype: "init", session_id: evt.thread_id }];
    }
    if (evt.type === "turn.completed")
        return [{ type: "result", num_turns: 1, usage: evt.usage ? codexUsage(st.thread, evt.usage) : undefined }];
    if (evt.type === "turn.failed")
        return [errorResult((evt.error || {}).message)];

    var item = evt.item || {};
    if (evt.type === "item.completed" && item.type === "agent_message")
        return [messageStart(), textDelta(item.text || "")];
    if (item.type !== "command_execution")
        return [];
    var out = [toolUse(item.id, "shell", { command: item.command })];
    if (evt.type === "item.completed")
        out.push(toolResult(item.id, item.aggregated_output || "", item.status === "failed"));
    return out;
}
