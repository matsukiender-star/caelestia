import "LayoutEngine.js" as Engine
import "DesktopModel.js" as Model
import QtQuick
import Quickshell
import Caelestia.Config
import qs.services

// Dragging tiles and dropping things on the desktop: the image that follows the
// pointer, what a drop would do at each spot, and doing it.
Scope {
    id: root

    required property var session

    property var dragKeys: []
    property string dragGroup: ""
    property string dragAnchor: ""
    property point dragHotSpot
    property var dropCells: []
    property string mergeKey: ""
    // The drop plan the preview was last built for. Drag moves arrive for
    // every pointer motion, and rebuilding the preview re-lays out every tile
    // and recreates the drop cells, so it only happens when the plan changes.
    property string previewPlanKey: ""
    property bool dragImageReady: false
    property bool foreignDrag: false
    property string pendingDragKey: ""
    property string dragImageKey: ""
    property point pressPoint

    function prepareDragImage(key: string): void {
        root.dragImageReady = false;
        root.dragImageKey = key;
        root.pendingDragKey = "";
        let source = root.session.tiles[key];
        if (!root.session.isBigKey(key)) {
            root.session.dragPreview.key = key;
            root.session.dragPreview.count = Math.max(1, root.session.entriesFor(root.session.selectedKeys()).length);
            source = root.session.dragPreview;
        }
        if (!source) {
            root.dragImageKey = "";
            return;
        }
        source.grabToImage(result => {
            if (root.dragImageKey !== key)
                return;
            root.session.dragImageProbe.source = result.url;
            root.session.dragSource.Drag.imageSource = result.url;
            root.dragImageReady = true;
            if (root.pendingDragKey === key) {
                root.pendingDragKey = "";
                root.beginDrag(key);
            }
        });
    }

    function beginDrag(key: string): void {
        if (root.session.renameActive || root.session.isKeyLocked(key))
            return;
        if (!root.dragImageReady && root.dragImageKey === key) {
            root.pendingDragKey = key;
            return;
        }
        const keys = (root.session.isSelected(key) ? root.session.selectedKeys() : [key]).filter(k => !root.session.isKeyLocked(k));
        if (keys.length === 0)
            return;
        let hotSpot = root.pressPoint;
        if (root.session.isBigKey(key)) {
            const tile = root.session.tiles[key];
            if (tile && tile.card) {
                hotSpot = Qt.point(
                    root.pressPoint.x - tile.card.anchors.leftMargin,
                    root.pressPoint.y - tile.card.anchors.topMargin
                );
            }
        } else {
            hotSpot = Qt.point(root.session.dragPreview.width / 2, Tokens.padding.small + root.session.iconSize / 2);
        }
        root.startDrag(keys, key, root.session.openGroupId, hotSpot);
    }

    function beginMemberDrag(groupId: string, name: string, item: Item, x: real, y: real): void {
        if (root.session.renameActive)
            return;
        const key = DesktopLayout.fileKey(name);
        root.session.setSelection([]);
        root.dragImageReady = false;
        root.dragImageKey = key;
        item.grabToImage(result => {
            if (root.dragImageKey !== key)
                return;
            root.session.dragSource.Drag.imageSource = result.url;
            root.dragImageReady = true;
            root.startDrag([key], key, groupId, Qt.point(x, y));
        });
    }

    function beginFileDrag(urls: var, item: Item, x: real, y: real): void {
        if (root.session.renameActive || urls.length === 0)
            return;
        root.dragImageKey = "";
        item.grabToImage(result => {
            root.dragKeys = [];
            root.dragGroup = "";
            root.dragAnchor = "";
            root.session.dragSource.Drag.mimeData = { "text/uri-list": urls.join("\r\n") + "\r\n" };
            root.session.dragSource.Drag.imageSource = result.url;
            root.session.dragSource.Drag.hotSpot = Qt.point(x, y);
            root.session.dragSource.Drag.active = true;
        });
    }

    function startDrag(keys: var, anchor: string, fromGroup: string, hotSpot: point): void {
        const urls = root.session.entriesFor(keys).map(e => e.url);
        if (urls.length === 0 && !keys.some(root.session.isWidgetKey))
            return;
        root.dragKeys = keys;
        root.dragGroup = fromGroup;
        root.dragAnchor = anchor;
        root.dragHotSpot = hotSpot;
        // Widgets have nothing to hand to other apps; the private type keeps
        // the drag alive for moving them around the desktop.
        const mime = { "application/x-caelestia-desktop-items": keys.join("\n") };
        if (urls.length > 0)
            mime["text/uri-list"] = urls.join("\r\n") + "\r\n";
        root.session.dragSource.Drag.mimeData = mime;
        root.session.dragSource.Drag.hotSpot = hotSpot;
        DesktopDrag.start(keys, fromGroup, anchor, hotSpot, root.session.screenData.name);
        if (!root.dragImageReady || root.dragImageKey !== anchor)
            root.session.dragSource.Drag.imageSource = "";
        root.session.dragSource.Drag.active = true;
    }

    function endDrag(): void {
        root.session.dragSource.Drag.active = false;
        Qt.callLater(() => DesktopDrag.finish());
        root.dragKeys = [];
        root.dragGroup = "";
        root.dragAnchor = "";
        root.clearDropPreview();
    }

    function clearDropPreview(): void {
        root.previewPlanKey = "";
        root.session.previewPositions = null;
        root.dropCells = [];
        root.mergeKey = "";
    }

    function isInternal(drag: var): bool {
        if (drag.source === root.session.dragSource)
            return root.dragKeys.length > 0;
        return DesktopDrag.active && DesktopDrag.screen !== root.session.screenData.name;
    }

    function adoptForeignDrag(drag: var): void {
        if (drag.source === root.session.dragSource || !DesktopDrag.active || DesktopDrag.screen === root.session.screenData.name)
            return;
        root.dragKeys = DesktopDrag.keys;
        root.dragGroup = DesktopDrag.group;
        root.dragAnchor = DesktopDrag.anchor;
        root.dragHotSpot = DesktopDrag.hotSpot;
        root.foreignDrag = true;
    }

    function resetForeignDrag(): void {
        if (!root.foreignDrag)
            return;
        root.foreignDrag = false;
        root.dragKeys = [];
        root.dragGroup = "";
        root.dragAnchor = "";
    }

    // Only this screen's items and the dragged ones take part in a cross-screen
    // drop: the items left behind must not block the landing spot or be moved.
    function dropBase(keys: var): var {
        if (!root.foreignDrag)
            return root.session.contextPositionsTopLevel();
        const owned = {};
        for (const key in DesktopLayout.positions)
            owned[key] = root.session.belongsToThisScreen(DesktopLayout.positions[key]);
        return Engine.screenBase(DesktopLayout.positions, keys, owned);
    }

    function dropPlan(x: real, y: real, internal: bool): var {
        const gx = x - root.session.gridX;
        const gy = y - root.session.gridY;
        const cell = {
            col: Math.max(0, Math.min(root.session.cols - 1, Math.floor(gx / root.session.cellWidth))),
            row: Math.max(0, Math.min(root.session.rows - 1, Math.floor(gy / root.session.cellHeight)))
        };
        const moving = internal && root.dragGroup === "" ? root.dragKeys : [];
        const target = root.session.cellOccupant(cell.col, cell.row, moving);
        const place = moving.length > 0 && root.session.isBigKey(root.dragAnchor) ? {
            col: Math.max(0, Math.min(root.session.cols - 1, Math.round((gx - root.dragHotSpot.x) / root.session.cellWidth))),
            row: Math.max(0, Math.min(root.session.rows - 1, Math.round((gy - root.dragHotSpot.y) / root.session.cellHeight)))
        } : cell;
        const plan = { cell, place, target, mode: "place", dest: "" };
        if (target === "")
            return plan;
        const draggingFiles = !internal || root.dragKeys.every(k => root.session.isGroupKey(k) ? root.dragGroup === "" : root.session.entryOf(k)?.fileIsDir === false);

        if (root.session.isBigKey(target)) {
            if (root.session.isGroupKey(target)) {
                if (internal && root.dragGroup === root.session.nameOf(target))
                    plan.mode = "none";
                else if (internal && draggingFiles)
                    plan.mode = "join";
            } else if (root.session.widgetOf(target)?.type === "folder" && (!internal || root.dragKeys.every(k => !root.session.isWidgetKey(k)))) {
                plan.mode = "folder";
                plan.dest = root.session.widgetCatalog.configFor("folder", root.session.widgetOf(target).config).path ?? "";
            }
            return plan;
        }

        const tile = root.session.tiles[target];
        if (!tile || !tile.overIcon(gx - cell.col * root.session.cellWidth, gy - cell.row * root.session.cellHeight))
            return plan;
        const targetEntry = root.session.entryOf(target);
        if (targetEntry?.fileIsDir) {
            plan.mode = "folder";
            plan.dest = targetEntry.path;
        } else if (internal) {
            const targetIsDraggedGroup = root.session.isGroupKey(target) && root.dragGroup === root.session.nameOf(target);
            if (draggingFiles && !targetIsDraggedGroup && (root.session.isGroupKey(target) || targetEntry))
                plan.mode = root.session.isGroupKey(target) ? "join" : "merge";
        } else if (targetEntry?.isDesktopFile) {
            plan.mode = "openWith";
        }
        return plan;
    }

    function updateDropPreview(x: real, y: real, internal: bool): void {
        const plan = root.dropPlan(x, y, internal);
        const planKey = [internal, plan.mode, plan.target, plan.cell.col, plan.cell.row, plan.place.col, plan.place.row].join(",");
        if (planKey === root.previewPlanKey)
            return;
        root.previewPlanKey = planKey;
        root.mergeKey = plan.mode === "place" || plan.mode === "none" ? "" : plan.target;
        if (plan.mode !== "place") {
            root.session.previewPositions = null;
            root.dropCells = [];
            return;
        }
        if (!internal) {
            root.dropCells = [{ col: plan.cell.col, row: plan.cell.row, w: 1, h: 1 }];
            root.session.previewPositions = null;
            return;
        }
        let moving = root.dragKeys;
        let anchor = root.dragAnchor;
        if (root.dragGroup !== "") {
            moving = root.dragKeys.filter(k => !root.session.isGroupKey(k));
            anchor = moving.indexOf(root.dragAnchor) !== -1 ? root.dragAnchor : moving[0];
        }
        const base = root.dropBase(moving);
        if (root.dragGroup !== "")
            moving.forEach((k, i) => base[k] = { col: plan.cell.col, row: plan.cell.row + i });
        const next = Model.land({
            base: base,
            keys: moving,
            anchor: anchor,
            spanKey: root.dragAnchor,
            place: plan.place,
            autoArrange: DesktopLayout.autoArrange,
            cols: root.session.cols,
            rows: root.session.rows,
            spans: root.session.spans,
            locked: root.session.lockedKeys(),
            lockedPositions: root.session.contextPositionsTopLevel(),
            isWidgetKey: root.session.isWidgetKey
        });
        root.dropCells = moving.map(k => Object.assign({}, next[k], root.session.spanOf(k)));
        const shown = Object.assign({}, DesktopLayout.positions, next);
        for (const k of moving)
            if (DesktopLayout.positions[k])
                shown[k] = DesktopLayout.positions[k];
        root.session.previewPositions = shown;
    }

    function commitDrop(drop: var): void {
        root.adoptForeignDrag(drop);
        const internal = root.isInternal(drop);
        const plan = root.dropPlan(drop.x, drop.y, internal);
        root.clearDropPreview();

        if (!internal) {
            const urls = drop.urls.map(u => u.toString());
            drop.accept(Qt.CopyAction);
            if (urls.length === 0)
                return;
            if (plan.mode === "openWith") {
                root.session.entryOf(plan.target).launchWith(urls.map(u => u.startsWith("file://") ? decodeURIComponent(u.substring(7)) : u));
            } else {
                const dest = plan.mode === "folder" ? (plan.dest !== "" ? plan.dest : root.session.entryOf(plan.target)?.path ?? root.session.desktopDir) : root.session.desktopDir;
                DesktopLayout.openDropMenu(root.session.screenData.name, drop.x, drop.y, urls, dest, plan.mode === "folder" ? null : plan.cell);
            }
            return;
        }

        drop.accept(Qt.MoveAction);
        const keys = root.dragKeys;
        const fromGroup = root.dragGroup;
        const current = root.dropBase(keys);
        if (plan.mode === "none")
            return;
        if (plan.mode === "folder") {
            const copy = drop.proposedAction === Qt.CopyAction;
            if (plan.dest !== "")
                root.session.fileOps.transfer(root.session.entriesFor(keys).map(e => e.url), plan.dest, copy ? "copy" : "move", null);
            return;
        }
        if (plan.mode === "merge" || plan.mode === "join") {
            const into = plan.mode === "join" ? root.session.nameOf(plan.target) : "";
            const merging = plan.mode === "merge" ? [plan.target].concat(keys) : keys;
            root.session.groupActions.makeGroup(merging, DesktopLayout.positions[plan.target], into);
            return;
        }
        if (fromGroup !== "") {
            root.session.groupActions.removeFromGroup(fromGroup, keys.filter(k => !root.session.isGroupKey(k)).map(root.session.nameOf), plan.cell);
            return;
        }
        const landed = Model.land({
            base: current,
            keys: keys,
            anchor: root.dragAnchor || keys[0],
            spanKey: root.dragAnchor || keys[0],
            place: plan.place,
            autoArrange: DesktopLayout.autoArrange,
            cols: root.session.cols,
            rows: root.session.rows,
            spans: root.session.spans,
            locked: root.session.lockedKeys(),
            lockedPositions: root.session.contextPositionsTopLevel(),
            isWidgetKey: root.session.isWidgetKey
        });
        for (const k of keys) {
            if (landed[k])
                landed[k] = Object.assign({}, landed[k], { screen: root.session.screenData.name });
        }
        DesktopLayout.setPositions(Object.assign({}, DesktopLayout.positions, landed));
        if (DesktopLayout.sortKey !== "")
            DesktopLayout.setSortKey("");
    }

    Tokens.screen: root.session.screenData.name
}
