import "LayoutEngine.js" as Engine
import "DesktopModel.js" as Model
import QtQuick
import Quickshell
import qs.services

// Adding, copying, removing and resizing what takes more than one cell.
Scope {
    id: root

    required property var session

    property var previewSpans: null
    property var previewOrigin: null

    // Spans with one key changed, for resize previews and commits.
    function spansWith(key: string, w: int, h: int): var {
        const out = Object.assign({}, root.session.spans);
        if (w === 1 && h === 1 && root.session.isGroupKey(key))
            delete out[key];
        else
            out[key] = { w, h };
        return out;
    }

    function resizePlan(key: string, w: int, h: int, origin: var): var {
        return Model.resizePlan(root.session.contextPositionsTopLevel(), key, root.spansWith(key, w, h), origin, root.session.cols, root.session.modelSpec());
    }

    function previewResize(key: string, w: int, h: int, origin: var): void {
        if (root.session.isKeyLocked(key))
            return;
        if (!DesktopLayout.positions[key])
            return;
        const span = root.previewSpans?.[key];
        if (span && span.w === w && span.h === h) {
            const sameOrigin = origin === undefined || (root.previewOrigin !== null && root.previewOrigin.col === origin.col && root.previewOrigin.row === origin.row);
            if (sameOrigin)
                return;
        }
        const next = root.resizePlan(key, w, h, origin);
        root.previewSpans = root.spansWith(key, w, h);
        root.previewOrigin = origin ?? null;
        root.session.previewPositions = Object.assign({}, DesktopLayout.positions, next);
    }

    function endResizePreview(): void {
        root.previewSpans = null;
        root.previewOrigin = null;
        root.session.previewPositions = null;
    }

    function resizeItem(key: string, w: int, h: int, origin: var): void {
        root.endResizePreview();
        if (root.session.isKeyLocked(key))
            return;
        const pos = DesktopLayout.positions[key];
        if (!pos)
            return;
        const next = Object.assign({}, DesktopLayout.positions, root.resizePlan(key, w, h, origin));
        if (root.session.isGroupKey(key)) {
            const id = root.session.nameOf(key);
            const groups = Object.assign({}, DesktopLayout.groups);
            if (!groups[id])
                return;
            groups[id] = Object.assign({}, groups[id], { size: { w, h } });
            DesktopLayout.setGroups(groups);
        } else if (root.session.isWidgetKey(key)) {
            const id = root.session.nameOf(key);
            const widgets = Object.assign({}, DesktopLayout.widgets);
            if (!widgets[id])
                return;
            widgets[id] = Object.assign({}, widgets[id], { size: { w, h } });
            DesktopLayout.setWidgets(widgets);
        }
        DesktopLayout.setPositions(next);
        Qt.callLater(root.session.syncEntries);
    }

    function placeWidgets(specs: var, from: var): var {
        if (!specs || specs.length === 0)
            return [];
        const cells = Engine.placeSpecs(root.session.contextPositionsTopLevel(), from, specs, root.session.cols, root.session.rows, root.session.spans);
        const widgets = Object.assign({}, DesktopLayout.widgets);
        const positions = Object.assign({}, DesktopLayout.positions);
        const placed = {};
        const keys = [];
        for (let i = 0; i < specs.length; i++) {
            let id;
            do
                id = DesktopLayout.newGroupId();
            while (id in widgets);
            const key = DesktopLayout.widgetKey(id);
            widgets[id] = {
                type: specs[i].type,
                size: { w: cells[i].w, h: cells[i].h },
                config: Object.assign({}, specs[i].config ?? {})
            };
            placed[key] = { col: cells[i].col, row: cells[i].row, screen: root.session.screenData.name };
            positions[key] = placed[key];
            keys.push(key);
        }
        DesktopLayout.setWidgets(widgets);
        let next = positions;
        if (DesktopLayout.autoArrange) {
            next = root.session.arranged(Object.assign(root.session.contextPositionsTopLevel(), placed), []);
            for (const key in next)
                next[key] = Object.assign({}, next[key], { screen: root.session.screenData.name });
            next = Object.assign(positions, next);
        }
        DesktopLayout.setPositions(next);
        Qt.callLater(() => {
            root.session.syncEntries();
            root.session.setSelection(keys);
        });
        return keys;
    }

    function addWidget(type: string, cell: var): void {
        const info = root.session.widgetCatalog.infoForGrid(type, root.session.cols, root.session.rows);
        if (!info.type)
            return;
        root.placeWidgets([
            {
                type: type,
                w: info.size.w,
                h: info.size.h
            }
        ], cell);
    }

    function requestWidgetGallery(): void {
        DesktopLayout.addWidgetRequested(root.session.screenData.name, root.session.gridX + root.session.cols * root.session.cellWidth / 2, root.session.gridY + root.session.rows * root.session.cellHeight / 2);
    }

    function openWidgetSettings(key: string): void {
        if (!root.session.isWidgetKey(key))
            return;
        const tile = root.session.tiles[key];
        const rect = tile ? { x: root.session.gridX + tile.x, y: root.session.gridY + tile.y, width: tile.width, height: tile.height } : { x: root.session.gridX, y: root.session.gridY, width: 0, height: 0 };
        DesktopLayout.widgetSettingsRequested(root.session.screenData.name, rect, root.session.nameOf(key));
    }

    function removeWidgets(keys: var): void {
        const widgets = Object.assign({}, DesktopLayout.widgets);
        const positions = Object.assign({}, DesktopLayout.positions);
        let changed = false;
        for (const key of keys) {
            if (!root.session.isWidgetKey(key) || !widgets[root.session.nameOf(key)])
                continue;
            delete widgets[root.session.nameOf(key)];
            delete positions[key];
            changed = true;
        }
        if (!changed)
            return;
        DesktopLayout.setWidgets(widgets);
        DesktopLayout.setPositions(positions);
        Qt.callLater(root.session.syncEntries);
    }

    function copyWidgets(keys: var): void {
        const specs = [];
        for (const key of keys) {
            const widget = root.session.widgetOf(key);
            if (!widget)
                continue;
            specs.push({
                type: widget.type,
                size: { w: widget.size?.w ?? 1, h: widget.size?.h ?? 1 },
                config: Object.assign({}, widget.config ?? {})
            });
        }
        WidgetEditor.clipboard = specs;
    }

    function pasteWidgets(): void {
        const specs = WidgetEditor.clipboard;
        if (specs.length === 0)
            return;
        const anchor = root.session.selectedKeys().map(key => DesktopLayout.positions[key]).find(pos => !!pos);
        root.placeWidgets(specs, anchor ? { col: anchor.col + 1, row: anchor.row } : null);
    }
}
