import QtQuick
import Quickshell.Io
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import "usage.js" as Usage

// How full the provider's limits (or the chat's context) are, at a glance.
// Clicking it opens the UsageCard with the details.
StyledRect {
    id: root

    property string provider
    // What Usage.command() needs: { bin, sessionId, launcher }.
    property var options: ({})
    property var environment: ({})
    // { used, max } in tokens, or null before the first reply.
    property var chatContext: null
    property bool open: false

    property var byProvider: ({})
    readonly property var usage: byProvider[provider] ?? Usage.parse("", "", 0)
    readonly property var context: usage.context ?? chatContext
    readonly property real value: Usage.headline(usage.limits, context)
    readonly property bool loading: query.running

    function refresh(): void {
        const cmd = Usage.command(provider, options);
        if (!cmd || query.running)
            return;
        query.agent = provider;
        query.command = cmd;
        query.environment = environment;
        query.running = true;
    }

    implicitWidth: implicitHeight
    radius: Tokens.rounding.full
    color: Colours.tPalette.m3secondaryContainer

    onProviderChanged: Qt.callLater(refresh)

    StateLayer {
        radius: Tokens.rounding.full
        color: Colours.palette.m3onSecondaryContainer
        onClicked: {
            root.open = !root.open;
            if (root.open)
                root.refresh();
        }
    }

    CircularProgress {
        anchors.centerIn: parent
        width: parent.height * 0.62
        height: width
        implicitSize: width
        value: root.value
        strokeWidth: 3
        fgColour: root.value > 0.85 ? Colours.palette.m3error : Colours.palette.m3primary
        bgColour: Qt.alpha(Colours.palette.m3onSurface, 0.2)
        hasEndIndicator: false
    }

    Process {
        id: query

        property string agent

        stdout: StdioCollector {
            onStreamFinished: root.byProvider = Object.assign({}, root.byProvider, {
                [query.agent]: Usage.parse(query.agent, text, Date.now())
            })
        }
        // The provider was switched while this ran.
        onExited: {
            if (agent !== root.provider)
                Qt.callLater(root.refresh);
        }
    }
}
