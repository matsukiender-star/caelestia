pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config

// The Claude Code installation and the accounts it can run as. An account is a
// config directory; the empty id is the CLI's own.
Scope {
    id: root

    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string bin: {
        const bin = (GlobalConfig.ai.claudeCodeBin || "claude").trim();
        return (bin === "" || bin === "claude") && root.home !== "" ? root.home + "/.local/bin/claude" : bin || "claude";
    }

    readonly property var accounts: {
        const list = [{ id: "", name: "Default", dir: "" }];
        try {
            for (const a of JSON.parse(GlobalConfig.ai.claudeAccountsJson || "[]"))
                if (a?.id)
                    list.push({ id: String(a.id), name: String(a.name || a.id), dir: root.home + "/.config/caelestia/claude/" + a.id });
        } catch (e) {
            // A broken list leaves the default account.
        }
        return list;
    }
    readonly property var ids: root.accounts.map(a => a.id)
    readonly property string active: GlobalConfig.ai.activeClaudeAccount || ""
    readonly property string configDir: root.accounts.find(a => a.id === root.active)?.dir ?? ""
    readonly property var environment: root.configDir !== "" ? ({ CLAUDE_CONFIG_DIR: root.configDir }) : ({})

    // The names the accounts themselves carry, by id.
    property var signedInNames: ({})

    function label(id: string): string {
        return root.signedInNames[id] || (root.accounts.find(a => a.id === id)?.name ?? "Default");
    }

    Instantiator {
        model: root.ids

        delegate: FileView {
            required property string modelData

            path: (modelData === "" ? root.home : root.home + "/.config/caelestia/claude/" + modelData) + "/.claude.json"
            printErrors: false
            onLoaded: {
                try {
                    const account = JSON.parse(text()).oauthAccount;
                    const name = account?.displayName || account?.emailAddress;
                    if (name)
                        root.signedInNames = Object.assign({}, root.signedInNames, { [modelData]: name });
                } catch (e) {
                    // Without a readable file the configured name stays.
                }
            }
        }
    }
}
