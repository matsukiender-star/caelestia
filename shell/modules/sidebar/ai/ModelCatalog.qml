import QtQuick
import Caelestia.Config
import qs.utils
import "claudecode.js" as ClaudeCode
import "cliagents.js" as CliAgents
import "providers.js" as Providers

// The models every provider offers and the one picked for each. Providers are
// asked rather than shipping lists that go stale with each release.
QtObject {
    id: root

    required property ChatState chat
    required property ApiKeys keys
    required property ClaudeAccounts accounts

    // Model ids by provider, and { id, label } for the command-line agents.
    property var lists: ({ "claude-code": ["default"] })
    property var agentModels: ({})
    // The installed Claude Code the list was read from.
    property string scannedBin

    // The models picked for the agents, by provider, or "provider:role" for the
    // two of Antigravity's Orchestrator.
    readonly property var agentChoices: {
        try {
            return JSON.parse(GlobalConfig.ai.cliAgentModelsJson) || {};
        } catch (e) {
            return {};
        }
    }

    readonly property string provider: root.chat.provider
    readonly property string current: {
        if (root.chat.isCliAgent)
            return root.agentChoices[root.provider] || "default";
        const chosen = GlobalConfig.ai[Providers.get(root.provider).model];
        return chosen || (root.lists[root.provider] || [])[0] || "";
    }
    readonly property var available: {
        if (!root.chat.isCliAgent)
            return root.lists[root.provider] || [];
        const ids = (root.agentModels[root.provider] || CliAgents.parseModels("")).map(m => m.id).filter(id => !id.startsWith("default:"));
        return Array.from(new Set(ids.concat(root.current)));
    }
    readonly property string wire: Providers.wire(root.provider, root.current)

    readonly property var efforts: {
        const levels = root.chat.isClaudeCode ? ClaudeCode.effortLevelsFor(root.current) : [];
        return levels.length > 0 ? ["default"].concat(levels) : [];
    }

    readonly property bool usesOrchestrator: root.provider === "antigravity-cli" && /orchestrator/i.test(root.label(root.current))
    // Both roles or none: the CLI resets the one that is missing.
    readonly property var orchestrator: {
        const planner = root.roleModel("planner");
        const executor = root.roleModel("executor");
        return root.usesOrchestrator && planner && executor ? { planner, executor } : undefined;
    }

    readonly property Component runner: Component {
        RunOnce {}
    }

    readonly property Connections keyWatch: Connections {
        function onLoaded(provider: string): void {
            root.fetch(provider);
        }

        target: root.keys
    }

    function label(id: string): string {
        return (root.chat.isCliAgent && (root.agentModels[root.provider] || []).find(m => m.id === id)?.label) || id;
    }

    function choose(id: string): void {
        if (root.chat.isCliAgent) {
            root.chooseFor(root.provider, id);
            return;
        }
        GlobalConfig.ai[Providers.get(root.provider).model] = id;
        if (root.chat.isClaudeCode)
            GlobalConfig.ai.claudeCodeEffort = "default";
    }

    function chooseFor(key: string, id: string): void {
        GlobalConfig.ai.cliAgentModelsJson = JSON.stringify(Object.assign({}, root.agentChoices, { [key]: id }));
    }

    function roleModel(role: string): string {
        return root.agentChoices[root.provider + ":" + role] || CliAgents.savedRoleModel(root.agentModels[root.provider] || [], role) || "";
    }

    function roleModels(role: string): var {
        return CliAgents.roleModels(root.agentModels[root.provider] || [], role).map(m => m.id);
    }

    function refresh(): void {
        for (const provider of root.chat.providers)
            root.fetch(provider);
    }

    function fetch(provider: string): void {
        if (provider === "claude-code")
            root.fetchClaudeCode();
        else if (CliAgents.isAgent(provider))
            root.fetchAgent(provider);
        else
            root.fetchHttp(provider);
    }

    function setList(provider: string, models: var): void {
        root.lists = Object.assign({}, root.lists, { [provider]: models });
    }

    function fetchHttp(provider: string): void {
        const p = Providers.get(provider);
        // What Ollama has changes with every pull; the others are asked once.
        if (p.api !== "ollama" && root.lists[provider])
            return;
        const key = root.keys.keyFor(provider);
        if (key === "" && Providers.needsKey(provider) && !p.publicCatalogue)
            return;

        const request = Providers.endpoint(provider, GlobalConfig.ai, key, "", "models");
        const xhr = new XMLHttpRequest();
        xhr.open("GET", request.url);
        for (const name in request.headers)
            xhr.setRequestHeader(name, request.headers[name]);
        xhr.onreadystatechange = () => {
            if (xhr.readyState !== XMLHttpRequest.DONE || !root)
                return;
            if (xhr.status !== 200) {
                Logger.log("[AI] " + p.name + " model list failed (status " + xhr.status + ")");
                return;
            }
            try {
                root.applyHttp(provider, Providers.modelsFrom(provider, JSON.parse(xhr.responseText)));
            } catch (e) {
                Logger.log("[AI] Error parsing " + p.name + " models: " + e.message);
            }
        };
        xhr.send();
    }

    function applyHttp(provider: string, models: var): void {
        if (models.length === 0 && provider !== "ollama")
            return;
        root.setList(provider, models);
        const field = Providers.get(provider).model;
        if (models.length > 0 && !models.includes(GlobalConfig.ai[field]))
            GlobalConfig.ai[field] = models[0];
    }

    // The CLI does not list its models, but its binary names them. Reading it
    // means going through hundreds of megabytes, so once per installed version.
    function fetchClaudeCode(): void {
        root.run(["readlink", "-f", root.accounts.bin], out => {
            const target = out.trim() || root.accounts.bin;
            if (target === root.scannedBin)
                return;
            root.scannedBin = target;
            root.run(["sh", "-c", "strings \"$1\" 2>/dev/null | grep -oE 'claude-(opus|sonnet|haiku|fable)-[0-9]+(-[0-9]+)?' | sort -u", "sh", target], text => root.setList("claude-code", ClaudeCode.parseModelList(text)));
        });
    }

    // Asked once per provider, and only for the one in use: starting these CLIs
    // is slow, and two opencode servers starting together can block the one that
    // answers the chat.
    function fetchAgent(provider: string): void {
        if (provider !== root.provider || root.agentModels[provider])
            return;
        root.agentModels = Object.assign({}, root.agentModels, { [provider]: CliAgents.parseModels("") });
        root.run(CliAgents.modelsCommand(provider), text => {
            const models = CliAgents.parseModels(text);
            // Without a list, the next opening of the panel asks again.
            root.agentModels = Object.assign({}, root.agentModels, { [provider]: models.length > 1 ? models : undefined });
        });
    }

    function run(command: var, finished: var): void {
        root.runner.createObject(root, { command, finished, running: true });
    }

    onProviderChanged: root.fetch(root.provider)
}
