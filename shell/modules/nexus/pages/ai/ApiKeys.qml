pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia

// The provider keys, kept in the session keyring through secret-tool.
Scope {
    id: root

    property var keyringKeys: ({})
    property int keyringRevision: 0
    property string pendingProvider: ""
    property string pendingKey: ""
    property var queuedKeyWrites: []
    property string lastKeyStoreError: ""

    function apiKeyFor(p) {
        return root.keyringKeys[p] || "";
    }

    function setApiKey(p, key) {
        root.keyringKeys = Object.assign({}, root.keyringKeys, { [p]: key });
    }

    function storeApiKey(p, key) {
        if (key === root.apiKeyFor(p))
            return;

        if (keyStoreProc.running) {
            root.queuedKeyWrites = root.queuedKeyWrites.concat([{ provider: p, key: key }]);
            return;
        }

        root.startKeyStore(p, key);
    }

    function startKeyStore(p, key) {
        root.pendingProvider = p;
        root.pendingKey = key;
        root.lastKeyStoreError = "";

        const attr = "caelestia-ai-" + p;
        const script = key === ""
            ? "secret-tool clear service caelestia key " + JSON.stringify(attr)
            : "printf %s \"$CAELESTIA_AI_KEY\" | secret-tool store --label=" + JSON.stringify("Caelestia " + p + " API key") +
              " service caelestia key " + JSON.stringify(attr);
        keyStoreProc.environment = ({ CAELESTIA_AI_KEY: key });
        keyStoreProc.command = ["sh", "-c", script];
        keyStoreProc.running = true;
    }

    // Apply the result of the write that just finished. keyringKeys is not
    // touched until secret-tool has actually succeeded, so a missing binary, a
    // locked keyring or a rejected store can no longer leave the field showing a
    // key that was never persisted (#652).
    function finishKeyStore(code, detail) {
        const p = root.pendingProvider;
        const key = root.pendingKey;
        const clearing = key === "";
        root.pendingProvider = "";
        root.pendingKey = "";

        if (code === 0) {
            root.setApiKey(p, key);

            if (!clearing)
                Toaster.toast(qsTr("API key saved"), p, "key");
        } else {
            const reason = detail !== "" ? detail : qsTr("secret-tool exited with code %1").arg(code);
            Toaster.toast(clearing ? qsTr("Couldn't remove API key") : qsTr("Couldn't save API key"),
                reason, "key_off", Toast.Error);
        }

        root.keyringRevision += 1;

        if (root.queuedKeyWrites.length > 0) {
            const next = root.queuedKeyWrites[0];
            root.queuedKeyWrites = root.queuedKeyWrites.slice(1);
            root.startKeyStore(next.provider, next.key);
        }
    }

    Process {
        id: keyStoreProc

        stderr: StdioCollector {
            onStreamFinished: root.lastKeyStoreError = (text || "").trim()
        }

        // Qt.callLater so the stderr collector's handler gets a chance to run
        // first. Reading lastKeyStoreError straight from here can race the
        // stream and lose the reason secret-tool gave.
        onExited: code => Qt.callLater(() => root.finishKeyStore(code, root.lastKeyStoreError))
    }

    Variants {
        model: ["claude", "openai", "gemini", "openrouter", "opencode", "cheaperinference"]

        Process {
            required property string modelData

            running: true
            command: ["secret-tool", "lookup", "service", "caelestia", "key", "caelestia-ai-" + modelData]
            stdout: StdioCollector {
                onStreamFinished: {
                    const key = (text || "").trim();
                    if (key !== "")
                        root.setApiKey(modelData, key);
                }
            }
        }
    }
}
