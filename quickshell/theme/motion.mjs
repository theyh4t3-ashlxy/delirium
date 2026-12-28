// theme/motion.mjs — speed multipliers, bezier curve tokens & Qt Easing resolver

const SPEED_MULTS = Object.freeze({
    instant: 0.01,
    snappy: 0.7,
    hyper: 0.4,
    chill: 1.6,
    hyprland: 0.85,
    normal: 1.0
});

/** Map named animation speed preset (`instant`/`snappy`/`hyper`/`chill`/`hyprland`) to factor. */
export function getSpeedMult(speed) {
    return SPEED_MULTS[speed ?? "normal"] ?? 1.0;
}

/** Resolve entrance Qt Easing enum constant from curve & speed preset. */
export function getEntranceEasing(animCurve, animSpeed, EasingEnum) {
    if (animCurve === "expressive" || animCurve === "hyprland" || animCurve === "back" || animSpeed === "hyprland") {
        return EasingEnum.OutBack;
    }
    return animCurve === "snappy" ? EasingEnum.OutQuad : EasingEnum.OutCubic;
}

/** Resolve exit Qt Easing enum constant from active curve preset. */
export function getExitEasing(animCurve, EasingEnum) {
    return animCurve === "snappy" ? EasingEnum.InQuad : EasingEnum.InCubic;
}

export const BEZIERS = Object.freeze({
    // synced with hypr/anims.lua delirium motion profile (lucidIn, silkOut, focusGlide)
    hyprland:          [0.18, 0.00, 0.36, 0.99, 1.0, 1.0],
    hyprlandExit:      [0.23, 0.83, 0.70, 0.99, 1.0, 1.0],
    lucidIn:           [0.18, 0.00, 0.36, 0.99, 1.0, 1.0],
    silkOut:           [0.23, 0.83, 0.70, 0.99, 1.0, 1.0],
    focusGlide:        [0.24, 0.19, 0.19, 0.99, 1.0, 1.0],
    smooth:            [0.16, 1.0, 0.3, 1.0, 1.0, 1.0],
    snappy:            [0.2, 0.0, 0.0, 1.0, 1.0, 1.0],
    expressive:        [0.1, 1.15, 0.2, 1.0, 1.0, 1.0],
    standard:          [0.25, 0.1, 0.25, 1.0, 1.0, 1.0],
    expressiveFast:           [0.38, 1.25, 0.25, 1.0, 1.0, 1.0],
    expressiveDefault:        [0.34, 1.45, 0.22, 1.0, 1.0, 1.0],
    expressiveSlow:           [0.25, 1.35, 0.15, 1.0, 1.0, 1.0],
    expressiveSpatialFast:    [0.42, 1.67, 0.21, 0.90, 1.0, 1.0],
    expressiveSpatialDefault: [0.38, 1.21, 0.22, 1.00, 1.0, 1.0],
    expressiveSpatialSlow:    [0.39, 1.29, 0.35, 0.98, 1.0, 1.0],
    expressiveEffectsFast:    [0.31, 0.94, 0.34, 1.00, 1.0, 1.0],
    expressiveEffectsDefault: [0.34, 0.80, 0.34, 1.00, 1.0, 1.0],
    expressiveEffectsSlow:    [0.34, 0.88, 0.34, 1.00, 1.0, 1.0],
    emphasized:               [0.20, 0.0, 0.0, 1.0, 1.0, 1.0],
    emphasizedDecel:          [0.05, 0.7, 0.1, 1.0, 1.0, 1.0],
    emphasizedAccel:          [0.30, 0.0, 0.8, 0.15, 1.0, 1.0]
});

export const SPRINGS = Object.freeze({
    fastSpatial:    Object.freeze({ spring: 4.5, damping: 0.35, composeDamping: 0.6, composeStiffness: 800 }),
    defaultSpatial: Object.freeze({ spring: 3.2, damping: 0.40, composeDamping: 0.8, composeStiffness: 380 }),
    slowSpatial:    Object.freeze({ spring: 2.2, damping: 0.45, composeDamping: 0.8, composeStiffness: 200 }),
    gentleNoBounce: Object.freeze({ spring: 1.6, damping: 0.95 })
});

const CURVE_ALIASES = Object.freeze({
    hyprland:             BEZIERS.hyprland,
    smooth:               BEZIERS.smooth,
    cubic:                BEZIERS.smooth,
    snappy:               BEZIERS.snappy,
    expressive:           BEZIERS.expressive,
    "expressive-fast":            BEZIERS.expressiveFast,
    "expressive-default":         BEZIERS.expressiveDefault,
    "expressive-slow":            BEZIERS.expressiveSlow,
    "expressive-spatial-fast":    BEZIERS.expressiveSpatialFast,
    "expressive-spatial-default": BEZIERS.expressiveSpatialDefault,
    "expressive-spatial-slow":    BEZIERS.expressiveSpatialSlow,
    "expressive-effects-fast":    BEZIERS.expressiveEffectsFast,
    "expressive-effects-default": BEZIERS.expressiveEffectsDefault,
    "expressive-effects-slow":    BEZIERS.expressiveEffectsSlow,
    emphasized:           BEZIERS.emphasized,
    "emphasized-decel":   BEZIERS.emphasizedDecel,
    "emphasized-accel":   BEZIERS.emphasizedAccel,
    linear:               [0.0, 0.0, 1.0, 1.0, 1.0, 1.0]
});

const EASING_FAMILY = Object.freeze({
    quad:       "Quad",
    snappy:     "Quad",
    quart:      "Quart",
    quint:      "Quint",
    sine:       "Sine",
    expo:       "Expo",
    circ:       "Circ",
    back:       "Back",
    expressive: "Back",
    elastic:    "Elastic",
    bounce:     "Bounce"
});

const EASING_DIR = Object.freeze({
    in:     "In",
    inout:  "InOut",
    in_out: "InOut",
    outin:  "OutIn",
    out_in: "OutIn"
});

/** Resolve a 6-element QML Easing.bezierCurve array from name, CSS string, or array. */
export function getBezierPoints(curve) {
    if (!curve) return BEZIERS.standard;
    if (Array.isArray(curve)) {
        if (curve.length >= 6) return [Number(curve[0]), Number(curve[1]), Number(curve[2]), Number(curve[3]), Number(curve[4]), Number(curve[5])];
        if (curve.length >= 4) return [Number(curve[0]), Number(curve[1]), Number(curve[2]), Number(curve[3]), 1.0, 1.0];
    }
    if (typeof curve !== "string") return BEZIERS.standard;

    const c = curve.trim().toLowerCase();
    if (CURVE_ALIASES[c]) return CURVE_ALIASES[c];

    const m = c.match(/^(?:cubic-bezier\s*\(\s*)?([0-9.-]+)\s*,\s*([0-9.-]+)\s*,\s*([0-9.-]+)\s*,\s*([0-9.-]+)(?:\s*\))?$/);
    if (m) {
        const p1 = parseFloat(m[1]), p2 = parseFloat(m[2]), p3 = parseFloat(m[3]), p4 = parseFloat(m[4]);
        if (!isNaN(p1) && !isNaN(p2) && !isNaN(p3) && !isNaN(p4)) {
            return [p1, p2, p3, p4, 1.0, 1.0];
        }
    }
    return BEZIERS.standard;
}

/** Map curve family + direction (`in`/`out`/`inout`/`outin`) to Qt Easing enum value. */
export function getEasing(curve, type, EasingEnum) {
    const c = (curve ?? "cubic").toLowerCase();
    const t = (type ?? "out").toLowerCase();

    if (c === "linear") return EasingEnum.Linear;
    if (c === "bezier" || c === "spline" || c === "bezierspline") return EasingEnum.BezierSpline;

    const family = EASING_FAMILY[c] ?? "Cubic";
    const dir = EASING_DIR[t] ?? "Out";
    return EasingEnum[dir + family] ?? EasingEnum.OutCubic;
}
