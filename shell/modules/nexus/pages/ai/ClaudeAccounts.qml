pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config

// The Claude logins. Each one past the default keeps its own CLAUDE_CONFIG_DIR.
Scope {
    id: root

    required property ClaudeCli cli
    readonly property string home: Quickshell.env("HOME")
    // What each account calls itself, read from its .claude.json.
    property var names: ({})
    property var emails: ({})

    function dirFor(id: string): string {
        return id === "" ? "" : `${home}/.config/caelestia/claude/${id}`;
    }

    function rawAccounts() {
        try {
            const p = JSON.parse(GlobalConfig.ai.claudeAccountsJson || "[]");
            if (Array.isArray(p))
                return p;
        } catch (e) {}
        return [];
    }

    function accounts() {
        const added = rawAccounts().filter(a => a?.id).map(a => ({ id: String(a.id), name: String(a.name || a.id) }));
        return [{ id: "", name: qsTr("Default") }, ...added];
    }

    function addAndLogin() {
        const arr = rawAccounts();
        const id = "acc_" + Date.now();
        arr.push({ id: id, name: qsTr("Account") + " " + (arr.length + 1) });
        GlobalConfig.ai.claudeAccountsJson = JSON.stringify(arr);
        GlobalConfig.ai.activeClaudeAccount = id;
        loginActive();
    }

    function dedupAccounts() {
        const arr = rawAccounts();
        const seen = {};
        const def = emails[""];
        if (def)
            seen[def] = true;
        const kept = [];
        let removedActive = false;
        for (let i = 0; i < arr.length; i++) {
            const a = arr[i];
            const em = emails[a.id];
            if (em && seen[em]) {
                if ((GlobalConfig.ai.activeClaudeAccount || "") === a.id)
                    removedActive = true;
                continue;
            }
            if (em)
                seen[em] = true;
            kept.push(a);
        }
        if (kept.length !== arr.length) {
            GlobalConfig.ai.claudeAccountsJson = JSON.stringify(kept);
            if (removedActive)
                GlobalConfig.ai.activeClaudeAccount = "";
        }
    }

    function removeAccount(id) {
        if (!id || id === "")
            return;
        const arr = rawAccounts().filter(a => a && a.id !== id);
        GlobalConfig.ai.claudeAccountsJson = JSON.stringify(arr);
        if ((GlobalConfig.ai.activeClaudeAccount || "") === id)
            GlobalConfig.ai.activeClaudeAccount = "";
    }

    function logoutDefault() {
        logoutProc.command = [cli.bin, "auth", "logout"];
        logoutProc.running = true;
    }

    function loginActive() {
        const id = GlobalConfig.ai.activeClaudeAccount || "";
        const dir = accounts().some(a => a.id === id) ? dirFor(id) : "";
        const term = GlobalConfig.ai.loginTerminal || "konsole";
        let inner = "";
        if (dir !== "")
            inner = "mkdir -p " + JSON.stringify(dir) + "; export CLAUDE_CONFIG_DIR=" + JSON.stringify(dir) + "; ";
        inner += JSON.stringify(cli.bin) + " auth login; echo; echo " + JSON.stringify(qsTr("Login done? You can close this window.")) + "; read -n1";
        loginProc.command = [term, "-e", "sh", "-lc", inner];
        loginProc.running = true;
    }

    Process {
        id: loginProc
    }

    Process {
        id: logoutProc

        onExited: root.cli.refresh()
    }

    Instantiator {
        model: root.accounts().map(account => account.id)
        delegate: FileView {
            required property string modelData

            path: (modelData === "" ? root.home : root.dirFor(modelData)) + "/.claude.json"
            printErrors: false
            watchChanges: false
            onLoaded: {
                try {
                    const account = JSON.parse(text()).oauthAccount ?? {};
                    const name = account.displayName || account.emailAddress;
                    if (name)
                        root.names = Object.assign({}, root.names, { [modelData]: name });
                    if (account.emailAddress) {
                        root.emails = Object.assign({}, root.emails, { [modelData]: account.emailAddress });
                        root.dedupAccounts();
                    }
                } catch (e) {}
            }
        }
    }
}
