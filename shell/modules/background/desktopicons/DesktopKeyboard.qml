import "LayoutEngine.js" as Engine
import QtQuick
import Quickshell
import qs.services

// The desktop's keys: moving the focus, the shortcuts and finding a name by typing.
Scope {
    id: root

    required property var session

    property string typeAhead: ""

    function editModeKey(event: var, ctrl: bool): bool {
        if (!root.session.widgetEditMode)
            return false;
        if (event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace) {
            root.session.widgetActions.removeWidgets(root.session.selectedKeys().filter(root.session.isWidgetKey));
        } else if (event.key === Qt.Key_Escape) {
            if (root.session.openGroupId !== "")
                root.session.groupActions.closeGroup();
            else
                WidgetEditor.close();
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            const picked = root.session.selectedKeys().filter(root.session.isWidgetKey);
            if (picked.length === 1)
                root.session.widgetActions.openWidgetSettings(picked[0]);
            else
                return false;
        } else if (ctrl && event.key === Qt.Key_A) {
            root.session.setSelection(Engine.orderedKeys(root.session.contextPositions(), root.session.rows).filter(root.session.isWidgetKey));
        } else if (ctrl && event.key === Qt.Key_C) {
            root.session.widgetActions.copyWidgets(root.session.selectedKeys());
        } else if (ctrl && event.key === Qt.Key_V) {
            root.session.widgetActions.pasteWidgets();
        } else {
            return false;
        }
        return true;
    }

    function focusOn(key: string, extend: bool): void {
        if (key === "")
            return;
        root.session.keyboardActive = true;
        root.session.focusKey = key;
        if (extend) {
            root.session.setSelection(root.session.rangeTo(key));
        } else {
            root.session.setSelection([key]);
            root.session.anchorKey = key;
        }
    }

    function handleKey(event: var): void {
        const ctrl = event.modifiers & Qt.ControlModifier;
        const shift = event.modifiers & Qt.ShiftModifier;
        const positions = root.session.contextPositions(root.session.fittedPositions);
        const order = root.session.openGroupId !== "" ? root.session.groupPopup.order() : Engine.orderedKeys(positions, root.session.rows);
        const current = root.session.focusKey !== "" && root.session.focusKey in positions ? root.session.focusKey : "";
        const dirs = {
            [Qt.Key_Left]: "left",
            [Qt.Key_Right]: "right",
            [Qt.Key_Up]: "up",
            [Qt.Key_Down]: "down"
        };
        event.accepted = true;

        if (root.editModeKey(event, ctrl))
            return;

        if (event.key in dirs) {
            if (current === "")
                root.focusOn(order[0] ?? "", false);
            else
                root.focusOn(Engine.navigate(positions, current, dirs[event.key], root.session.openGroupId !== "" ? null : root.session.spans) ?? current, shift);
        } else if (event.key === Qt.Key_Home) {
            root.focusOn(order[0] ?? "", shift);
        } else if (event.key === Qt.Key_End) {
            root.focusOn(order[order.length - 1] ?? "", shift);
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.session.openKeys(root.session.selectedKeys());
        } else if (event.key === Qt.Key_F2) {
            const keys = root.session.selectedKeys();
            if (keys.length === 1)
                root.session.startRename(keys[0]);
        } else if (event.key === Qt.Key_Delete) {
            const keys = root.session.selectedKeys();
            root.session.fileOps.trashKeys(keys);
            root.session.widgetActions.removeWidgets(keys.filter(k => root.session.isWidgetKey(k) && !(root.session.widgetOf(k)?.type === "note" && (root.session.widgetOf(k)?.config.text ?? "").length > 0)));
        } else if (event.key === Qt.Key_Escape) {
            if (root.session.openGroupId !== "")
                root.session.groupActions.closeGroup();
            else
                root.session.clearSelection();
        } else if (ctrl && event.key === Qt.Key_A) {
            root.session.setSelection(order);
        } else if (ctrl && event.key === Qt.Key_C) {
            root.session.fileOps.copyKeys(root.session.selectedKeys(), false);
        } else if (ctrl && event.key === Qt.Key_X) {
            root.session.fileOps.copyKeys(root.session.selectedKeys(), true);
        } else if (ctrl && event.key === Qt.Key_V) {
            root.session.fileOps.paste(null);
        } else if (ctrl && event.key === Qt.Key_G) {
            if (shift)
                root.session.selectedKeys().filter(root.session.isGroupKey).forEach(k => root.session.groupActions.ungroup(root.session.nameOf(k)));
            else
                root.session.groupActions.groupSelection();
        } else if (ctrl && (event.key === Qt.Key_Plus || event.key === Qt.Key_Equal)) {
            DesktopLayout.stepIconSize(1);
        } else if (ctrl && event.key === Qt.Key_Minus) {
            DesktopLayout.stepIconSize(-1);
        } else if (event.key === Qt.Key_Menu || (shift && event.key === Qt.Key_F10)) {
            const key = current || root.session.selectedKeys()[0];
            if (key && root.session.tiles[key]) {
                if (!root.session.isSelected(key))
                    root.focusOn(key, false);
                root.session.tileContextMenu(key, root.session.tiles[key].width / 2, root.session.tiles[key].height / 2);
            }
        } else if (!ctrl && event.text.length === 1 && event.text.trim().length === 1) {
            root.typeAhead += event.text.toLowerCase();
            typeAheadTimer.restart();
            const start = Math.max(0, order.indexOf(current));
            const rotated = order.slice(start + (root.typeAhead.length === 1 ? 1 : 0)).concat(order.slice(0, start + (root.typeAhead.length === 1 ? 1 : 0)));
            const hit = rotated.find(k => root.session.labelOf(k).toLowerCase().startsWith(root.typeAhead));
            if (hit)
                root.focusOn(hit, false);
        } else {
            event.accepted = false;
        }
    }

    Timer {
        id: typeAheadTimer

        interval: 900
        onTriggered: root.typeAhead = ""
    }
}
