#!/usr/bin/env bash

set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SIDEBAR="$REPO_ROOT/shell/modules/sidebar"

# The assistant's logic that does not need Qt lives in .pragma library files
# (shell/modules/sidebar/ai/*.js). run_ai_js loads them as ClaudeCode, Live, Sessions,
# Attachments, CliAgents, Usage, Providers and ChatApi, runs the given script with node's assert, and prints "ok"
# when every assertion held.
JS_PRELUDE='
const fs = require("fs");
const assert = require("assert");
function load(file) {
    const src = fs.readFileSync(process.env.AI_DIR + "/" + file, "utf8").replace(/^\.pragma library$/m, "");
    const names = [...src.matchAll(/^(?:function|var) (\w+)/gm)].map(m => m[1]);
    return new Function(src + "\nreturn {" + names.join(",") + "};")();
}
const ClaudeCode = load("claudecode.js");
const Live = load("claudelive.js");
const Sessions = load("chatsessions.js");
const Attachments = load("attachments.js");
const CliAgents = load("cliagents.js");
const Usage = load("usage.js");
const Providers = load("providers.js");
const ChatApi = load("chatapi.js");
// Feeds stream-json events to a fresh reply and collects the updates.
function stream(events) {
    const st = ClaudeCode.createState();
    const updates = [];
    for (const e of events)
        updates.push(...ClaudeCode.handleLine(st, JSON.stringify(e)));
    return { st, updates, of: type => updates.filter(u => u.type === type) };
}
// The same for the events of another command-line agent.
function agentStream(provider, events) {
    const st = CliAgents.createState();
    return stream(events.flatMap(e => CliAgents.translate(provider, st, JSON.stringify(e))));
}
const delta = text => ({ type: "stream_event", event: { type: "content_block_delta", delta: { type: "text_delta", text } } });
const messageStart = { type: "stream_event", event: { type: "message_start" } };
'

run_ai_js() {
    AI_DIR="$SIDEBAR/ai" node -e "$JS_PRELUDE"$'\n'"$1"$'\n''console.log("ok");' 2>&1
}

check_ai_js() {
    local message="$1" script="$2" out
    out="$(run_ai_js "$script")"
    [[ "$out" == "ok" ]] || fail_with_output "$message" "$out"
}

have_node() {
    command -v node >/dev/null 2>&1
}

test_text_around_a_tool_call_stays_in_separate_paragraphs() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_ai_js "text before and after a tool call should not run together, and the card sits between them" '
const r = stream([
    { type: "system", subtype: "init", session_id: "S1" },
    messageStart,
    delta("Let me look."),
    { type: "stream_event", event: { type: "content_block_start", content_block: { type: "tool_use", id: "t1", name: "Read" } } },
    { type: "assistant", message: { content: [{ type: "text", text: "Let me look." }, { type: "tool_use", id: "t1", name: "Read", input: { file_path: "/home/u/README.md" } }] } },
    { type: "user", message: { content: [{ type: "tool_result", tool_use_id: "t1", content: "hello" }] } },
    messageStart,
    delta("Found it."),
    { type: "result", result: "Found it.", num_turns: 2 }
]);
const reply = r.of("finished")[0].reply;
assert.strictEqual(reply.text, "Let me look.\n\nFound it.");
assert.strictEqual(reply.sessionId, "S1");
assert.strictEqual(reply.tools.length, 1);
assert.strictEqual(reply.tools[0].at, "Let me look.".length);
assert.strictEqual(reply.tools[0].summary, "/home/u/README.md");
assert.strictEqual(reply.tools[0].result, "hello");
assert.strictEqual(reply.tools[0].done, true);
assert.deepStrictEqual(r.of("toolStarted").map(u => u.name), ["Read", "Read"]);
assert.strictEqual(r.of("toolsDone").length, 1);
'
}

test_a_backgrounded_subagent_is_waited_for() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_ai_js "a backgrounded subagent should finish the reply only after its notification" '
const r = stream([
    { type: "assistant", message: { content: [{ type: "tool_use", id: "a1", name: "Agent", input: { description: "Find the config" } }] } },
    { type: "user", message: { content: [{ type: "tool_result", tool_use_id: "a1", content: "started" }] }, tool_use_result: { isAsync: true } },
    { type: "result", result: "", num_turns: 1, usage: { input_tokens: 10, output_tokens: 1 }, total_cost_usd: 0.01 }
]);
assert.strictEqual(r.of("finished").length, 0, "the first result must not finish the reply");
const card = r.st.tools[0];
assert.strictEqual(card.async, true);
assert.strictEqual(card.result, "", "the placeholder answer is not the report");

const more = [
    { type: "system", subtype: "task_notification", tool_use_id: "a1", status: "completed", summary: "It is in Config.qml" },
    messageStart,
    delta("Done."),
    { type: "result", result: "Done.", num_turns: 1, usage: { input_tokens: 5, output_tokens: 2 }, total_cost_usd: 0.03 },
    { type: "result", result: "", num_turns: 1, usage: { input_tokens: 1, output_tokens: 1 }, total_cost_usd: 0.04 }
];
const updates = [];
for (const e of more)
    updates.push(...ClaudeCode.handleLine(r.st, JSON.stringify(e)));
const finished = updates.filter(u => u.type === "finished");
assert.strictEqual(finished.length, 1);
assert.strictEqual(finished[0].reply.tools[0].result, "It is in Config.qml");
assert.strictEqual(finished[0].reply.usage, "2 turns · 15 in / 3 out · $0.030");
const usage = updates.filter(u => u.type === "usage");
assert.strictEqual(usage.length, 1, "a result after the reply finished only updates the usage line");
assert.strictEqual(usage[0].text, "3 turns · 16 in / 4 out · $0.040");
'
}

test_subagent_steps_are_listed_on_its_card() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_ai_js "a subagent tool call should become a step on the subagent card" '
const r = stream([
    { type: "assistant", message: { content: [{ type: "tool_use", id: "a1", name: "Task", input: { description: "Look around" } }] } },
    { type: "assistant", parent_tool_use_id: "a1", message: { content: [{ type: "tool_use", id: "s1", name: "Grep", input: { pattern: "width" } }] } },
    { type: "user", parent_tool_use_id: "a1", message: { content: [{ type: "tool_result", tool_use_id: "s1", is_error: true }] } },
    { type: "system", subtype: "task_progress", tool_use_id: "a1", description: "Reading files" }
]);
const card = r.st.tools[0];
assert.strictEqual(r.st.acc, "", "subagent events stay out of the reply text");
assert.deepStrictEqual(card.steps.map(s => [s.name, s.summary, s.done, s.isError]), [["Grep", "width", true, true]]);
assert.strictEqual(r.of("progress").pop().text, "Reading files");
'
}

test_failures_become_a_readable_reply() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_ai_js "auth problems and crashes should explain themselves" '
const auth = stream([{ type: "result", is_error: true, result: "Invalid API key · Please run /login" }]);
assert.strictEqual(auth.of("finished")[0].reply.text, ClaudeCode.authHint);

const st = ClaudeCode.createState();
st.errAcc = "error: simulated CLI failure\n";
assert.strictEqual(ClaudeCode.handleExit(st, 1, false).text,
    "⚠️ Claude Code exited with code 1.\n\n```\nerror: simulated CLI failure\n```");
assert.strictEqual(ClaudeCode.handleExit(st, 1, false), null, "a finished reply is not finished again");

const stopped = ClaudeCode.createState();
assert.strictEqual(ClaudeCode.handleExit(stopped, 143, true).text, "", "a stopped reply gets no error text");
'
}

test_other_cli_agents_reply_through_the_same_handler() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_ai_js "opencode and Antigravity events should become text, tool cards, usage and a session" '
const oc = agentStream("opencode-cli", [
    { type: "text", sessionID: "ses_1", part: { type: "text", text: "Let me look." } },
    { type: "tool_use", sessionID: "ses_1", part: { id: "p1", tool: "read", state: { status: "completed", input: { filePath: "/a/b" }, output: "hello" } } },
    { type: "step_finish", sessionID: "ses_1", part: { reason: "tool-calls", cost: 0, tokens: { input: 10, output: 2, cache: { read: 5 } } } },
    { type: "text", sessionID: "ses_1", part: { type: "text", text: "Found it." } },
    { type: "step_finish", sessionID: "ses_1", part: { reason: "stop", cost: 0, tokens: { input: 1, output: 3, cache: { read: 0 } } } }
]).of("finished");
assert.strictEqual(oc.length, 1, "a step that ends in tool calls does not finish the reply");
assert.strictEqual(oc[0].reply.text, "Let me look.\n\nFound it.");
assert.strictEqual(oc[0].reply.sessionId, "ses_1");
assert.strictEqual(oc[0].reply.usage, "2 turns · 16 in / 5 out");
assert.deepStrictEqual(oc[0].reply.tools.map(t => [t.name, t.summary, t.result, t.isError]), [["read", "/a/b", "hello", false]]);

const step = s => ({ event: "step_update", step_update: s });
const tool = { step_index: 2, step_type: "tool", tool_name: "run_command" };
const params = { CommandLine: "touch x" };
const agy = agentStream("antigravity-cli", [
    { event: "init", conversation_id: "c1", init: {} },
    step({ step_index: 1, step_type: "agent_response", state: "ACTIVE", text_delta: "Tr" }),
    step({ step_index: 1, step_type: "agent_response", state: "DONE", text_delta: "ying.\n" }),
    step(Object.assign({ state: "ACTIVE", tool_info: { parameters: params } }, tool)),
    step(Object.assign({ state: "ERROR", tool_info: { parameters: params, error: { message: "Permission denied" } } }, tool)),
    step({ step_index: 3, step_type: "agent_response", state: "ACTIVE", text_delta: "Blocked." }),
    { event: "result", result: { status: "SUCCESS", response: "Trying.\nBlocked.", duration_seconds: 2, num_turns: 1, usage: { input_tokens: 9, cache_read_tokens: 3, output_tokens: 4 } } }
]).of("finished")[0].reply;
assert.strictEqual(agy.text, "Trying.\n\nBlocked.");
assert.strictEqual(agy.sessionId, "c1");
assert.ok(agy.usage.endsWith("1 turn · 12 in / 4 out"));
assert.deepStrictEqual(agy.tools.map(t => [t.summary, t.result, t.isError]), [["touch x", "Permission denied", true]]);

const failed = agentStream("opencode-cli", [{ type: "error", sessionID: "s", error: { message: "Model unavailable: a/b" } }]);
assert.strictEqual(failed.of("finished")[0].reply.text, "Model unavailable: a/b");
const missing = ClaudeCode.createState(CliAgents.agents["antigravity-cli"]);
assert.ok(ClaudeCode.handleExit(missing, 127, false).text.includes("`agy` CLI installed"));
'
}

test_usage_is_read_from_what_each_cli_reports() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_ai_js "limits, resets and the context should come out alike for every provider" '
const now = Date.parse("2026-12-30T12:00:00Z");
const claude = Usage.parse("claude-code", JSON.stringify({ result: "Current session: 6% used · 40m of 5h · resets Dec 30, 4:40pm (America/Mexico_City)\nCurrent week (all models): 13% used · resets Jan 4, 5am (UTC)" }), now);
assert.deepStrictEqual(claude.limits, [
    { window: "5h", detail: "", used: 0.06, resets: "Dec 30, 4:40pm" },
    { window: "week", detail: "", used: 0.13, resets: "Jan 4, 5am" }]);
const agy = Usage.parse("antigravity-cli", JSON.stringify({ response: "Gemini Models\tFive Hour Limit Remaining\t75%\t2026-12-30T22:00:00Z\n" }), now);
assert.deepStrictEqual(agy.limits, [{ window: "5h", detail: "Gemini", used: 0.25, resets: Date.parse("2026-12-30T22:00:00Z") }]);

const line = resets => JSON.stringify({ timestamp: "2026-12-17T00:00:00Z", payload: {
    info: { last_token_usage: { total_tokens: 50 }, model_context_window: 200 },
    rate_limits: { primary: { used_percent: 77, window_minutes: 43200, resets_at: resets / 1000 }, secondary: null } } });
const codex = Usage.parse("codex-cli", line(now + 1000) + "\n./a.jsonl:" + line(now), now);
assert.deepStrictEqual(codex.limits, [{ window: 30, detail: "", used: 0.77, resets: now + 1000 }]);
assert.deepStrictEqual(codex.context, { used: 50, max: 200 });
assert.strictEqual(Usage.parse("codex-cli", line(now - 1000), now).limits[0].used, 0, "a window that reset is empty");
assert.deepStrictEqual(Usage.parse("claude-code", "garbage", now).limits, []);
assert.strictEqual(Usage.headline([], { used: 50, max: 200 }), 0.25);

const ctx = stream([
    { type: "assistant", message: { content: [], usage: { input_tokens: 1, cache_read_input_tokens: 20, output_tokens: 4 } } },
    { type: "assistant", parent_tool_use_id: "a", message: { content: [], usage: { input_tokens: 900 } } },
    { type: "result", result: "x", modelUsage: { m: { contextWindow: 100 } } }
]).of("finished")[0].reply.context;
assert.deepStrictEqual(ctx, { used: 25, max: 100 });
'
}

test_other_cli_agents_cannot_write_or_run_commands() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_ai_js "every run should carry the rules that keep the agent read-only" '
const oc = CliAgents.replyCommand("opencode-cli", "- hi", "ses_1");
const rules = JSON.parse(oc.find(a => a.startsWith("OPENCODE_CONFIG_CONTENT=")).replace(/^[^=]*=/, "")).permission;
assert.strictEqual(rules["*"], "deny");
assert.ok(!["bash", "shell", "edit", "write", "task"].some(t => t in rules));
assert.ok(oc.includes("--standalone"), "a running opencode service would ignore the rules");
assert.deepStrictEqual(oc.slice(-4), ["--session", "ses_1", "--", "- hi"]);

const agy = CliAgents.replyCommand("antigravity-cli", "- hi", "c1");
const deny = JSON.parse(agy[agy.indexOf("--settings") + 1]).permissions.deny;
assert.ok(deny.includes("command(*)") && deny.includes("write_file(*)"));
assert.deepStrictEqual(agy.slice(-3), ["--conversation", "c1", "--print=- hi"]);

assert.ok(CliAgents.replyCommand("opencode-cli", "hi", "", "a/b").join(" ").includes(" --model a/b -- hi"));
assert.ok(!CliAgents.replyCommand("antigravity-cli", "hi", "", "default").includes("--model"));
assert.deepStrictEqual(CliAgents.parseModels("Fetching available models...\ndefault\tNeon (High)\nneon-low\tNeon (Low)\na/b\n"),
    [{ id: "default", label: "default (Neon (High))" }, { id: "neon-low", label: "Neon (Low)" }, { id: "a/b", label: "a/b" }]);
'
}

test_antigravity_totals_are_those_of_one_reply() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_ai_js "a resumed conversation reports the totals of all its turns" '
const st = CliAgents.createState();
const feed = e => CliAgents.translate("antigravity-cli", st, JSON.stringify(e));
feed({ event: "step_update", step_update: { step_type: "agent_response", state: "DONE", step_index: 6,
    usage: { input_tokens: 20, cache_read_tokens: 5, output_tokens: 3 } } });
const [r] = feed({ event: "result", result: { status: "SUCCESS", response: "ok", duration_seconds: 2365, num_turns: 3,
    usage: { input_tokens: 900, cache_read_tokens: 90, output_tokens: 80 } } });
assert.deepStrictEqual(r.usage, { input_tokens: 20, cache_read_input_tokens: 5, output_tokens: 3 });
assert.ok(r.duration_ms < 60000 && r.num_turns === 1);
'
}

test_each_mode_lifts_only_its_own_rules() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_ai_js "an agent should only get what the mode of the chat allows" '
const cmd = (p, mode) => CliAgents.replyCommand(p, "hi", "", "default", { mode });
const run = (p, mode) => cmd(p, mode).join(" ");
const rules = mode => JSON.parse(cmd("opencode-cli", mode).find(a => a.startsWith("OPENCODE_CONFIG_CONTENT=")).replace(/^[^=]*=/, "")).permission;
const deny = mode => JSON.parse(cmd("antigravity-cli", mode)[cmd("antigravity-cli", mode).indexOf("--settings") + 1]).permissions.deny;

for (const mode of ["default", "plan", "nonsense", undefined]) {
    assert.ok(rules(mode)["*"] === "deny" && !("edit" in rules(mode)) && !("shell" in rules(mode)));
    assert.ok(deny(mode).includes("write_file(*)") && deny(mode).includes("command(*)"));
    assert.ok(run("codex-cli", mode).includes("--sandbox read-only"));
    for (const p of ["opencode-cli", "antigravity-cli", "codex-cli"])
        assert.strictEqual(run(p, mode).includes("Plan mode:"), mode === "plan");
}

assert.ok(rules("acceptEdits").edit === "allow" && !("shell" in rules("acceptEdits")));
assert.ok(!deny("acceptEdits").includes("write_file(*)") && deny("acceptEdits").includes("command(*)"));
assert.ok(deny("default").includes("write_file(*)"), "one reply must not change the next");

assert.ok(run("opencode-cli", "auto").includes("--auto") && !run("opencode-cli", "auto").includes("OPENCODE_CONFIG_CONTENT="));
assert.ok(run("antigravity-cli", "auto").includes("--mode auto") && !run("antigravity-cli", "auto").includes("deny"));
assert.ok(run("codex-cli", "auto").includes("--sandbox workspace-write"));

for (const p of ["opencode-cli", "antigravity-cli", "codex-cli"])
    assert.ok(CliAgents.agents[p].modes.includes(CliAgents.agents[p].autoMode));
assert.ok(run("antigravity-cli", "bypassPermissions").includes("--dangerously-skip-permissions"));
assert.ok(!run("opencode-cli", "bypassPermissions").includes("--auto"), "a mode the agent lacks only reads");
'
}

test_the_orchestrator_pair_is_sent_with_the_rules() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_ai_js "each role should offer its own models and keep the read-only rules" '
const models = CliAgents.parseModels("default\tOrchestrator (Neon)\ndefault:planner\tNeon (Low)\ndefault:executor\tHelium (Low)\n" +
    "g-neon-low\tNeon (Low)\ng-helium-low\tHelium (Low)\ng-pro-orchestrator-neon\tOrchestrator (Neon)\nclaude-opus\tOpus\nclaude-sonnet\tSonnet\n");
const ids = role => CliAgents.roleModels(models, role).map(m => m.id);
assert.deepStrictEqual(ids("planner"), ["g-neon-low", "claude-opus"]);
assert.deepStrictEqual(ids("executor"), ["g-neon-low", "g-helium-low", "claude-sonnet"]);
assert.strictEqual(CliAgents.savedRoleModel(models, "planner"), "g-neon-low");
assert.strictEqual(CliAgents.savedRoleModel(models, "executor"), "g-helium-low");
assert.strictEqual(CliAgents.savedRoleModel([], "planner"), "");

const pair = { planner: "claude-opus", executor: "g-helium-low" };
const cmd = CliAgents.replyCommand("antigravity-cli", "hi", "", "g-pro-orchestrator-neon", { orchestrator: pair });
const settings = JSON.parse(cmd[cmd.indexOf("--settings") + 1]);
assert.deepStrictEqual(settings.orchestrator, pair);
assert.ok(settings.permissions.deny.includes("write_file(*)"));
assert.ok(!("orchestrator" in CliAgents.antigravitySettings), "one reply must not change the next");
'
}

test_codex_tokens_are_those_of_one_reply() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_ai_js "Codex reports the totals of the conversation, not of the reply" '
const turn = (id, input, output) => {
    const st = CliAgents.createState();
    const feed = e => CliAgents.translate("codex-cli", st, JSON.stringify(e));
    feed({ type: "thread.started", thread_id: id });
    return feed({ type: "turn.completed", usage: { input_tokens: input, output_tokens: output } })[0].usage;
};
assert.deepStrictEqual(turn("a", 100, 5), { input_tokens: 100, output_tokens: 5 });
CliAgents.replyCommand("codex-cli", "hi", "a", "default");
assert.deepStrictEqual(turn("a", 250, 9), { input_tokens: 150, output_tokens: 4 });
CliAgents.replyCommand("codex-cli", "hi", "old", "default");
assert.strictEqual(turn("old", 900, 90), undefined, "the totals before a restart are not known");
assert.deepStrictEqual(turn("old", 1000, 95), { input_tokens: 100, output_tokens: 5 });
'
}

test_the_command_line_follows_the_chat_settings() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_ai_js "permission mode, model, effort, attachments and resume should map to CLI flags" '
const base = { bin: "claude", prompt: "hi", allowedTools: ["Bash", "Read"] };
const cmd = ClaudeCode.replyCommand(Object.assign({}, base, {
    attachments: ["/tmp/a/x.png", "/tmp/a/y.txt"],
    permissionMode: "acceptEdits", model: "claude-opus-4-5", effort: "high", sessionId: "S1"
}));
assert.deepStrictEqual(cmd, ["claude", "-p", "hi", "--add-dir", "/tmp/a",
    "--output-format", "stream-json", "--verbose", "--include-partial-messages",
    "--permission-mode", "acceptEdits", "--allowedTools", "Bash,Read",
    "--model", "claude-opus-4-5", "--effort", "high", "--resume", "S1"]);

const noBypass = ClaudeCode.replyCommand(Object.assign({}, base, { permissionMode: "bypassPermissions", bypassAllowed: false }));
assert.ok(noBypass.indexOf("--dangerously-skip-permissions") === -1, "bypass needs to be allowed in the settings");
const bypass = ClaudeCode.replyCommand(Object.assign({}, base, { permissionMode: "bypassPermissions", bypassAllowed: true }));
assert.ok(bypass.indexOf("--dangerously-skip-permissions") !== -1);

const haiku = ClaudeCode.replyCommand(Object.assign({}, base, { model: "claude-haiku-4-5", effort: "high" }));
assert.ok(haiku.indexOf("--effort") === -1, "a model without effort levels gets no --effort");
'
}

test_a_fresh_session_is_seeded_with_the_conversation() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_ai_js "the transcript should carry over earlier messages and attachments" '
const one = [Sessions.newMessage({ isUser: true, text: "hello" })];
assert.strictEqual(ClaudeCode.transcript(one), "", "a first message needs no transcript");
const msgs = [
    Sessions.newMessage({ isUser: true, text: "Remember pineapple", attachments: "/tmp/a.png" }),
    Sessions.newMessage({ text: "OK" }),
    Sessions.newMessage({ text: "", isFinished: false }),
    Sessions.newMessage({ isUser: true, text: "What word?" })
];
const t = ClaudeCode.transcript(msgs);
assert.ok(t.indexOf("User: Remember pineapple\n\nAttached files (use the Read tool to view them):\n- /tmp/a.png") !== -1);
assert.ok(t.indexOf("Assistant: OK\n\nUser: What word?") !== -1, "an unfinished reply is left out");
'
}

test_stored_chats_load_finished_and_save_without_view_state() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_ai_js "loading and saving chats should keep ids and drop what only the view needs" '
const loaded = Sessions.parseStored(JSON.stringify([
    { id: "chat_1", title: "x", claudeCodeCwd: "/tmp", messages: [
        { isUser: true, text: "a" },
        { isUser: false, text: "", isFinished: false },
        { isUser: false, text: "b", isFinished: false }
    ] },
    null,
    { title: "no id" }
]));
assert.strictEqual(loaded.length, 1);
const msgs = loaded[0].messages;
assert.strictEqual(msgs.length, 2, "an empty reply placeholder is dropped");
assert.ok(msgs.every(m => m.isFinished), "nothing is still running after a restart");
assert.ok(msgs[0].msgId && msgs[0].msgId !== msgs[1].msgId, "every message gets its own id");
assert.strictEqual(loaded[0].claudeCodeCwd, "/tmp");

msgs[1].isNew = true;
msgs[1].expandedTools = "t1";
loaded.push({ id: "chat_2", title: "New Chat", messages: [] });
loaded[0].messages.push(Sessions.newMessage({ text: "", isFinished: false }));
const saved = JSON.parse(Sessions.serialize(loaded));
assert.deepStrictEqual(saved.map(s => s.id), ["chat_1"], "a chat without messages is not stored");
assert.strictEqual(saved[0].messages.length, 2, "a reply that has nothing yet is not stored");
assert.ok(!("isNew" in saved[0].messages[1]) && !("expandedTools" in saved[0].messages[1]));
assert.strictEqual(saved[0].messages[1].msgId, msgs[1].msgId);

assert.strictEqual(Sessions.withoutChats(JSON.stringify(saved), ["chat_9"]), null);
assert.strictEqual(Sessions.withoutChats(JSON.stringify(saved), ["chat_1"]), "[]");
'
}

test_the_open_chat_view_follows_its_session() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_ai_js "every message edit should reach the session and the same row of the open chat's view" '
// Stands in for the ListModel: append copies a message into a row, set
// changes only the given roles.
function fakeView() {
    const rows = [];
    return {
        rows,
        append: m => rows.push(Object.assign({}, m)),
        set: (i, patch) => Object.assign(rows[i], patch),
        remove: i => rows.splice(i, 1),
        clear: () => rows.splice(0)
    };
}
const agree = (s, view) => assert.deepStrictEqual(view.rows, s.messages.map(m => Object.assign({}, m)));

const open = { id: "a", messages: [] };
const other = { id: "b", messages: [] };
const view = fakeView();
const ids = ["x", "y", "z"].map(t => Sessions.editMessage(open, view, "append", "", Sessions.newMessage({ text: t, isFinished: false })).msgId);
agree(open, view);

Sessions.editMessage(open, view, "update", ids[1], { text: "y2", isFinished: true });
assert.strictEqual(open.messages[1].text, "y2");
agree(open, view);

assert.strictEqual(Sessions.editMessage(open, view, "remove", ids[0]).msgId, ids[0]);
assert.deepStrictEqual(open.messages.map(m => m.text), ["y2", "z"]);
agree(open, view);

assert.strictEqual(Sessions.editMessage(open, view, "update", "missing", { text: "no" }), null);
agree(open, view);

// A chat that is not open has no view; only its session changes.
const r = Sessions.editMessage(other, null, "append", "", Sessions.newMessage({ text: "bg", isFinished: false, isNew: true }));
Sessions.editMessage(other, null, "update", r.msgId, { text: "bg done" });
assert.strictEqual(other.messages[0].text, "bg done");
agree(open, view);

// Opening it shows what it has, with nothing left to pop in.
Sessions.showMessages(other, view);
assert.strictEqual(other.messages[0].isNew, false);
agree(other, view);
'
}

test_only_the_chat_sessions_module_writes_the_open_chat_view() {
    local writers
    writers="$(grep -rlE '\b(messages|view)\.(append|insert|set|setProperty|remove|clear|move)\(' "$SIDEBAR" | sed "s|$SIDEBAR/||" | sort)"
    assert_eq "ai/chatsessions.js" "$writers" "the open chat's view should be written only by editMessage() and showMessages()"
}

test_history_rows() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_ai_js "the history list should match, order and preview chats" '
const msg = (isUser, text) => Sessions.newMessage({ isUser, text });
const sessions = [
    { id: "chat_1000", title: "Old", messages: [msg(true, "find the needle here"), msg(false, "**bold** reply")] },
    { id: "chat_2000", title: "Pinned one", pinned: true, updatedAt: 500, messages: [msg(true, "hi")] },
    { id: "chat_3000", title: "Code", provider: "claude-code", claudeCodeCwd: "/tmp/x", updatedAt: 9000, messages: [msg(true, "a\n```js\nx()\n```")] },
    { id: "chat_4000", title: "New Chat", messages: [] }
];
const now = new Date(2026, 9, 4, 12, 0);
const list = Sessions.historyRows(sessions, "", now);
const all = list.rows;
assert.deepStrictEqual(all.map(r => r.chatId), ["chat_2000", "chat_3000", "chat_1000"], "pinned first, then newest; empty chats are left out");
assert.strictEqual(all[2].ts, 1000, "without updatedAt the id gives the time");
assert.strictEqual(all[2].preview, "bold reply");
assert.strictEqual(all[2].previewIsUser, false);
assert.strictEqual(all[1].preview, "a [code]");
assert.strictEqual(all[1].cwd, "/tmp/x");
assert.strictEqual(all[2].cwd, "", "only Claude Code chats show a directory");
assert.deepStrictEqual(all.map(r => r.section), ["pinned", "older", "older"]);
assert.deepStrictEqual([list.total, list.pinned, list.unpinnedIds], [3, 1, ["chat_1000", "chat_3000"]]);

const hit = Sessions.historyRows(sessions, " NEEDLE ", now);
assert.deepStrictEqual(hit.rows.map(r => r.chatId), ["chat_1000"]);
assert.strictEqual(hit.rows[0].preview, "find the needle here");
assert.deepStrictEqual([hit.total, hit.pinned, hit.unpinnedIds], [list.total, list.pinned, list.unpinnedIds], "the counts do not depend on the query");
assert.deepStrictEqual(Sessions.historyRows(sessions, "pinned", now).rows.map(r => r.chatId), ["chat_2000"], "titles match too");

assert.strictEqual(Sessions.asMarkdown(sessions[1]), "# Pinned one\n\n**You:**\n\nhi");
'
}

test_history_sections_and_ages() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_ai_js "history rows should be grouped and dated by their last activity" '
const now = new Date(2026, 9, 4, 12, 0);
const at = (d, h, m) => new Date(2026, 9, d, h, m || 0).getTime();
const section = ts => Sessions.historySection(false, ts, now);
assert.strictEqual(Sessions.historySection(true, at(4, 11), now), "pinned");
assert.strictEqual(section(at(4, 0)), "today");
assert.strictEqual(section(at(3, 23, 59)), "yesterday");
assert.strictEqual(section(at(3, 0)), "yesterday");
assert.strictEqual(section(at(2, 23)), "week");
assert.strictEqual(section(new Date(2026, 8, 28).getTime()), "week", "the week starts 6 days before today");
assert.strictEqual(section(new Date(2026, 8, 27, 23).getTime()), "month");
assert.strictEqual(section(new Date(2026, 8, 5).getTime()), "month");
assert.strictEqual(section(new Date(2026, 8, 4, 23).getTime()), "older");

const age = ts => Sessions.chatAge(ts, now);
assert.strictEqual(age(0).kind, "");
assert.strictEqual(age(at(4, 11, 59) + 30000).kind, "now");
assert.deepStrictEqual(age(at(4, 11, 15)), { kind: "minutes", minutes: 45 });
assert.strictEqual(age(at(4, 1)).kind, "time");
assert.strictEqual(age(at(3, 23)).kind, "weekday", "yesterday is not today, even within the hour mark");
assert.strictEqual(age(at(1, 12)).kind, "weekday");
assert.strictEqual(age(new Date(2026, 8, 28, 12).getTime()).kind, "date");
assert.strictEqual(age(new Date(2025, 11, 31).getTime()).kind, "fullDate");
'
}

test_the_history_list_is_its_own_component() {
    local assistant
    assistant="$(cat "$SIDEBAR/AiAssistant.qml")"
    assert_contains "$assistant" 'HistoryPane {' "the assistant should show the history through HistoryPane"
    assert_not_contains "$assistant" "historyRows" "building the history list should be left to HistoryPane"
    assert_not_contains "$assistant" "takeChats" "removing chats from the history should be left to HistoryPane"
}

test_attachment_paths() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_ai_js "dropped URLs should become local paths" '
assert.strictEqual(Attachments.localPath("file:///home/u/My%20Shot.png"), "/home/u/My Shot.png");
assert.strictEqual(Attachments.isImagePath("/a/b.JPEG"), true);
assert.strictEqual(Attachments.isImagePath("/a/b.txt"), false);
assert.strictEqual(Attachments.fileName("/a/b.txt"), "b.txt");
'
}

test_chats_live_in_their_own_file() {
    local store
    store="$(cat "$SIDEBAR/ai/ChatStore.qml")"
    assert_contains "$store" '`${Paths.state}/ai-chats.json`' "chats should be kept out of shell.json, which is read again at every change"
    assert_contains "$store" $'if (GlobalConfig.ai.saveChatHistory)\n            file.setText(Sessions.serialize(sessions));' \
        "store() should write only with history saving enabled"
    assert_eq '                GlobalConfig.ai.ollamaHistoryJson = "[]";' "$(grep -rh 'ollamaHistoryJson *= ' "$SIDEBAR")" \
        "the old place should only ever be emptied"
    assert_contains "$(sed -n '/onSaved:/,/^        }/p' "$SIDEBAR/ai/ChatStore.qml")" 'ollamaHistoryJson = "[]"' \
        "and only once the file is written"
}

test_old_chats_join_the_stored_ones_once() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_ai_js "chats from shell.json should be added without repeating any" '
const chat = (id, title) => ({ id, title, messages: [] });
const stored = [chat("chat_30", "new"), chat("chat_10", "kept")];
assert.strictEqual(Sessions.merge(stored, []), stored);
const all = Sessions.merge(stored, [chat("chat_20", "old"), chat("chat_10", "stale")]);
assert.deepStrictEqual(all.map(s => s.title), ["new", "old", "kept"]);
assert.deepStrictEqual(Sessions.merge([], [chat("chat_5", "a")]).length, 1);
'
}

test_tool_names_drop_the_mcp_prefix() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_ai_js "MCP tools should be named by server and tool" '
assert.strictEqual(ClaudeCode.toolLabel("mcp__agent-kwin__app_launch"), "agent-kwin: app_launch");
assert.strictEqual(ClaudeCode.toolLabel("Bash"), "Bash");
'
}

test_a_reply_is_split_where_tools_were_called() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_ai_js "each piece of text should be followed by the tools used after it" '
const plain = x => JSON.parse(JSON.stringify(x));
assert.deepStrictEqual(plain(Sessions.splitReply("hola", [])), [{ text: "hola", first: 0, count: 0 }]);
const tools = [{ at: 5 }, { at: 5 }, { at: 9 }];
assert.deepStrictEqual(plain(Sessions.splitReply("uno. dos. fin", tools)), [
    { text: "uno.", first: 0, count: 2 },
    { text: "dos.", first: 2, count: 1 },
    { text: "fin", first: 3, count: 0 }
]);
assert.deepStrictEqual(plain(Sessions.splitReply("", [{ at: 0 }])), [{ text: "", first: 0, count: 1 }, { text: "", first: 1, count: 0 }]);
assert.strictEqual(Sessions.isViewState({ isNew: false }), true);
assert.strictEqual(Sessions.isViewState({ expandedTools: "", text: "x" }), false);
'
}

test_the_chat_is_laid_out_in_full() {
    local view
    view="$(cat "$SIDEBAR/ai/ChatView.qml")"
    assert_not_contains "$view" "cacheBuffer" "the chat should not rely on a ListView cache to keep its layout"
    assert_contains "$view" "model: root.chat.store.messages" "messages should be drawn from the store's view"
}

test_switching_chats_does_not_stop_claude_code() {
    local leave
    leave="$(sed -n '/^    function leave(): void {/,/^    }/p' "$SIDEBAR/ai/Assistant.qml")"
    assert_ne "" "$leave" "leave() should exist"
    assert_not_contains "$leave" "cli.stop" "leaving a chat should leave its Claude Code reply running"
}

test_a_provider_decides_the_protocol_and_the_address() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_ai_js "each provider should get the request its API expects" '
const none = {};
assert.deepStrictEqual(Providers.enabled(none), ["ollama"], "there is always a provider");
assert.deepStrictEqual(Providers.enabled({ enableGemini: true, enableCodexCli: true }), ["gemini", "codex-cli"]);
assert.strictEqual(Providers.keyOwner("opencode-go"), "opencode", "both opencode catalogues share a key");
assert.strictEqual(Providers.needsKey("ollama"), false);

assert.strictEqual(Providers.wire("opencode", "claude-x"), "anthropic");
assert.strictEqual(Providers.wire("opencode", "kimi"), "openai");
assert.strictEqual(Providers.supportsModel("opencode", "gpt-5"), false);

const claude = Providers.endpoint("claude", none, "K", "m", "chat", "c1");
assert.strictEqual(claude.url, "https://api.anthropic.com/v1/messages");
assert.strictEqual(claude.headers["x-api-key"], "K");
assert.strictEqual(claude.headers.Authorization, undefined);

const zen = Providers.endpoint("opencode", none, "K", "claude-x", "chat", "c1");
assert.strictEqual(zen.url, "https://opencode.ai/zen/v1/messages");
assert.strictEqual(zen.headers["x-opencode-session"], "c1");

const own = Providers.endpoint("openai", { openaiUrl: "http://box/v1" }, "", "m", "models");
assert.strictEqual(own.url, "http://box/v1/models");
assert.strictEqual(own.headers.Authorization, undefined, "no empty bearer token");

assert.deepStrictEqual(Providers.modelsFrom("gemini", { data: [{ id: "models/b" }, { id: "a" }, { id: "text-embedding" }, {}] }), ["a", "b"]);
assert.deepStrictEqual(Providers.modelsFrom("ollama", { models: [{ name: "llama3" }] }), ["llama3"]);
'
}

test_a_streamed_answer_is_read_in_any_pieces() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_ai_js "an answer should read the same however it is cut" '
const line = o => "data: " + JSON.stringify(o) + "\n";
const openai = line({ choices: [{ delta: { reasoning_content: "hm" } }] }) + ": ping\n\n" + line({ choices: [{ delta: { content: "Hola " } }] }) + line({ choices: [{ delta: { content: "mundo" } }] }) + "data: [DONE]";
for (let cut = 0; cut <= openai.length; cut++) {
    const st = ChatApi.createStream("openai");
    ChatApi.feed(st, openai.substring(0, cut), false);
    ChatApi.feed(st, openai, true);
    assert.deepStrictEqual([st.raw, st.thought, st.errors], ["Hola mundo", "hm", []], "cut at " + cut);
}

const anthropic = ChatApi.createStream("anthropic");
assert.strictEqual(ChatApi.feed(anthropic, "event: x\n" + line({ type: "content_block_delta", delta: { type: "text_delta", text: "a" } }), false), true);
assert.strictEqual(ChatApi.feed(anthropic, "event: x\n" + line({ type: "content_block_delta", delta: { type: "text_delta", text: "a" } }), false), false, "nothing new");
assert.strictEqual(anthropic.raw, "a");

const ollama = ChatApi.createStream("ollama");
ChatApi.feed(ollama, JSON.stringify({ message: { content: "x", thinking: "t" } }), true);
assert.deepStrictEqual([ollama.raw, ollama.thought], ["x", "t"]);

const failed = ChatApi.createStream("openai");
ChatApi.feed(failed, line({ error: { message: "no" } }), true);
assert.strictEqual(failed.errors.length, 1);
'
}

test_requests_errors_and_thoughts() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_ai_js "bodies, thoughts and refusals should be read right" '
const history = [{ isUser: true, text: "hi" }, { isUser: false, text: "" }];
const claude = ChatApi.chatBody("anthropic", "m", "sys", history, { text: "res", image: "B64" });
assert.strictEqual(claude.system, "sys");
assert.strictEqual(claude.messages.length, 2, "Anthropic refuses empty messages");
assert.strictEqual(claude.messages[1].content[1].source.data, "B64");
const ollama = ChatApi.chatBody("ollama", "m", "sys", history, { text: "res", image: "B64" });
assert.strictEqual(ollama.messages[0].role, "system");
assert.deepStrictEqual(ollama.messages[3].images, ["B64"]);
assert.strictEqual(ChatApi.chatBody("openai", "m", "sys", history, null).messages.length, 3);

assert.deepStrictEqual(ChatApi.splitThought("<think>why</think> yes", ""), { text: "yes", thought: "why" });
assert.deepStrictEqual(ChatApi.splitThought("<think>wh", ""), { text: "", thought: "wh" });
assert.deepStrictEqual(ChatApi.splitThought("a <think>", "own"), { text: "a <think>", thought: "own" });

assert.strictEqual(ChatApi.retryDelaySeconds("3", ""), 4);
assert.strictEqual(ChatApi.retryDelaySeconds(null, "Please retry in 7.2s"), 8);
assert.strictEqual(ChatApi.retryDelaySeconds(null, ""), 15);
assert.strictEqual(ChatApi.isDailyQuota("GenerateRequestsPerDay"), true);
assert.strictEqual(ChatApi.errorDetail(JSON.stringify([{ error: { message: "bad\nmore" } }])), "bad");
assert.strictEqual(ChatApi.errorDetail("<html>"), "");
assert.strictEqual(ChatApi.titleFrom("openai", { choices: [{ message: { content: "T" } }] }), "T");
'
}

test_messages_from_other_devices_are_told_from_our_own() {
    have_node || return 0
    check_ai_js "only what another device wrote should become a message" '
const user = (content, more) => Object.assign({ type: "user", uuid: "u1", parent_tool_use_id: null, message: { role: "user", content } }, more);
assert.strictEqual(Live.remoteText(user("hola"), {}), "hola");
assert.strictEqual(Live.remoteText(user([{ type: "text", text: "a" }, { type: "text", text: "b" }]), {}), "a\nb");
assert.strictEqual(Live.remoteText(user("hola"), { u1: true }), "", "our own message comes back");
assert.strictEqual(Live.remoteText(user([{ type: "tool_result", content: "x" }]), {}), "");
assert.strictEqual(Live.remoteText(user("x", { parent_tool_use_id: "t1" }), {}), "", "a subagent prompt");
assert.strictEqual(Live.remoteText(user("x", { isSynthetic: true }), {}), "");
assert.strictEqual(Live.remoteText(user([{ type: "text", text: "[Request interrupted by user]" }]), {}), "");
assert.strictEqual(Live.isAnswer({ type: "assistant", parent_tool_use_id: null }), true);
assert.strictEqual(Live.isAnswer({ type: "assistant", parent_tool_use_id: "t1" }), false);
assert.strictEqual(Live.isAnswer({ type: "result" }), false);
assert.deepStrictEqual(Live.answerOf({ type: "control_response", response: { subtype: "error", request_id: "r", error: "no" } }), { id: "r", error: "no", body: {} });
assert.match(Live.newUuid(), /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-8[0-9a-f]{3}-[0-9a-f]{12}$/);
'
}

test_the_command_menu_offers_what_fits() {
    have_node || return 0
    check_ai_js "the menu should list the panel commands and the CLI ones" '
const own = [{ name: "remote-control", aliases: ["rc"] }, { name: "clear", aliases: ["new"] }];
const all = Live.commandList(own, [{ name: "clear" }, { name: "__hidden" }, { name: "color" }, { name: "design:clean-up" }, { name: "usage", argumentHint: "[x]" }]);
assert.deepStrictEqual(all.map(c => c.name), ["remote-control", "clear", "color", "design:clean-up", "usage"]);
assert.strictEqual(all[4].hint, "[x]");
const names = typed => Live.matching(all, typed).map(c => c.name);
assert.strictEqual(names("/").length, 5);
assert.deepStrictEqual(names("/rc"), ["remote-control"]);
assert.deepStrictEqual(names("/cl"), ["clear", "design:clean-up"]);
for (const typed of ["", "hola /cl", "/clear ", "/usage now", "/zzz"])
    assert.deepStrictEqual(names(typed), [], typed);
assert.deepStrictEqual(Live.split(" /model  opus 5 "), { name: "model", arg: "opus 5" });
assert.strictEqual(Live.split("/home/me/file is broken"), null, "a path is not a command");
assert.strictEqual(Live.pick(["default", "claude-opus-5-6", "claude-opus-5"], "opus"), "claude-opus-5-6");
assert.strictEqual(Live.pick(["low", "max"], ""), "");
assert.strictEqual(Live.refusedCommand("/rc isn\u0027t available in this environment."), "/rc");
assert.strictEqual(Live.refusedCommand("It isn\u0027t available."), "");
'
}

test_a_session_that_stays_open_never_allows_commands_for_good() {
    have_node || return 0
    check_ai_js "the mode of an open session can change, so nothing is allowed at launch" '
const cmd = ClaudeCode.liveCommand({ bin: "claude", permissionMode: "acceptEdits", bypassAllowed: false, model: "default", effort: "high", sessionId: "s1" });
assert.ok(!cmd.includes("--allowedTools") && !cmd.some(a => a.includes("dangerously")));
assert.strictEqual(cmd[cmd.indexOf("--permission-mode") + 1], "acceptEdits");
assert.deepStrictEqual(cmd.slice(-2), ["--resume", "s1"]);
const free = ClaudeCode.liveCommand({ bin: "claude", permissionMode: "bypassPermissions", bypassAllowed: true });
assert.ok(free.includes("--allow-dangerously-skip-permissions"));
'
}

test_each_agent_gets_its_commands_its_own_way() {
    have_node || return 0
    check_ai_js "commands should be read and sent as each CLI understands them" '
const names = (p, t) => CliAgents.parseCommands(p, t).map(c => c.name);
assert.deepStrictEqual(names("opencode-cli", JSON.stringify({ data: [{ name: "init" }, { name: "goal" }] }) + "\n" + JSON.stringify({ data: [{ name: "Report", description: "d" }] })), ["init", "Report"]);
assert.deepStrictEqual(names("antigravity-cli", JSON.stringify({ command: { data: { commands: [{ name: "usage" }, { name: "model" }] } } }) + "\n" + JSON.stringify({ command: { data: { skills: [{ name: "automation" }] } } })), ["usage", "automation"]);
const told = JSON.stringify([{ content: [{ text: "- `r0` = `/x`\n### Available skills\n- pdf:pdf: Read PDFs (file: r0/pdf)\n- imagegen: (file: r0/i)\n- Note: nothing" }] }]);
assert.deepStrictEqual(CliAgents.parseCommands("codex-cli", told), [{ name: "pdf:pdf", description: "Read PDFs" }, { name: "imagegen", description: "" }]);
for (const p of ["opencode-cli", "antigravity-cli", "codex-cli"])
    assert.deepStrictEqual(names(p, "not json"), [], p);
assert.strictEqual(CliAgents.commandPrompt("codex-cli", { name: "pdf:pdf" }, "a.pdf"), "$pdf:pdf a.pdf");
assert.strictEqual(CliAgents.commandPrompt("antigravity-cli", { name: "usage" }, ""), "/usage");
assert.match(CliAgents.commandPrompt("opencode-cli", { name: "review", description: "review changes" }, "main"), /\/review .*review changes[^]*Arguments: main/);
const off = "--disable-slash-commands";
assert.ok(CliAgents.replyCommand("antigravity-cli", "/etc is full", "", "", { mode: "default" }).includes(off));
const slash = CliAgents.replyCommand("antigravity-cli", "/usage", "", "", { mode: "plan", slash: true });
assert.ok(!slash.includes(off));
assert.ok(slash[slash.length - 1].startsWith("--print=/usage"), "the command has to come first");
'
}

test_what_the_panel_says_is_not_sent_to_the_model() {
    have_node || return 0
    check_ai_js "a note should be kept but left out of the conversation" '
const note = Sessions.newMessage({ text: "Remote Control is on.", isNote: true });
const said = Sessions.newMessage({ text: "hola", isUser: true });
assert.strictEqual(ClaudeCode.transcript([note, said]), "", "the first message goes as it was typed");
assert.strictEqual(Sessions.parseStored(Sessions.serialize([{ id: "c", messages: [note] }]))[0].messages[0].isNote, true);
'
}

test_unreadable_chats_are_told_from_none() {
    have_node || return 0
    check_ai_js "a damaged file should be noticed before it is written over" '
for (const ok of ["", "[]", "[{\"id\":\"a\"}]"])
    assert.strictEqual(Sessions.isDamaged(ok), false, ok);
for (const bad of ["{}", "[{", "null"])
    assert.strictEqual(Sessions.isDamaged(bad), true, bad);
'
}

test_the_sidebar_lifetime_does_not_depend_on_assistant_dialogs() {
    local content
    content="$(cat "$SIDEBAR/Content.qml")"
    assert_not_contains "$content" "dialogOpen" "Content should not know which dialogs the assistant has"
    assert_contains "$content" "Visibilities.openDialogs > 0" "any open shell dialog should keep the sidebar loaded"
}

run_tests
