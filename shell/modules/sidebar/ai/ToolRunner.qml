import QtQuick
import Quickshell
import qs.services
import qs.utils

// Runs the tools a model asks for in its answer. The ones that show the screen,
// reach an address the model chose or launch something wait for the user's yes.
QtObject {
    id: root

    required property ChatState chat

    readonly property var consentTools: ({
            "take_screenshot": true,
            "read_webpage": true,
            "open_app": true
        })
    property var pendingToolConsent: null
    property var consentPrompt: null

    // Tools of an answer that was left behind report to nobody.
    property int round: 0

    readonly property string screenshot: Paths.runtimeTemp("orion_screenshot")

    readonly property Component runner: Component {
        RunOnce {}
    }

    readonly property var toolHandlers: ({
            "take_screenshot": function (args) {
                root.chat.action = "Analyzing screen...";
                root.startTool(["sh", "-c", 'spectacle -b -m -n -o "$1.png" && magick "$1.png" -resize "1024x1024>" -quality 85 "$1.jpg" && base64 -w0 "$1.jpg"', "sh", root.screenshot], out => {
                    const image = out.trim();
                    AiToolCalls.recordImage(image);
                    AiToolCalls.recordResult("Result of take_screenshot:\n" + (image === "" ? "The screen could not be captured." : "Screenshot taken. Analyze the attached image.") + "\n\n");
                });
            },
            "web_search": function (args) {
                root.chat.action = "Searching the web...";
                root.startScript("web_search", ["--mode", "search", "--query", String(args.query || ""), "--page", String(args.page || 1)]);
            },
            "read_webpage": function (args) {
                root.chat.action = "Reading webpage...";
                root.startScript("read_webpage", ["--mode", "read", "--url", String(args.url || "")]);
            },
            "open_app": function (args) {
                root.chat.action = "Opening app...";
                const name = String(args.app_name || "").trim();
                const entry = name === "" ? null : DesktopEntries.applications.values.find(e => e.name.toLowerCase().includes(name.toLowerCase())) ?? DesktopEntries.heuristicLookup(name);
                if (entry)
                    Launch.launchEntry(entry);
                AiToolCalls.recordResult("Tool: open_app\nResult: " + (entry ? entry.name + " was launched" : "no application called '" + name + "' is installed") + ".\n\n");
            },
            "set_timer": function (args) {
                root.chat.action = "Setting timer...";
                const seconds = Number(args.seconds) || 5;
                const message = String(args.message || "Timer finished");
                Chrono.startFor(seconds + "s", message);
                AiToolCalls.recordResult("Tool: set_timer\nResult: Timer set for " + seconds + " seconds with message: " + message + "\n\n");
            },
            "get_weather": function (args) {
                root.chat.action = "Checking weather...";
                AiToolCalls.recordResult(`Tool: get_weather\nResult: Local weather from system dashboard: ${Weather.city}: ${Weather.temp} (${Weather.description}). Humidity: ${Weather.humidity}%, Wind: ${Weather.windSpeed} km/h\n\n`);
            },
            // The model's output is untrusted input, so the only thing it may name is
            // an action from the table: there is no argument string for a prompt
            // injection to carry flags in, and a name that is not there never reaches
            // argv. Array.isArray also keeps the lookup off the prototype chain.
            "caelestia_command": function (args) {
                const action = String(args.action || "").trim();
                const argv = AiToolCalls.caelestiaActions[action];
                if (!Array.isArray(argv)) {
                    Logger.log("[AI] Refusing caelestia action: " + action);
                    AiToolCalls.recordResult("Tool: caelestia_command\nResult: " + (action ? "'" + action + "' is not an allowed action" : "no action was given") + "; nothing was executed.\n\n");
                    return;
                }
                root.chat.action = "Running caelestia...";
                root.startTool(["caelestia"].concat(argv), root.report("caelestia_command"));
            }
        })

    // Runs the calls of one answer. Returns whether an answer to them will come.
    function runAll(calls: var): bool {
        root.cancel();
        for (const call of calls)
            root.dispatchTool(String(call.name || ""), call.args || {});
        if (AiToolCalls.runningToolsCount > 0 || root.pendingToolConsent !== null)
            return true;
        const answered = AiToolCalls.accumulatedToolResults !== "";
        if (answered)
            AiToolCalls.checkToolsFinished();
        return answered;
    }

    function cancel(): void {
        root.round++;
        root.clearToolConsent();
        AiToolCalls.reset();
    }

    function dispatchTool(toolName: string, args: var): void {
        const handler = root.toolHandlers[toolName];
        if (typeof handler !== "function") {
            Logger.log("[AI] Unknown tool: " + toolName);
            AiToolCalls.recordResult("Tool: " + toolName + "\nResult: unknown tool; nothing was executed.\n\n");
            return;
        }

        if (root.consentTools[toolName] === undefined) {
            handler(args);
            return;
        }

        if (root.pendingToolConsent !== null) {
            // One question at a time. A second call is a second thing to agree to before
            // the first has an answer, which is how a chain slips past a single prompt.
            AiToolCalls.recordResult("Tool: " + toolName + "\nResult: the user is still deciding about another tool call; nothing was executed.\n\n");
            return;
        }

        // The question counts as a running tool: the others must not answer for it.
        AiToolCalls.runningToolsCount++;
        root.pendingToolConsent = {
            "name": toolName,
            "args": args,
            "handler": handler
        };

        root.consentPrompt = Notifs.addShellNotification({
            summary: qsTr("Assistant permission"),
            body: root.consentBody(toolName, args),
            appName: qsTr("Assistant"),
            materialIcon: "shield_person",
            actions: [
                { identifier: "deny", text: qsTr("Don't allow"), invoke: () => root.denyPendingTool() },
                { identifier: "allow", text: qsTr("Allow"), invoke: () => root.allowPendingTool() }
            ]
        });
    }

    function consentBody(toolName: string, args: var): string {
        switch (toolName) {
        case "take_screenshot":
            return qsTr("The assistant wants to capture your screen and send it to the model.");
        case "read_webpage":
            return qsTr("The assistant wants to fetch %1.").arg(String((args || {}).url || "(no address)"));
        case "open_app":
            return qsTr("The assistant wants to launch %1.").arg(String((args || {}).app_name || "(no application)"));
        default:
            return qsTr("The assistant wants to use %1.").arg(toolName);
        }
    }

    function allowPendingTool(): void {
        const pending = root.pendingToolConsent;
        root.clearToolConsent();
        if (!pending)
            return;
        pending.handler(pending.args);
        AiToolCalls.finishOneTool();
    }

    function denyPendingTool(): void {
        const pending = root.pendingToolConsent;
        root.clearToolConsent();
        if (!pending)
            return;
        AiToolCalls.recordResult("Tool: " + pending.name + "\nResult: the user declined; nothing was executed.\n\n");
        AiToolCalls.finishOneTool();
    }

    function clearToolConsent(): void {
        if (root.consentPrompt !== null) {
            if (Notifs.list.includes(root.consentPrompt) && !root.consentPrompt.closed)
                root.consentPrompt.close();
            root.consentPrompt = null;
        }
        root.pendingToolConsent = null;
    }

    function startScript(toolName: string, args: var): void {
        root.startTool(["env", "PYTHONIOENCODING=utf8", "python3", Quickshell.shellDir + "/scripts/orion_search.py"].concat(args), root.report(toolName));
    }

    /// Starts a tool's command and counts it as outstanding. Counting where the
    /// process starts is what keeps the count and the table from drifting apart.
    function startTool(command: var, record: var): void {
        const round = root.round;
        AiToolCalls.runningToolsCount++;
        root.runner.createObject(root, {
            command,
            running: true,
            finished: (out, err) => {
                if (round !== root.round)
                    return;
                record(out, err);
                AiToolCalls.finishOneTool();
            }
        });
    }

    function report(toolName: string): var {
        return (out, err) => {
            const text = out.trim();
            const errors = err.trim();
            const shown = text || errors ? text : "(Command completed with no output. If it was a background task, it has been launched successfully.)";
            AiToolCalls.recordResult("Result of " + toolName + ":\n" + shown + (errors ? "\n\nErrors reported:\n" + errors : "") + "\n\n");
        };
    }
}
