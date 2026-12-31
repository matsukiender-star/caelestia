pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// The Claude Code binary: which version is there, and the official installer.
Scope {
    id: root

    readonly property string bin: Quickshell.env("HOME") + "/.local/bin/claude"
    property string version: ""
    property bool installing: false
    property string installStatus: ""
    readonly property bool installed: version !== "" && version !== "NOT_INSTALLED"
    readonly property string shortVersion: {
        const m = (version || "").match(/[0-9]+\.[0-9]+\.[0-9]+/);
        return m ? m[0] : version;
    }

    function refresh(): void {
        statusProc.running = false;
        statusProc.running = true;
    }

    // Installs, updates, or looks for an update when there is none to apply.
    function installOrCheck(): void {
        if (installing || UpdateChecker.claudeCodeChecking)
            return;
        if (installed && !UpdateChecker.claudeCodeHasUpdate) {
            installStatus = "";
            UpdateChecker.checkClaudeCodeUpdate();
            return;
        }
        installing = true;
        installStatus = qsTr("Installing…");
        installProc.running = true;
    }

    Component.onCompleted: UpdateChecker.checkClaudeCodeUpdate()

    Process {
        id: statusProc

        running: true
        command: ["sh", "-c", "test -x " + JSON.stringify(root.bin) + " && " + JSON.stringify(root.bin) + " --version 2>/dev/null || echo NOT_INSTALLED"]
        stdout: StdioCollector {
            onStreamFinished: root.version = (text || "").trim()
        }
    }

    Process {
        id: installProc

        // Downloaded to a file and then run, rather than piped into bash: a transfer
        // that stops halfway would otherwise execute whatever arrived, and nothing
        // would be left behind to look at.
        command: ["sh", "-c", `
f="$(mktemp)"
if curl -fsSL --connect-timeout 10 --max-time 60 https://claude.ai/install.sh -o "$f"; then
bash "$f"
status=$?
else
status=1
fi
rm -f "$f"
exit $status`]
        stdout: SplitParser {
            onRead: line => root.installStatus = line
        }
        stderr: SplitParser {
            onRead: line => root.installStatus = line
        }
        onExited: code => {
            root.installing = false;
            root.installStatus = code === 0 ? qsTr("Installed.") : qsTr("Install failed (%1)").arg(code);
            root.refresh();
            UpdateChecker.checkClaudeCodeUpdate();
        }
    }
}
