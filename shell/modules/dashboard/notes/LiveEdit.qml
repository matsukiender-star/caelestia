pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import "livepreview.js" as LivePreview
import "markdown.js" as Markdown

// Edits markdown and shows it formatted at once. Every character of the source
// is there, so positions in the editor are positions in the note; the line with
// the cursor shows its markers, and the others draw them.
TextEdit {
    id: ed

    property string source
    property var noteId
    property color dimColour
    property color accentColour
    property color codeColour

    // Switches itself off if Qt's rich text doesn't round-trip the note exactly.
    property bool live: true

    property bool ready: false
    property bool busy: false
    property string current: ""
    property real lastEdit: 0
    property int lastPos: 0
    property var undoStack: []
    property var redoStack: []

    property var marks: []
    property int shownA: -1
    property int shownB: -1
    property var highlightWords: []
    readonly property var hits: {
        const out = [];
        const low = current.toLowerCase();
        for (const w of highlightWords) {
            let i = low.indexOf(w);
            while (i >= 0 && out.length < 200) {
                out.push({
                    s: i,
                    e: i + w.length
                });
                i = low.indexOf(w, i + w.length);
            }
        }
        return out;
    }
    property real listIndent: 20

    signal edited(string text)

    function hex(c) {
        if (!c)
            return "#808080";
        const p = v => Math.round(v * 255).toString(16).padStart(2, "0");
        return "#" + p(c.r) + p(c.g) + p(c.b);
    }

    function plain() {
        if (!live)
            return text;
        return getText(0, length).replace(/[\u2028\u2029]/g, "\n");
    }

    function render(src, from, to) {
        busy = true;
        const la = activeFocus ? LivePreview.lineAt(src, Math.min(from, to)) : -1;
        const lb = activeFocus ? LivePreview.lineAt(src, Math.max(from, to)) : -1;
        shownA = la;
        shownB = lb;
        marks = [];
        if (live) {
            const out = LivePreview.htmlFor(src, {
                dim: hex(dimColour),
                accent: hex(accentColour),
                codeBg: hex(codeColour),
                indent: listIndent
            }, la, lb);
            text = out.html;
            const back = plain();
            if (back !== src) {
                let at = 0;
                while (at < src.length && src[at] === back[at])
                    at++;
                console.warn(`NotesTab: styled editing switched off, rich text changed the note (first difference at ${at}, lengths ${src.length} vs ${back.length})`);
                live = false;
            } else {
                marks = out.marks;
            }
        }
        if (!live)
            text = src;
        const a = Math.min(from, length);
        const b = Math.min(to, length);
        if (a === b)
            cursorPosition = a;
        else
            select(a, b);
        busy = false;
    }

    function load(src) {
        if (!ready)
            return;
        current = src;
        undoStack = [];
        redoStack = [];
        lastEdit = 0;
        render(src, 0, 0);
        lastPos = 0;
    }

    function sync() {
        if (!ready || busy || inputMethodComposing)
            return;
        const src = plain();
        if (src === current)
            return;
        if (undoStack.length === 0 || Date.now() - lastEdit > 700) {
            undoStack.push({
                src: current,
                pos: lastPos
            });
            if (undoStack.length > 200)
                undoStack.shift();
        }
        redoStack = [];
        lastEdit = Date.now();
        current = src;
        edited(src);
        if (live)
            regen.restart();
        lastPos = cursorPosition;
    }

    // Restyles after typing. Runs just after the keystroke so Qt has finished with it.
    function regenerate() {
        if (!live || busy || inputMethodComposing)
            return;
        if (plain() !== current) {
            sync();
            return;
        }
        render(current, cursorPosition, cursorPosition);
        lastPos = cursorPosition;
    }

    function commit(r, keepFocus) {
        undoStack.push({
            src: current,
            pos: lastPos
        });
        if (undoStack.length > 200)
            undoStack.shift();
        redoStack = [];
        lastEdit = 0;
        current = r.src;
        edited(r.src);
        render(r.src, r.s, r.e);
        lastPos = r.e;
        if (!keepFocus)
            forceActiveFocus();
    }

    function restore(snap) {
        current = snap.src;
        edited(snap.src);
        render(snap.src, snap.pos, snap.pos);
        lastPos = snap.pos;
        lastEdit = 0;
    }

    function undoEdit() {
        if (undoStack.length === 0)
            return;
        const snap = undoStack.pop();
        redoStack.push({
            src: current,
            pos: cursorPosition
        });
        restore(snap);
    }

    function redoEdit() {
        if (redoStack.length === 0)
            return;
        const snap = redoStack.pop();
        undoStack.push({
            src: current,
            pos: cursorPosition
        });
        restore(snap);
    }

    function mdFormat(kind) {
        commit(Markdown.toggleInline(current, selectionStart, selectionEnd, kind));
    }

    function mdLines(kind) {
        commit(Markdown.toggleLines(current, selectionStart, selectionEnd, kind));
    }

    function mdHeading() {
        commit(Markdown.cycleHeading(current, selectionStart, selectionEnd));
    }

    function mdLink() {
        commit(Markdown.makeLink(current, selectionStart, selectionEnd));
    }

    function toggleTask(pos) {
        const ch = current[pos + 1];
        const src = current.slice(0, pos + 1) + (ch === " " ? "x" : " ") + current.slice(pos + 2);
        commit({
            src: src,
            s: selectionStart,
            e: selectionEnd
        }, true);
    }

    // Re-renders when the cursor moves to another line, so the old line goes back to
    // preview and the new one shows its markers. Skipped mid-selection so dragging and
    // shift-selecting aren't interrupted.
    function checkLines() {
        if (!ready || !live || busy || inputMethodComposing || selectionStart !== selectionEnd)
            return;
        if (plain() !== current)
            return;
        const l = activeFocus ? LivePreview.lineAt(current, cursorPosition) : -1;
        if (l === shownA && l === shownB)
            return;
        render(current, cursorPosition, cursorPosition);
        lastPos = cursorPosition;
    }

    textFormat: live ? TextEdit.RichText : TextEdit.PlainText

    onTextChanged: sync()
    onInputMethodComposingChanged: {
        if (!inputMethodComposing)
            sync();
    }
    onSourceChanged: {
        if (ready && source !== current)
            load(source);
    }
    onNoteIdChanged: load(source)
    onCursorPositionChanged: lineCheck.restart()
    onSelectionEndChanged: lineCheck.restart()
    onActiveFocusChanged: lineCheck.restart()

    Component.onCompleted: {
        ready = true;
        load(source);
    }

    Keys.onPressed: event => {
        if (!(event.modifiers & Qt.ControlModifier))
            return;
        if (event.key === Qt.Key_Z) {
            event.accepted = true;
            if (event.modifiers & Qt.ShiftModifier)
                redoEdit();
            else
                undoEdit();
        } else if (event.key === Qt.Key_Y) {
            event.accepted = true;
            redoEdit();
        } else if (event.key === Qt.Key_B) {
            event.accepted = true;
            mdFormat("bold");
        } else if (event.key === Qt.Key_I) {
            event.accepted = true;
            mdFormat("italic");
        }
    }

    Timer {
        id: regen

        interval: 0
        onTriggered: ed.regenerate()
    }

    Timer {
        id: lineCheck

        interval: 0
        onTriggered: ed.checkLines()
    }

    Repeater {
        model: ed.hits

        delegate: Rectangle {
            required property var modelData

            readonly property rect a: {
                ed.width;
                ed.contentHeight;
                ed.marks;
                return ed.positionToRectangle(modelData.s);
            }
            readonly property rect b: {
                ed.width;
                ed.contentHeight;
                ed.marks;
                return ed.positionToRectangle(modelData.e);
            }

            visible: a.y === b.y && b.x > a.x
            x: a.x
            y: a.y
            width: b.x - a.x
            height: a.height
            radius: 3
            color: Qt.alpha(ed.accentColour, 0.28)
        }
    }

    Repeater {
        model: ed.marks

        delegate: Item {
            id: mk

            required property var modelData

            readonly property string kind: modelData.kind
            readonly property int span: kind === "todo" || kind === "done" ? 3 : 0
            readonly property rect r: {
                ed.width;
                ed.contentHeight;
                return ed.positionToRectangle(modelData.pos);
            }
            readonly property rect rSpan: {
                ed.width;
                ed.contentHeight;
                return ed.positionToRectangle(modelData.pos + span);
            }
            readonly property rect rEnd: {
                ed.width;
                ed.contentHeight;
                return ed.positionToRectangle(modelData.end);
            }

            x: kind === "rule" ? 0 : kind === "bullet" ? r.x - ed.listIndent : r.x
            y: r.y
            width: kind === "rule" ? ed.width : kind === "quote" ? 3 : kind === "bullet" ? ed.listIndent : Math.max(rSpan.x - r.x, r.height)
            height: kind === "quote" ? rEnd.y + rEnd.height - r.y : r.height

            Rectangle {
                visible: mk.kind === "bullet"
                anchors.centerIn: parent
                width: 6
                height: 6
                radius: 3
                color: ed.accentColour
            }

            Rectangle {
                visible: mk.kind === "quote"
                anchors.fill: parent
                radius: Tokens.rounding.full
                color: ed.dimColour
            }

            Rectangle {
                visible: mk.kind === "rule"
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 1
                color: ed.dimColour
            }

            MaterialIcon {
                visible: mk.kind === "todo" || mk.kind === "done"
                anchors.centerIn: parent
                text: mk.kind === "done" ? "check_box" : "check_box_outline_blank"
                fill: mk.kind === "done" ? 1 : 0
                color: ed.accentColour
                fontStyle: Tokens.font.icon.small

                CustomMouseArea {
                    anchors.fill: parent
                    anchors.margins: -Tokens.padding.extraSmall
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ed.toggleTask(mk.modelData.pos)
                }
            }
        }
    }
}
