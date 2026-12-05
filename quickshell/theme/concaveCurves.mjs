// theme/concaveCurves.mjs — unified GPU vector curve & contour builders for concave corners, scoops, popups & notifications

export const CORNER_STYLE_OPTIONS = Object.freeze([
    { label: "g2 continuous", value: "continuous-bezier" },
    { label: "cubic circle", value: "cubic" },
    { label: "squircle", value: "squircle" },
    { label: "hyperbolic", value: "hyperbolic" },
    { label: "stepped pixel", value: "stepped" },
    { label: "chamfer 45°", value: "chamfer" },
    { label: "flared", value: "flared" },
    { label: "sharp 90°", value: "sharp" }
]);

export const SCOOP_OUTLINE_COLOR_OPTIONS = Object.freeze([
    { label: "auto", value: "auto" },
    { label: "accent", value: "accent" },
    { label: "surface", value: "surface" },
    { label: "highlight", value: "highlight" },
    { label: "contrast", value: "oled" }
]);

export function clamp(v, lo, hi) {
    const n = Number(v);
    if (!Number.isFinite(n)) return lo;
    return Math.max(lo, Math.min(hi, n));
}

export function fmt(n) {
    if (!Number.isFinite(n)) return "0";
    const r = Math.abs(n) < 1e-4 ? 0 : n;
    return r.toFixed(3).replace(/\.?0+$/, "");
}

export function normalizeCornerStyle(style) {
    const s = String(style ?? "cubic").trim().toLowerCase();
    if (s === "g2") return "continuous-bezier";
    if (s === "continuous-bezier" || s === "cubic" || s === "squircle" || s === "flared"
        || s === "hyperbolic" || s === "stepped" || s === "chamfer" || s === "sharp") {
        return s;
    }
    return "cubic";
}

export function isSharpStyle(style) {
    return normalizeCornerStyle(style) === "sharp";
}

export function resolveTension(style, customTension, smoothing) {
    const st = normalizeCornerStyle(style);
    const sm = clamp(smoothing ?? 0.7, 0.0, 1.0);
    if (st === "squircle") return clamp(0.72 + (sm - 0.7) * 0.14, 0.62, 0.84);
    if (st === "flared") return clamp(0.38 - (sm - 0.7) * 0.08, 0.24, 0.46);
    if (st === "continuous-bezier") return clamp(0.58 + (sm - 0.7) * 0.10, 0.48, 0.68);
    const base = Number(customTension);
    return Number.isFinite(base) ? clamp(base, 0.10, 0.95) : 0.5522847498307936;
}

/**
 * Emit SVG path commands from current point (x0, y0) around corner vertex (cx, cy) to (x1, y1).
 * Handles continuous-bezier (G2 dual-cubic clothoid), cubic, squircle, flared, hyperbolic, stepped, chamfer, and sharp.
 */
export function curveSegmentSvg(x0, y0, cx, cy, x1, y1, style, customTension, smoothing) {
    if (Math.hypot(x1 - x0, y1 - y0) < 0.05) {
        return "L " + fmt(x1) + " " + fmt(y1);
    }

    const st = normalizeCornerStyle(style);
    const sm = clamp(smoothing ?? 0.7, 0.0, 1.0);

    if (st === "sharp") {
        return "L " + fmt(cx) + " " + fmt(cy) + " L " + fmt(x1) + " " + fmt(y1);
    }
    if (st === "chamfer") {
        return "L " + fmt(x1) + " " + fmt(y1);
    }
    if (st === "stepped") {
        const steps = Math.max(2, Math.round(2 + sm * 2.0));
        const ux = x0 - cx, uy = y0 - cy;
        const vx = x1 - cx, vy = y1 - cy;
        const cmds = [];
        for (let i = 1; i <= steps; i++) {
            const prevU = 1.0 - (i - 1) / steps;
            const nextU = 1.0 - i / steps;
            const curV = i / steps;
            cmds.push("L " + fmt(cx + ux * prevU + vx * curV) + " " + fmt(cy + uy * prevU + vy * curV));
            cmds.push("L " + fmt(cx + ux * nextU + vx * curV) + " " + fmt(cy + uy * nextU + vy * curV));
        }
        return cmds.join(" ");
    }
    if (st === "hyperbolic") {
        const f = clamp(0.20 - (sm - 0.5) * 0.08, 0.10, 0.28);
        const hx = cx + (x0 + x1 - 2.0 * cx) * f;
        const hy = cy + (y0 + y1 - 2.0 * cy) * f;
        return "Q " + fmt(hx) + " " + fmt(hy) + " " + fmt(x1) + " " + fmt(y1);
    }
    if (st === "continuous-bezier") {
        // symmetric G2 dual-cubic fairing: zero curvature (k=0) at both straight-edge endpoints
        const m = clamp(0.2929 - sm * 0.06, 0.21, 0.30);
        const c2 = 2.0 * m;
        const c1 = 1.0 - (1.0 - c2) * 0.54;
        const ux = x0 - cx, uy = y0 - cy;
        const vx = x1 - cx, vy = y1 - cy;
        const mx = cx + m * (ux + vx);
        const my = cy + m * (uy + vy);
        const p1x = cx + c1 * ux, p1y = cy + c1 * uy;
        const p2x = cx + c2 * ux, p2y = cy + c2 * uy;
        const q1x = cx + c2 * vx, q1y = cy + c2 * vy;
        const q2x = cx + c1 * vx, q2y = cy + c1 * vy;
        return "C " + fmt(p1x) + " " + fmt(p1y) + " " + fmt(p2x) + " " + fmt(p2y) + " " + fmt(mx) + " " + fmt(my)
             + " C " + fmt(q1x) + " " + fmt(q1y) + " " + fmt(q2x) + " " + fmt(q2y) + " " + fmt(x1) + " " + fmt(y1);
    }

    const t = resolveTension(st, customTension, sm);
    const c1x = x0 + (cx - x0) * t;
    const c1y = y0 + (cy - y0) * t;
    const c2x = x1 + (cx - x1) * t;
    const c2y = y1 + (cy - y1) * t;
    return "C " + fmt(c1x) + " " + fmt(c1y) + " " + fmt(c2x) + " " + fmt(c2y) + " " + fmt(x1) + " " + fmt(y1);
}

/**
 * Closed fill SVG path for a single ConcaveCorner bounding box (w x h).
 * flipX=false, flipY=false fills the top-left corner fillet pointing down-right.
 */
export function buildCornerFillPath(w, h, flipX, flipY, style, customTension, smoothing) {
    if (w <= 0 || h <= 0) return "";
    const cx = flipX ? w : 0;
    const cy = flipY ? h : 0;
    const sx = flipX ? 0 : w;
    const sy = flipY ? h : 0;
    const p2x = flipX ? w : 0;
    const p2y = flipY ? 0 : h;

    return "M " + fmt(sx) + " " + fmt(sy)
         + " L " + fmt(cx) + " " + fmt(cy)
         + " L " + fmt(p2x) + " " + fmt(p2y)
         + " " + curveSegmentSvg(p2x, p2y, cx, cy, sx, sy, style, customTension, smoothing)
         + " Z";
}

/**
 * Open stroke SVG path along the concave curve of a ConcaveCorner box (w x h).
 * insetX/insetY allow shifting the curve into an abutting screen rail (half stroke width) so borders meet seamlessly.
 */
export function buildCornerStrokePath(w, h, flipX, flipY, style, customTension, smoothing, insetX, insetY) {
    if (w <= 0 || h <= 0) return "";
    const ix = Number(insetX ?? 0);
    const iy = Number(insetY ?? 0);
    // normal into filled rail along X (vertical leg at p2) and Y (horizontal leg at s)
    const nx = flipX ? ix : -ix;
    const ny = flipY ? iy : -iy;

    const cx = (flipX ? w : 0) + nx;
    const cy = (flipY ? h : 0) + ny;
    const p2x = (flipX ? w : 0) + nx;
    const p2y = flipY ? 0 : h;
    const sx = flipX ? 0 : w;
    const sy = (flipY ? h : 0) + ny;

    return "M " + fmt(p2x) + " " + fmt(p2y)
         + " " + curveSegmentSvg(p2x, p2y, cx, cy, sx, sy, style, customTension, smoothing);
}

/**
 * Build docked StatusBar fill path and open inner perimeter stroke path.
 * Returns { fillPath, strokePath } in item coordinates (0..W x 0..H).
 */
export function buildDockedBarPaths(opts) {
    const W = Number(opts.W ?? 0);
    const H = Number(opts.H ?? 0);
    const barH = Number(opts.barH ?? 34);
    const r = Math.max(0, Number(opts.r ?? 0));
    const bwL = Math.max(0, Number(opts.bwL ?? 0));
    const bwR = Math.max(0, Number(opts.bwR ?? 0));
    const bwT = Math.max(0, Number(opts.bwT ?? 0));
    const bwB = Math.max(0, Number(opts.bwB ?? 0));
    const sL = Boolean(opts.sL && r > 0);
    const sR = Boolean(opts.sR && r > 0);
    const sT = Boolean(opts.sT && r > 0);
    const sB = Boolean(opts.sB && r > 0);
    const style = normalizeCornerStyle(opts.style);
    const tension = opts.tension;
    const smoothing = opts.smoothing;
    const strokeW = Math.max(0, Number(opts.strokeW ?? 0));
    const half = strokeW * 0.5;

    if (W <= 0 || H <= 0 || barH <= 0) return { fillPath: "", strokePath: "" };

    let fillPath = "";
    let strokePath = "";

    if (opts.isTop) {
        const f = ["M 0 0", "L " + fmt(W) + " 0"];
        if (sR) {
            f.push("L " + fmt(W) + " " + fmt(barH + r));
            if (bwR > 0) f.push("L " + fmt(W - bwR) + " " + fmt(barH + r));
            f.push(curveSegmentSvg(W - bwR, barH + r, W - bwR, barH, W - bwR - r, barH, style, tension, smoothing));
        } else {
            f.push("L " + fmt(W) + " " + fmt(barH));
        }
        f.push("L " + fmt(sL ? (bwL + r) : 0) + " " + fmt(barH));
        if (sL) {
            f.push(curveSegmentSvg(bwL + r, barH, bwL, barH, bwL, barH + r, style, tension, smoothing));
            if (bwL > 0) f.push("L 0 " + fmt(barH + r));
        }
        f.push("Z");
        fillPath = f.join(" ");

        if (strokeW > 0) {
            const yLine = Math.max(half, barH - half);
            const sxL = sL ? (bwL > 0 ? bwL - half : 0) : (bwL > 0 ? bwL - half : 0);
            const sxR = sR ? (bwR > 0 ? W - bwR + half : W) : (bwR > 0 ? W - bwR + half : W);
            const s = [];
            if (sL) {
                s.push("M " + fmt(sxL) + " " + fmt(barH + r));
                s.push(curveSegmentSvg(sxL, barH + r, sxL, yLine, bwL + r, yLine, style, tension, smoothing));
            } else {
                s.push("M " + fmt(sxL) + " " + fmt(yLine));
            }
            s.push("L " + fmt(sR ? (W - bwR - r) : sxR) + " " + fmt(yLine));
            if (sR) {
                s.push(curveSegmentSvg(W - bwR - r, yLine, sxR, yLine, sxR, barH + r, style, tension, smoothing));
            }
            strokePath = s.join(" ");
        }
    } else if (opts.isBottom) {
        const topY = H - barH;
        const f = ["M 0 " + fmt(H), "L " + fmt(W) + " " + fmt(H)];
        if (sR) {
            f.push("L " + fmt(W) + " 0");
            if (bwR > 0) f.push("L " + fmt(W - bwR) + " 0");
            f.push(curveSegmentSvg(W - bwR, 0, W - bwR, topY, W - bwR - r, topY, style, tension, smoothing));
        } else {
            f.push("L " + fmt(W) + " " + fmt(topY));
        }
        f.push("L " + fmt(sL ? (bwL + r) : 0) + " " + fmt(topY));
        if (sL) {
            f.push(curveSegmentSvg(bwL + r, topY, bwL, topY, bwL, 0, style, tension, smoothing));
            if (bwL > 0) f.push("L 0 0");
        }
        f.push("Z");
        fillPath = f.join(" ");

        if (strokeW > 0) {
            const yLine = Math.min(H - half, topY + half);
            const sxL = bwL > 0 ? bwL - half : 0;
            const sxR = bwR > 0 ? W - bwR + half : W;
            const s = [];
            if (sL) {
                s.push("M " + fmt(sxL) + " 0");
                s.push(curveSegmentSvg(sxL, 0, sxL, yLine, bwL + r, yLine, style, tension, smoothing));
            } else {
                s.push("M " + fmt(sxL) + " " + fmt(yLine));
            }
            s.push("L " + fmt(sR ? (W - bwR - r) : sxR) + " " + fmt(yLine));
            if (sR) {
                s.push(curveSegmentSvg(W - bwR - r, yLine, sxR, yLine, sxR, 0, style, tension, smoothing));
            }
            strokePath = s.join(" ");
        }
    } else if (opts.isLeft) {
        const f = ["M 0 0", "L 0 " + fmt(H)];
        if (sB) {
            f.push("L " + fmt(barH + r) + " " + fmt(H));
            if (bwB > 0) f.push("L " + fmt(barH + r) + " " + fmt(H - bwB));
            f.push(curveSegmentSvg(barH + r, H - bwB, barH, H - bwB, barH, H - bwB - r, style, tension, smoothing));
        } else {
            f.push("L " + fmt(barH) + " " + fmt(H));
        }
        f.push("L " + fmt(barH) + " " + fmt(sT ? (bwT + r) : 0));
        if (sT) {
            f.push(curveSegmentSvg(barH, bwT + r, barH, bwT, barH + r, bwT, style, tension, smoothing));
            if (bwT > 0) f.push("L " + fmt(barH + r) + " 0");
        }
        f.push("Z");
        fillPath = f.join(" ");

        if (strokeW > 0) {
            const xLine = Math.max(half, barH - half);
            const syT = bwT > 0 ? bwT - half : 0;
            const syB = bwB > 0 ? H - bwB + half : H;
            const s = [];
            if (sT) {
                s.push("M " + fmt(barH + r) + " " + fmt(syT));
                s.push(curveSegmentSvg(barH + r, syT, xLine, syT, xLine, bwT + r, style, tension, smoothing));
            } else {
                s.push("M " + fmt(xLine) + " " + fmt(syT));
            }
            s.push("L " + fmt(xLine) + " " + fmt(sB ? (H - bwB - r) : syB));
            if (sB) {
                s.push(curveSegmentSvg(xLine, H - bwB - r, xLine, syB, barH + r, syB, style, tension, smoothing));
            }
            strokePath = s.join(" ");
        }
    } else if (opts.isRight) {
        const leftX = W - barH;
        const f = ["M " + fmt(W) + " 0", "L " + fmt(W) + " " + fmt(H)];
        if (sB) {
            f.push("L 0 " + fmt(H));
            if (bwB > 0) f.push("L 0 " + fmt(H - bwB));
            f.push(curveSegmentSvg(0, H - bwB, leftX, H - bwB, leftX, H - bwB - r, style, tension, smoothing));
        } else {
            f.push("L " + fmt(leftX) + " " + fmt(H));
        }
        f.push("L " + fmt(leftX) + " " + fmt(sT ? (bwT + r) : 0));
        if (sT) {
            f.push(curveSegmentSvg(leftX, bwT + r, leftX, bwT, 0, bwT, style, tension, smoothing));
            if (bwT > 0) f.push("L 0 0");
        }
        f.push("Z");
        fillPath = f.join(" ");

        if (strokeW > 0) {
            const xLine = Math.min(W - half, leftX + half);
            const syT = bwT > 0 ? bwT - half : 0;
            const syB = bwB > 0 ? H - bwB + half : H;
            const s = [];
            if (sT) {
                s.push("M 0 " + fmt(syT));
                s.push(curveSegmentSvg(0, syT, xLine, syT, xLine, bwT + r, style, tension, smoothing));
            } else {
                s.push("M " + fmt(xLine) + " " + fmt(syT));
            }
            s.push("L " + fmt(xLine) + " " + fmt(sB ? (H - bwB - r) : syB));
            if (sB) {
                s.push(curveSegmentSvg(xLine, H - bwB - r, xLine, syB, 0, syB, style, tension, smoothing));
            }
            strokePath = s.join(" ");
        }
    }

    return { fillPath, strokePath };
}

/**
 * Build unified docked or floating PopupPanel fillPath, open/closed borderPath, and inner glass highlightPath.
 * Supports top, bottom, left, right docked edges with outward concave scoops + floating rounded card.
 */
export function buildPopupHullPaths(opts) {
    const bx = Number(opts.bx ?? 0);
    const by = Number(opts.by ?? 0);
    const bw = Math.max(0, Number(opts.bw ?? 0));
    const bh = Math.max(0, Number(opts.bh ?? 0));
    const sw = Math.max(0, Number(opts.sw ?? 0));
    const sh = Math.max(0, Number(opts.sh ?? 0));
    const br = Math.max(0, Number(opts.br ?? 0));
    const style = normalizeCornerStyle(opts.style);
    const tension = opts.tension;
    const smoothing = opts.smoothing;
    const isFloating = Boolean(opts.isFloating);
    const edge = String(opts.edge ?? "top");
    const inset = Math.max(0, Number(opts.highlightInset ?? 1.5));

    if (bw < 1 || bh < 1) {
        return { fillPath: "", borderPath: "", highlightPath: "" };
    }

    if (isFloating) {
        const effBr = isSharpStyle(style) ? 0 : br;
        const fill = buildRoundedRectOpen(bx, by, bw, bh, effBr, style, tension, smoothing, true);
        const hi = (bw > inset * 4 && bh > inset * 4)
            ? ("M " + fmt(bx + effBr + inset) + " " + fmt(by + inset) + " L " + fmt(bx + bw - effBr - inset) + " " + fmt(by + inset))
            : "";
        return { fillPath: fill, borderPath: fill, highlightPath: hi };
    }

    const seg = (x0, y0, cx, cy, x1, y1) => curveSegmentSvg(x0, y0, cx, cy, x1, y1, style, tension, smoothing);
    const effBr = isSharpStyle(style) ? 0 : br;
    const effSw = isSharpStyle(style) ? 0 : sw;
    const effSh = isSharpStyle(style) ? 0 : sh;

    if (edge === "top") {
        const p0x = bx - effSw, p0y = 0;
        const openPts = [
            "M " + fmt(p0x) + " " + fmt(p0y),
            effSw > 0 && effSh > 0 ? seg(p0x, 0, bx, 0, bx, effSh) : ("L " + fmt(bx) + " " + fmt(effSh)),
            "L " + fmt(bx) + " " + fmt(bh - effBr),
            effBr > 0 ? seg(bx, bh - effBr, bx, bh, bx + effBr, bh) : ("L " + fmt(bx) + " " + fmt(bh)),
            "L " + fmt(bx + bw - effBr) + " " + fmt(bh),
            effBr > 0 ? seg(bx + bw - effBr, bh, bx + bw, bh, bx + bw, bh - effBr) : ("L " + fmt(bx + bw) + " " + fmt(bh)),
            "L " + fmt(bx + bw) + " " + fmt(effSh),
            effSw > 0 && effSh > 0 ? seg(bx + bw, effSh, bx + bw, 0, bx + bw + effSw, 0) : ("L " + fmt(bx + bw) + " 0")
        ];
        const borderPath = openPts.join(" ");
        const fillPath = borderPath + " L " + fmt(p0x) + " " + fmt(p0y) + " Z";
        const hi = (bw > inset * 4 && bh > effBr + inset * 2)
            ? ("M " + fmt(bx + inset) + " " + fmt(Math.max(inset, effSh * 0.45))
             + " L " + fmt(bx + inset) + " " + fmt(bh - effBr)
             + (effBr > inset ? (" " + curveSegmentSvg(bx + inset, bh - effBr, bx + inset, bh - inset, bx + effBr, bh - inset, style, tension, smoothing)) : "")
             + " L " + fmt(bx + bw - effBr) + " " + fmt(bh - inset))
            : "";
        return { fillPath, borderPath, highlightPath: hi };
    }

    if (edge === "bottom") {
        const botY = by + bh;
        const p0x = bx - effSw;
        const openPts = [
            "M " + fmt(p0x) + " " + fmt(botY),
            effSw > 0 && effSh > 0 ? seg(p0x, botY, bx, botY, bx, botY - effSh) : ("L " + fmt(bx) + " " + fmt(botY - effSh)),
            "L " + fmt(bx) + " " + fmt(by + effBr),
            effBr > 0 ? seg(bx, by + effBr, bx, by, bx + effBr, by) : ("L " + fmt(bx) + " " + fmt(by)),
            "L " + fmt(bx + bw - effBr) + " " + fmt(by),
            effBr > 0 ? seg(bx + bw - effBr, by, bx + bw, by, bx + bw, by + effBr) : ("L " + fmt(bx + bw) + " " + fmt(by)),
            "L " + fmt(bx + bw) + " " + fmt(botY - effSh),
            effSw > 0 && effSh > 0 ? seg(bx + bw, botY - effSh, bx + bw, botY, bx + bw + effSw, botY) : ("L " + fmt(bx + bw) + " " + fmt(botY))
        ];
        const borderPath = openPts.join(" ");
        const fillPath = borderPath + " L " + fmt(p0x) + " " + fmt(botY) + " Z";
        const hi = (bw > inset * 4 && bh > inset * 4)
            ? ("M " + fmt(bx + effBr + inset) + " " + fmt(by + inset) + " L " + fmt(bx + bw - effBr - inset) + " " + fmt(by + inset))
            : "";
        return { fillPath, borderPath, highlightPath: hi };
    }

    if (edge === "left") {
        const p0y = by - effSh;
        const openPts = [
            "M 0 " + fmt(p0y),
            effSw > 0 && effSh > 0 ? seg(0, p0y, 0, by, effSw, by) : ("L " + fmt(effSw) + " " + fmt(by)),
            "L " + fmt(bw - effBr) + " " + fmt(by),
            effBr > 0 ? seg(bw - effBr, by, bw, by, bw, by + effBr) : ("L " + fmt(bw) + " " + fmt(by)),
            "L " + fmt(bw) + " " + fmt(by + bh - effBr),
            effBr > 0 ? seg(bw, by + bh - effBr, bw, by + bh, bw - effBr, by + bh) : ("L " + fmt(bw) + " " + fmt(by + bh)),
            "L " + fmt(effSw) + " " + fmt(by + bh),
            effSw > 0 && effSh > 0 ? seg(effSw, by + bh, 0, by + bh, 0, by + bh + effSh) : ("L 0 " + fmt(by + bh))
        ];
        const borderPath = openPts.join(" ");
        const fillPath = borderPath + " L 0 " + fmt(p0y) + " Z";
        const hi = (bw > inset * 4 && bh > inset * 4)
            ? ("M " + fmt(Math.max(inset, effSw * 0.45)) + " " + fmt(by + inset) + " L " + fmt(bw - effBr - inset) + " " + fmt(by + inset))
            : "";
        return { fillPath, borderPath, highlightPath: hi };
    }

    // edge === "right"
    const rx = bx + bw;
    const p0y = by - effSh;
    const openPts = [
        "M " + fmt(rx) + " " + fmt(p0y),
        effSw > 0 && effSh > 0 ? seg(rx, p0y, rx, by, rx - effSw, by) : ("L " + fmt(rx - effSw) + " " + fmt(by)),
        "L " + fmt(bx + effBr) + " " + fmt(by),
        effBr > 0 ? seg(bx + effBr, by, bx, by, bx, by + effBr) : ("L " + fmt(bx) + " " + fmt(by)),
        "L " + fmt(bx) + " " + fmt(by + bh - effBr),
        effBr > 0 ? seg(bx, by + bh - effBr, bx, by + bh, bx + effBr, by + bh) : ("L " + fmt(bx) + " " + fmt(by + bh)),
        "L " + fmt(rx - effSw) + " " + fmt(by + bh),
        effSw > 0 && effSh > 0 ? seg(rx - effSw, by + bh, rx, by + bh, rx, by + bh + effSh) : ("L " + fmt(rx) + " " + fmt(by + bh))
    ];
    const borderPath = openPts.join(" ");
    const fillPath = borderPath + " L " + fmt(rx) + " " + fmt(p0y) + " Z";
    const hi = (bw > inset * 4 && bh > inset * 4)
        ? ("M " + fmt(bx + effBr + inset) + " " + fmt(by + inset) + " L " + fmt(rx - Math.max(inset, effSw * 0.45)) + " " + fmt(by + inset))
        : "";
    return { fillPath, borderPath, highlightPath: hi };
}

function buildRoundedRectOpen(x, y, w, h, r, style, tension, smoothing, closeIt) {
    const cr = Math.max(0, Math.min(r, Math.min(w, h) * 0.48));
    const seg = (x0, y0, cx, cy, x1, y1) => curveSegmentSvg(x0, y0, cx, cy, x1, y1, style, tension, smoothing);
    if (cr <= 0.1) {
        const base = "M " + fmt(x) + " " + fmt(y) + " L " + fmt(x + w) + " " + fmt(y)
                   + " L " + fmt(x + w) + " " + fmt(y + h) + " L " + fmt(x) + " " + fmt(y + h);
        return closeIt ? (base + " Z") : base;
    }
    const pts = [
        "M " + fmt(x + cr) + " " + fmt(y),
        "L " + fmt(x + w - cr) + " " + fmt(y),
        seg(x + w - cr, y, x + w, y, x + w, y + cr),
        "L " + fmt(x + w) + " " + fmt(y + h - cr),
        seg(x + w, y + h - cr, x + w, y + h, x + w - cr, y + h),
        "L " + fmt(x + cr) + " " + fmt(y + h),
        seg(x + cr, y + h, x, y + h, x, y + h - cr),
        "L " + fmt(x) + " " + fmt(y + cr),
        seg(x, y + cr, x, y, x + cr, y)
    ];
    return closeIt ? (pts.join(" ") + " Z") : pts.join(" ");
}

/**
 * Build NotificationCard concave docked hull paths for edge ("right"|"left"|"top"|"bottom").
 */
export function buildNotificationHullPaths(opts) {
    const w = Math.max(0, Number(opts.w ?? 0));
    const h = Math.max(0, Number(opts.h ?? 0));
    const style = normalizeCornerStyle(opts.style);
    const sharp = isSharpStyle(style);
    const s = sharp ? 0 : Math.max(0, Number(opts.s ?? 0));
    const r = sharp ? 0 : Math.max(0, Number(opts.r ?? 0));
    const tension = opts.tension;
    const smoothing = opts.smoothing;
    const edge = String(opts.edge ?? "right");
    const inset = Math.max(0, Number(opts.highlightInset ?? 1.5));

    if (w < 1 || h < 1) return { fillPath: "", borderPath: "", highlightPath: "" };
    const seg = (x0, y0, cx, cy, x1, y1) => curveSegmentSvg(x0, y0, cx, cy, x1, y1, style, tension, smoothing);

    let openPts = [];
    let closePt = "";
    let hi = "";

    if (edge === "right") {
        openPts = [
            "M " + fmt(w) + " " + fmt(-s),
            s > 0 ? seg(w, -s, w, 0, w - s, 0) : ("L " + fmt(w) + " 0"),
            "L " + fmt(r) + " 0",
            r > 0 ? seg(r, 0, 0, 0, 0, r) : "L 0 0",
            "L 0 " + fmt(h - r),
            r > 0 ? seg(0, h - r, 0, h, r, h) : ("L 0 " + fmt(h)),
            "L " + fmt(w - s) + " " + fmt(h),
            s > 0 ? seg(w - s, h, w, h, w, h + s) : ("L " + fmt(w) + " " + fmt(h))
        ];
        closePt = "L " + fmt(w) + " " + fmt(-s) + " Z";
        hi = "M " + fmt(r + inset) + " " + fmt(inset) + " L " + fmt(Math.max(r + inset, w - s)) + " " + fmt(inset);
    } else if (edge === "left") {
        openPts = [
            "M 0 " + fmt(-s),
            s > 0 ? seg(0, -s, 0, 0, s, 0) : "L 0 0",
            "L " + fmt(w - r) + " 0",
            r > 0 ? seg(w - r, 0, w, 0, w, r) : ("L " + fmt(w) + " 0"),
            "L " + fmt(w) + " " + fmt(h - r),
            r > 0 ? seg(w, h - r, w, h, w - r, h) : ("L " + fmt(w) + " " + fmt(h)),
            "L " + fmt(s) + " " + fmt(h),
            s > 0 ? seg(s, h, 0, h, 0, h + s) : ("L 0 " + fmt(h))
        ];
        closePt = "L 0 " + fmt(-s) + " Z";
        hi = "M " + fmt(s) + " " + fmt(inset) + " L " + fmt(Math.max(s, w - r - inset)) + " " + fmt(inset);
    } else if (edge === "top") {
        openPts = [
            "M " + fmt(-s) + " 0",
            s > 0 ? seg(-s, 0, 0, 0, 0, s) : "L 0 0",
            "L 0 " + fmt(h - r),
            r > 0 ? seg(0, h - r, 0, h, r, h) : ("L 0 " + fmt(h)),
            "L " + fmt(w - r) + " " + fmt(h),
            r > 0 ? seg(w - r, h, w, h, w, h - r) : ("L " + fmt(w) + " " + fmt(h)),
            "L " + fmt(w) + " " + fmt(s),
            s > 0 ? seg(w, s, w, 0, w + s, 0) : ("L " + fmt(w) + " 0")
        ];
        closePt = "L " + fmt(-s) + " 0 Z";
        hi = "M " + fmt(r + inset) + " " + fmt(h - inset) + " L " + fmt(Math.max(r + inset, w - r - inset)) + " " + fmt(h - inset);
    } else {
        openPts = [
            "M " + fmt(-s) + " " + fmt(h),
            s > 0 ? seg(-s, h, 0, h, 0, h - s) : ("L 0 " + fmt(h)),
            "L 0 " + fmt(r),
            r > 0 ? seg(0, r, 0, 0, r, 0) : "L 0 0",
            "L " + fmt(w - r) + " 0",
            r > 0 ? seg(w - r, 0, w, 0, w, r) : ("L " + fmt(w) + " 0"),
            "L " + fmt(w) + " " + fmt(h - s),
            s > 0 ? seg(w, h - s, w, h, w + s, h) : ("L " + fmt(w) + " " + fmt(h))
        ];
        closePt = "L " + fmt(-s) + " " + fmt(h) + " Z";
        hi = "M " + fmt(r + inset) + " " + fmt(inset) + " L " + fmt(Math.max(r + inset, w - r - inset)) + " " + fmt(inset);
    }

    const borderPath = openPts.join(" ");
    const fillPath = borderPath + " " + closePt;
    return { fillPath, borderPath, highlightPath: hi };
}
