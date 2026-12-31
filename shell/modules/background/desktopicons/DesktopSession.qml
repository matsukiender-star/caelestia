pragma ComponentBehavior: Bound

import "LayoutEngine.js" as Engine
import "DesktopModel.js" as Model
import "DesktopGroups.js" as Groups
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.Port
import Caelestia.Config
import qs.components
import qs.services
import qs.utils
import qs.modules.launcher.services

// Per-screen desktop session: the file registry, selection, groups, widgets,
// layout reconciliation, rename and file operations, previews and drop
// planning. DesktopIcons renders it; the tiles and the desktop menus call it.
Scope {
    id: root

    // The screen this session belongs to and the geometry the view lays out
    // with.
    required property ShellScreen screenData
    property Item viewItem: null
    property real gridX: 0
    property real gridY: 0
    property int cols: 1
    property int rows: 1
    property real cellWidth: 1
    property real cellHeight: 1
    property int iconSize: 64
    property bool gridReady: false
    // Read by the tiles through the controller.
    property Item glass: null
    property Item wallpaper: null
    property int glassRevision: 0
    property bool quickshellWallpaperActive: false
    property bool widgetsActive: false
    // The view's drag source and preview, the probe that decodes the grabbed
    // image, and the group popup the session opens.
    property var dragSource: null
    property var dragPreview: null
    property var dragImageProbe: null
    property var groupPopup: null
    readonly property point gridOrigin: Qt.point(gridX, gridY)

    readonly property var screenConfig: GlobalConfig.forScreen(root.screenData.name).background
    readonly property bool iconsEnabled: screenConfig.desktopIconsEnabled
    readonly property bool widgetEditMode: WidgetEditor.active
    readonly property bool materialYou: screenConfig.materialYouIconsEnabled
    readonly property bool vibrant: screenConfig.materialYouIconsVibrant
    readonly property real vibrancy: screenConfig.materialYouIconsVibrancy
    readonly property string desktopDir: Paths.home + "/Desktop"
    readonly property bool isPrimaryScreen: Screens.screens.length > 0 && Screens.screens[0].name === root.screenData.name
    readonly property bool folderReady: folderModel.status === FolderListModel.Ready

    property var files: ({})

    property var selection: ({})
    property string anchorKey: ""
    property string focusKey: ""
    property bool keyboardActive: false

    property var previewPositions: null
    property var fittedPositions: null

    property string openGroupId: ""
    property var tiles: ({})
    readonly property var cardTiles: Object.keys(tiles).filter(k => root.isBigKey(k)).map(k => tiles[k])
    // The two list projections the view repeats over. They are exposed as
    // properties because a child object's id cannot be read through the object
    // that owns it, and the view repeats these lists.
    readonly property var entriesModel: entriesModelStore
    readonly property var bigModel: bigModelStore

    property var pendingRenames: ({})
    property var pendingPlacements: ({})
    property point lastPointer: Qt.point(0, 0)
    property string pendingNewName: ""

    property Item renamingDelegate: null
    property bool noteFocused: false
    readonly property bool renameActive: root.renamingDelegate !== null
    readonly property bool hasSelection: Object.keys(selection).length > 0
    readonly property bool needsKeyboard: root.hasSelection || root.openGroupId !== "" || root.noteFocused
    readonly property var displayPositions: previewPositions ?? fittedPositions ?? DesktopLayout.positions
    readonly property var spans: {
        const out = {};
        for (const id in DesktopLayout.groups) {
            const s = DesktopLayout.groups[id].size;
            if (s && (s.w > 1 || s.h > 1))
                out[DesktopLayout.groupKey(id)] = s;
        }
        for (const id in DesktopLayout.widgets)
            out[DesktopLayout.widgetKey(id)] = DesktopLayout.widgets[id].size;
        return out;
    }
    readonly property var displaySpans: root.widgetActions.previewSpans ?? spans

    readonly property DesktopFileOps fileOps: DesktopFileOps {
        session: root
    }
    readonly property DesktopDragDrop drag: DesktopDragDrop {
        session: root
    }
    readonly property DesktopKeyboard keyboard: DesktopKeyboard {
        session: root
    }
    readonly property DesktopGroupActions groupActions: DesktopGroupActions {
        session: root
    }
    readonly property DesktopWidgetActions widgetActions: DesktopWidgetActions {
        session: root
    }
    readonly property WidgetCatalog widgetCatalog: WidgetCatalog {
        screenName: root.screenData.name
    }

    property string ctrlAdded: ""

    function isGroupKey(key: string): bool {
        return key.startsWith("g/");
    }

    function isWidgetKey(key: string): bool {
        return key.startsWith("w/");
    }

    function isBigKey(key: string): bool {
        return isWidgetKey(key) || (isGroupKey(key) && key in spans);
    }

    function belongsToThisScreen(pos: var): bool {
        return Engine.belongsToScreen(pos, root.screenData.name, root.isPrimaryScreen);
    }

    function spanOf(key: string): var {
        return spans[key] ?? { w: 1, h: 1 };
    }

    function widgetOf(key: string): var {
        return isWidgetKey(key) ? (DesktopLayout.widgets[nameOf(key)] ?? null) : null;
    }

    function nameOf(key: string): string {
        return key.substring(2);
    }

    function entryOf(key: string): var {
        return key.startsWith("f/") ? (files[nameOf(key)] ?? null) : null;
    }

    function groupOf(key: string): var {
        return isGroupKey(key) ? (DesktopLayout.groups[nameOf(key)] ?? null) : null;
    }

    function groupEntries(id: string): var {
        const g = DesktopLayout.groups[id];
        return g ? g.members.map(m => files[m]).filter(e => !!e) : [];
    }

    function groupContaining(name: string): string {
        for (const id in DesktopLayout.groups)
            if (DesktopLayout.groups[id].members.indexOf(name) !== -1)
                return id;
        return "";
    }

    function labelOf(key: string): string {
        if (isWidgetKey(key))
            return root.widgetCatalog.info(widgetOf(key)?.type ?? "").name;
        if (isGroupKey(key))
            return root.groupOf(key)?.name ?? "";
        return entryOf(key)?.displayName ?? nameOf(key);
    }

    function entriesFor(keys: var): var {
        const out = [];
        for (const key of keys) {
            if (isGroupKey(key))
                out.push(...groupEntries(nameOf(key)));
            else if (!isWidgetKey(key) && entryOf(key))
                out.push(entryOf(key));
        }
        return out;
    }

    function topLevelKeys(): var {
        const out = [];
        for (let i = 0; i < entriesModel.count; i++)
            out.push(entriesModel.get(i).key);
        for (let i = 0; i < bigModel.count; i++)
            out.push(bigModel.get(i).key);
        return out;
    }

    // The cells the keyboard and the context menu work on. A pending fit draws its own
    // grid, so callers that follow what is on screen pass it as the source.
    function contextPositions(source = null): var {
        if (root.openGroupId !== "")
            return groupPopup.memberPositions();
        const src = source ?? DesktopLayout.positions;
        const out = {};
        for (const key of root.topLevelKeys())
            if (src[key] && (root.iconsEnabled || isWidgetKey(key)))
                out[key] = src[key];
        return out;
    }

    function cellOccupant(col: int, row: int, exclude: var): string {
        return Engine.occupantAt(root.visiblePositionsTopLevel(), col, row, exclude, spans);
    }

    function registerFile(entry: var): void {
        const next = Object.assign({}, files);
        if (entry.registeredName !== "" && next[entry.registeredName] === entry)
            delete next[entry.registeredName];
        next[entry.fileName] = entry;
        entry.registeredName = entry.fileName;
        files = next;
        Qt.callLater(root.syncEntries);
    }

    function unregisterFile(entry: var): void {
        const name = entry.registeredName !== "" ? entry.registeredName : entry.fileName;
        if (files[name] !== entry)
            return;
        const next = Object.assign({}, files);
        delete next[name];
        files = next;
        Qt.callLater(root.syncEntries);
    }

    function modelSpec(): var {
        return {
            isWidgetKey: isWidgetKey,
            isGroupKey: isGroupKey,
            labelOf: labelOf,
            widgetOf: widgetOf,
            entryOf: entryOf,
            rows: rows,
            spans: spans,
            sortKey: DesktopLayout.sortKey,
            autoArrange: DesktopLayout.autoArrange,
            lockedKeys: lockedKeys()
        };
    }

    function arranged(positions: var, newKeys: var): var {
        return Model.arranged(positions, newKeys, modelSpec());
    }

    function samePositions(a: var, b: var): bool {
        return Model.samePositions(a, b);
    }

    function syncEntries(): void {
        if (!DesktopLayout.loaded || !root.gridReady)
            return;

        const result = Model.reconcile({
            files: files,
            folderReady: root.folderReady,
            iconsEnabled: root.iconsEnabled,
            isPrimaryScreen: root.isPrimaryScreen,
            screenName: root.screenData.name,
            groups: DesktopLayout.groups,
            widgets: DesktopLayout.widgets,
            positions: DesktopLayout.positions,
            renames: pendingRenames,
            placements: pendingPlacements,
            autoArrange: DesktopLayout.autoArrange,
            cols: cols,
            rows: rows,
            spans: spans,
            spec: modelSpec(),
            isBigKey: root.isBigKey
        });

        if (result.renamesChanged)
            pendingRenames = result.renames;
        for (const name of result.consumed)
            delete pendingPlacements[name];

        if (result.groupsChanged)
            DesktopLayout.setGroups(result.groups);
        const nextPositions = Model.applyScreen(DesktopLayout.positions, root.screenData.name, root.isPrimaryScreen, result.positions);
        if (!root.samePositions(nextPositions, DesktopLayout.positions))
            DesktopLayout.setPositions(nextPositions);

        root.mirror(entriesModel, result.entriesKeys);
        root.mirror(bigModel, result.bigKeys);

        if (root.openGroupId !== "" && !result.groups[root.openGroupId] && root.folderReady)
            root.groupActions.closeGroup();
        root.pruneSelection();
        if (root.pendingNewName !== "" && files[root.pendingNewName]) {
            if (root.iconsEnabled)
                Qt.callLater(root.renameNewItem);
            else
                root.pendingNewName = "";
        }
    }

    function renameNewItem(): void {
        const key = DesktopLayout.fileKey(root.pendingNewName);
        if (!tiles[key])
            return;
        root.pendingNewName = "";
        root.setSelection([key]);
        root.startRename(key);
    }

    function mirror(model: ListModel, keys: var): void {
        const want = {};
        for (const key of keys)
            want[key] = true;
        for (let i = model.count - 1; i >= 0; i--)
            if (!want[model.get(i).key])
                model.remove(i);
        const have = {};
        for (let i = 0; i < model.count; i++)
            have[model.get(i).key] = true;
        for (const key of keys)
            if (!have[key])
                model.append({ key });
    }

    function refit(): void {
        if (!DesktopLayout.loaded || !root.gridReady)
            return;
        const current = root.contextPositionsTopLevel();
        const next = DesktopLayout.autoArrange
            ? arranged(current, [])
            : Engine.fitIntoGrid(current, cols, rows, spans, lockedKeys());
        for (const k in next) {
            if (next[k])
                next[k] = Object.assign({}, next[k], { screen: root.screenData.name });
        }
        fittedPositions = root.samePositions(next, current) ? null : next;
    }

    function visiblePositionsTopLevel(): var {
        const src = fittedPositions ?? DesktopLayout.positions;
        const out = {};
        for (const key of root.topLevelKeys())
            if (src[key])
                out[key] = src[key];
        return out;
    }

    function contextPositionsTopLevel(): var {
        const out = {};
        for (const key of root.topLevelKeys())
            if (DesktopLayout.positions[key])
                out[key] = DesktopLayout.positions[key];
        return out;
    }

    function sortBy(key: string): void {
        DesktopLayout.setSortKey(key);
        const current = root.contextPositionsTopLevel();
        const next = arranged(current, []);
        for (const k in next) {
            if (next[k] && !isWidgetKey(k))
                next[k] = Object.assign({}, next[k], { screen: root.screenData.name });
        }
        DesktopLayout.setPositions(Object.assign({}, DesktopLayout.positions, next));
        if (!DesktopLayout.autoArrange)
            DesktopLayout.setSortKey("");
    }

    function setAutoArrange(on: bool): void {
        DesktopLayout.setAutoArrange(on);
    }

    function isSelected(key: string): bool {
        return selection[key] === true;
    }

    function selectedKeys(): var {
        return Object.keys(selection);
    }

    function setSelection(keys: var): void {
        const next = {};
        for (const k of keys)
            next[k] = true;
        selection = next;
    }

    function toggleSelected(key: string): void {
        const next = Object.assign({}, selection);
        if (next[key])
            delete next[key];
        else
            next[key] = true;
        selection = next;
    }

    function clearSelection(): void {
        if (Object.keys(selection).length > 0)
            selection = {};
    }

    function pruneSelection(): void {
        const valid = root.contextPositions();
        const keys = root.selectedKeys();
        const kept = keys.filter(k => k in valid);
        if (kept.length !== keys.length)
            root.setSelection(kept);
        if (root.focusKey !== "" && !(root.focusKey in valid))
            root.focusKey = "";
    }

    function rangeTo(key: string): var {
        if (root.openGroupId !== "")
            return groupPopup.range(root.anchorKey || key, key);
        return Engine.rangeBetween(root.contextPositions(fittedPositions), root.anchorKey || key, key, rows);
    }

    function grabKeyboard(): void {
        root.viewItem.forceActiveFocus();
        DesktopPort.monitors.setActiveOutputName(root.screenData.name);
    }

    function tilePressed(key: string, mouse: var): void {
        if (root.renameActive && root.renamingDelegate !== tiles[key])
            root.renamingDelegate.commitRename();
        root.grabKeyboard();
        root.keyboardActive = false;
        root.lastPointer = root.viewItem.mapFromItem(tiles[key], mouse.x, mouse.y);
        root.drag.pressPoint = Qt.point(mouse.x, mouse.y);
        const ctrl = mouse.modifiers & Qt.ControlModifier;
        const shift = mouse.modifiers & Qt.ShiftModifier;
        if (mouse.button === Qt.RightButton) {
            if (!root.isSelected(key)) {
                root.setSelection([key]);
                root.anchorKey = key;
            }
            root.focusKey = key;
            return;
        }
        if (shift) {
            const range = root.rangeTo(key);
            root.setSelection(ctrl ? root.selectedKeys().concat(range) : range);
        } else if (!ctrl && !root.isSelected(key)) {
            root.setSelection([key]);
            root.anchorKey = key;
        } else if (ctrl && !root.isSelected(key)) {
            // Ctrl+press adds right away so a Ctrl+drag carries the item;
            // Ctrl+click on a selected item removes it on release instead.
            root.toggleSelected(key);
            root.anchorKey = key;
            root.ctrlAdded = key;
        }
        root.focusKey = key;
        root.drag.prepareDragImage(key);
    }

    function tileClicked(key: string, mouse: var): void {
        const ctrl = mouse.modifiers & Qt.ControlModifier;
        const shift = mouse.modifiers & Qt.ShiftModifier;
        if (ctrl) {
            if (root.ctrlAdded !== key)
                root.toggleSelected(key);
            root.ctrlAdded = "";
            root.anchorKey = key;
            return;
        }
        root.ctrlAdded = "";
        if (shift)
            return;
        root.setSelection([key]);
        root.anchorKey = key;
        if (DesktopLayout.singleClick)
            root.openKeys([key]);
    }

    function tileDoubleClicked(key: string, mouse: var): void {
        if (DesktopLayout.singleClick || (mouse.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)))
            return;
        root.openKeys([key]);
    }

    function tileContextMenu(key: string, x: real, y: real): void {
        const p = root.viewItem.mapFromItem(tiles[key] ?? root.viewItem, x, y);
        DesktopLayout.openIconContextMenu(root.screenData.name, p.x, p.y, root.selectedKeys(), root.openGroupId);
    }

    function memberContextMenu(groupId: string, name: string, x: real, y: real): void {
        DesktopLayout.openIconContextMenu(root.screenData.name, x, y, [DesktopLayout.fileKey(name)], groupId);
    }

    function openKeys(keys: var): void {
        if (root.widgetEditMode)
            return;
        let launched = false;
        for (const key of keys) {
            if (isWidgetKey(key))
                continue;
            if (isGroupKey(key)) {
                if (keys.length === 1)
                    root.groupActions.openGroup(nameOf(key));
                continue;
            }
            const e = entryOf(key);
            if (e) {
                e.launch();
                launched = true;
            }
        }
        if (launched && root.openGroupId !== "")
            root.groupActions.closeGroup();
    }

    function isKeyLocked(key: string): bool {
        return isWidgetKey(key) && DesktopLayout.isWidgetLocked(nameOf(key));
    }

    function lockedKeys(): var {
        const out = [];
        for (const key of root.topLevelKeys()) {
            if (root.isKeyLocked(key))
                out.push(key);
        }
        return out;
    }

    function startRename(key: string): void {
        const tile = tiles[key];
        if (!tile)
            return;
        if (root.renameActive && root.renamingDelegate !== tile)
            root.renamingDelegate.commitRename();
        if (isWidgetKey(key))
            return;
        root.renamingDelegate = tile;
        if (isGroupKey(key)) {
            tile.startRename(labelOf(key), 0);
            return;
        }
        const e = entryOf(key);
        if (!e)
            return;
        // Otherwise preselect the base name so typing keeps the extension.
        const dot = e.fileName.lastIndexOf(".");
        tile.startRename(e.isDesktopFile ? e.displayName : e.fileName, !e.isDesktopFile && !e.fileIsDir && dot > 0 ? dot : 0);
    }

    function finishRename(tile: Item): void {
        if (root.renamingDelegate === tile)
            root.renamingDelegate = null;
    }

    function applyRename(key: string, text: string): void {
        if (isGroupKey(key)) {
            root.groupActions.renameGroup(nameOf(key), text);
            return;
        }
        const e = entryOf(key);
        const trimmed = text.trim();
        if (!e || trimmed.length === 0)
            return;
        if (e.isDesktopFile) {
            if (trimmed !== e.displayName) {
                if (CUtils.setDesktopEntryKey(e.path, e.desktopNameKey, trimmed))
                    e.reloadDesktopFile();
                else
                    Toaster.toast(qsTr("Rename failed"), qsTr("Could not save desktop entry"), "error", Toast.Error);
            }
            return;
        }
        if (trimmed === e.fileName || trimmed === "." || trimmed === ".." || trimmed.includes("/"))
            return;
        const name = e.fileName;
        const renames = Object.assign({}, pendingRenames);
        renames[name] = trimmed;
        pendingRenames = renames;
        root.fileOps.runFileOp(["kioclient", "move", e.url, "file://" + root.desktopDir + "/" + encodeURIComponent(trimmed)], qsTr("Rename failed"), exitCode => {
            if (exitCode === 0 || pendingRenames[name] !== trimmed)
                return;
            const next = Object.assign({}, pendingRenames);
            delete next[name];
            pendingRenames = next;
        });
    }

    function cellAt(x: real, y: real): var {
        return {
            col: Math.max(0, Math.min(cols - 1, Math.floor((x - gridX) / cellWidth))),
            row: Math.max(0, Math.min(rows - 1, Math.floor((y - gridY) / cellHeight)))
        };
    }

    onIconsEnabledChanged: {
        if (!root.iconsEnabled) {
            if (root.openGroupId !== "")
                root.groupActions.closeGroup();
            if (root.renameActive && !isWidgetKey(root.renamingDelegate.key))
                root.renamingDelegate.cancelRename();
            root.clearSelection();
        }
        Qt.callLater(root.syncEntries);
    }

    // The mode is a property, not a command aimed at this screen, so the settling
    // happens here: no group popup over the grid, no half-finished rename, and no
    // selection left over from before that a Delete would act on.
    onWidgetEditModeChanged: {
        if (root.widgetEditMode) {
            if (root.openGroupId !== "")
                root.groupActions.closeGroup();
            if (root.renameActive)
                root.renamingDelegate.commitRename();
            root.clearSelection();
        }
        root.widgetActions.endResizePreview();
        root.drag.clearDropPreview();
    }

    onColsChanged: {
        if (root.gridReady && root.isPrimaryScreen)
            DesktopLayout.seedDefaults(cols, rows, root.screenData.name);
        refitTimer.restart();
    }
    onRowsChanged: {
        if (root.gridReady && root.isPrimaryScreen)
            DesktopLayout.seedDefaults(cols, rows, root.screenData.name);
        refitTimer.restart();
    }
    onFolderReadyChanged: Qt.callLater(root.syncEntries)
    onGridReadyChanged: {
        if (root.gridReady && root.isPrimaryScreen)
            DesktopLayout.seedDefaults(cols, rows, root.screenData.name);
        Qt.callLater(root.syncEntries);
    }
    onTilesChanged: {
        if (root.pendingNewName !== "" && files[root.pendingNewName] && tiles[DesktopLayout.fileKey(root.pendingNewName)])
            Qt.callLater(root.renameNewItem);
    }

    Component.onCompleted: {
        DesktopLayout.registerController(root.screenData.name, root);
        if (root.gridReady && root.isPrimaryScreen)
            DesktopLayout.seedDefaults(cols, rows, root.screenData.name);
    }
    Component.onDestruction: DesktopLayout.unregisterController(root.screenData.name)

    Connections {
        function onLoadedChanged(): void {
            Qt.callLater(root.syncEntries);
        }

        function onGroupsChanged(): void {
            Qt.callLater(root.syncEntries);
        }

        function onPositionsChanged(): void {
            if (root.fittedPositions !== null)
                root.refit();
        }

        function onWidgetsChanged(): void {
            Qt.callLater(root.syncEntries);
            if (root.fittedPositions !== null)
                Qt.callLater(root.refit);
        }

        function onScreenAssignmentsChanged(): void {
            Qt.callLater(root.syncEntries);
        }

        function onAutoArrangeChanged(): void {
            if (DesktopLayout.autoArrange) {
                if (!DesktopLayout.loaded || !root.gridReady)
                    return;
                const current = root.contextPositionsTopLevel();
                const next = root.arranged(current, []);
                for (const k in next) {
                    if (next[k])
                        next[k] = Object.assign({}, next[k], { screen: root.screenData.name });
                }
                root.fittedPositions = null;
                if (!root.samePositions(next, current))
                    DesktopLayout.setPositions(Object.assign({}, DesktopLayout.positions, next));
            } else {
                root.refit();
            }
        }

        function onPasteRequested(screenName: string, x: real, y: real): void {
            if (screenName !== root.screenData.name)
                return;
            root.fileOps.paste(root.cellAt(x, y));
        }

        function onArrangeRequested(screenName: string, sortKey: string): void {
            if (screenName === root.screenData.name)
                root.sortBy(sortKey);
        }

        target: DesktopLayout
    }

    Timer {
        id: refitTimer

        interval: 300
        onTriggered: root.refit()
    }

    Instantiator {
        model: FolderListModel {
            id: folderModel

            folder: "file://" + root.desktopDir
            showDirsFirst: true
            nameFilters: ["*"]
        }
        delegate: FileEntry {}
        onObjectAdded: (index, object) => {
            root.registerFile(object);
            object.fileNameChanged.connect(() => root.registerFile(object));
        }
        onObjectRemoved: (index, object) => root.unregisterFile(object)
    }

    ListModel {
        id: entriesModelStore
    }

    ListModel {
        id: bigModelStore
    }
}
