import "LayoutEngine.js" as Engine
import "DesktopGroups.js" as Groups
import QtQuick
import Quickshell
import qs.services
import qs.modules.launcher.services

// Making, opening, filling and dissolving groups of icons.
Scope {
    id: root

    required property var session

    function openGroup(id: string): void {
        if (!DesktopLayout.groups[id])
            return;
        const tile = root.session.tiles[DesktopLayout.groupKey(id)];
        root.session.groupPopup.anchorRect = tile ? tile.mapToItem(root.session.viewItem, 0, 0, tile.width, tile.height) : Qt.rect(root.session.viewItem.width / 2, root.session.viewItem.height / 2, 0, 0);
        root.session.openGroupId = id;
        root.session.selection = {};
        root.session.focusKey = "";
        root.session.anchorKey = "";
    }

    function closeGroup(): void {
        if (root.session.openGroupId === "")
            return;
        if (root.session.renameActive)
            root.session.renamingDelegate.commitRename();
        const key = DesktopLayout.groupKey(root.session.openGroupId);
        root.session.openGroupId = "";
        root.session.setSelection(DesktopLayout.groups[root.session.nameOf(key)] ? [key] : []);
        root.session.focusKey = root.session.isSelected(key) ? key : "";
        root.session.anchorKey = root.session.focusKey;
    }

    function defaultGroupName(entries: var): string {
        let common = "";
        for (const e of entries) {
            const cat = e.isDesktopFile ? Categories.categoryForApp({ categories: e.categories }) : "other";
            if (cat === "other" || (common !== "" && cat !== common))
                return qsTr("Group");
            common = cat;
        }
        return Categories.definitions.find(d => d.id === common)?.name ?? qsTr("Group");
    }

    function groupable(keys: var): bool {
        if (keys.length < 2)
            return false;
        for (const key of keys)
            if (!root.session.isGroupKey(key) && root.session.entryOf(key)?.fileIsDir !== false)
                return false;
        return true;
    }

    function makeGroup(keys: var, cell: var, intoGroup: string): void {
        const result = Groups.merge({
            groups: DesktopLayout.groups,
            positions: DesktopLayout.positions,
            keys: keys,
            cell: cell,
            intoGroup: intoGroup,
            screenName: root.session.screenData.name,
            newId: () => DesktopLayout.newGroupId(),
            defaultName: names => root.defaultGroupName(names.map(n => root.session.files[n]).filter(e => !!e))
        });
        DesktopLayout.setGroups(result.groups);
        DesktopLayout.setPositions(result.positions);
        root.session.setSelection([result.key]);
        root.session.focusKey = result.key;
        root.session.anchorKey = result.key;
        Qt.callLater(root.session.syncEntries);
    }

    function groupSelection(): void {
        const keys = root.session.selectedKeys();
        if (root.session.openGroupId !== "" || !root.groupable(keys))
            return;
        const first = Engine.orderedKeys(root.session.contextPositions(), root.session.rows).find(k => keys.indexOf(k) !== -1);
        root.makeGroup(keys, DesktopLayout.positions[first], "");
    }

    function ungroup(id: string): void {
        const result = Groups.dissolve({
            groups: DesktopLayout.groups,
            positions: DesktopLayout.positions,
            id: id,
            cols: root.session.cols,
            rows: root.session.rows,
            spans: root.session.spans,
            screenName: root.session.screenData.name,
            isPrimaryScreen: root.session.isPrimaryScreen
        });
        if (!result)
            return;
        if (root.session.openGroupId === id)
            root.session.openGroupId = "";
        DesktopLayout.setGroups(result.groups);
        DesktopLayout.setPositions(DesktopLayout.autoArrange ? Object.assign(result.positions, root.session.arranged(root.session.contextPositionsTopLevel(), [])) : result.positions);
        Qt.callLater(() => {
            root.session.syncEntries();
            root.session.setSelection(result.keys);
        });
    }

    function removeFromGroup(id: string, names: var, cell: var): void {
        const result = Groups.eject({
            groups: DesktopLayout.groups,
            positions: DesktopLayout.positions,
            id: id,
            names: names,
            cell: cell,
            cols: root.session.cols,
            rows: root.session.rows,
            spans: root.session.spans,
            screenName: root.session.screenData.name,
            isPrimaryScreen: root.session.isPrimaryScreen
        });
        if (!result)
            return;
        if (result.dissolved && root.session.openGroupId === id)
            root.session.openGroupId = "";
        DesktopLayout.setGroups(result.groups);
        DesktopLayout.setPositions(DesktopLayout.autoArrange ? Object.assign(result.positions, root.session.arranged(root.session.contextPositionsTopLevel(), [])) : result.positions);
        Qt.callLater(root.session.syncEntries);
    }

    function renameGroup(id: string, name: string): void {
        const groups = Groups.rename(DesktopLayout.groups, id, name);
        if (groups)
            DesktopLayout.setGroups(groups);
    }

    function reorderGroup(id: string, names: var, index: int): void {
        const groups = Groups.reorder(DesktopLayout.groups, id, names, index);
        if (groups)
            DesktopLayout.setGroups(groups);
    }
}
