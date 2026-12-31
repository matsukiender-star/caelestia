pragma Singleton

import "./vpn"
import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.Config
import qs.services

Singleton {
    id: root

    property bool connected: false
    property var status: clients.offline()

    property bool connectPending: false
    property bool disconnectPending: false
    readonly property bool connecting: connectProc.running || connectPending
    readonly property bool disconnecting: disconnectProc.running || disconnectPending

    readonly property string selectedProvider: GlobalConfig.utilities.vpn.selectedProvider

    property double connectedSince: 0
    property string bytesIn: ""
    property string bytesOut: ""
    property int pingMs: -1
    property string serverLocation: ""

    property string pendingSwitchProvider: ""

    property bool connectExited
    property bool disconnectExited

    property bool autoConnectPending
    property bool pendingDisconnect
    property bool registerSent: false
    property int statusGen: 0
    property bool statusCheckQueued: false

    readonly property var selected: root.providers.find(p => p.id === root.selectedProvider) ?? null

    readonly property var active: clients.resolve(root.selected)

    readonly property var providers: GlobalConfig.utilities.vpn.provider.values

    readonly property list<string> optionalKeys: ["displayName", "interface", "connectCmd", "disconnectCmd"]

    function generateId(): string {
        return `vpn-${Date.now().toString(36)}-${Math.floor(Math.random() * 0x1000000).toString(36)}`;
    }

    function setOrReset(provider: var, key: string, value: var): void {
        if (value && value.length > 0)
            provider[key] = value;
        else
            provider.resetOption(key);
    }

    function buildProviderProps(id: string, data: var): var {
        const props = {
            "id": id,
            "name": data.name
        };
        for (const key of root.optionalKeys)
            if (data[key] && data[key].length > 0)
                props[key] = data[key];
        return props;
    }

    function providerIdAt(index: int): string {
        return GlobalConfig.utilities.vpn.provider.at(index)?.id ?? "";
    }

    function addProvider(data: var): void {
        GlobalConfig.utilities.vpn.provider.insert(root.buildProviderProps(root.generateId(), data));
    }

    function updateProvider(index: int, data: var): void {
        const provider = GlobalConfig.utilities.vpn.provider.at(index);
        if (!provider)
            return;
        if (provider.id.length === 0)
            provider.id = root.generateId();
        provider.name = data.name;
        for (const key of root.optionalKeys)
            root.setOrReset(provider, key, data[key]);
    }

    function deleteProvider(index: int): void {
        GlobalConfig.utilities.vpn.provider.remove(index);
    }

    function setActiveProvider(index: int): void {
        const id = root.providerIdAt(index);
        if (id.length === 0)
            return;
        if (root.connected || root.autoConnectPending) {
            root.pendingSwitchProvider = id;
            root.disconnect();
        } else {
            applySelectedProvider(id);
        }
    }

    function applySelectedProvider(id: string): void {
        GlobalConfig.utilities.vpn.selectedProvider = id;
    }

    function applyPendingSwitch(): void {
        if (pendingSwitchProvider.length === 0)
            return;
        const id = pendingSwitchProvider;
        pendingSwitchProvider = "";
        Qt.callLater(() => {
            applySelectedProvider(id);
            root.connect();
        });
    }

    function ensureSelection(): void {
        const providers = root.providers;
        if (providers.some(p => p.id === root.selectedProvider))
            return;
        const next = providers.length > 0 ? providers[0].id : "";
        if (next !== root.selectedProvider)
            GlobalConfig.utilities.vpn.selectedProvider = next;
    }

    function connect(): void {
        if (status.state === "needs-auth" && status.authUrl) {
            emitStatusToast(status);
            return;
        }
        if (!connected && !connecting) {
            statusGen++;
            connectPending = true;
            connectProc.exec(active.connectCmd);
        }
    }

    function disconnect(): void {
        if (connected && !connecting) {
            statusGen++;
            disconnectPending = true;
            disconnectProc.exec(active.disconnectCmd);
            return;
        }
        if (autoConnectPending) {
            // The first status check has not reported yet, so we do not know whether
            // the VPN is up. Cancel the pending auto-connect and ask for a fresh
            // status; updateStatus() disconnects if it turns out to be connected.
            autoConnectPending = false;
            pendingDisconnect = true;
            disconnectPending = true;
            if (pendingSwitchProvider.length === 0)
                GlobalConfig.utilities.vpn.enabled = false;
            statusGen++;
            checkStatus();
        }
    }

    function toggle(): void {
        connected || autoConnectPending ? disconnect() : connect();
    }

    function reportConnectFailure(reason: string): void {
        connectPending = false;
        connected = false;
        connectedChanged();
        if (GlobalConfig.utilities.toasts.vpnChanged)
            Toaster.toast(qsTr("VPN connection failed"), reason, "vpn_key_alert");
    }

    function reportDisconnectFailure(reason: string): void {
        disconnectPending = false;
        connectedChanged();
        if (GlobalConfig.utilities.toasts.vpnChanged)
            Toaster.toast(qsTr("VPN disconnection failed"), reason, "vpn_key_alert");
    }

    function checkStatus(): void {
        if (root.selectedProvider.length === 0)
            return;
        if (statusProc.running || connectProc.running || disconnectProc.running) {
            statusCheckQueued = true;
            return;
        }
        statusCheckQueued = false;
        statusProc.running = true;
    }

    function refreshStats(): void {
        if (!connected)
            return;
        const iface = active.interface;
        if (iface.length > 0) {
            statsProc.command = ["sh", "-c", 'cat "/sys/class/net/$1/statistics/rx_bytes" "/sys/class/net/$1/statistics/tx_bytes" 2>/dev/null', "--", iface];
            statsProc.running = true;
            if (!pingProc.running) {
                pingProc.command = ["sh", "-c", 'ping -c1 -W2 -I "$1" 1.1.1.1 2>/dev/null || ping -c1 -W2 1.1.1.1 2>/dev/null', "--", iface];
                pingProc.running = true;
            }
        }
        if (active.serverCmd && serverLocation.length === 0)
            serverProc.exec(active.serverCmd);
    }

    function updateStatus(newStatus: var): void {
        const oldState = status.state;
        if (newStatus.state === "needs-auth" && !newStatus.authUrl && status.authUrl) {
            newStatus.authUrl = status.authUrl;
        }

        status = newStatus;
        root.connected = newStatus.connected;

        root.connectPending = false;
        root.disconnectPending = false;

        if (newStatus.connected && newStatus.server)
            root.serverLocation = newStatus.server;

        if (oldState !== newStatus.state) {
            emitStatusToast(newStatus);
        }

        if (root.pendingDisconnect) {
            root.pendingDisconnect = false;
            if (newStatus.connected)
                root.disconnect();
            else
                root.applyPendingSwitch();
        } else if (root.autoConnectPending) {
            root.autoConnectPending = false;
            if (!newStatus.connected)
                root.connect();
        }
    }

    function emitStatusToast(statusObj: var): void {
        if (!GlobalConfig.utilities.toasts.vpnChanged)
            return;

        const displayName = active.displayName || "VPN";

        switch (statusObj.state) {
        case "connected":
            Toaster.toast(qsTr("VPN connected"), qsTr("Connected to %1").arg(displayName), "vpn_key");
            break;
        case "disconnected":
            Toaster.toast(qsTr("VPN disconnected"), qsTr("Disconnected from %1").arg(displayName), "vpn_key_off");
            break;
        case "needs-auth":
            const authMsg = statusObj.reason || qsTr("Authentication required");
            Toaster.toast(qsTr("VPN authentication required"), qsTr("%1: %2").arg(displayName).arg(authMsg), "vpn_lock");
            break;
        case "error":
            if (status.state === "connected" || status.state === "connecting" || status.state === "needs-auth") {
                const errMsg = statusObj.reason || "Unknown error";
                Toaster.toast(qsTr("VPN error"), qsTr("%1: %2").arg(displayName).arg(errMsg), "error");
            }
            break;
        }
    }

    function ensureProviderIds(): void {
        for (const provider of root.providers)
            if (provider.id.length === 0)
                provider.id = root.generateId();
    }

    onConnectedChanged: {
        if (connected) {
            if (connectedSince === 0)
                connectedSince = Date.now();
        } else {
            connectedSince = 0;
            bytesIn = "";
            bytesOut = "";
            serverLocation = "";
            pingMs = -1;
        }

        if (pendingSwitchProvider.length === 0 && !pendingDisconnect && GlobalConfig.utilities.vpn.enabled !== connected)
            GlobalConfig.utilities.vpn.enabled = connected;

        if (!connected)
            applyPendingSwitch();
    }

    onStatusChanged: {
        if (status.state === "needs-auth" && !registerSent && active.registerCmd) {
            registerSent = true;
            registerProc.exec(active.registerCmd);
        } else if (status.state !== "needs-auth") {
            registerSent = false;
        }
    }

    onProvidersChanged: {
        root.ensureSelection();
    }

    onSelectedProviderChanged: {
        statusGen++;
        status = clients.offline();
        root.connected = false;
        root.connectPending = false;
        root.disconnectPending = false;
        root.serverLocation = "";
        root.bytesIn = "";
        root.bytesOut = "";
        root.pingMs = -1;
        statusCheckTimer.start();
    }

    Component.onCompleted: {
        root.ensureProviderIds();
        root.ensureSelection();
        if (root.selectedProvider.length > 0) {
            root.autoConnectPending = GlobalConfig.utilities.vpn.enabled;
            statusCheckTimer.start();
        }
    }

    VpnProviders {
        id: clients
    }

    Process {
        id: nmMonitor

        running: root.selectedProvider.length > 0
        command: ["nmcli", "monitor"]
        stdout: SplitParser {
            onRead: statusCheckTimer.restart()
        }
    }

    Process {
        id: statusProc

        property int gen: 0

        command: root.active.statusCmd
        onRunningChanged: {
            if (running) {
                gen = ++root.statusGen;
                return;
            }
            if (root.statusCheckQueued) {
                root.statusCheckQueued = false;
                root.checkStatus();
            }
        }
        // qmllint disable incompatible-type
        environment: ({
                // qmllint enable incompatible-type
                LANG: "C.UTF-8",
                LC_ALL: "C.UTF-8",
                LANGUAGE: "C.UTF-8"
            })
        stdout: StdioCollector {
            onStreamFinished: {
                if (statusProc.gen !== root.statusGen)
                    return; // stale output from a provider that is no longer selected
                const newStatus = root.active.parse(text);
                root.updateStatus(newStatus);
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim().length === 0)
                    return;

                const daemonDown = text.includes("doesn't appear to be running") || text.includes("failed to connect") || text.includes("daemon is not running") || (text.includes("not running") && root.active.service);
                if (daemonDown && root.active.service) {
                    root.updateStatus(clients.offline("disconnected", `Service not running (run: sudo systemctl start ${root.active.service})`));
                }
            }
        }
    }

    Process {
        id: connectProc

        onRunningChanged: {
            if (running) {
                root.connectExited = false;
                return;
            }

            if (!root.connectExited) {
                console.warn(lc, `Failed to start connect command '${command.join(" ")}'`);
                root.reportConnectFailure(qsTr("Could not start %1. Is it installed?").arg(root.active.displayName));
            }
        }

        onExited: exitCode => { // qmllint disable signal-handler-parameters
            root.connectExited = true;

            Qt.callLater(() => {
                if (root.status.state === "needs-auth")
                    return;

                if (exitCode !== 0) {
                    console.warn(lc, `Connect command '${command.join(" ")}' failed with exit code`, exitCode);
                    root.reportConnectFailure(qsTr("Could not connect to %1").arg(root.active.displayName));
                    return;
                }

                statusCheckTimer.start();
            });
        }
        stdout: SplitParser {
            onRead: data => {
                const authUrl = clients.extractAuthUrl(data);
                if (authUrl) {
                    root.updateStatus(clients.createAuthStatus(authUrl));
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const error = text.trim();

                const hint = root.active.connectHint ? root.active.connectHint(error) : "";
                if (hint) {
                    root.updateStatus(clients.offline("disconnected", hint));
                    return;
                }

                const authUrl = clients.extractAuthUrl(error);

                if (authUrl) {
                    root.updateStatus(clients.createAuthStatus(authUrl));
                } else if (error.includes("already exists")) {
                    root.connectPending = false;
                    root.connected = true;
                }
            }
        }
    }

    Process {
        id: disconnectProc

        onRunningChanged: {
            if (running) {
                root.disconnectExited = false;
                return;
            }

            if (!root.disconnectExited) {
                console.warn(lc, `Failed to start disconnect command '${command.join(" ")}'`);
                root.reportDisconnectFailure(qsTr("Could not start %1. Is it installed?").arg(root.active.displayName));
            }
        }

        onExited: { // qmllint disable signal-handler-parameters
            root.disconnectExited = true;
            statusCheckTimer.start();
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const error = text.trim();
                if (error && !error.includes("[#]")) {
                    console.warn(lc, "Disconnection error:", error);
                }
            }
        }
    }

    Process {
        id: registerProc

        onExited: exitCode => { // qmllint disable signal-handler-parameters
            if (exitCode === 0) {
                statusCheckTimer.start();
            }
        }
    }

    Process {
        id: statsProc

        stdout: StdioCollector {
            onStreamFinished: {
                const nums = text.trim().split("\n").map(n => parseInt(n.trim(), 10)).filter(n => !isNaN(n));
                if (nums.length >= 2) {
                    root.bytesIn = Units.formatBytes(nums[0]);
                    root.bytesOut = Units.formatBytes(nums[1]);
                }
            }
        }
    }

    Process {
        id: pingProc

        stdout: StdioCollector {
            onStreamFinished: {
                const m = text.match(/time[=<]\s*([\d.]+)\s*ms/i);
                if (m) {
                    root.pingMs = Math.round(parseFloat(m[1]));
                } else if (root.connected) {
                    root.pingMs = -1;
                }
            }
        }
    }

    Process {
        id: serverProc

        stdout: StdioCollector {
            onStreamFinished: {
                if (root.active.parseServer) {
                    const server = root.active.parseServer(text);
                    if (server)
                        root.serverLocation = server;
                }
            }
        }
    }

    Timer {
        id: statusCheckTimer

        interval: 500
        onTriggered: root.checkStatus()
    }

    LoggingCategory {
        id: lc

        name: "caelestia.qml.services.vpn"
        defaultLogLevel: LoggingCategory.Info
    }
}
