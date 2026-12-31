pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Widgets
import Caelestia.Config
import Caelestia.Layouts
import Caelestia.Port
import qs.components
import qs.components.controls
import qs.services

Item {
    id: root

    property var cardItems: []
    property var activeInfoClient: null
    property var panels: null
    required property ShellScreen screen
    property var closingWindows: []
    property alias indicatorContainer: indicatorContainer
    readonly property real overviewBorderThickness: Math.min(width, height) * 0.15
    readonly property real indicatorScale: Math.max(0.5, Math.min(3, height / 768))
    readonly property real indicatorSpace: indicatorContainer.height + (Tokens.padding.large * 2) * indicatorScale
    readonly property real verticalOffset: indicatorSpace - overviewBorderThickness
    readonly property int activeWsId: {
        void DesktopPort.workspaces.activeId;
        void DesktopPort.workspaces.activeByOutput;
        return DesktopPort.workspaces.activeWorkspaceFor(root.screen.name);
    }
    property bool ignoreNextSwitch: false
    property bool _initialized: false
    property bool isDragging: false
    readonly property real edgeBand: 140
    readonly property int edgeDirection: {
        if (!root.isDragging || Visibilities.dragAddress === "" || Visibilities.dragOriginScreen !== root.screen.name)
            return 0;
        const local = Visibilities.dragX - root.screen.x;
        const span = root.screen.width;
        if (local < 0 || local >= span)
            return 0;
        if (local < root.edgeBand)
            return -1;
        if (local > span - root.edgeBand)
            return 1;
        return 0;
    }
    readonly property real hoverScale: 1.02
    property int selectedIndex: -1
    readonly property var currentWindows: {
        // The trigger and the filter are read here, not inside gridWindows(): a
        // property read inside a function does not register as a dependency.
        const _winTrigger = DesktopPort.windows.windowList;
        const _monitorTrigger = DesktopPort.monitors.count;
        const _appFilter = Visibilities.overviewAppFilter;
        if (listView.currentIndex < 0 || listView.currentIndex >= DesktopPort.workspaces.list.length)
            return [];
        return root.gridWindows(DesktopPort.workspaces.list[listView.currentIndex].index);
    }

    signal requestWindowInfo(var client)
    signal requestClose()

    /// What one page lays out: this screen, one workspace, and — when the overview was
    /// opened from a dock entry — one application. The grid and the selection both ask
    /// this, so they cannot disagree about what is on a page.
    function gridWindows(wsId: int): var {
        const wins = DesktopPort.windows.filterWindows(DesktopPort.windows.windowsForWorkspace(wsId, false), null, root.screen.name, true);
        const filter = Visibilities.overviewAppFilter;
        return filter.length === 0 ? wins : wins.filter(w => DesktopPort.windows.windowMatchesApp(w, filter));
    }

    function cycleSelection(backwards: bool): void {
        const n = root.currentWindows.length;
        if (n === 0)
            return;
        if (backwards)
            root.selectedIndex = root.selectedIndex <= 0 ? n - 1 : root.selectedIndex - 1;
        else
            root.selectedIndex = root.selectedIndex >= n - 1 ? 0 : root.selectedIndex + 1;
    }
    function activateSelected(): void {
        const wins = root.currentWindows;
        if (root.selectedIndex < 0 || root.selectedIndex >= wins.length)
            return;
        const addr = wins[root.selectedIndex].address;
        if (!addr)
            return;
        DesktopPort.windows.focusWindow(addr);
        if (listView.currentIndex >= 0)
            DesktopPort.workspaces.switchTo(DesktopPort.workspaces.list[listView.currentIndex].index, root.screen.name);
        root.requestClose();
    }

    function pageWorkspace(): int {
        return DesktopPort.workspaces.list[listView.currentIndex].index;
    }

    // Switches the desktop to the page being shown, once it settles.
    function followPage(): void {
        switchTimer.restart();
    }

    function syncPage(): void {
        if (root.isDragging) return;
        const page = DesktopPort.workspaces.list.findIndex(ws => ws.index === activeWsId);
        if (page >= 0) {
            listView.currentIndex = page;
            if (!root._initialized || root.opacity <= 0.01)
                listView.positionViewAtIndex(page, ListView.SnapPosition);
        }
        root.ignoreNextSwitch = false;
        ignoreTimer.stop();
        root._initialized = true;
    }

    onOpacityChanged: {
        if (opacity <= 0) {
            selectedIndex = -1;
            root.isDragging = false;
        } else {
            root.syncPage();
            const before = Visibilities.preOverviewActiveWindowAddress;
            root.selectedIndex = before ? root.currentWindows.findIndex(w => w.address === before) : -1;
        }
    }
    onActiveWsIdChanged: root.syncPage()
    Component.onCompleted: {
        const count = DesktopPort.workspaces.list.length;
        for (let i = 0; i < count; ++i) {
            workspaceModel.append({});
        }

        Qt.callLater(syncPage);
    }

    Connections {
        function onCycleOverview(backwards) {
            if (root.opacity > 0)
                root.cycleSelection(backwards);
        }

        target: Visibilities
    }
    Shortcut {
        sequences: ["Return", "Enter"]
        enabled: root.opacity > 0
        onActivated: root.activateSelected()
    }
    Shortcut {
        sequences: {
            const s = ["Tab", "Right", "Down"];
            if (GlobalConfig.launcher.vimKeybinds) {
                s.push("Ctrl+J", "Ctrl+N");
            }
            return s;
        }
        enabled: root.opacity > 0
        onActivated: root.cycleSelection(false)
    }
    Shortcut {
        sequences: {
            const s = ["Shift+Tab", "Backtab", "Left", "Up"];
            if (GlobalConfig.launcher.vimKeybinds) {
                s.push("Ctrl+K", "Ctrl+P");
            }
            return s;
        }
        enabled: root.opacity > 0
        onActivated: root.cycleSelection(true)
    }
    ListModel {
        id: workspaceModel
    }
    Connections {
        function onListChanged() {
            const newCount = DesktopPort.workspaces.list.length;
            while (workspaceModel.count < newCount) {
                workspaceModel.append({});
            }
            while (workspaceModel.count > newCount) {
                workspaceModel.remove(workspaceModel.count - 1);
            }
        }

        target: DesktopPort.workspaces
    }
    ListView {
        id: listView

        property real rawSwipeOffset: DesktopPort.workspaces.swipeOffsetByOutput?.[root.screen.name] ?? DesktopPort.workspaces.swipeOffset

        property real targetContentX: (currentIndex + rawSwipeOffset) * width

        anchors.fill: parent
        anchors.topMargin: -verticalOffset
        anchors.bottomMargin: verticalOffset
        orientation: ListView.Horizontal
        highlightRangeMode: ListView.NoHighlightRange
        cacheBuffer: 100000
        boundsBehavior: Flickable.StopAtBounds
        interactive: false
        contentX: root._initialized ? targetContentX : currentIndex * width
        model: workspaceModel

        onCountChanged: Qt.callLater(root.syncPage)
        onCurrentIndexChanged: {
            if (root.ignoreNextSwitch) return;
            if (root.isDragging) return;
            switchTimer.restart();
        }

        delegate: Item {
            id: page

            required property int index
            readonly property int wsId: DesktopPort.workspaces.list?.[index]?.index ?? index + 1
            readonly property string wsName: DesktopPort.workspaces.list?.[index]?.name ?? wsId.toString()
            property var wsWindows: []
            readonly property var _winTrigger: DesktopPort.windows.windowList
            readonly property int _monitorTrigger: DesktopPort.monitors.count
            readonly property var _workspaceTrigger: DesktopPort.workspaces.list
            readonly property var _appFilter: Visibilities.overviewAppFilter

            readonly property bool _shown: root.opacity > 0

            function _updateWsWindows(): void {
                const arr = root.gridWindows(wsId);

                let changed = arr.length !== wsWindows.length;
                if (!changed) {
                    for (let i = 0; i < arr.length; ++i) {
                        const a = arr[i];
                        const b = wsWindows[i];
                        if (a.address !== b.address || a.width !== b.width || a.height !== b.height || a.x !== b.x || a.y !== b.y || a.title !== b.title) {
                            changed = true;
                            break;
                        }
                    }
                }

                if (changed) {
                    wsWindows = arr;
                }
            }

            on_WinTriggerChanged: if (_shown) _updateWsWindows()
            on_MonitorTriggerChanged: if (_shown) _updateWsWindows()
            on_WorkspaceTriggerChanged: if (_shown) _updateWsWindows()
            on_AppFilterChanged: _updateWsWindows()
            onWsIdChanged: _updateWsWindows()
            on_ShownChanged: if (_shown) _updateWsWindows()

            width: listView.width
            height: listView.height
            Component.onCompleted: _updateWsWindows()

            TapHandler {
                onTapped: root.requestClose()
            }
            DropArea {
                anchors.fill: parent
                onDropped: drop => {
                    const sourceItem = drop.source;
                    if (sourceItem && sourceItem.clientAddress) {
                        if (sourceItem.wsId !== undefined && sourceItem.wsId !== page.wsId) {
                            sourceItem.visible = false;
                            const addr = sourceItem.clientAddress;
                            const targetId = page.wsId;
                            Qt.callLater(() => {
                                DesktopPort.windows.setWindowDesktop(addr, targetId);
                            });
                            drop.accept();
                        }
                    }
                }
            }
            Item {
                id: gridItem

                readonly property real hoverHeadroom: Math.ceil(Math.max(parent.width, parent.height) * (root.hoverScale - 1) / 2)
                property var windowLayout: Config.overview.layoutType === 0 ? LayoutKde.calculateLayout(page.wsWindows, width, height, Tokens.spacing.large, Tokens.spacing.large) : LayoutGnome.calculateLayout(page.wsWindows, width, height, Tokens.spacing.large, Tokens.spacing.large)

                anchors.fill: parent
                anchors.margins: (root.panels ? root.panels.overviewBorderThickness : Tokens.padding.extraLarge) + hoverHeadroom

                Repeater {
                    model: ScriptModel {
                        // Keep the live preview attached when a window's title or geometry changes.
                        objectProp: "address"
                        values: page.wsWindows
                    }

                    delegate: WindowCard {
                        grid: root
                        wsId: page.wsId
                        current: page.index === listView.currentIndex
                        near: Math.abs(page.index - listView.currentIndex) <= 1
                        slot: gridItem.windowLayout?.[modelData.address] ?? { x: 0, y: 0, width: 200, height: 150 }
                    }
                }
            }
        }

        Timer {
            id: switchTimer

            interval: 50
            onTriggered: {
                if (DesktopPort.workspaces.list.length > listView.currentIndex) {
                    const wId = DesktopPort.workspaces.list[listView.currentIndex].index;
                    if (root.activeWsId !== wId) {
                        DesktopPort.workspaces.switchTo(wId, root.screen.name);
                    }
                }
            }
        }
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: event => {
                if (!Config.bar.scrollActions.workspaces) return;

                if (event.angleDelta.y > 0 || event.angleDelta.x > 0) {
                    if (listView.currentIndex > 0) {
                        listView.currentIndex -= 1;
                    }
                } else if (event.angleDelta.y < 0 || event.angleDelta.x < 0) {
                    if (listView.currentIndex < listView.count - 1) {
                        listView.currentIndex += 1;
                    }
                }
            }
        }

        Behavior on contentX {
            enabled: root._initialized

            NumberAnimation {
                duration: listView.rawSwipeOffset === 0.0 ? Tokens.anim.duration(300) : 0
                easing.type: listView.rawSwipeOffset === 0.0 ? Easing.OutCubic : Easing.Linear
            }
        }
    }
    StyledRect {
        id: indicatorContainer

        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottomMargin: Tokens.padding.large * root.indicatorScale
        implicitWidth: workspaceIndicator.implicitWidth + (Tokens.padding.large * 2) * root.indicatorScale
        implicitHeight: workspaceIndicator.implicitHeight + (Tokens.padding.medium * 2) * root.indicatorScale
        radius: Tokens.rounding.large * root.indicatorScale
        color: Colours.layer(Colours.palette.m3surfaceContainerHigh, 2)

        WorkspaceIndicator {
            id: workspaceIndicator

            anchors.centerIn: parent
            baseScale: root.indicatorScale
            maxWidth: Math.max(200, root.width - 100)
            screenName: root.screen.name
            count: listView.count
            currentIndex: listView.currentIndex
            closingWindows: root.closingWindows
            onWorkspaceSelected: index => {
                root.ignoreNextSwitch = false;
                listView.currentIndex = index;
            }
            onWorkspaceReselected: root.requestClose()
            onCreateWorkspaceRequest: {
                root.ignoreNextSwitch = true;
                DesktopPort.workspaces.createWorkspace();
                ignoreTimer.restart();
            }
        }
    }
    Timer {
        id: ignoreTimer

        interval: 500
        onTriggered: root.ignoreNextSwitch = false
    }
    IncomingWindow {
        grid: root
        screen: root.screen
        indicator: workspaceIndicator
    }

    Timer {
        id: edgeDwell

        interval: 900
        repeat: true
        running: root.isDragging && root.edgeDirection !== 0
        onTriggered: {
            if (root.edgeDirection < 0 && listView.currentIndex > 0)
                listView.currentIndex -= 1;
            else if (root.edgeDirection > 0 && listView.currentIndex < listView.count - 1)
                listView.currentIndex += 1;
        }
    }

    PageButton {
        anchors.left: parent.left
        visible: listView.currentIndex > 0
        icon: "chevron_left"
        label: qsTr("Previous workspace")
        onClicked: listView.currentIndex -= 1
    }

    PageButton {
        anchors.right: parent.right
        visible: listView.currentIndex < listView.count - 1
        icon: "chevron_right"
        label: qsTr("Next workspace")
        onClicked: listView.currentIndex += 1
    }

    component PageButton: StyledRect {
        id: button

        required property string icon
        required property string label
        readonly property bool hovered: buttonHover.hovered

        signal clicked

        anchors.verticalCenter: parent.verticalCenter
        anchors.margins: Tokens.padding.large
        implicitWidth: buttonIcon.implicitWidth + Tokens.padding.large * 2
        implicitHeight: buttonIcon.implicitHeight + Tokens.padding.large * 2
        radius: Tokens.rounding.full
        color: Colours.tPalette.m3surfaceContainerHigh
        opacity: hovered ? 1 : 0.6

        HoverHandler {
            id: buttonHover
        }

        Tooltip {
            target: button
            text: button.label
        }

        StateLayer {
            anchors.fill: parent
            radius: parent.radius
            onClicked: button.clicked()
        }

        MaterialIcon {
            id: buttonIcon

            anchors.centerIn: parent
            text: button.icon
            color: Colours.palette.m3onSurface
            fontStyle.pointSize: Tokens.font.body.large.pointSize
        }
    }
}
