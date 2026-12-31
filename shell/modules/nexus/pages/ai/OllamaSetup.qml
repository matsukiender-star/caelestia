pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import qs.utils

// Whether Ollama is there, and the elevated helper that installs it.
Scope {
    id: root

    readonly property string script: PrivilegedHelpers.path("ollama_setup.sh")
    property string version: ""
    property string service: ""
    property bool installing: false
    property string installStatus: ""
    readonly property bool installed: version !== "" && version !== "NOT_INSTALLED"
    readonly property bool canInstall: GlobalConfig.ai.enableOllama && version !== "" && !installed
    readonly property string statusText: {
        if (version === "")
            return qsTr("Checking…");
        if (!installed)
            return qsTr("Not installed");
        const m = (version || "").match(/[0-9]+\.[0-9]+\.[0-9]+/);
        return m ? m[0] : version;
    }

    readonly property string hintText: {
        if (installStatus !== "")
            return installStatus;
        if (installed && (service === "inactive" || service === "failed"))
            return qsTr("Daemon not running. Start it with sudo systemctl start ollama");
        return "";
    }

    function refresh(): void {
        statusProc.running = false;
        statusProc.running = true;
    }

    function install(): void {
        if (installing)
            return;

        // Nothing is elevated unless the installer left a copy only root can write.
        if (script === "") {
            installStatus = qsTr("Reinstall Caelestia to restore the Ollama helper");
            return;
        }

        installing = true;
        installStatus = qsTr("Installing…");
        installProc.running = true;
    }

    Process {
        id: statusProc

        running: root.script !== ""
        command: ["/bin/bash", root.script, "--status"]
        stdout: SplitParser {
            onRead: line => {
                const t = (line || "").trim();
                if (t.startsWith("VERSION="))
                    root.version = t.slice(8) || "unknown";
                else if (t.startsWith("SERVICE="))
                    root.service = t.slice(8);
            }
        }
    }

    Process {
        id: installProc

        command: ["/usr/bin/pkexec", "/bin/bash", root.script, "--models", GlobalConfig.ai.defaultOllamaModel || "llama3"]
        stdout: SplitParser {
            onRead: line => root.installStatus = line
        }
        stderr: SplitParser {
            onRead: line => root.installStatus = line
        }
        onExited: code => {
            root.installing = false;
            if (code === 0)
                root.installStatus = qsTr("Installed.");
            else if (code === 126)
                root.installStatus = qsTr("Canceled.");
            else
                root.installStatus = qsTr("Ollama install failed (%1)").arg(code);
            root.refresh();
        }
    }
}
