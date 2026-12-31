// launcherHelpers.mjs — pure JS helpers for AppLauncher

export function fmtText(s, textCase) {
    if (!s) return "";
    if (textCase === "lower") return s.toLowerCase();
    if (textCase === "upper") return s.toUpperCase();
    return s;
}

export function appKey(app) {
    if (!app) return "";
    return ((app.id || app.name) || "").trim().toLowerCase();
}

export function stripExecFieldCodes(execString) {
    return String(execString || "").replace(/%[fFuUdDnNickvm]/g, "").trim();
}

// smart frecency score combining launch count and recency decay
export function getFrecencyScore(app, usageMap, nowMs) {
    const k = appKey(app);
    if (!k || !usageMap || !usageMap[k]) return 0;
    const entry = usageMap[k];
    const count = entry.count || 0;
    const ageHours = Math.max(0, ((nowMs ?? Date.now()) - (entry.lastUsed || 0)) / 3600000);
    const recencyMult = ageHours < 4 ? 2.5 : (ageHours < 24 ? 1.8 : (ageHours < 168 ? 1.2 : 0.7));
    return count * recencyMult;
}

export function isAppPinned(app, pinnedApps) {
    if (!app || !pinnedApps) return false;
    const aid = (app.id || "").toLowerCase();
    const aname = (app.name || "").toLowerCase();
    return (aid !== "" && pinnedApps.includes(aid)) || (aname !== "" && pinnedApps.includes(aname));
}

export function splitExecArgs(raw) {
    const out = [];
    let cur = "";
    let quote = "";
    let escaped = false;
    for (let i = 0; i < raw.length; i++) {
        const ch = raw[i];
        if (escaped) {
            cur += ch;
            escaped = false;
        } else if (ch === "\\" && quote !== "'") {
            escaped = true;
        } else if (quote !== "") {
            if (ch === quote) quote = "";
            else cur += ch;
        } else if (ch === "'" || ch === "\"") {
            quote = ch;
        } else if (/\s/.test(ch)) {
            if (cur !== "") {
                out.push(cur);
                cur = "";
            }
        } else {
            cur += ch;
        }
    }
    if (escaped) cur += "\\";
    if (cur !== "") out.push(cur);
    return out;
}

export function sanitizeHexAddress(address) {
    let addr = address ? String(address).trim() : "";
    if (!addr) return "";
    if (!addr.startsWith("0x")) addr = "0x" + addr;
    return /^0x[0-9a-fA-F]+$/.test(addr) ? addr : "";
}

export function appMatchesAutoCat(app, matchList) {
    const cats = app?.categories;
    if (!cats || cats.length === 0 || !matchList) return false;
    for (let i = 0; i < cats.length; i++) {
        if (matchList.includes(cats[i])) return true;
    }
    return false;
}

export function isAppInCategory(app, customCats, catId) {
    if (!app || !catId) return false;
    const custom = Array.isArray(customCats) ? customCats : [];
    const cat = custom.find(c => c && c.id === catId);
    if (!cat || !cat.appIds) return false;
    const aid = (app.id || "").toLowerCase();
    const aname = (app.name || "").toLowerCase();
    const assigned = cat.appIds.map(x => String(x).toLowerCase());
    return assigned.includes(aid) || assigned.includes(aname);
}

export function getAppCategories(app, customCats, textCase, resolveCategoryIcon, normalizeTagColor) {
    if (!app) return [];
    const custom = Array.isArray(customCats) ? customCats : [];
    const aid = (app.id || "").toLowerCase();
    const aname = (app.name || "").toLowerCase();
    const res = [];
    for (let i = 0; i < custom.length; i++) {
        const c = custom[i];
        if (!c || !c.appIds) continue;
        const assigned = c.appIds.map(x => String(x).toLowerCase());
        if (assigned.includes(aid) || assigned.includes(aname)) {
            res.push({
                id: c.id,
                name: fmtText(c.name, textCase),
                icon: resolveCategoryIcon ? resolveCategoryIcon(c.icon) : c.icon,
                color: normalizeTagColor ? normalizeTagColor(c.color) : String(c.color || "")
            });
        }
    }
    return res;
}

const MATH_FUNCS = {
    sqrt: Math.sqrt,
    abs: Math.abs,
    sin: Math.sin,
    cos: Math.cos,
    tan: Math.tan,
    log: Math.log,
    floor: Math.floor,
    ceil: Math.ceil,
    round: Math.round
};

const MATH_CONSTS = {
    pi: Math.PI,
    e: Math.E
};

function tokenizeMath(input) {
    const tokens = [];
    let i = 0;
    const n = input.length;
    while (i < n) {
        const ch = input[i];
        if (/\s/.test(ch)) {
            i++;
            continue;
        }
        if (ch === "0" && (input[i + 1] === "x" || input[i + 1] === "X")) {
            let j = i + 2;
            while (j < n && /[0-9a-fA-F]/.test(input[j])) j++;
            if (j === i + 2) return null;
            tokens.push({ type: "num", value: parseInt(input.slice(i + 2, j), 16) });
            i = j;
            continue;
        }
        if (ch === "0" && (input[i + 1] === "b" || input[i + 1] === "B")) {
            let j = i + 2;
            while (j < n && (input[j] === "0" || input[j] === "1")) j++;
            if (j === i + 2) return null;
            tokens.push({ type: "num", value: parseInt(input.slice(i + 2, j), 2) });
            i = j;
            continue;
        }
        if (/\d/.test(ch) || (ch === "." && /\d/.test(input[i + 1] || ""))) {
            let j = i;
            let seenDot = false;
            while (j < n) {
                const c = input[j];
                if (/\d/.test(c)) j++;
                else if (c === "." && !seenDot) { seenDot = true; j++; }
                else break;
            }
            const val = Number(input.slice(i, j));
            if (isNaN(val)) return null;
            tokens.push({ type: "num", value: val });
            i = j;
            continue;
        }
        if (/[a-zA-Z]/.test(ch)) {
            let j = i;
            while (j < n && /[a-zA-Z]/.test(input[j])) j++;
            const ident = input.slice(i, j).toLowerCase();
            if (Object.prototype.hasOwnProperty.call(MATH_FUNCS, ident)) {
                tokens.push({ type: "fn", value: ident });
            } else if (Object.prototype.hasOwnProperty.call(MATH_CONSTS, ident)) {
                tokens.push({ type: "num", value: MATH_CONSTS[ident] });
            } else {
                return null;
            }
            i = j;
            continue;
        }
        if (input.slice(i, i + 3) === ">>>") {
            tokens.push({ type: "op", value: ">>>" });
            i += 3;
            continue;
        }
        const two = input.slice(i, i + 2);
        if (two === "<<" || two === ">>") {
            tokens.push({ type: "op", value: two });
            i += 2;
            continue;
        }
        if ("+-*/%^()&|~".indexOf(ch) !== -1) {
            tokens.push({ type: ch === "(" || ch === ")" ? ch : "op", value: ch });
            i++;
            continue;
        }
        return null;
    }
    return tokens;
}

function evalMathTokens(tokens) {
    let pos = 0;
    const maxDepth = 64;
    const peek = () => tokens[pos];
    const next = () => tokens[pos++];

    function parseBitOr(depth) {
        if (depth > maxDepth) throw new Error("depth");
        let left = parseBitAnd(depth + 1);
        while (peek()?.type === "op" && peek().value === "|") {
            next();
            left = left | parseBitAnd(depth + 1);
        }
        return left;
    }

    function parseBitAnd(depth) {
        if (depth > maxDepth) throw new Error("depth");
        let left = parseShift(depth + 1);
        while (peek()?.type === "op" && peek().value === "&") {
            next();
            left = left & parseShift(depth + 1);
        }
        return left;
    }

    function parseShift(depth) {
        if (depth > maxDepth) throw new Error("depth");
        let left = parseAdd(depth + 1);
        while (peek()?.type === "op" && (peek().value === "<<" || peek().value === ">>" || peek().value === ">>>")) {
            const op = next().value;
            const right = parseAdd(depth + 1);
            if (op === "<<") left = left << right;
            else if (op === ">>") left = left >> right;
            else left = left >>> right;
        }
        return left;
    }

    function parseAdd(depth) {
        if (depth > maxDepth) throw new Error("depth");
        let left = parseMul(depth + 1);
        while (peek()?.type === "op" && (peek().value === "+" || peek().value === "-")) {
            const op = next().value;
            const right = parseMul(depth + 1);
            left = op === "+" ? left + right : left - right;
        }
        return left;
    }

    function parseMul(depth) {
        if (depth > maxDepth) throw new Error("depth");
        let left = parseUnary(depth + 1);
        while (peek()?.type === "op" && (peek().value === "*" || peek().value === "/" || peek().value === "%")) {
            const op = next().value;
            const right = parseUnary(depth + 1);
            if (op === "*") left = left * right;
            else if (op === "/") left = left / right;
            else left = left % right;
        }
        return left;
    }

    function parseUnary(depth) {
        if (depth > maxDepth) throw new Error("depth");
        const tok = peek();
        if (tok?.type === "op" && (tok.value === "+" || tok.value === "-" || tok.value === "~")) {
            next();
            if (tok.value === "+") return +parseUnary(depth + 1);
            if (tok.value === "-") return -parseUnary(depth + 1);
            return ~parseUnary(depth + 1);
        }
        return parsePower(depth + 1);
    }

    function parsePower(depth) {
        if (depth > maxDepth) throw new Error("depth");
        const base = parsePrimary(depth + 1);
        if (peek()?.type === "op" && peek().value === "^") {
            next();
            return Math.pow(base, parseUnary(depth + 1));
        }
        return base;
    }

    function parsePrimary(depth) {
        if (depth > maxDepth) throw new Error("depth");
        const tok = peek();
        if (!tok) throw new Error("eof");
        if (tok.type === "num") {
            next();
            return tok.value;
        }
        if (tok.type === "fn") {
            const fnName = next().value;
            if (peek()?.type !== "(") throw new Error("lparen");
            next();
            const arg = parseBitOr(depth + 1);
            if (peek()?.type !== ")") throw new Error("rparen");
            next();
            return MATH_FUNCS[fnName](arg);
        }
        if (tok.type === "(") {
            next();
            const val = parseBitOr(depth + 1);
            if (peek()?.type !== ")") throw new Error("rparen");
            next();
            return val;
        }
        throw new Error("tok");
    }

    const res = parseBitOr(0);
    if (pos !== tokens.length) throw new Error("trailing");
    return res;
}

/*
math & programmer calculator:
handles "% of", "to hex", "to bin", 0xff hex literals, trig, and standard expressions safely
*/
export function evaluateMath(expr) {
    if (!expr || expr.length < 2) return null;
    const s = expr.trim();

    // "255 to hex" or "0xff to bin"
    const convMatch = s.match(/^(0x[0-9a-fA-F]+|0b[01]+|\d+)\s+(?:to|in)\s+(hex|bin|dec|oct)$/i);
    if (convMatch) {
        const num = Number(convMatch[1]);
        const target = convMatch[2].toLowerCase();
        if (!isNaN(num)) {
            if (target === "hex") return "0x" + num.toString(16).toUpperCase();
            if (target === "bin") return "0b" + num.toString(2);
            if (target === "oct") return "0o" + num.toString(8);
            return String(num);
        }
    }

    // standalone hex or binary literal (e.g. "0xff" -> "255  (0b11111111)")
    if (/^0x[0-9a-fA-F]{1,12}$/.test(s)) {
        const n = parseInt(s, 16);
        return isNaN(n) ? null : (n + "  (0b" + n.toString(2) + ")");
    }
    if (/^0b[01]{1,32}$/.test(s)) {
        const n = parseInt(s.slice(2), 2);
        return isNaN(n) ? null : (n + "  (0x" + n.toString(16).toUpperCase() + ")");
    }

    // "15% of 240" -> "((15 / 100) * 240)"
    const normalized = s.replace(/(\d+(?:\.\d+)?)\s*%\s*of\s*(\d+(?:\.\d+)?)/gi, "(($1 / 100) * $2)");

    if (!/[\+\-\*\/\^\%\<\>\&\|\~]|sqrt|abs|sin|cos|tan|log|floor|ceil|round/i.test(normalized)) {
        return null;
    }

    const tokens = tokenizeMath(normalized);
    if (!tokens || tokens.length === 0) return null;

    try {
        const res = evalMathTokens(tokens);
        if (typeof res === "number" && !isNaN(res) && isFinite(res)) {
            return String(Math.round(res * 1000000) / 1000000);
        }
    } catch (e) {}
    return null;
}

// subsequence + acronym fuzzy score so "vsc" matches "Visual Studio Code" and "ffx" matches "Firefox"
export function fuzzySubsequenceScore(queryStr, targetStr) {
    if (!queryStr || !targetStr) return 0;
    const qLen = queryStr.length;
    const tLen = targetStr.length;
    if (qLen > tLen) return 0;

    let qIdx = 0;
    let consecutive = 0;
    let boundaryHits = 0;

    for (let i = 0; i < tLen && qIdx < qLen; i++) {
        if (targetStr[i] === queryStr[qIdx]) {
            if (i === 0 || targetStr[i - 1] === " " || targetStr[i - 1] === "-" || targetStr[i - 1] === "_") {
                boundaryHits++;
            }
            consecutive++;
            qIdx++;
        } else {
            consecutive = 0;
        }
    }
    if (qIdx < qLen) return 0;
    return 18 + (boundaryHits * 14) + (consecutive * 6) - Math.min(12, tLen - qLen);
}

export function filterQuickActions(quickActions, cleanQuery) {
    const q = String(cleanQuery || "").slice(1).trim().toLowerCase();
    if (!q) return quickActions || [];
    return (quickActions || []).filter(a => a.id.includes(q) || a.name.toLowerCase().includes(q) || a.desc.toLowerCase().includes(q));
}

export function filterWindows(toplevels, cleanQuery) {
    const raw = String(cleanQuery || "");
    const q = (raw.startsWith("@") ? raw.slice(1) : raw).trim().toLowerCase();
    const list = [...(toplevels ?? [])];
    if (!q) return list;
    return list.filter(w => {
        const title = (w.title || "").toLowerCase();
        const ipc = w.lastIpcObject;
        const cls = (ipc?.class || ipc?.initialClass || "").toLowerCase();
        return title.includes(q) || cls.includes(q);
    });
}

export function filterAssignApps(allApps, filterQuery) {
    const q = String(filterQuery || "").trim().toLowerCase();
    let apps = [...(allApps ?? [])].filter(a => a && a.name && !a.noDisplay);
    if (q) {
        apps = apps.filter(a => {
            const n = (a.name || "").toLowerCase();
            const g = (a.genericName || "").toLowerCase();
            return n.includes(q) || g.includes(q);
        });
    }
    return apps.sort((a, b) => (a.name || "").localeCompare(b.name || ""));
}

export function filterAndSortApps(allApps, opts) {
    const q = String(opts?.query || "").trim().toLowerCase();
    const cat = opts?.category || "all";
    const pinned = opts?.pinnedApps || [];
    const usageMap = opts?.usageMap || {};
    const customList = Array.isArray(opts?.customCategories) ? opts.customCategories : [];
    const autoCatDefs = opts?.autoCatDefs || [];
    const sortMode = opts?.sortMode || "smart";
    const nowMs = opts?.nowMs ?? Date.now();

    let apps = [...(allApps ?? [])].filter(a => a && a.name && !a.noDisplay);

    if (cat === "pinned") {
        apps = apps.filter(app => isAppPinned(app, pinned));
    } else if (cat.startsWith("auto:")) {
        const def = autoCatDefs.find(d => d.id === cat);
        if (def) {
            apps = apps.filter(app => appMatchesAutoCat(app, def.match));
        }
    } else if (cat !== "all") {
        const targetCat = customList.find(c => c && c.id === cat);
        if (targetCat) {
            const assigned = (targetCat.appIds || []).map(x => String(x).toLowerCase());
            apps = apps.filter(app => {
                const aid = (app.id || "").toLowerCase();
                const aname = (app.name || "").toLowerCase();
                return assigned.includes(aid) || assigned.includes(aname);
            });
        }
    }

    if (!q) {
        return apps.sort((a, b) => {
            const ap = isAppPinned(a, pinned) ? 1 : 0;
            const bp = isAppPinned(b, pinned) ? 1 : 0;
            if (ap !== bp) return bp - ap;

            if (sortMode === "smart") {
                const fa = getFrecencyScore(a, usageMap, nowMs);
                const fb = getFrecencyScore(b, usageMap, nowMs);
                if (Math.abs(fa - fb) > 0.01) return fb - fa;
            } else if (sortMode === "recent") {
                const la = usageMap[appKey(a)]?.lastUsed || 0;
                const lb = usageMap[appKey(b)]?.lastUsed || 0;
                if (la !== lb) return lb - la;
            }
            return (a.name || "").localeCompare(b.name || "");
        });
    }

    return apps.map(app => {
        let score = 0;
        const name = (app.name || "").toLowerCase();
        const gen = (app.genericName || "").toLowerCase();
        const comment = (app.comment || "").toLowerCase();
        const execBin = ((app.execString || "").split(" ")[0] || "").replace(/^.*\//, "").toLowerCase();
        const kw = app.keywords || [];

        if (name === q || execBin === q) score += 200;
        else if (name.startsWith(q)) score += 130;
        else if (execBin.startsWith(q)) score += 110;
        else if (name.includes(q)) score += 75;
        else if (execBin.includes(q)) score += 65;
        else {
            const fz = fuzzySubsequenceScore(q, name);
            if (fz > 0) score += fz;
        }

        if (gen.startsWith(q)) score += 45;
        else if (gen.includes(q)) score += 28;

        if (kw.some(k => (k || "").toLowerCase().includes(q))) score += 20;
        if (comment.includes(q)) score += 12;

        if (score > 0) {
            if (isAppPinned(app, pinned)) score += 18;
            score += Math.min(25, Math.round(getFrecencyScore(app, usageMap, nowMs) * 2));
        }

        return { app, score };
    })
        .filter(item => item.score > 0)
        .sort((a, b) => b.score !== a.score ? b.score - a.score : (a.app.name || "").localeCompare(b.app.name || ""))
        .map(item => item.app);
}

export function parseLauncherStateConf(raw, parseFlatConf, unescapeField) {
    if (!raw || raw.trim() === "") return null;
    const data = parseFlatConf(raw);
    if (!data) return null;

    const patch = {};
    if (data.gridViewMode === "true" || data.gridViewMode === "false") patch.gridViewMode = (data.gridViewMode === "true");
    if (["smart", "recent", "alpha"].includes(data.sortMode)) patch.sortMode = data.sortMode;
    if (["lower", "normal", "upper"].includes(data.textCase)) patch.textCase = data.textCase;
    if (["desc", "exec", "hide"].includes(data.subtitleMode)) patch.subtitleMode = data.subtitleMode;
    if (["compact", "cozy", "roomy"].includes(data.rowDensity)) patch.rowDensity = data.rowDensity;
    const cols = parseInt(data.gridColumns, 10);
    if ([3, 4, 5].includes(cols)) patch.gridColumns = cols;
    if (data.autoDesktopCats === "true" || data.autoDesktopCats === "false") patch.autoDesktopCats = (data.autoDesktopCats === "true");
    if (data.showUsageBadges === "true" || data.showUsageBadges === "false") patch.showUsageBadges = (data.showUsageBadges === "true");
    if (data.launcherWide === "true" || data.launcherWide === "false") patch.launcherWide = (data.launcherWide === "true");

    const loadedUsage = {};
    for (const k in data) {
        if (!k.startsWith("usage.")) continue;
        const appK = unescapeField(k.slice(6));
        const parts = String(data[k] || "").split(",");
        const count = parseInt(parts[0], 10);
        const lastUsed = parseInt(parts[1], 10);
        if (appK && !isNaN(count)) {
            loadedUsage[appK] = {
                count: count,
                lastUsed: isNaN(lastUsed) ? 0 : lastUsed
            };
        }
    }
    patch.usageMap = loadedUsage;
    return patch;
}

export function serializeLauncherStateConf(state, escapeField) {
    const lines = [
        "# Quickshell App Launcher State & Preferences",
        "gridViewMode=" + (state.gridViewMode ? "true" : "false"),
        "sortMode=\"" + state.sortMode + "\"",
        "textCase=\"" + state.textCase + "\"",
        "subtitleMode=\"" + state.subtitleMode + "\"",
        "rowDensity=\"" + state.rowDensity + "\"",
        "gridColumns=" + state.gridColumns,
        "autoDesktopCats=" + (state.autoDesktopCats ? "true" : "false"),
        "showUsageBadges=" + (state.showUsageBadges ? "true" : "false"),
        "launcherWide=" + (state.launcherWide ? "true" : "false"),
        "",
        "# App Usage Statistics: usage.<appKey>=<count>,<lastUsed>"
    ];
    const usage = state.usageMap || {};
    const keys = Object.keys(usage).sort();
    for (let i = 0; i < keys.length; i++) {
        const k = keys[i];
        const entry = usage[k];
        if (!entry) continue;
        lines.push("usage." + escapeField(k) + "=" + (entry.count || 0) + "," + (entry.lastUsed || 0));
    }
    return lines.join("\n") + "\n";
}
