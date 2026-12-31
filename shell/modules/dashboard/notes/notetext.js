.pragma library

// How notes are searched and summed up in the list.

function words(query) {
    return query.toLowerCase().split(/\s+/).filter(w => w.length > 0);
}

// The indexes of the notes holding every word: pinned ones first, then newest first.
function matching(notes, wanted) {
    const out = [];
    for (let i = 0; i < notes.length; i++) {
        const hay = `${notes[i].title}\n${notes[i].body}`.toLowerCase();
        if (wanted.every(w => hay.includes(w)))
            out.push(i);
    }
    return out.filter(i => notes[i].pinned).concat(out.filter(i => !notes[i].pinned));
}

// The body as one line of plain text, without markdown markers, for list previews.
function snippet(body) {
    return body.replace(/^\s*```.*$/gm, "").replace(/^\s{0,3}(#{1,6}|>+|[-*+]\s\[[ xX]\]|[-*+]|\d+[.)])\s+/gm, "").replace(/!?\[([^\]]*)\]\([^)]*\)/g, "$1").replace(/[*_~`]/g, "").replace(/\s+/g, " ").trim();
}

function searchSnippet(body, words) {
    const text = snippet(body);
    const low = text.toLowerCase();
    let at = -1;
    for (const w of words) {
        const i = low.indexOf(w);
        if (i >= 0 && (at < 0 || i < at))
            at = i;
    }
    if (at <= 20)
        return text;
    const from = text.lastIndexOf(" ", at - 15);
    return "\u2026" + text.slice(from < 0 ? at - 15 : from + 1);
}

function mark(str, words) {
    const esc = t => t.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    const low = str.toLowerCase();
    const hit = new Array(str.length).fill(false);
    for (const w of words) {
        let i = low.indexOf(w);
        while (i >= 0) {
            for (let k = i; k < i + w.length; k++)
                hit[k] = true;
            i = low.indexOf(w, i + w.length);
        }
    }
    let out = "";
    let i = 0;
    while (i < str.length) {
        let j = i + 1;
        while (j < str.length && hit[j] === hit[i])
            j++;
        const seg = esc(str.slice(i, j));
        out += hit[i] ? `<b><u>${seg}</u></b>` : seg;
        i = j;
    }
    return out;
}

function wordCount(body) {
    const t = body.trim();
    return t ? t.split(/\s+/).length : 0;
}
