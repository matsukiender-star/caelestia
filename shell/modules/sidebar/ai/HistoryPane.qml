pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import qs.components
import qs.components.containers
import qs.components.controls
import qs.services
import "chatsessions.js" as Sessions

Item {
    id: root

    required property ChatStore store
    property bool active
    property bool busy

    property string query: ""
    property string renamingId: ""
    property bool dirty: true
    property int total: 0
    property int pinnedCount: 0
    property var unpinnedIds: []
    // { removed, previousChatId, switchedTo, label } while a deletion can be undone.
    property var undo: null

    readonly property ListModel rows: ListModel {}
    readonly property string home: Quickshell.env("HOME") || ""

    signal chatOpened(string chatId)
    signal newChatRequested
    signal removing(var chatIds)
    signal switchChat(string chatId)

    function markDirty(): void {
        dirty = true;
        if (active && !renamingId)
            rebuild();
    }

    function rebuild(): void {
        if (!store)
            return;
        dirty = false;
        const list = Sessions.historyRows(store.sessions, query, new Date());
        total = list.total;
        pinnedCount = list.pinned;
        unpinnedIds = list.unpinnedIds;

        rows.clear();
        for (let i = 0; i < list.rows.length; i++) {
            const r = list.rows[i];
            rows.append({
                "chatId": r.chatId,
                "title": r.title,
                "preview": (r.previewIsUser ? qsTr("You: ") : "") + r.preview,
                "pinned": r.pinned,
                "timeText": ageText(r.ts),
                "msgCount": r.msgCount,
                "isClaudeCode": r.isClaudeCode,
                "cwd": shortPath(r.cwd),
                "section": r.section
            });
        }
    }

    function sectionLabel(section: string): string {
        switch (section) {
        case "pinned":
            return qsTr("Pinned");
        case "today":
            return qsTr("Today");
        case "yesterday":
            return qsTr("Yesterday");
        case "week":
            return qsTr("Previous 7 days");
        case "month":
            return qsTr("Previous 30 days");
        default:
            return qsTr("Older");
        }
    }

    function ageText(ts: real): string {
        const age = Sessions.chatAge(ts, new Date());
        const d = new Date(ts);
        switch (age.kind) {
        case "now":
            return qsTr("just now");
        case "minutes":
            return qsTr("%1 min ago").arg(age.minutes);
        case "time":
            return d.toLocaleTimeString(Time.locale, "hh:mm");
        case "weekday":
            return d.toLocaleString(Time.locale, "ddd hh:mm");
        case "date":
            return d.toLocaleDateString(Time.locale, Time.dayMonthFormat);
        case "fullDate":
            return Qt.formatDate(d, "yyyy-MM-dd");
        default:
            return "";
        }
    }

    function shortPath(p: string): string {
        if (home !== "" && (p === home || p.indexOf(home + "/") === 0))
            return "~" + p.substring(home.length);
        return p;
    }

    function highlight(text: string): string {
        const esc = s => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
        const out = esc(text || "");
        const q = query.trim();
        if (!q)
            return out;
        const pattern = esc(q).replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
        return out.replace(new RegExp(pattern, "gi"), m => "<b><font color=\"" + Colours.palette.m3primary + "\">" + m + "</font></b>");
    }

    function togglePin(id: string): void {
        const s = store.session(id);
        if (s)
            store.setChatProps(id, { "pinned": !s.pinned });
    }

    function rename(id: string, title: string): void {
        store.rename(id, (title || "").trim().replace(/\s+/g, " "));
        renamingId = "";
        markDirty();
    }

    function copyAsMarkdown(id: string): void {
        const s = store.session(id);
        if (s)
            Quickshell.clipboardText = Sessions.asMarkdown(s);
    }

    function removeChats(ids: var, label: string): void {
        removing(ids);
        const previousChatId = store.currentChatId;
        const removed = store.takeChats(ids);
        if (removed.length === 0)
            return;
        if (!store.current())
            switchChat(store.sessions.length > 0 ? store.sessions[0].id : "");
        undo = {
            "removed": removed,
            "previousChatId": previousChatId,
            "switchedTo": store.currentChatId,
            "label": label
        };
        undoTimer.restart();
    }

    function deleteChat(id: string): void {
        removeChats([id], qsTr("Chat deleted"));
    }

    function clearUnpinned(): void {
        if (dirty)
            rebuild();
        const ids = unpinnedIds;
        removeChats(ids, ids.length === 1 ? qsTr("1 chat cleared") : qsTr("%1 chats cleared").arg(ids.length));
    }

    function undoRemoval(): void {
        const u = undo;
        undo = null;
        undoTimer.stop();
        if (!u)
            return;
        store.restoreChats(u.removed);
        if (store.currentChatId === u.switchedTo && u.switchedTo !== u.previousChatId && store.session(u.previousChatId) && !busy)
            switchChat(u.previousChatId);
    }

    opacity: active ? 1 : 0
    visible: opacity > 0
    onActiveChanged: {
        if (active && dirty)
            rebuild();
    }

    Behavior on opacity { Anim { type: Anim.DefaultEffects } }

    Connections {
        function onRevisionChanged(): void {
            root.markDirty();
        }

        target: root.store
    }

    Timer {
        id: undoTimer

        interval: 8000
        onTriggered: root.undo = null
    }

    SearchBar {
        id: historySearch

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        topPadding: Tokens.padding.medium
        bottomPadding: Tokens.padding.medium
        placeholderText: root.total === 1 ? qsTr("Search 1 chat") : qsTr("Search %1 chats").arg(root.total)
        bg.color: Colours.tPalette.m3surfaceContainerHigh

        onTextChanged: {
            root.query = text;
            historySearchDebounce.restart();
        }
        Keys.onReturnPressed: {
            if (rows.count > 0)
                root.chatOpened(rows.get(0).chatId);
        }
        Keys.onEscapePressed: event => {
            if (text) {
                clear();
                event.accepted = true;
            } else {
                event.accepted = false;
            }
        }
    }

    Timer {
        id: historySearchDebounce

        interval: 150
        onTriggered: root.rebuild()
    }

    VerticalFadeListView {
        id: historyList

        anchors.top: historySearch.bottom
        anchors.bottom: historyActions.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: Tokens.spacing.small
        anchors.bottomMargin: Tokens.spacing.medium
        clip: true
        spacing: Tokens.spacing.small
        model: rows

        section.property: "section"
        section.delegate: StyledText {
            required property string section

            width: historyList.width
            topPadding: Tokens.spacing.medium
            bottomPadding: Tokens.spacing.small
            leftPadding: Tokens.padding.small
            text: root.sectionLabel(section)
            color: Colours.palette.m3primary
            font: Tokens.font.label.medium
        }

        ScrollBar.vertical: StyledScrollBar {
            flickable: historyList
        }

        delegate: HistoryRow {
            width: historyList.width
            pane: root
        }
    }

    ColumnLayout {
        anchors.centerIn: historyList
        width: historyList.width - Tokens.padding.large * 2
        visible: rows.count === 0
        spacing: Tokens.spacing.small

        MaterialIcon {
            Layout.alignment: Qt.AlignHCenter
            text: root.query.trim() ? "search_off" : "forum"
            color: Colours.palette.m3outline
            font: Tokens.font.icon.extraLarge
        }

        StyledText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: root.query.trim() ? qsTr("No chats match \"%1\"").arg(root.query.trim()) : qsTr("No saved chats yet")
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.medium
            wrapMode: Text.Wrap
        }

        StyledText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            visible: !GlobalConfig.ai.saveChatHistory && !root.query.trim()
            text: qsTr("Saving chat history is turned off in AI settings")
            color: Colours.palette.m3outline
            font: Tokens.font.body.small
            wrapMode: Text.Wrap
        }
    }

    HistoryUndoBar {
        anchors.bottom: historyActions.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottomMargin: Tokens.spacing.small
        z: 1
        pane: root
    }

    HistoryActions {
        id: historyActions

        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        pane: root
    }
}
