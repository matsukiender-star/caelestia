.pragma library

// Markdown as the rich text LiveEdit shows, with the source kept character for
// character. No QML types here, so this can be tested on its own.

// What a character is, as bits: how it is drawn, and how the preview hides it.
var BOLD = 1, ITALIC = 2, STRIKE = 4, CODE = 8, DIM = 16, ACCENT = 32, HEAD = 64, HIDE = 128, GHOST = 256, MUTED = 512;

function styleLine(line, inFence) {
    const n = line.length;
    const f = new Array(n).fill(0);
    let level = 0;
    if (inFence) {
        f.fill(CODE);
        return {
            f: f,
            level: 0
        };
    }

    let start = 0;
    let m;
    if ((m = /^(#{1,6})(\s+)/.exec(line))) {
        level = Math.min(m[1].length, 3);
        start = m[0].length;
        for (let i = 0; i < n; i++)
            f[i] = i < start ? DIM | HEAD : HEAD;
    } else if (/^\s*([-*_])(\s*\1){2,}\s*$/.test(line)) {
        f.fill(DIM);
        return {
            f: f,
            level: 0
        };
    } else {
        if ((m = /^(\s*>+\s?)/.exec(line))) {
            for (let i = 0; i < m[0].length; i++)
                f[i] = DIM;
            start = m[0].length;
        }
        const l = /^(\s*)([-*+]|\d+[.)])(\s+)(\[[ xX]\]\s+)?/.exec(line.slice(start));
        if (l) {
            const a = start + l[1].length;
            for (let i = a; i < a + l[2].length; i++)
                f[i] = ACCENT;
            if (l[4]) {
                const c = a + l[2].length + l[3].length;
                for (let i = c; i < c + 3; i++)
                    f[i] = ACCENT;
            }
            start += l[0].length;
        }
    }

    let work = line.slice(0, start).replace(/[\s\S]/g, "\u0001") + line.slice(start);
    const mask = (a, b) => {
        work = work.slice(0, a) + "\u0001".repeat(b - a) + work.slice(b);
    };
    const flag = (a, b, v) => {
        for (let i = a; i < b; i++)
            f[i] |= v;
    };
    const wordChar = i => i >= 0 && i < n && /\w/.test(line[i]);
    let r;

    const code = /`([^`]+)`/g;
    while ((r = code.exec(work))) {
        const a = r.index, b = a + r[0].length;
        flag(a, b, CODE);
        flag(a, a + 1, DIM);
        flag(b - 1, b, DIM);
        mask(a, b);
    }

    const bold = /(\*\*|__)(\S(?:.*?\S)?)\1/g;
    while ((r = bold.exec(work))) {
        const a = r.index, len = r[1].length, b = a + r[0].length;
        if (r[1] === "__" && (wordChar(a - 1) || wordChar(b)))
            continue;
        flag(a, a + len, DIM);
        flag(b - len, b, DIM);
        flag(a + len, b - len, BOLD);
        mask(a, a + len);
        mask(b - len, b);
    }

    const strike = /~~(\S(?:.*?\S)?)~~/g;
    while ((r = strike.exec(work))) {
        const a = r.index, b = a + r[0].length;
        flag(a, a + 2, DIM);
        flag(b - 2, b, DIM);
        flag(a + 2, b - 2, STRIKE);
        mask(a, a + 2);
        mask(b - 2, b);
    }

    const star = /\*([^\s*](?:[^*]*[^\s*])?)\*/g;
    while ((r = star.exec(work))) {
        const a = r.index, b = a + r[0].length;
        flag(a, a + 1, DIM);
        flag(b - 1, b, DIM);
        flag(a + 1, b - 1, ITALIC);
    }

    const under = /_([^\s_](?:[^_]*[^\s_])?)_/g;
    while ((r = under.exec(work))) {
        const a = r.index, b = a + r[0].length;
        if (wordChar(a - 1) || wordChar(b))
            continue;
        flag(a, a + 1, DIM);
        flag(b - 1, b, DIM);
        flag(a + 1, b - 1, ITALIC);
    }

    return {
        f: f,
        level: level
    };
}

function runs(line, f, level, col) {
    const esc = s => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    const size = level === 1 ? "x-large" : level === 2 ? "large" : "";
    let out = "";
    let i = 0;
    while (i < line.length) {
        let j = i + 1;
        while (j < line.length && f[j] === f[i])
            j++;
        const fl = f[i];
        let css = [];
        if (fl & HIDE) {
            css = ["font-size:1px", "color:transparent"];
        } else {
            let colour = "";
            if (fl & CODE)
                css.push("font-family:monospace", "background-color:" + col.codeBg);
            if (fl & ACCENT) {
                colour = col.accent;
                css.push("font-weight:600");
            }
            if (fl & (DIM | MUTED))
                colour = col.dim;
            if (fl & GHOST)
                colour = "transparent";
            if (colour)
                css.push("color:" + colour);
            if (fl & (BOLD | HEAD))
                css.push("font-weight:700");
            if (fl & ITALIC)
                css.push("font-style:italic");
            if (fl & STRIKE)
                css.push("text-decoration: line-through");
            if ((fl & HEAD) && size)
                css.push("font-size:" + size);
        }
        const text = esc(line.slice(i, j));
        out += css.length ? '<span style="' + css.join("; ") + '">' + text + "</span>" : text;
        i = j;
    }
    return out;
}

// Live preview for lines the cursor isn't on: markers are hidden, and bullets,
// checkboxes, quotes and rules get drawn over their (invisible) source characters.
function decorate(line, f) {
    const marks = [];

    if (/^\s*([-*_])(\s*\1){2,}\s*$/.test(line)) {
        f.fill(GHOST);
        marks.push({
            kind: "rule",
            at: 0
        });
        return marks;
    }

    const g = f.map(v => (v & DIM) ? HIDE : v);
    if (g.every(v => v === HIDE))
        return marks;
    for (let i = 0; i < f.length; i++)
        f[i] = g[i];

    let start = 0;
    let m;
    if ((m = /^(\s*)(>+\s?)/.exec(line))) {
        for (let i = m[1].length; i < m[0].length; i++)
            f[i] = GHOST;
        marks.push({
            kind: "quote",
            at: m[1].length,
            end: line.length
        });
        start = m[0].length;
    }

    const l = /^(\s*)([-*+])(\s+)(\[([ xX])\]\s+)?/.exec(line.slice(start));
    if (l) {
        const a = start + l[1].length;
        if (l[4]) {
            const c = a + l[2].length + l[3].length;
            for (let i = a; i < c; i++)
                f[i] = HIDE;
            for (let i = c; i < c + 3; i++)
                f[i] = GHOST;
            const done = l[5] !== " ";
            if (done) {
                for (let i = start + l[0].length; i < line.length; i++)
                    if (f[i] !== HIDE)
                        f[i] |= STRIKE | MUTED;
            }
            marks.push({
                kind: done ? "done" : "todo",
                at: c
            });
        } else {
            const c = a + l[2].length + l[3].length;
            if (c < line.length) {
                for (let i = a; i < c; i++)
                    f[i] = HIDE;
                marks.push({
                    kind: "bullet",
                    at: c
                });
            }
        }
    }
    return marks;
}

function lineAt(src, pos) {
    let n = 0;
    for (let i = 0; i < pos && i < src.length; i++)
        if (src[i] === "\n")
            n++;
    return n;
}

// The whole note as rich text. Every source character stays exactly one character,
// so positions in the editor are positions in the markdown. Lines activeA..activeB
// are shown raw; the rest get the live preview treatment.
function htmlFor(src, col, activeA, activeB) {
    const margins = "margin-top:0px; margin-bottom:0px; margin-left:0px; margin-right:0px; -qt-block-indent:0; text-indent:0px;";
    let out = '<html><head><meta name="qrichtext" content="1" /><style type="text/css">p, li { white-space: pre-wrap; }</style></head><body>';
    const marks = [];
    let fence = false;
    let off = 0;
    let idx = 0;
    for (const line of src.split("\n")) {
        if (line === "") {
            out += '<p style="-qt-paragraph-type:empty; ' + margins + '"><br /></p>';
        } else {
            let st;
            const fenceLine = /^\s*```/.test(line);
            if (fenceLine) {
                st = {
                    f: new Array(line.length).fill(DIM),
                    level: 0
                };
            } else {
                st = styleLine(line, fence);
                if (!fence && (idx < activeA || idx > activeB)) {
                    for (const mk of decorate(line, st.f))
                        marks.push({
                            kind: mk.kind,
                            pos: off + mk.at,
                            end: off + (mk.end !== undefined ? mk.end : mk.at)
                        });
                }
            }
            if (fenceLine)
                fence = !fence;
            const listy = !fence && !fenceLine && /^\s*(>+\s?)?\s*[-*+]\s+/.test(line);
            const pm = listy ? margins.replace("margin-left:0px", "margin-left:" + col.indent + "px") : margins;
            out += '<p style="' + pm + '">' + runs(line, st.f, st.level, col) + "</p>";
        }
        off += line.length + 1;
        idx++;
    }
    return {
        html: out + "</body></html>",
        marks: marks
    };
}
