import QtQuick
import Quickshell
import Caelestia.Config
import qs.utils
import "providers.js" as Providers

// The providers' API keys. The environment wins, then the system keyring; a key
// an older version left in shell.json is moved to the keyring on load.
QtObject {
    id: root

    property var stored: ({})

    readonly property Component runner: Component {
        RunOnce {}
    }

    signal loaded(string provider)

    function keyFor(provider: string): string {
        const p = Providers.get(provider);
        const env = (p.env ? Quickshell.env(p.env) || "" : "").trim();
        return env || root.stored[Providers.keyOwner(provider)] || (GlobalConfig.ai[p.key] || "").trim();
    }

    function load(): void {
        for (const { provider, field } of Providers.keyFields()) {
            const legacy = (GlobalConfig.ai[field] || "").trim();
            if (legacy !== "") {
                root.store(provider, legacy);
                GlobalConfig.ai[field] = "";
                Logger.log("[AI] moved " + provider + " API key from shell.json into the keyring");
                continue;
            }
            root.run(["secret-tool", "lookup", "service", "caelestia", "key", "caelestia-ai-" + provider], {}, out => root.remember(provider, out.trim()));
        }
    }

    function remember(provider: string, key: string): void {
        if (key === "")
            return;
        root.stored = Object.assign({}, root.stored, { [provider]: key });
        root.loaded(provider);
    }

    // The key travels in the environment: arguments are visible to every process.
    function store(provider: string, key: string): void {
        root.remember(provider, key);
        root.run(["sh", "-c", 'printf %s "$CAELESTIA_AI_KEY" | secret-tool store --label="Caelestia $1 API key" service caelestia key "caelestia-ai-$1"', "sh", provider], { CAELESTIA_AI_KEY: key }, () => {});
    }

    function run(command: var, environment: var, finished: var): void {
        root.runner.createObject(root, { command, environment, finished, running: true });
    }
}
