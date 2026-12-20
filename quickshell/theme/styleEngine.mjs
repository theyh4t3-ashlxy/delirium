// theme/styleEngine.mjs — palette parsing, wallpaper vibrancy, color math & barStyle token resolver

/** Parse matugen `palette.css` `--name: #hex` declarations into a token dictionary. */
export function parsePaletteCss(raw) {
    if (!raw || raw.trim() === "") return null;
    const next = {};
    const re = /--([a-z0-9-]+)\s*:\s*(#[0-9a-fA-F]{3,8})\b/g;
    let m;
    while ((m = re.exec(raw)) !== null) {
        next[m[1]] = m[2];
    }
    return Object.keys(next).length > 0 ? next : null;
}

function parseIpv4Part(part) {
    if (/^0x[0-9a-f]+$/i.test(part)) return parseInt(part, 16);
    if (/^0[0-7]+$/.test(part)) return parseInt(part, 8);
    if (/^\d+$/.test(part)) return parseInt(part, 10);
    return NaN;
}

function parseIpv4Int(host) {
    const parts = host.split(".");
    if (parts.length < 1 || parts.length > 4) return null;
    if (!parts.every((p) => /^(?:0x[0-9a-f]+|\d+)$/i.test(p))) return null;
    const nums = parts.map(parseIpv4Part);
    if (nums.some((n) => !Number.isFinite(n) || n < 0)) return null;
    if (nums.length === 1) return nums[0] <= 0xffffffff ? (nums[0] >>> 0) : null;
    if (nums.length === 2) {
        return (nums[0] <= 0xff && nums[1] <= 0xffffff) ? (((nums[0] << 24) | nums[1]) >>> 0) : null;
    }
    if (nums.length === 3) {
        return (nums[0] <= 0xff && nums[1] <= 0xff && nums[2] <= 0xffff)
            ? (((nums[0] << 24) | (nums[1] << 16) | nums[2]) >>> 0)
            : null;
    }
    return nums.every((n) => n <= 0xff)
        ? (((nums[0] << 24) | (nums[1] << 16) | (nums[2] << 8) | nums[3]) >>> 0)
        : null;
}

function isBlockedIpv4Int(ip) {
    const b0 = ip >>> 24;
    const b1 = (ip >>> 16) & 0xff;
    if (b0 === 0 || b0 === 10 || b0 === 127 || b0 >= 224) return true;
    if (b0 === 100 && b1 >= 64 && b1 <= 127) return true;
    if (b0 === 169 && b1 === 254) return true;
    if (b0 === 172 && b1 >= 16 && b1 <= 31) return true;
    if (b0 === 192 && b1 === 168) return true;
    return false;
}

function isBlockedIpv6(rawHost) {
    const h = rawHost.split("%")[0];
    const halves = h.split("::");
    if (halves.length > 2) return true;
    const parseSide = (side) => {
        if (!side) return [];
        const items = side.split(":");
        const out = [];
        for (let i = 0; i < items.length; i++) {
            const tok = items[i];
            if (tok.includes(".")) {
                if (i !== items.length - 1) return null;
                const v4 = parseIpv4Int(tok);
                if (v4 === null) return null;
                out.push((v4 >>> 16) & 0xffff, v4 & 0xffff);
            } else if (/^[0-9a-f]{1,4}$/i.test(tok)) {
                out.push(parseInt(tok, 16));
            } else {
                return null;
            }
        }
        return out;
    };
    const left = parseSide(halves[0]);
    const right = halves.length === 2 ? parseSide(halves[1]) : [];
    if (!left || !right) return true;
    let groups;
    if (halves.length === 2) {
        const missing = 8 - (left.length + right.length);
        if (missing < 1) return true;
        groups = left.concat(new Array(missing).fill(0), right);
    } else {
        if (left.length !== 8) return true;
        groups = left;
    }
    const allZeroPrefix6 = groups.slice(0, 6).every((g) => g === 0);
    const allZeroPrefix5 = groups.slice(0, 5).every((g) => g === 0);
    if (allZeroPrefix6 && groups[6] === 0 && (groups[7] === 0 || groups[7] === 1)) return true;
    if ((groups[0] & 0xfe00) === 0xfc00) return true; // fc00::/7
    if ((groups[0] & 0xffc0) === 0xfe80) return true; // fe80::/10
    if ((groups[0] & 0xff00) === 0xff00) return true; // multicast
    if (allZeroPrefix5 && (groups[5] === 0xffff || groups[5] === 0)) {
        const v4 = ((groups[6] << 16) | groups[7]) >>> 0;
        if (isBlockedIpv4Int(v4)) return true;
    }
    return false;
}

/** Validate remote HTTPS artwork URLs while blocking localhost and private network ranges. */
export function isSafeRemoteArtUrl(rawUrl) {
    const u = String(rawUrl ?? "").trim();
    const m = u.match(/^https:\/\/([^/?#]+)/i);
    if (!m) return false;
    const rawAuthority = m[1];
    if (!rawAuthority || rawAuthority.includes("@")) return false;
    let host = rawAuthority.toLowerCase();
    if (host.startsWith("[")) {
        const end = host.indexOf("]");
        if (end < 0) return false;
        const rest = host.slice(end + 1);
        if (rest && !/^:\d+$/.test(rest)) return false;
        host = host.slice(1, end);
    } else {
        const colon = host.indexOf(":");
        if (colon >= 0) {
            const port = host.slice(colon + 1);
            if (!/^\d+$/.test(port)) return false;
            host = host.slice(0, colon);
        }
    }
    host = host.replace(/\.+$/, "");
    if (!host || host === "localhost" || host.endsWith(".localhost") || host.endsWith(".local")) return false;
    if (host.includes(":")) return !isBlockedIpv6(host);
    const v4 = parseIpv4Int(host);
    if (v4 !== null) return !isBlockedIpv4Int(v4);
    return true;
}

/** Resolve a local filesystem path or `~/...` path to a `file://` URL (empty for HTTP/invalid). */
export function resolveLocalFileUrl(wp, homeDir) {
    const raw = (wp ?? "").trim();
    if (!raw || raw.startsWith("http://") || raw.startsWith("https://")) return "";
    if (raw.startsWith("file://")) return raw;
    if (raw.startsWith("/") || raw.startsWith("~")) {
        const p = raw.startsWith("~") ? ((homeDir || "") + raw.slice(1)) : raw;
        return "file://" + p;
    }
    return "";
}

/** Compute clamped peak saturation `[0.1..1.0]` across quantized wallpaper colors. */
export function computeVibrancy(qColors) {
    if (!qColors || qColors.length === 0) return 0.5;
    let maxSat = 0.0;
    for (let i = 0; i < qColors.length; i++) {
        const c = qColors[i];
        if (!c) continue;
        const mx = Math.max(c.r, c.g, c.b);
        const mn = Math.min(c.r, c.g, c.b);
        const sat = mx === 0 ? 0 : (mx - mn) / mx;
        if (sat > maxSat) maxSat = sat;
    }
    return Math.max(0.1, Math.min(1.0, maxSat));
}

/** Map density preset name (`compact`/`cozy`/`comfortable`) to spacing multiplier. */
export function getPaddingScaleMult(ps) {
    if (ps === "compact") return 0.8;
    if (ps === "comfortable") return 1.25;
    return 1.0;
}

/** Resolve screen-corner fillet fill color for active cornerColorMode. */
export function getCornerFill(mode, primary, isLightMode, surfaceContainerHigh, barBg) {
    const cm = normalizeCornerColorMode(mode);
    if (cm === "accent") return primary;
    if (cm === "oled") return isLightMode ? "#f5f5f5" : "#0a0a0a";
    if (cm === "theme") return surfaceContainerHigh;
    return barBg;
}

/** Resolve docked bar/scoop outline color from scoopBorderColor setting ("auto"|"accent"|"surface"|"highlight"|"oled"|#hex). */
export function getScoopBorderColor(modeStr, cornerColorMode, barBorderColor, primary, outline, glassHighlight, isLightMode, rgbaFn) {
    const raw = String(modeStr ?? "auto").trim();
    const m = raw.toLowerCase();
    if (!m || m === "auto") {
        if (normalizeCornerColorMode(cornerColorMode) === "accent") return primary;
        return barBorderColor;
    }
    if (m === "accent" || m === "primary") return primary;
    if (m === "surface" || m === "outline") return alpha(outline, 0.68, rgbaFn);
    if (m === "highlight") return glassHighlight;
    if (m === "oled" || m === "contrast") return parseHexColor(isLightMode ? "#000000" : "#ffffff", rgbaFn);
    const parsed = parseHexColor(raw, rgbaFn);
    return parsed ?? barBorderColor;
}

function parseHexColor(str, rgbaFn) {
    if (typeof str !== "string") return null;
    const m = str.trim().match(/^#([0-9a-fA-F]+)$/);
    if (!m) return null;
    const h = m[1];
    if (h.length === 3 || h.length === 4) {
        const hasA = h.length === 4;
        const a = hasA ? parseInt(h[0] + h[0], 16) / 255 : 1.0;
        const r = parseInt(h[hasA ? 1 : 0].repeat(2), 16) / 255;
        const g = parseInt(h[hasA ? 2 : 1].repeat(2), 16) / 255;
        const b = parseInt(h[hasA ? 3 : 2].repeat(2), 16) / 255;
        return rgbaFn(r, g, b, a);
    }
    if (h.length === 6) {
        return rgbaFn(
            parseInt(h.slice(0, 2), 16) / 255,
            parseInt(h.slice(2, 4), 16) / 255,
            parseInt(h.slice(4, 6), 16) / 255,
            1.0
        );
    }
    if (h.length === 8) {
        return rgbaFn(
            parseInt(h.slice(2, 4), 16) / 255,
            parseInt(h.slice(4, 6), 16) / 255,
            parseInt(h.slice(6, 8), 16) / 255,
            parseInt(h.slice(0, 2), 16) / 255
        );
    }
    return null;
}

function resolveColor(c, rgbaFn) {
    if (c !== undefined && c !== null && c.r !== undefined) return c;
    return parseHexColor(c, rgbaFn);
}

/** Return color `c` with clamped alpha `a` (supports QML colors and #hex strings). */
export function alpha(c, a, rgbaFn) {
    const col = resolveColor(c, rgbaFn);
    if (!col) return rgbaFn(0, 0, 0, 0);
    const val = (typeof a !== "number" || isNaN(a)) ? 1.0 : Math.max(0.0, Math.min(1.0, a));
    return rgbaFn(col.r, col.g, col.b, val);
}

/** Blend `c1` -> `c2` by `t` in approximate linear RGB space. */
export function blend(c1, c2, t, rgbaFn) {
    const col1 = resolveColor(c1, rgbaFn);
    const col2 = resolveColor(c2, rgbaFn);
    if (!col1) return col2 ?? rgbaFn(0, 0, 0, 0);
    if (!col2) return col1;

    const f = (typeof t !== "number" || isNaN(t)) ? 0.0 : Math.max(0.0, Math.min(1.0, t));
    const inv = 1.0 - f;

    return rgbaFn(
        Math.sqrt((col1.r * col1.r * inv) + (col2.r * col2.r * f)),
        Math.sqrt((col1.g * col1.g * inv) + (col2.g * col2.g * f)),
        Math.sqrt((col1.b * col1.b * inv) + (col2.b * col2.b * f)),
        (col1.a * inv) + (col2.a * f)
    );
}

/** Blend state layer `contentColor` over `baseColor` at `ratio`. */
export function stateColor(baseColor, contentColor, ratio, fallbackOnSurface, rgbaFn) {
    const hasContent = contentColor !== undefined && contentColor !== null && contentColor !== "";
    return blend(baseColor, hasContent ? contentColor : fallbackOnSurface, ratio, rgbaFn);
}

/** Semantic battery fill color based on level and charging state. */
export function getBatteryColor(pct, isCharging, t) {
    if (isCharging) return t.primary;
    const p = (pct === undefined || isNaN(pct)) ? 100 : pct;
    if (p <= 15) return t.error;
    if (p <= 30) return t.warn;
    return t.on_surface;
}

export const BAR_STYLES = Object.freeze([
    { id: "solid",       label: "solid",       desc: "opaque surface container matching active palette" },
    { id: "glass",       label: "glass",       desc: "low-alpha smoked surface with top highlight" },
    { id: "frosted",     label: "frosted",     desc: "higher-density glass with firmer border contrast" },
    { id: "translucent", label: "translucent", desc: "balanced semi-transparent panel over wallpaper" },
    { id: "tinted",      label: "tinted",      desc: "primary container fill with subtle accent halo" },
    { id: "outlined",    label: "outlined",    desc: "high-contrast backing with primary accent strokes" },
    { id: "oled",        label: "oled",        desc: "deep tinted low-luminance surfaces without dead pitch black" },
    { id: "monochrome",  label: "monochrome",  desc: "flat matte tonal surface with subtle rules" },
    { id: "islands",     label: "islands",     desc: "detached floating zone capsules with gap spacing" }
]);

const VALID_BAR_STYLES = Object.freeze({
    solid: true, glass: true, frosted: true, translucent: true,
    tinted: true, outlined: true, oled: true, monochrome: true, islands: true
});

/** Validate `barStyle` ID against supported presets, falling back to `"solid"`. */
export function normalizeBarStyle(bs) {
    const s = String(bs ?? "solid").trim().toLowerCase();
    return VALID_BAR_STYLES[s] ? s : "solid";
}

/** Validate `cornerColorMode` value (`bar` | `theme` | `accent` | `oled`). */
export function normalizeCornerColorMode(cm) {
    const s = String(cm ?? "bar").trim().toLowerCase();
    return (s === "bar" || s === "theme" || s === "accent" || s === "oled") ? s : "bar";
}

const OLED_RULES = {
    barBg:            (t, a) => t.isLightMode ? blend(t.surface_container_lowest, "#fafafa", 0.55, t.rgba) : blend(t.surface_container_lowest, "#060606", 0.55, t.rgba),
    barBorderColor:   (t, a) => a(t.outline_variant, t.isLightMode ? 0.55 : 0.34),
    widgetBg:         (t, a) => t.isLightMode ? blend(t.surface_container_low, "#f2f2f2", 0.50, t.rgba) : blend(t.surface_container_low, "#0e0e0e", 0.50, t.rgba),
    widgetHover:      (t, a) => t.isLightMode ? blend(t.surface_container, "#e6e6e6", 0.45, t.rgba) : blend(t.surface_container, "#181818", 0.45, t.rgba),
    widgetActive:     (t, a) => a(t.primary_container, t.isLightMode ? 0.72 : 0.68),
    widgetBorder:     (t, a) => a(t.outline_variant, t.isLightMode ? 0.48 : 0.30),
    popupBg:          (t, a) => t.isLightMode ? blend(t.surface_container_lowest, "#fafafa", 0.50, t.rgba) : blend(t.surface_container_lowest, "#080808", 0.50, t.rgba),
    popupBorderColor: (t, a) => a(t.outline_variant, t.isLightMode ? 0.60 : 0.38),
    cardBg:           (t, a) => t.isLightMode ? blend(t.surface_container_low, "#f3f3f3", 0.50, t.rgba) : blend(t.surface_container_low, "#101010", 0.50, t.rgba),
    cardBorder:       (t, a) => a(t.outline_variant, t.isLightMode ? 0.45 : 0.28),
    pillBg:           (t, a) => t.isLightMode ? blend(t.surface_container_low, "#f2f2f2", 0.50, t.rgba) : blend(t.surface_container_low, "#121212", 0.50, t.rgba),
    pillHover:        (t, a) => t.isLightMode ? blend(t.surface_container_high, "#e6e6e6", 0.45, t.rgba) : blend(t.surface_container_high, "#1c1c1c", 0.45, t.rgba),
    pillBorder:       (t, a) => a(t.outline_variant, t.isLightMode ? 0.50 : 0.32)
};

const ROLE_RULES = {
    barBg: {
        solid:       (t, a) => a(t.surface_container_low, 0.95),
        glass:       (t, a) => a(t.surface_container_lowest, Math.min(1.0, (t.isLightMode ? 0.68 : 0.40) * t.glassAlphaScale + t.adaptiveAlphaBoost)),
        frosted:     (t, a) => a(t.surface_container_lowest, Math.min(1.0, (t.isLightMode ? 0.78 : 0.55) * t.glassAlphaScale + t.adaptiveAlphaBoost)),
        outlined:    (t, a) => t.isLightMode ? a(t.surface_container_lowest, 0.94) : a("#050508", 0.94),
        islands:     (t, a) => a(t.surface_container_low, Math.min(1.0, 0.88 + t.adaptiveAlphaBoost)),
        translucent: (t, a) => a(t.surface_container_low, Math.min(1.0, (t.isLightMode ? 0.80 : 0.70) * t.surfaceScale + t.adaptiveAlphaBoost)),
        tinted:      (t, a) => a(t.surface_container_lowest, 0.90),
        monochrome:  (t)    => t.surface_container_highest,
        fallback:    (t)    => t.surface_container_low
    },
    barBorderColor: {
        solid:       (t, a) => a(t.outline_variant, 0.40),
        glass:       (t, a) => t.isLightMode ? a(t.outline_variant, 0.52) : t.rgba(1, 1, 1, Math.min(0.45, 0.16 * t.glassBorderBoost)),
        frosted:     (t, a) => t.isLightMode ? a(t.outline_variant, 0.65) : t.rgba(1, 1, 1, Math.min(0.55, 0.24 * t.glassBorderBoost)),
        outlined:    (t)    => t.primary,
        islands:     (t, a) => a(t.outline_variant, 0.45),
        tinted:      (t)    => t.primary,
        translucent: (t, a) => a(t.outline_variant, 0.35),
        fallback:    (t, a) => a(t.outline_variant, 0.50)
    },
    widgetBg: {
        solid:       (t, a) => a(t.surface_container_high, Math.min(1.0, (t.isLightMode ? 0.75 : 0.60) * t.surfaceScale)),
        glass:       (t, a) => a(t.surface_container_high, Math.min(1.0, (t.isLightMode ? 0.55 : 0.28) * t.glassAlphaScale * t.surfaceScale)),
        frosted:     (t, a) => a(t.surface_container_high, Math.min(1.0, (t.isLightMode ? 0.68 : 0.38) * t.glassAlphaScale * t.surfaceScale)),
        outlined:    (t, a) => a(t.surface_container_lowest, Math.min(1.0, 0.85 * t.surfaceScale)),
        islands:     (t, a) => a(t.surface_container_high, Math.min(1.0, (t.isLightMode ? 0.65 : 0.50) * t.surfaceScale)),
        translucent: (t, a) => a(t.surface_container_high, Math.min(1.0, (t.isLightMode ? 0.58 : 0.40) * t.surfaceScale)),
        tinted:      (t, a) => a(t.primary_container, Math.min(1.0, 0.65 * t.surfaceScale)),
        monochrome:  (t)    => t.surface_container_high,
        fallback:    (t)    => t.surface_container_low
    },
    widgetHover: {
        solid:       (t, a) => a(t.surface_container_highest, 0.85),
        glass:       (t, a) => a(t.surface_container_highest, t.isLightMode ? 0.72 : 0.48),
        frosted:     (t, a) => a(t.surface_container_highest, t.isLightMode ? 0.82 : 0.60),
        outlined:    (t, a) => a(t.primary_container, 0.50),
        islands:     (t, a) => a(t.surface_container_highest, 0.70),
        translucent: (t, a) => a(t.surface_container_highest, 0.65),
        tinted:      (t, a) => a(t.primary, 0.35),
        monochrome:  (t)    => t.surface_container_highest,
        fallback:    (t)    => t.surface_container_highest
    },
    widgetActive: {
        solid:       (t, a) => a(t.primary_container, 0.90),
        glass:       (t, a) => a(t.surface_container_highest, t.isLightMode ? 0.85 : 0.65),
        frosted:     (t, a) => a(t.surface_container_highest, t.isLightMode ? 0.90 : 0.80),
        outlined:    (t, a) => a(t.primary, 0.45),
        islands:     (t, a) => a(t.surface_container_highest, 0.90),
        translucent: (t, a) => a(t.surface_container_highest, 0.85),
        tinted:      (t, a) => a(t.primary, 0.55),
        monochrome:  (t, a) => a(t.on_surface, 0.20),
        fallback:    (t)    => t.surface_container_highest
    },
    widgetBorder: {
        solid:       (t, a) => a(t.outline_variant, 0.40),
        glass:       (t, a) => t.isLightMode ? a(t.outline_variant, 0.52) : t.rgba(1, 1, 1, 0.12),
        frosted:     (t, a) => t.isLightMode ? a(t.outline_variant, 0.65) : t.rgba(1, 1, 1, 0.20),
        outlined:    (t, a) => a(t.primary, 0.60),
        islands:     (t, a) => a(t.outline_variant, 0.40),
        translucent: (t, a) => a(t.outline_variant, 0.35),
        tinted:      (t, a) => a(t.primary, 0.70),
        monochrome:  (t, a) => a(t.outline, 0.40),
        fallback:    (t, a) => a(t.outline_variant, 0.50)
    },
    popupBg: {
        solid:       (t, a) => a(t.surface_container_low, 0.96),
        glass:       (t, a) => a(t.surface_container_lowest, Math.min(1.0, (t.isLightMode ? 0.86 : 0.60) * t.glassAlphaScale + t.adaptiveAlphaBoost)),
        frosted:     (t, a) => a(t.surface_container_lowest, Math.min(1.0, (t.isLightMode ? 0.92 : 0.75) * t.glassAlphaScale + t.adaptiveAlphaBoost)),
        outlined:    (t, a) => t.isLightMode ? a(t.surface_container_lowest, 0.96) : a("#07070b", 0.96),
        islands:     (t, a) => a(t.surface_container_low, Math.min(1.0, 0.92 + t.adaptiveAlphaBoost)),
        translucent: (t, a) => a(t.surface_container_low, Math.min(1.0, (t.isLightMode ? 0.88 : 0.80) * t.surfaceScale + t.adaptiveAlphaBoost)),
        tinted:      (t, a) => a(t.surface_container_lowest, 0.95),
        monochrome:  (t)    => t.surface_container_low,
        fallback:    (t)    => t.surface_container_low
    },
    popupBorderColor: {
        solid:       (t, a) => a(t.outline_variant, 0.45),
        glass:       (t, a) => t.isLightMode ? a(t.outline_variant, 0.65) : t.rgba(1, 1, 1, Math.min(0.45, 0.18 * t.glassBorderBoost)),
        frosted:     (t, a) => t.isLightMode ? a(t.outline_variant, 0.65) : t.rgba(1, 1, 1, Math.min(0.55, 0.26 * t.glassBorderBoost)),
        outlined:    (t)    => t.primary,
        islands:     (t, a) => a(t.outline_variant, 0.50),
        tinted:      (t, a) => a(t.primary, 0.85),
        translucent: (t, a) => a(t.outline_variant, 0.40),
        monochrome:  (t, a) => a(t.outline, 0.45),
        fallback:    (t, a) => a(t.outline_variant, 0.50)
    },
    cardBg: {
        solid:       (t, a) => a(t.surface_container_high, Math.min(1.0, (t.isLightMode ? 0.85 : 0.75) * t.surfaceScale)),
        glass:       (t, a) => a(t.surface_container_high, Math.min(1.0, (t.isLightMode ? 0.65 : 0.30) * t.glassAlphaScale * t.surfaceScale)),
        frosted:     (t, a) => a(t.surface_container_high, Math.min(1.0, (t.isLightMode ? 0.76 : 0.45) * t.glassAlphaScale * t.surfaceScale)),
        outlined:    (t, a) => a(t.surface_container_low, Math.min(1.0, 0.75 * t.surfaceScale)),
        islands:     (t, a) => a(t.surface_container_high, Math.min(1.0, (t.isLightMode ? 0.75 : 0.60) * t.surfaceScale)),
        translucent: (t, a) => a(t.surface_container_high, Math.min(1.0, (t.isLightMode ? 0.68 : 0.50) * t.surfaceScale)),
        tinted:      (t, a) => a(t.primary_container, Math.min(1.0, 0.45 * t.surfaceScale)),
        monochrome:  (t)    => t.surface_container_high,
        fallback:    (t)    => t.surface_container_high
    },
    cardBorder: {
        solid:       (t, a) => a(t.outline_variant, 0.35),
        glass:       (t, a) => t.isLightMode ? a(t.outline_variant, 0.52) : t.rgba(1, 1, 1, 0.12),
        frosted:     (t, a) => t.isLightMode ? a(t.outline_variant, 0.65) : t.rgba(1, 1, 1, 0.20),
        outlined:    (t, a) => a(t.primary, 0.50),
        islands:     (t, a) => a(t.outline_variant, 0.35),
        translucent: (t, a) => a(t.outline_variant, 0.30),
        tinted:      (t, a) => a(t.primary, 0.60),
        monochrome:  (t, a) => a(t.outline, 0.35),
        fallback:    (t, a) => a(t.outline_variant, 0.40)
    },
    pillBg: {
        solid:       (t, a) => a(t.surface_container_high, t.isLightMode ? 0.78 : 0.65),
        glass:       (t, a) => a(t.surface_container_high, t.isLightMode ? 0.62 : 0.25),
        frosted:     (t, a) => a(t.surface_container_high, t.isLightMode ? 0.74 : 0.35),
        outlined:    (t, a) => a(t.surface_container_low, 0.60),
        islands:     (t, a) => a(t.surface_container_high, t.isLightMode ? 0.68 : 0.50),
        translucent: (t, a) => a(t.surface_container_high, t.isLightMode ? 0.62 : 0.45),
        tinted:      (t, a) => a(t.primary, 0.22),
        monochrome:  (t)    => t.surface_container,
        fallback:    (t)    => t.surface_container_high
    },
    pillHover: {
        solid:       (t, a) => a(t.surface_container_highest, 0.85),
        glass:       (t, a) => a(t.surface_container_highest, t.isLightMode ? 0.78 : 0.45),
        frosted:     (t, a) => a(t.surface_container_highest, t.isLightMode ? 0.85 : 0.55),
        outlined:    (t, a) => a(t.primary_container, 0.40),
        islands:     (t, a) => a(t.surface_container_highest, 0.65),
        translucent: (t, a) => a(t.surface_container_highest, 0.70),
        tinted:      (t, a) => a(t.primary, 0.40),
        monochrome:  (t)    => t.surface_container_highest,
        fallback:    (t)    => t.surface_container_highest
    },
    pillBorder: {
        solid:       (t, a) => a(t.outline_variant, 0.35),
        glass:       (t, a) => t.isLightMode ? a(t.outline_variant, 0.52) : t.rgba(1, 1, 1, 0.14),
        frosted:     (t, a) => t.isLightMode ? a(t.outline_variant, 0.65) : t.rgba(1, 1, 1, 0.22),
        outlined:    (t, a) => a(t.primary, 0.75),
        islands:     (t, a) => a(t.outline_variant, 0.30),
        translucent: (t, a) => a(t.outline_variant, 0.25),
        tinted:      (t, a) => a(t.primary, 0.85),
        monochrome:  (t, a) => a(t.outline, 0.35),
        fallback:    (t)    => t.rgba(0, 0, 0, 0)
    }
};

/** Resolve surface/border role color for the active `barStyle` preset `bs`. */
export function getStyleColor(role, bs, t) {
    const style = normalizeBarStyle(bs);
    const rules = ROLE_RULES[role];
    if (!rules) return t.surface_container_low;

    if (style === "oled" && OLED_RULES[role]) {
        const a = (hex, op) => alpha(hex, op, t.rgba);
        return OLED_RULES[role](t, a);
    }

    const gl = Number.isFinite(Number(t.glassmorphismLevel)) ? Math.max(0.1, Math.min(1.0, Number(t.glassmorphismLevel))) : 0.85;
    const so = Number.isFinite(Number(t.surfaceOpacity)) ? Math.max(0.2, Math.min(1.0, Number(t.surfaceOpacity))) : 0.90;
    const normT = Object.assign({}, t, {
        glassAlphaScale: Math.max(0.45, 1.35 - 0.42 * gl),
        glassBorderBoost: Math.max(0.50, gl / 0.85),
        surfaceScale: so / 0.90
    });

    const alphaFn = (c, op) => alpha(c, op, t.rgba);
    const fn = rules[style] ?? rules.fallback;
    return fn(normT, alphaFn);
}
