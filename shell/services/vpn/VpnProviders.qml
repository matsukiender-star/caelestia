pragma ComponentBehavior: Bound

import QtQuick

// How each VPN client is started, stopped and read.
QtObject {
    id: root

    readonly property list<QtObject> adapters: [
        Adapter {
            name: "wireguard"
            display: iface => iface
            connectCmd: iface => ["pkexec", "wg-quick", "up", iface]
            disconnectCmd: iface => ["pkexec", "wg-quick", "down", iface]
            connectHint: error => error.includes("Unknown device type") || error.includes("Protocol not supported") ? "WireGuard module not loaded. Run: sudo modprobe wireguard" : ""
        },
        Adapter {
            name: "warp"
            display: "Warp"
            iface: "CloudflareWARP"
            service: "warp-svc"
            connectCmd: ["warp-cli", "connect"]
            disconnectCmd: ["warp-cli", "disconnect"]
            statusCmd: ["warp-cli", "status"]
            parse: out => root.parseWarpStatus(out)
            registerCmd: ["warp-cli", "registration", "new"]
            serverCmd: ["warp-cli", "tunnel", "stats"]
            parseServer: out => root.parseWarpServer(out)
        },
        Adapter {
            name: "netbird"
            display: "NetBird"
            iface: "wt0"
            service: "netbird"
            connectCmd: ["netbird", "up", "--no-browser"]
            disconnectCmd: ["netbird", "down"]
            statusCmd: ["netbird", "status", "--json"]
            parse: out => root.parseNetBirdStatus(out)
        },
        Adapter {
            name: "tailscale"
            display: "Tailscale"
            iface: "tailscale0"
            service: "tailscaled"
            connectCmd: ["tailscale", "up"]
            disconnectCmd: ["tailscale", "down"]
            statusCmd: ["tailscale", "status", "--json"]
            parse: out => root.parseTailscaleStatus(out)
            connectHint: error => error.includes("Access denied") || error.includes("checkprefs access denied") ? "Permission denied. Run in terminal: sudo tailscale set --operator=$USER" : ""
        }
    ]

    function offline(state = "disconnected", reason = "", authUrl = "") {
        return { connected: false, state, reason, authUrl, server: "" };
    }

    // What the service runs for one entry of the provider list: its own commands where
    // it has them, the adapter's otherwise.
    function resolve(custom: var): var {
        const name = custom ? (custom.name || "custom") : "wireguard";
        const adapter = adapters.find(a => a.name === name) ?? null;
        const iface = (custom ? custom.interface : "") || (adapter ? adapter.iface : "") || (adapter ? "" : name);
        const own = c => typeof c === "function" ? c(iface) : c;
        return {
            name: name,
            displayName: (custom ? custom.displayName : "") || own(adapter ? adapter.display : null) || name,
            interface: iface,
            connectCmd: (custom && custom.connectCmd.length > 0 ? custom.connectCmd : own(adapter ? adapter.connectCmd : null)) || [name, "up"],
            disconnectCmd: (custom && custom.disconnectCmd.length > 0 ? custom.disconnectCmd : own(adapter ? adapter.disconnectCmd : null)) || [name, "down"],
            statusCmd: (adapter ? adapter.statusCmd : null) || ["ip", "link", "show"],
            parse: (adapter ? adapter.parse : null) || (out => root.parseInterfaceStatus(out, iface)),
            service: adapter ? adapter.service : `${name}d`,
            connectHint: adapter ? adapter.connectHint : null,
            registerCmd: adapter ? adapter.registerCmd : null,
            serverCmd: adapter ? adapter.serverCmd : null,
            parseServer: adapter ? adapter.parseServer : null
        };
    }

    function parseTailscaleStatus(output: string): var {
        const status = offline();

        if (!output || output.trim().length === 0)
            return status;

        if (["Logged out", "Stopped", "not running"].some(sign => output.includes(sign)))
            return status;

        try {
            const data = JSON.parse(output);
            const backendState = data.BackendState || "";

            if (backendState === "Running") {
                status.connected = true;
                status.state = "connected";

                const exit = Object.values(data.Peer || {}).find(peer => peer?.ExitNode);
                if (exit)
                    status.server = (exit.DNSName || exit.HostName || "").replace(/\.$/, "");
            } else if (backendState === "Starting") {
                status.state = "connecting";
            } else if (backendState === "NeedsLogin" || backendState === "NeedsMachineAuth") {
                status.state = "needs-auth";
                status.reason = backendState === "NeedsLogin" ? qsTr("Login required") : qsTr("Machine authorization required");
                status.authUrl = data.AuthURL || "";
            }
        } catch (e) {
            if (["error", "Error", "failed"].some(sign => output.includes(sign)))
                status.reason = qsTr("Tailscale may not be running");
        }
        return status;
    }

    function parseNetBirdStatus(output: string): var {
        const status = offline();
        try {
            const data = JSON.parse(output);
            const mgmtConnected = data.management?.connected;
            const signalConnected = data.signal?.connected;

            if (mgmtConnected && signalConnected) {
                status.connected = true;
                status.state = "connected";
                const url = data.management?.url || data.management?.URL || "";
                if (url)
                    status.server = url.replace(/^https?:\/\//, "").replace(/:\d+$/, "");
            } else if (data.management?.error) {
                const error = data.management.error;
                if (error.includes("auth") || error.includes("login")) {
                    status.state = "needs-auth";
                    status.reason = qsTr("Authentication required");
                } else {
                    status.reason = error;
                }
            }
        } catch (e) {
            status.state = "error";
            status.reason = "Failed to parse status";
        }
        return status;
    }

    function parseWarpStatus(output: string): var {
        const status = offline();

        if (output.includes("Registration Missing") || output.includes("registration") || output.includes("register") || output.includes("Unable to connect")) {
            status.state = "needs-auth";
            status.reason = "WARP registration required";
        } else if (output.includes("Disconnected")) {
            status.state = "disconnected";
        } else if (output.includes("Connecting")) {
            status.state = "connecting";
        } else if (output.includes("Connected")) {
            status.connected = true;
            status.state = "connected";
        } else {
            status.state = "error";
            status.reason = "Unknown WARP status";
        }
        return status;
    }

    function parseInterfaceStatus(output: string, iface: string): var {
        const status = offline();

        if (iface && output.includes(iface + ":")) {
            status.connected = true;
            status.state = "connected";
        }
        return status;
    }

    function parseWarpServer(output: string): string {
        return output.match(/Endpoint[^\d\n]*([\d.]+)/i)?.[1] ?? "";
    }

    function extractAuthUrl(text: string): string {
        const urlMatch = text.match(/(https?:\/\/[^\s]+)/);
        return urlMatch ? urlMatch[1] : "";
    }

    function createAuthStatus(authUrl: string): var {
        return offline("needs-auth", qsTr("Authentication required"), authUrl);
    }

    component Adapter: QtObject {
        required property string name
        property var display
        property string iface
        property string service
        property var connectCmd
        property var disconnectCmd
        property var statusCmd
        property var parse
        property var connectHint
        property var registerCmd
        property var serverCmd
        property var parseServer
    }
}
