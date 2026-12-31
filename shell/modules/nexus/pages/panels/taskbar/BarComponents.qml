pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Services.UPower
import Caelestia.Config
import Caelestia.Services
import qs.components
import qs.components.controls
import qs.components.effects
import qs.services
import qs.modules.bar
import qs.modules.bar.components as BarComponents
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var cfg: monitorTarget.targetScreen ? GlobalConfig.forScreen(monitorTarget.targetScreen).bar : GlobalConfig.bar
    readonly property var categoryOrder: ["all", "navigation", "system", "sensors", "utilities", "plugins"]
    readonly property var componentMeta: {
        const meta = {
            "logo": { icon: "rocket_launch", name: qsTr("Logo"), category: "navigation" },
            "workspaces": { icon: "workspaces", name: qsTr("Workspaces"), category: "navigation" },
            "appmenu": { icon: "menu", name: qsTr("App menu"), category: "navigation" },
            "github": {
                icon: "commit",
                name: qsTr("GitHub"),
                category: "utilities",
                available: !BarComponents.GithubStore.tokenMissing,
                unavailableText: qsTr("GitHub token not detected")
            },
            "media": { icon: "graphic_eq", name: qsTr("Now playing"), category: "utilities" },
            "greeter": { icon: "waving_hand", name: qsTr("Greeter"), category: "navigation" },
            "tray": { icon: "expand_more", name: qsTr("System tray"), category: "system" },
            "pinnedTray": { icon: "push_pin", name: qsTr("Pinned tray icons"), category: "system" },
            "updateIndicator": { icon: "update", name: qsTr("Updates"), category: "system" },
            "shellHealth": { icon: "health_and_safety", name: qsTr("Shell health"), category: "system" },
            "clock": { icon: "schedule", name: qsTr("Clock"), category: "system" },
            "statusIcons": { icon: "wifi", name: qsTr("Status icons"), category: "system" },
            "perfCpu": { icon: "memory", name: qsTr("CPU"), category: "sensors", available: Cpu.name.length > 0, unavailableText: qsTr("CPU sensor not detected") },
            "perfMemory": { icon: "memory_alt", name: qsTr("Memory"), category: "sensors" },
            "perfStorage": { icon: "hard_disk", name: qsTr("Storage"), category: "sensors" },
            "perfNetwork": { icon: "swap_vert", name: qsTr("Network"), category: "sensors" },
            "perfGpu": { icon: "desktop_windows", name: qsTr("GPU"), category: "sensors", available: Gpu.type !== Gpu.None, unavailableText: qsTr("GPU not detected") },
            "perfBattery": { icon: "battery_full", name: qsTr("Battery"), category: "sensors", available: UPower.displayDevice.isLaptopBattery, unavailableText: qsTr("Battery not detected") },
            "dock": { icon: "apps", name: qsTr("Dock"), category: "navigation" },
            "power": { icon: "power_settings_new", name: qsTr("Power menu"), category: "utilities" },
            "shortcuts": { icon: "toggle_on", name: qsTr("Shortcuts"), category: "utilities" },
            "screencapture": { icon: "screenshot_region", name: qsTr("Screen Capture"), category: "utilities" },
            "keepawake": { icon: "coffee", name: qsTr("Keep Awake"), category: "utilities" },
            "performance": { icon: "speed", name: qsTr("Performance"), category: "utilities" },
            "weather": { icon: "cloud", name: qsTr("Weather"), category: "utilities" },
            "statusIcon:clipboard": { icon: "content_paste", name: qsTr("Clipboard"), category: "utilities" }
        };

        for (const widget of BarWidgetRegistry.widgets) {
            if (meta[widget.id])
                continue;
            meta[widget.id] = {
                icon: widget.icon ?? "widgets",
                name: widget.name ?? widget.id,
                category: "plugins",
                available: widget.available ?? true,
                unavailableText: widget.unavailableText
            };
        }

        return meta;
    }
    property bool isGlobalDragging: false
    property string globalDragCompId: ""
    property string globalDragSourceList: ""
    property string globalDragHoveredList: ""
    property real globalDragStartY: 0
    property bool libraryDropSettling: false
    property string libraryDropCompId: ""
    property real libraryDropY: 0
    property bool trayExpanded: true
    property bool statusExpanded: true
    property bool saving: false
    readonly property real libraryCardWidth: libraryPane.cardWidth
    // The lists by name. A row belongs to one of them at a time.
    readonly property var lists: ({
        left: leftModel,
        middle: middleModel,
        right: rightModel,
        tray: trayModel,
        statusIcons: statusModel,
        library: libraryModel
    })

    property Component panelDelegate: Component {
        BarRowItem {
            page: root
            allowSublist: true
        }
    }
    property Component childDelegate: Component {
        BarRowItem {
            page: root
            allowSublist: false
        }
    }

    function categoryMeta(key: string): var {
        const known = {
            all: { label: qsTr("All"), icon: "apps" },
            navigation: { label: qsTr("Navigation"), icon: "explore" },
            system: { label: qsTr("System"), icon: "tune" },
            sensors: { label: qsTr("Sensors"), icon: "monitoring" },
            utilities: { label: qsTr("Utilities"), icon: "widgets" },
            plugins: { label: qsTr("Plugins"), icon: "extension" }
        };
        return Object.assign({ key }, known[key] ?? { label: key, icon: "widgets" });
    }

    function metaFor(id: string): var {
        if (componentMeta[id])
            return componentMeta[id];
        const iconId = BarWidgets.statusIconId(id);
        if (iconId.length > 0) {
            return {
                icon: BarIconMeta.iconOf(iconId) || "widgets",
                name: BarIconMeta.nameOf(iconId) || iconId,
                category: "system",
                available: true
            };
        }
        return null;
    }

    function getModel(name: string): ListModel {
        return lists[name] ?? null;
    }

    function findItemIndex(model: ListModel, compId: string): int {
        if (!model) return -1;
        for (let i = 0; i < model.count; i++) {
            let item = model.get(i);
            if (item && item.compId === compId && !item.isPlaceholder)
                return i;
        }
        return -1;
    }

    // The gap a list holds open for the row that is being dragged over it.
    function placeholderIndex(model: ListModel): int {
        for (let i = 0; i < model.count; i++)
            if (model.get(i).isPlaceholder)
                return i;
        return -1;
    }

    function clearPlaceholders(exceptModelName: string): void {
        for (const name in lists) {
            if (name === exceptModelName)
                continue;
            for (let i = lists[name].count - 1; i >= 0; i--)
                if (lists[name].get(i).isPlaceholder)
                    lists[name].remove(i);
        }
    }

    function hoverList(name: string, source: Item): void {
        if (!source)
            return;
        globalDragHoveredList = name;
        clearPlaceholders(name);
        if (source["sourceList"] !== name && placeholderIndex(lists[name]) === -1)
            lists[name].append({ compId: globalDragCompId, isPlaceholder: true });
    }

    function endDrag(dragItem: Item): void {
        isGlobalDragging = false;
        globalDragCompId = "";
        globalDragSourceList = "";
        globalDragHoveredList = "";
        clearPlaceholders("");
        if (dragItem) {
            dragItem.x = 0;
            dragItem.y = 0;
        }
    }

    function finishDrag(dragItem: Item): void {
        const from = lists[globalDragSourceList];
        const to = lists[globalDragHoveredList];
        const index = from && to && from !== to ? findItemIndex(from, globalDragCompId) : -1;
        if (index !== -1) {
            if (to === libraryModel) {
                libraryDropCompId = globalDragCompId;
                libraryDropY = globalDragStartY;
                libraryDropSettling = true;
                librarySettleAnim.restart();
            }
            const row = { compId: globalDragCompId, isPlaceholder: false };
            const gap = placeholderIndex(to);
            from.remove(index);
            if (gap !== -1)
                to.set(gap, row);
            else
                to.append(row);
        }
        endDrag(dragItem);
        save();
    }

    function moveItemToZone(compId: string, targetZone: string): void {
        const source = Object.keys(lists).find(name => findItemIndex(lists[name], compId) !== -1);
        if (!source || source === targetZone || !lists[targetZone])
            return;
        lists[source].remove(findItemIndex(lists[source], compId));
        lists[targetZone].append({ compId, isPlaceholder: false });
        save();
    }

    function load(): void {
        const entries = BarWidgets.entriesOf(root.cfg);
        for (const name in lists)
            lists[name].clear();

        let activeCounts = {};
        const statusGroup = entries.find(entry => entry.id === "statusIcons");
        const statusEnabled = !statusGroup || statusGroup.enabled !== false;
        const statusZone = statusGroup?.zone || "right";

        for (let i = 0; i < entries.length; i++) {
            let entry = entries[i];
            if (entry.id === "spacer") continue;
            if (!BarWidgets.isKnown(entry.id) || TrayRegistry.keyOfRow(entry.id).length > 0) continue;

            activeCounts[entry.id] = (activeCounts[entry.id] || 0) + 1;

            if (entry.enabled) {
                let zone = entry.zone || "left";
                const iconId = BarWidgets.statusIconId(entry.id);
                const inPill = entry.inStatusPill === true || (iconId.length > 0 && entry.inStatusPill !== false && statusEnabled && zone === statusZone);
                if (zone === BarPlacements.trayZone)
                    trayModel.append({ compId: entry.id, isPlaceholder: false });
                else if (inPill && statusEnabled)
                    statusModel.append({ compId: entry.id, isPlaceholder: false });
                else if (["left", "middle", "right"].includes(zone))
                    lists[zone].append({ compId: entry.id, isPlaceholder: false });
            } else {
                libraryModel.append({ compId: entry.id, isPlaceholder: false });
            }
        }

        for (const icon of root.cfg.statusIcons.values ?? []) {
            const id = BarWidgets.statusIconPrefix + icon.id;
            if (activeCounts[id])
                continue;
            activeCounts[id] = 1;
            if (icon.enabled && statusEnabled)
                statusModel.append({ compId: id, isPlaceholder: false });
            else
                libraryModel.append({ compId: id, isPlaceholder: false });
        }

        for (const id of BarWidgets.ids) {
            if (!activeCounts[id]) {
                if (id === "pinnedTray") {
                    const trayEntry = entries.find(entry => entry.id === "tray");
                    const targetZone = trayEntry && trayEntry.enabled !== false ? (trayEntry.zone || "left") : "right";
                    const targetModel = getModel(targetZone);
                    const trayIdx = findItemIndex(targetModel, "tray");
                    if (trayIdx >= 0)
                        targetModel.insert(trayIdx + 1, { compId: id, isPlaceholder: false });
                    else
                        targetModel.append({ compId: id, isPlaceholder: false });
                } else {
                    libraryModel.append({ compId: id, isPlaceholder: false });
                }
            }
        }
    }

    function resetToDefaults(): void {
        BarPlacements.resetToDefaults(monitorTarget.targetScreen);
        load();
    }

    function save(): void {
        let newEntries = [];
        const current = BarWidgets.entriesOf(root.cfg);
        // Tray icon rows are owned by the Tray page: keep them untouched here.
        const trayOverrides = current.filter(entry => TrayRegistry.keyOfRow(entry.id).length > 0);
        let pushedTrayOverrides = false;

        const rows = model => {
            const ids = [];
            for (let i = 0; i < model.count; i++)
                if (!model.get(i).isPlaceholder)
                    ids.push(model.get(i).compId);
            return ids;
        };
        // The tray and the status pill bring along what they hold.
        const push = (id, enabled, zoneOf) => {
            if (id === "tray" && !pushedTrayOverrides) {
                newEntries.push(...trayOverrides);
                pushedTrayOverrides = true;
            }
            newEntries.push({ id, enabled, zone: zoneOf(id), inStatusPill: false });
            if (id === "statusIcons")
                for (const child of rows(statusModel))
                    newEntries.push({ id: child, enabled, zone: zoneOf(child), inStatusPill: true });
        };

        for (const zone of ["left", "middle", "right"])
            rows(lists[zone]).forEach(id => push(id, true, () => zone));
        for (const id of rows(trayModel))
            newEntries.push({ id, enabled: true, zone: BarPlacements.trayZone, inStatusPill: false });
        rows(libraryModel).forEach(id => push(id, false, BarPlacements.declaredZone));
        if (!pushedTrayOverrides)
            newEntries.push(...trayOverrides);

        const iconDisabled = {};
        for (const id of rows(libraryModel))
            iconDisabled[BarWidgets.statusIconId(id)] = true;
        root.saving = true;
        const values = root.cfg.statusIcons.values ?? [];
        for (let i = 0; i < values.length; i++) {
            const shouldEnable = !iconDisabled[values[i].id];
            if (values[i].enabled !== shouldEnable)
                root.cfg.statusIcons.at(i).enabled = shouldEnable;
        }

        BarPlacements.replaceAll(newEntries, monitorTarget.targetScreen);
        root.saving = false;
    }

    title: qsTr("Toggle & rearrange")
    isSubPage: true
    scrollable: true

    Component.onCompleted: load()

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.large

        MonitorTargetSelector {
            id: monitorTarget

            configNode: root.cfg
            onTargetScreenChanged: root.load()
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Tokens.spacing.large

            SequentialAnimation {
                id: librarySettleAnim

                PauseAnimation {
                    duration: Tokens.anim.durations.expressiveFastSpatial
                }

                ScriptAction {
                    script: {
                        root.libraryDropSettling = false;
                        root.libraryDropCompId = "";
                    }
                }
            }

            Connections {
                function onEntriesChanged(): void {
                    if (!root.saving && !root.isGlobalDragging)
                        root.load();
                }

                target: root.cfg
            }

            Connections {
                function onValuesChanged(): void {
                    if (!root.saving && !root.isGlobalDragging)
                        root.load();
                }

                target: root.cfg.statusIcons
            }

            ListModel { id: leftModel }
            ListModel { id: middleModel }
            ListModel { id: rightModel }
            ListModel { id: trayModel }
            ListModel { id: statusModel }
            ListModel { id: libraryModel }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 4
                Layout.minimumWidth: 0
                Layout.alignment: Qt.AlignTop
                spacing: Tokens.spacing.medium

                Text {
                    text: qsTr("Active components")
                    font: Tokens.font.title.small
                    color: Colours.palette.m3onSurface
                }

                Text {
                    text: qsTr("Drag to rearrange or disable")
                    font: Tokens.font.body.small
                    color: Colours.palette.m3onSurfaceVariant
                }

                BarZone {
                    id: leftZone

                    Layout.fillWidth: true
                    page: root
                    zone: "left"
                    title: qsTr("Left Zone")
                    model: leftModel
                }

                BarZone {
                    id: middleZone

                    Layout.fillWidth: true
                    page: root
                    zone: "middle"
                    title: qsTr("Middle Zone")
                    model: middleModel
                }

                BarZone {
                    id: rightZone

                    Layout.fillWidth: true
                    page: root
                    zone: "right"
                    title: qsTr("Right Zone")
                    model: rightModel
                }
            }

            LibraryPane {
                id: libraryPane

                Layout.fillWidth: true
                Layout.preferredWidth: 5
                Layout.minimumWidth: 0
                Layout.alignment: Qt.AlignTop
                libraryModel: libraryModel
                dragLayer: root.flickable.contentItem
                categoryOrder: root.categoryOrder
                categoryMetaFn: root.categoryMeta
                metaFn: root.metaFor
                isGlobalDragging: root.isGlobalDragging
                globalDragCompId: root.globalDragCompId
                globalDragSourceList: root.globalDragSourceList
                globalDragHoveredList: root.globalDragHoveredList
                globalDragY: root.globalDragStartY
                libraryDropSettling: root.libraryDropSettling
                libraryDropCompId: root.libraryDropCompId
                libraryDropY: root.libraryDropY
                activeRowWidth: leftZone.list.width
                onResetRequested: root.resetToDefaults()
                onMoveToZoneRequested: (compId, zone) => root.moveItemToZone(compId, zone)
                onDragStarted: compId => {
                    root.globalDragCompId = compId;
                    root.globalDragSourceList = "library";
                    root.globalDragHoveredList = "library";
                }
                onDragActivated: {
                    if (!root.isGlobalDragging)
                        root.isGlobalDragging = true;
                }
                onDragFinished: dragItem => root.finishDrag(dragItem)
                onDragCanceled: dragItem => root.endDrag(dragItem)
                onDropHovered: {
                    root.globalDragHoveredList = "library";
                    root.clearPlaceholders("library");
                }
            }
        }
    }
}
