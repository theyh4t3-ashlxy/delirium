// theme/fonts.mjs — variable font axis inspection, weight clamping & Qt Font weight resolver

export const FALLBACK_FONT_AXES = Object.freeze({
    "google sans flex":  { opsz: { min: 1, def: 18, max: 144 }, wdth: { min: 25, def: 100, max: 151 }, wght: { min: 1, def: 400, max: 1000 }, ROND: { min: 0, def: 0, max: 100 }, slnt: { min: -10, def: 0, max: 0 } },
    "segoe ui variable": { wght: { min: 300, def: 400, max: 700 }, opsz: { min: 5, def: 10.5, max: 36 } },
    "cascadia mono":     { wght: { min: 200, def: 400, max: 700 } },
    "noto sans":         { wght: { min: 100, def: 400, max: 900 }, wdth: { min: 62.5, def: 100, max: 100 } },
    "noto sans mono":    { wght: { min: 100, def: 400, max: 900 }, wdth: { min: 62.5, def: 100, max: 100 } },
    "bahnschrift":       { wght: { min: 300, def: 400, max: 700 }, wdth: { min: 75, def: 100, max: 100 } },
    "adwaita sans":      { opsz: { min: 14, def: 14, max: 32 }, wght: { min: 100, def: 400, max: 900 } }
});

/** Parse `tag:min:def:max;...` output from `scripts/fonts.py inspect`. */
export function parseAxesSpec(specStr) {
    const out = {};
    if (!specStr || String(specStr).trim() === "") return out;
    const parts = String(specStr).split(";");
    for (let i = 0; i < parts.length; i++) {
        const p = parts[i].trim().split(":");
        if (p.length >= 4) {
            const tag = p[0];
            const mn = parseFloat(p[1]), df = parseFloat(p[2]), mx = parseFloat(p[3]);
            if (tag && !isNaN(mn) && !isNaN(df) && !isNaN(mx)) {
                out[tag] = { min: mn, def: df, max: mx };
            }
        }
    }
    return out;
}

/** Merge `fonts.py inspect` output lines into a family->axes lookup table. */
export function mergeInspectedAxes(existing, recs) {
    if (!recs || recs.length === 0) return existing;
    const next = Object.assign({}, existing);
    for (let i = 0; i < recs.length; i++) {
        const r = recs[i];
        if (r && r.family) {
            next[String(r.family).trim().toLowerCase()] = parseAxesSpec(r.axes || "");
        }
    }
    return next;
}

/** Resolve font variation axis specs from inspected families or built-in fallbacks. */
export function axesSpecForFamily(familyName, inspectedByFamily) {
    const key = String(familyName || "").trim().toLowerCase();
    if (!key) return {};
    if (inspectedByFamily && inspectedByFamily[key] !== undefined) return inspectedByFamily[key];
    return FALLBACK_FONT_AXES[key] ?? {};
}

/** Return clamped `[min, max]` weight bounds for a parsed axis spec. */
export function weightBounds(varAxes) {
    if (!varAxes || !varAxes.wght) return { min: 100, max: 900 };
    return {
        min: Math.max(100, Math.round(varAxes.wght.min)),
        max: Math.min(950, Math.round(varAxes.wght.max))
    };
}

/** Clamp a font weight into resolved axis bounds. */
export function clampWeight(w, bounds) {
    const min = bounds ? bounds.min : 100;
    const max = bounds ? bounds.max : 900;
    return Math.max(min, Math.min(max, Math.round(w)));
}

/** Build a Qt `font.variableAxes` map for a target pixel size and axis spec. */
export function buildAxes(spec, pxSize, isDisplay, isMono, opts) {
    if (!spec || Object.keys(spec).length === 0) return {};
    const axes = {};
    if (spec.opsz !== undefined) {
        const rawOpsz = opts.opticalAuto
            ? (Math.max(5, Number(pxSize) || 11) * (isDisplay ? 1.25 : 1.0))
            : (opts.opticalSize ?? spec.opsz.def);
        axes.opsz = Math.max(spec.opsz.min, Math.min(spec.opsz.max, Math.round(rawOpsz * 10) / 10));
    }
    if (spec.wdth !== undefined) {
        const rawW = isMono ? opts.monoWidth : opts.width;
        axes.wdth = Math.max(spec.wdth.min, Math.min(spec.wdth.max, Math.round(rawW * 10) / 10));
    }
    if (!isMono && spec.ROND !== undefined) {
        axes.ROND = Math.max(spec.ROND.min, Math.min(spec.ROND.max, Math.round(opts.roundness)));
    }
    if (!isMono && spec.slnt !== undefined) {
        axes.slnt = Math.max(spec.slnt.min, Math.min(spec.slnt.max, Math.round(opts.slant * 10) / 10));
    }
    return axes;
}

/** Map symbolic weight names to Qt Font weight enum constants. */
export function getFontWeight(weight, FontObj) {
    if (!weight || typeof weight !== "string") return FontObj.Normal;
    const map = {
        thin:       FontObj.Thin,
        extralight: FontObj.ExtraLight,
        ultralight: FontObj.ExtraLight,
        light:      FontObj.Light,
        normal:     FontObj.Normal,
        regular:    FontObj.Normal,
        medium:     FontObj.Medium,
        demibold:   FontObj.DemiBold,
        semibold:   FontObj.DemiBold,
        bold:       FontObj.Bold,
        extrabold:  FontObj.ExtraBold,
        ultrabold:  FontObj.ExtraBold,
        black:      FontObj.Black,
        heavy:      FontObj.Black
    };
    return map[weight.toLowerCase().trim()] ?? FontObj.Normal;
}
