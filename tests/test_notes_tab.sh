#!/usr/bin/env bash

set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DASHBOARD="$REPO_ROOT/shell/modules/dashboard/Content.qml"
EXPORT="$REPO_ROOT/shell/scripts/export_config.py"

NOTES="$REPO_ROOT/shell/modules/dashboard/notes"
STORE="$(cat "$NOTES/NoteStore.qml")"

# The logic that does not need Qt lives in .pragma library files, run here by node.
check_notes_js() {
    local message="$1" script="$2" out
    command -v node >/dev/null 2>&1 || { skip_test "node is not installed"; return 0; }
    out="$(NOTES="$NOTES" node -e '
const fs = require("fs");
const assert = require("assert");
function load(file) {
    const src = fs.readFileSync(process.env.NOTES + "/" + file, "utf8").replace(/^\.pragma library$/m, "");
    const names = [...src.matchAll(/^(?:function|var) (\w+)/gm)].map(m => m[1]);
    return new Function(src + "\nreturn {" + names.join(",") + "};")();
}
const Files = load("notefiles.js");
const Text = load("notetext.js");
const Markdown = load("markdown.js");
const Preview = load("livepreview.js");
'"$script"'
console.log("ok");' 2>&1)"
    [[ "$out" == "ok" ]] || fail_with_output "$message" "$out"
}

test_a_note_is_one_markdown_file_in_the_state_directory() {
    assert_contains "$STORE" 'readonly property string notesDir: `${root.stateDir}/notes`' "notes live under the shell's state directory"
    assert_contains "$STORE" 'readonly property string legacyFile: `${root.stateDir}/notes_tab.json`' "the old JSON store is still found"
    assert_contains "$STORE" '`${root.legacyFile}.bak`' "and is kept as a backup once converted"
}

test_a_folder_of_notes_is_read_back_as_written() {
    command -v node >/dev/null 2>&1 || { skip_test "node is not installed"; return 0; }
    local dir script out
    dir="$(mktemp -d)"
    printf -- '---\ntitle: "Una: nota"\npinned: true\ncolour: primary\ntags: x\n---\nhola\n' >"$dir/a.md"
    printf '# Sin cabecera\ntexto' >"$dir/b.md"
    echo no >"$dir/c.txt"
    script="$(NOTES="$NOTES" node -e 'const s = require("fs").readFileSync(process.env.NOTES + "/notefiles.js", "utf8").replace(/^\.pragma library$/m, ""); console.log(new Function(s + ";return dumpScript")())')"
    sh -c "$script" sh "$dir" "$dir/none.json" >"$dir/dump"
    out="$(NOTES="$NOTES" DUMP="$dir/dump" node -e '
const fs = require("fs"), assert = require("assert");
const s = fs.readFileSync(process.env.NOTES + "/notefiles.js", "utf8").replace(/^\.pragma library$/m, "");
const F = new Function(s + ";return { parseDump, parseNote, serialise }")();
const { notes, legacy } = F.parseDump(fs.readFileSync(process.env.DUMP, "utf8"));
assert.strictEqual(legacy, false);
assert.strictEqual(notes.length, 2);
const a = notes.find(n => n.id === "a"), b = notes.find(n => n.id === "b");
assert.deepStrictEqual([a.title, a.pinned, a.colour, a.body, a.extra], ["Una: nota", true, "primary", "hola\n", ["tags: x"]]);
assert.strictEqual(b.title, "Sin cabecera");
const again = F.parseNote("a.md", 0, F.serialise(a));
assert.deepStrictEqual(again, a, "keys we do not use are written back untouched");
console.log("ok");' 2>&1)"
    rm -rf "$dir"
    [[ "$out" == "ok" ]] || fail_with_output "notes should survive the trip through their files" "$out"
}

test_the_old_json_store_is_converted_rather_than_dropped() {
    check_notes_js "a v1 store should become markdown notes" '
const old = JSON.stringify([{ id: 5, title: "T", items: [{ checked: true, text: "a" }, { text: "b" }], imagePath: "/i.png", caption: "c" }]);
const { notes, legacy } = Files.parseDump("\x1d" + old);
assert.strictEqual(legacy, true);
assert.strictEqual(notes[0].body, "- [x] a\n- [ ] b\n![c](/i.png)");
assert.strictEqual(notes[0].id, "5");
assert.deepStrictEqual(Files.parseDump("\x1dbroken").notes, []);
assert.strictEqual(Files.parseNote("n.md", 1, "---\ncolour: pink\n---\n").colour, "", "only a known role is taken as the colour");
'
}

test_pinned_notes_float_and_the_search_needs_every_word() {
    check_notes_js "searching should narrow and pins should float" '
const notes = [{ title: "Pan", body: "harina" }, { title: "Lista", body: "pan y **leche**", pinned: true }];
assert.deepStrictEqual(Text.matching(notes, []), [1, 0]);
assert.deepStrictEqual(Text.matching(notes, Text.words(" PAN leche ")), [1]);
assert.strictEqual(Text.snippet("# A\n- [ ] **b** [c](d)"), "A b c");
assert.strictEqual(Text.mark("a<b pan", ["pan"]), "a&lt;b <b><u>pan</u></b>");
assert.strictEqual(Text.wordCount(" uno  dos "), 2);
'
}

test_the_format_buttons_edit_markdown() {
    check_notes_js "formatting should toggle and keep the selection" '
const bold = Markdown.toggleInline("un dia", 3, 6, "bold");
assert.deepStrictEqual(bold, { src: "un **dia**", s: 5, e: 8 });
assert.strictEqual(Markdown.toggleInline(bold.src, bold.s, bold.e, "bold").src, "un dia");
assert.strictEqual(Markdown.toggleLines("a\nb", 0, 3, "numbered").src, "1. a\n2. b");
assert.strictEqual(Markdown.toggleLines("- a", 0, 0, "task").src, "- [ ] a");
assert.strictEqual(Markdown.cycleHeading("### a", 0, 0).src, "a");
assert.strictEqual(Markdown.makeLink("web", 0, 3).src, "[web](url)");
'
}

test_the_preview_keeps_every_character() {
    check_notes_js "the rich text should hold the source, with markers drawn over it" '
const col = { dim: "#1", accent: "#2", codeBg: "#3", indent: 20 };
const src = "# T\n- [x] hecho\n- punto\n> cita\n---\n```\n**no**\n```\n**si** <b>";
const out = Preview.htmlFor(src, col, -1, -1);
const text = out.html.replace(/^.*<body>|<\/body>.*$/g, "").split("</p>").slice(0, -1).map(p => p.replace(/<[^>]+>/g, "").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&amp;/g, "&")).join("\n");
assert.strictEqual(text, src);
assert.deepStrictEqual(out.marks.map(m => m.kind), ["done", "bullet", "quote", "rule"]);
assert.strictEqual(src[out.marks[0].pos], "[", "the checkbox is drawn over its brackets");
assert.deepStrictEqual(Preview.htmlFor("- a", col, 0, 0).marks, [], "the line with the cursor shows its source");
'
}

test_a_deleted_note_waits_before_its_file_goes() {
    assert_contains "$STORE" 'interval: 5000' "the undo window is five seconds"
    assert_contains "$STORE" 'Quickshell.execDetached(["rm", "-f", root.notePath(root.pendingDelete.note.id)]);' "the file is only removed after the window"
}

test_the_notes_tab_is_still_the_one_the_dashboard_opens() {
    assert_contains "$(cat "$DASHBOARD")" 'NotesTab {}' "the dashboard still builds the notes tab"
    assert_contains "$(cat "$DASHBOARD")" 'enabled: Config.dashboard.showNotes' "the tab is still gated on its setting"
}

test_the_old_bar_notes_are_retired() {
    assert_file_missing "$REPO_ROOT/shell/modules/bar/popouts/Notes.qml" "the bar's notes popout is gone"
    assert_file_missing "$REPO_ROOT/shell/modules/bar/components/Notes.qml" "and so is the widget that opened it"
    assert_not_contains "$(cat "$REPO_ROOT/shell/modules/bar/popouts/Content.qml")" 'name: "notes"' "the popout is no longer registered"
    assert_not_contains "$(cat "$REPO_ROOT/shell/modules/bar/BarWidgets.qml")" '{ id: "notes", zone: "right" }' "the widget is no longer offered"
    assert_not_contains "$(cat "$REPO_ROOT/shell/modules/bar/components/BarWidgetDelegate.qml")" 'roleValue: "notes"' "nothing draws it"
}

test_the_config_export_carries_the_markdown_notes() {
    assert_contains "$(cat "$EXPORT")" 'def load_notes(state_dir):' "the export reads the notes folder"
    assert_contains "$(cat "$EXPORT")" 'out["notes"] = load_notes(state_dir)' "and puts them in the export"
    assert_not_contains "$(cat "$EXPORT")" 'notes_tab.json' "the old JSON store is no longer what gets exported"
}

run_tests
