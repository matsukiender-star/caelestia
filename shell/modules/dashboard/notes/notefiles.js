.pragma library

// A note as the file it is kept in: markdown with its title, dates, pin and
// colour in a YAML header. No QML types here, so this can be tested on its own.

// The palette roles a note can take, "" being none.
var colours = ["", "primary", "secondary", "tertiary", "error"];

// Prints every note as <RS>name<US>mtime<US>contents. With no notes but a v1
// notes_tab.json present, prints <GS> and the JSON instead so it can be migrated.
var dumpScript = 'mkdir -p "$1" || exit 1\n'
    + 'n=0\n'
    + 'for f in "$1"/*.md; do\n'
    + '  [ -f "$f" ] || continue\n'
    + '  n=1\n'
    + '  printf "\\036%s\\037%s\\037" "${f##*/}" "$(stat -c %Y "$f")"\n'
    + '  cat "$f"\n'
    + 'done\n'
    + 'if [ "$n" = 0 ] && [ -f "$2" ]; then printf "\\035"; cat "$2"; fi\n';

function newNote(id, title, body, created, updated) {
    return {
        id: id,
        title: title,
        body: body,
        created: created,
        updated: updated,
        pinned: false,
        colour: "",
        extra: []
    };
}

function unquote(v) {
    v = v.trim();
    if (v.startsWith('"')) {
        try {
            return JSON.parse(v);
        } catch (e) {
            return v.slice(1, -1);
        }
    }
    if (v.length >= 2 && v.startsWith("'") && v.endsWith("'"))
        return v.slice(1, -1).replace(/''/g, "'");
    return v;
}

function parseNote(name, mtime, raw) {
    const text = raw.replace(/\r\n/g, "\n");
    const id = name.replace(/\.md$/, "");
    const extra = [];
    let body = text;
    let title = "";
    let hasTitle = false;
    let created = 0;
    let updated = 0;
    let pinned = false;
    let colour = "";

    const m = /^---\n([\s\S]*?)\n---(?:\n|$)/.exec(text);
    if (m) {
        body = text.slice(m[0].length);
        for (const line of m[1].split("\n")) {
            const kv = /^(\w+):\s*(.*)$/.exec(line);
            if (kv && kv[1] === "title") {
                title = unquote(kv[2]);
                hasTitle = true;
            } else if (kv && kv[1] === "created") {
                created = Date.parse(unquote(kv[2])) || 0;
            } else if (kv && kv[1] === "updated") {
                updated = Date.parse(unquote(kv[2])) || 0;
            } else if (kv && kv[1] === "pinned") {
                pinned = /^true$/i.test(unquote(kv[2]));
            } else if (kv && kv[1] === "colour") {
                colour = colours.includes(unquote(kv[2])) ? unquote(kv[2]) : "";
            } else {
                extra.push(line);
            }
        }
    }

    if (!hasTitle) {
        const h = /^#{1,6}\s+(.+)$/m.exec(body);
        title = h ? h[1].trim() : id;
    }
    if (!updated)
        updated = mtime || Date.now();
    if (!created)
        created = /^\d{12,}$/.test(id) ? Number(id) : updated;

    return {
        id,
        title,
        body,
        created,
        updated,
        pinned,
        colour,
        extra
    };
}

function serialise(note) {
    const head = [`title: ${JSON.stringify(note.title)}`, `created: ${new Date(note.created).toISOString()}`, `updated: ${new Date(note.updated).toISOString()}`];
    if (note.pinned)
        head.push("pinned: true");
    if (note.colour)
        head.push(`colour: ${note.colour}`);
    head.push(...(note.extra || []));
    return `---\n${head.join("\n")}\n---\n${note.body}`;
}

// { notes, legacy } from what dumpScript printed. `legacy` notes came from the old
// store and have no file yet.
function parseDump(out) {
    if (out.charAt(0) === "\x1d")
        return {
            notes: fromLegacy(out.slice(1)),
            legacy: true
        };
    const list = [];
    for (const rec of out.split("\x1e")) {
        const a = rec.indexOf("\x1f");
        const b = a < 0 ? -1 : rec.indexOf("\x1f", a + 1);
        if (b >= 0)
            list.push(parseNote(rec.slice(0, a), Number(rec.slice(a + 1, b)) * 1000, rec.slice(b + 1)));
    }
    list.sort((x, y) => y.created - x.created);
    return {
        notes: list,
        legacy: false
    };
}

function legacyBody(n) {
    const parts = [];
    if (n.body)
        parts.push(String(n.body));
    for (const item of Array.isArray(n.items) ? n.items : [])
        parts.push(`- [${item.checked ? "x" : " "}] ${item.text ?? ""}`);
    if (n.imagePath)
        parts.push(`![${n.caption ?? n.title ?? ""}](${n.imagePath})`);
    else if (n.caption)
        parts.push(String(n.caption));
    if (n.audioPath)
        parts.push(`[${n.caption ?? n.title ?? "audio"}](${n.audioPath})`);
    return parts.join("\n");
}

function fromLegacy(json) {
    let data;
    try {
        data = JSON.parse(json);
    } catch (e) {
        return [];
    }
    const now = Date.now();
    return (Array.isArray(data) ? data : []).map((n, i) => {
        const updated = Number(n.updated) || now;
        return newNote(String(n.id ?? now + i), String(n.title ?? ""), legacyBody(n), Number(n.id) || updated, updated);
    });
}
