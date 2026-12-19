// Compte les variables locales actives de la fonction principale de fichiers Lua 5.1.
//
// Lua refuse de charger un fichier dont la fonction principale a plus de 200
// locales actives en même temps (« main function has more than 200 local
// variables »). Sont actives à un endroit donné : les locales du premier niveau
// déjà déclarées, plus celles des blocs do ... end (et des boucles for) ouverts
// à cet endroit. Un bloc do ... end ne retire donc ses locales du compte qu'une
// fois refermé : ses locales s'ajoutent à celles du premier niveau.
//
// Usage : node tools/count-locals.js GearAutopilot.lua Locales.lua
// Code de sortie 1 si un fichier dépasse la limite.

const fs = require('fs');

const LIMIT = 200;

function tokenize(src) {
    const toks = [];
    let i = 0, line = 1;
    const countLines = (a, b) => (src.slice(a, b).match(/\n/g) || []).length;
    const longLevel = (p) => {
        const m = /^\[(=*)\[/.exec(src.slice(p, p + 20));
        return m ? m[1].length : -1;
    };
    const skipLong = (start, level) => {
        const close = ']' + '='.repeat(level) + ']';
        const end = src.indexOf(close, start);
        const stop = end < 0 ? src.length : end + close.length;
        line += countLines(start, stop);
        return stop;
    };
    while (i < src.length) {
        const c = src[i];
        if (c === '\n') { line++; i++; continue; }
        if (/\s/.test(c)) { i++; continue; }
        if (src.startsWith('--', i)) {
            const level = longLevel(i + 2);
            if (level >= 0) {
                i = skipLong(i, level);
            } else {
                while (i < src.length && src[i] !== '\n') i++;
            }
            continue;
        }
        if (c === '[') {
            const level = longLevel(i);
            if (level >= 0) {
                const at = line;
                i = skipLong(i, level);
                toks.push({ t: 'str', line: at });
                continue;
            }
        }
        if (c === '"' || c === "'") {
            const at = line;
            let j = i + 1;
            while (j < src.length && src[j] !== c) {
                if (src[j] === '\\') j++;
                if (src[j] === '\n') line++;
                j++;
            }
            i = j + 1;
            toks.push({ t: 'str', line: at });
            continue;
        }
        const id = /^[A-Za-z_]\w*/.exec(src.slice(i, i + 200));
        if (id) { toks.push({ t: 'id', v: id[0], line }); i += id[0].length; continue; }
        const num = /^\d[\w.]*/.exec(src.slice(i, i + 50));
        if (num) { toks.push({ t: 'num', line }); i += num[0].length; continue; }
        toks.push({ t: 'op', v: c, line });
        i++;
    }
    toks.push({ t: 'eof', line });
    return toks;
}

// Noms après « local » ou « for » : a, b, c
function nameList(toks, k) {
    const names = [];
    while (toks[k].t === 'id') {
        names.push(toks[k].v);
        if (toks[k + 1].v !== ',') break;
        k += 2;
    }
    return names;
}

function analyze(file) {
    const toks = tokenize(fs.readFileSync(file, 'utf8'));
    const blocks = [];          // { kind, locals: [{ name, line }] }
    const top = [];             // locales du premier niveau
    let peak = { count: 0, line: 0 };
    let overflow = null;
    let pendingFor = null;

    const inFunction = () => blocks.some((b) => b.kind === 'function');
    const active = () => top.length + blocks.reduce((n, b) => n + b.locals.length, 0);
    const declare = (names, line) => {
        if (inFunction()) return;
        const scope = blocks.length ? blocks[blocks.length - 1].locals : top;
        for (const name of names) {
            scope.push({ name, line });
            const count = active();
            if (count > peak.count) peak = { count, line };
            if (count > LIMIT && !overflow) overflow = { line, name };
        }
    };

    for (let k = 0; k < toks.length; k++) {
        const tk = toks[k];
        if (tk.t !== 'id') continue;
        switch (tk.v) {
            case 'local':
                if (toks[k + 1].v === 'function') declare([toks[k + 2].v], tk.line);
                else declare(nameList(toks, k + 1), tk.line);
                break;
            case 'function':
                blocks.push({ kind: 'function', locals: [] });
                break;
            case 'for':
                // Lua 5.1 ajoute 3 variables cachées à chaque boucle for.
                pendingFor = ['(for state)', '(for limit)', '(for step)', ...nameList(toks, k + 1)];
                break;
            case 'do':
                blocks.push({ kind: 'do', locals: [] });
                if (pendingFor) { declare(pendingFor, tk.line); pendingFor = null; }
                break;
            case 'if':
            case 'repeat':
                blocks.push({ kind: tk.v, locals: [] });
                break;
            case 'end':
            case 'until':
                blocks.pop();
                break;
        }
    }
    return { top: top.length, peak, overflow, unclosed: blocks.length };
}

const files = process.argv.slice(2);
if (!files.length) {
    console.error('Usage : node tools/count-locals.js fichier.lua [autre.lua ...]');
    process.exit(2);
}

let failed = false;
for (const file of files) {
    const r = analyze(file);
    const margin = LIMIT - r.peak.count;
    console.log(`${file} : ${r.top} locales au premier niveau, pic ${r.peak.count}/${LIMIT} ligne ${r.peak.line} (marge ${margin})`);
    if (r.unclosed) {
        console.log(`  attention : ${r.unclosed} bloc(s) non refermé(s), le compte peut être faux`);
    }
    if (r.overflow) {
        console.log(`  ERREUR : 201e locale « ${r.overflow.name} » ligne ${r.overflow.line}, le jeu ne chargera pas ce fichier`);
        failed = true;
    }
}
process.exit(failed ? 1 : 0);
