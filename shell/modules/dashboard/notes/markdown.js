.pragma library

// What the format buttons do to a note. Each function takes the markdown and the
// selection and returns { src, s, e }: the new text and where the selection went.

function runBefore(src, i, ch) {
    let n = 0;
    while (i - 1 - n >= 0 && src[i - 1 - n] === ch)
        n++;
    return n;
}

function runAfter(src, i, ch) {
    let n = 0;
    while (i + n < src.length && src[i + n] === ch)
        n++;
    return n;
}

function toggleInline(src, s, e, kind) {
    const ch = {
        bold: "*",
        italic: "*",
        strike: "~",
        code: "`"
    }[kind];
    const len = {
        bold: 2,
        italic: 1,
        strike: 2,
        code: 1
    }[kind];
    const mark = ch.repeat(len);

    let a = s;
    let b = e;
    while (a < b && src[a] === ch)
        a++;
    while (b > a && src[b - 1] === ch)
        b--;
    if (a >= b && s !== e) {
        a = s;
        b = s;
    }

    const run = Math.min(runBefore(src, a, ch), runAfter(src, b, ch));
    const on = kind === "bold" ? run >= 2 : kind === "italic" ? run % 2 === 1 : run >= len;
    if (on)
        return {
            src: src.slice(0, a - len) + src.slice(a, b) + src.slice(b + len),
            s: a - len,
            e: b - len
        };
    return {
        src: src.slice(0, a) + mark + src.slice(a, b) + mark + src.slice(b),
        s: a + len,
        e: b + len
    };
}

// Adds or removes a list or quote prefix on every line the selection touches.
function toggleLines(src, s, e, kind) {
    const ls = s === 0 ? 0 : src.lastIndexOf("\n", s - 1) + 1;
    const endRef = e > s && src[e - 1] === "\n" ? e - 1 : e;
    let le = src.indexOf("\n", endRef);
    if (le < 0)
        le = src.length;
    const lines = src.slice(ls, le).split("\n");

    const any = /^(\s*)(?:[-*+]\s\[[ xX]\]\s|[-*+]\s|\d+[.)]\s)/;
    const own = {
        bullet: /^(\s*)[-*+]\s(?!\[[ xX]\]\s)/,
        task: /^(\s*)[-*+]\s\[[ xX]\]\s/,
        numbered: /^(\s*)\d+[.)]\s/,
        quote: /^(\s*)>\s?/
    }[kind];

    const filled = lines.filter(l => l.trim() !== "");
    const allOn = filled.length > 0 && filled.every(l => own.test(l));
    let n = 0;
    const out = lines.map(l => {
        if (l.trim() === "")
            return l;
        if (allOn)
            return l.replace(own, "$1");
        const indent = /^\s*/.exec(l)[0];
        const base = kind === "quote" ? l.slice(indent.length) : l.replace(any, "$1").slice(indent.length);
        n++;
        const prefix = kind === "bullet" ? "- " : kind === "task" ? "- [ ] " : kind === "numbered" ? n + ". " : "> ";
        return indent + prefix + base;
    });

    const joined = out.join("\n");
    const next = src.slice(0, ls) + joined + src.slice(le);
    if (s === e) {
        const pos = Math.max(ls, s + out[0].length - lines[0].length);
        return {
            src: next,
            s: pos,
            e: pos
        };
    }
    return {
        src: next,
        s: ls,
        e: ls + joined.length
    };
}

function cycleHeading(src, s, e) {
    const ls = s === 0 ? 0 : src.lastIndexOf("\n", s - 1) + 1;
    let le = src.indexOf("\n", ls);
    if (le < 0)
        le = src.length;
    const line = src.slice(ls, le);
    const m = /^(#{1,6})\s+/.exec(line);
    const level = m ? Math.min(m[1].length, 3) : 0;
    const next = (level + 1) % 4;
    const out = (next ? "#".repeat(next) + " " : "") + line.slice(m ? m[0].length : 0);
    const delta = out.length - line.length;
    return {
        src: src.slice(0, ls) + out + src.slice(le),
        s: Math.max(ls, s + delta),
        e: Math.max(ls, e + delta)
    };
}

function makeLink(src, s, e) {
    const sel = src.slice(s, e);
    const label = sel || "text";
    const next = src.slice(0, s) + "[" + label + "](url)" + src.slice(e);
    if (sel)
        return {
            src: next,
            s: s + label.length + 3,
            e: s + label.length + 6
        };
    return {
        src: next,
        s: s + 1,
        e: s + 5
    };
}
