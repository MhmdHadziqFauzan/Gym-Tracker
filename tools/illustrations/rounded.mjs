// Drawing style (rounded). Capsules for limbs and bars, circles for joints and discs,
// polygons with rounded corners for everything else. Each shape gets a soft
// highlight offset toward the light, which gives a smooth "toy" volume.
import { motion } from './motion.mjs';
import { PALETTE, P, add, sub, mul, lerp, norm, perp, dot, centroid, shade, pt, r1, LIGHT, rectPts } from './geom.mjs';

const BASE = 0.93;
const HL = 1.14;

// Polygon → closed path with each corner replaced by a quadratic curve.
function roundedPath(pts, t = 0.42, maxR = 14) {
  const n = pts.length;
  let d = '';
  for (let i = 0; i < n; i++) {
    const prev = pts[(i - 1 + n) % n];
    const cur = pts[i];
    const next = pts[(i + 1) % n];
    const toPrev = sub(prev, cur);
    const toNext = sub(next, cur);
    const a = add(cur, mul(norm(toPrev), Math.min(Math.hypot(toPrev.x, toPrev.y) * t, maxR)));
    const b = add(cur, mul(norm(toNext), Math.min(Math.hypot(toNext.x, toNext.y) * t, maxR)));
    d += `${i === 0 ? 'M' : 'L'}${pt(a)} Q${pt(cur)} ${pt(b)} `;
  }
  return d + 'Z';
}

const fillPath = (d, color) => `<path d="${d}" fill="${color}"/>`;

export function facet(points, color, { dim = 1, round = 0.42, maxR = 14, hl = true } = {}) {
  const pts = points.map(P);
  let s = fillPath(roundedPath(pts, round, maxR), shade(color, BASE * dim));
  if (hl) {
    const c = centroid(pts);
    const size = pts.reduce((m, p) => m + Math.hypot(p.x - c.x, p.y - c.y), 0) / pts.length;
    const hc = add(c, mul(LIGHT, size * 0.2));
    const inner = pts.map((p) => add(hc, mul(sub(p, c), 0.55)));
    s += fillPath(roundedPath(inner, 0.5, maxR), shade(color, HL * dim));
  }
  return s;
}

export const torsoShape = (_upper, _lower, outline, color, opts) => facet(outline, color, { ...opts, maxR: 18 });
// Capsule ends already round the joints; nothing extra to draw.
export const joint = () => '';

function capsulePath(a, b, ra, rb, bulge = 1, mid = 0.45) {
  const u = norm(sub(b, a));
  const n = perp(u);
  const m = lerp(a, b, mid);
  const rm = (ra + (rb - ra) * mid) * bulge;
  const A1 = add(a, mul(n, ra)), B1 = add(b, mul(n, rb)), B2 = sub(b, mul(n, rb)), A2 = sub(a, mul(n, ra));
  // Control points chosen so each side passes through the bulged mid point.
  const C1 = sub(mul(add(m, mul(n, rm)), 2), mul(add(A1, B1), 0.5));
  const C2 = sub(mul(sub(m, mul(n, rm)), 2), mul(add(A2, B2), 0.5));
  return `M${pt(A1)} Q${pt(C1)} ${pt(B1)} A${r1(rb)} ${r1(rb)} 0 0 0 ${pt(B2)} Q${pt(C2)} ${pt(A2)} A${r1(ra)} ${r1(ra)} 0 0 0 ${pt(A1)} Z`;
}

export function limb(a, b, wa, wb, color, { dim = 1, bulge = 1.1, mid = 0.45, hl = true } = {}) {
  a = P(a);
  b = P(b);
  let s = fillPath(capsulePath(a, b, wa / 2, wb / 2, bulge, mid), shade(color, BASE * dim));
  if (hl) {
    let n = perp(norm(sub(b, a)));
    if (dot(n, LIGHT) < 0) n = mul(n, -1);
    const off = mul(n, Math.min(wa, wb) * 0.2);
    s += fillPath(capsulePath(add(lerp(a, b, 0.1), off), add(lerp(a, b, 0.9), off), wa * 0.2, wb * 0.2, bulge, mid), shade(color, HL * dim));
  }
  return s;
}
export const bar = (a, b, w, color, opts = {}) => limb(a, b, w, w, color, { bulge: 1, ...opts, hl: w >= 8 });

export function halfLimb(a, b, wa, wb, side, color, opts = {}) {
  a = P(a);
  b = P(b);
  const n = mul(perp(norm(sub(b, a))), side);
  const ia = lerp(a, b, 0.12), ib = lerp(a, b, 0.88);
  const m = lerp(a, b, 0.45);
  const wm = (wa + (wb - wa) * 0.45) * 1.1;
  return facet([ia, ib, add(ib, mul(n, wb * 0.42)), add(m, mul(n, wm * 0.48)), add(ia, mul(n, wa * 0.42))], color, { ...opts, hl: false, round: 0.5 });
}

export function ngon(c, r, _k, color, { sy = 1, dim = 1, hl = true } = {}) {
  c = P(c);
  let s = `<ellipse cx="${r1(c.x)}" cy="${r1(c.y)}" rx="${r1(r)}" ry="${r1(r * sy)}" fill="${shade(color, BASE * dim)}"/>`;
  if (hl && r >= 6) {
    const hc = add(c, mul(LIGHT, r * 0.28));
    s += `<ellipse cx="${r1(hc.x)}" cy="${r1(hc.y)}" rx="${r1(r * 0.55)}" ry="${r1(r * 0.55 * sy)}" fill="${shade(color, HL * dim)}"/>`;
  }
  return s;
}

export function rect(x, y, w, h, color, opts = {}) {
  const small = Math.min(w, h) < 12;
  const rx = Math.min(w, h) * (small ? 0.5 : 0.22);
  let s = `<rect x="${r1(x)}" y="${r1(y)}" width="${r1(w)}" height="${r1(h)}" rx="${r1(rx)}" fill="${shade(color, BASE * (opts.dim ?? 1))}"/>`;
  if (!small && opts.hl !== false) {
    const inset = Math.min(w, h) * 0.16;
    s += `<rect x="${r1(x + inset * 0.6)}" y="${r1(y + inset * 0.6)}" width="${r1(w * 0.45)}" height="${r1(h - inset * 2)}" rx="${r1(rx * 0.7)}" fill="${shade(color, 1.06 * (opts.dim ?? 1))}"/>`;
  }
  return s;
}

export function shadow(cx, cy, rx, ry) {
  return `<ellipse cx="${cx}" cy="${cy}" rx="${rx}" ry="${ry}" fill="${PALETTE.shadow}" opacity="0.55"/>`;
}

export function arrow(a, c, b, color = PALETTE.lime, w = 6) {
  // The moving picture needs no arrow.
  if (motion.animating) return '';
  a = P(a);
  b = P(b);
  c = P(c);
  const d = norm(sub(b, c));
  const n = perp(d);
  const head = facet([add(b, mul(d, 15)), add(b, mul(n, 11)), sub(b, mul(n, 11))], color, { hl: false, round: 0.3, maxR: 4 });
  return `<path d="M${pt(a)} Q${pt(c)} ${pt(b)}" fill="none" stroke="${color}" stroke-width="${w}" stroke-linecap="round" stroke-dasharray="0.1 11"/>${head}`;
}

export { rectPts };
