// Reusable machine parts (side and front views).
import { PALETTE as C, P, add, sub, mul, norm, perp, facet, rect, bar, ngon, line } from './kit.mjs';

// lift: how far the plates above the pin are raised (px).
export function weightStack(x, y, w, h, { plates = 10, pinAt = 3, lift = 0 } = {}) {
  // Lime frame = a slightly larger lime panel behind the dark window.
  const b = 4;
  let s = rect(x - b, y - b, w + 2 * b, h + 2 * b, C.lime, { contrast: 0.15, hl: false });
  s += rect(x, y, w, h, C.window, { contrast: 0.08, hl: false });
  const ph = 9, gap = 2;
  const top = y + h - plates * (ph + gap);
  s += line([x + w * 0.3, y + 6], [x + w * 0.3, top], C.steel, 1.5);
  s += line([x + w * 0.7, y + 6], [x + w * 0.7, top], C.steel, 1.5);
  for (let i = 0; i < plates; i++) s += rect(x + 3, top + i * (ph + gap) - (i <= pinAt ? lift : 0), w - 6, ph, C.plate, { contrast: 0.25 });
  s += ngon([x + w + 2, top + pinAt * (ph + gap) + ph / 2 - lift], 4.5, 6, C.lime, { contrast: 0.2 });
  return s;
}

export function pulley(c, r = 12) {
  return ngon(c, r, 8, C.frameDark, { contrast: 0.3 }) + ngon(c, r * 0.38, 6, C.lime, { contrast: 0.2 });
}

// Plate seen face-on (side view of a plate-loaded machine).
export function plate(c, r = 30) {
  return ngon(c, r, 10, '#4A505A', { contrast: 0.4, rot: 0.2 }) + ngon(c, r * 0.66, 10, '#2E3238', { contrast: 0.25, rot: 0.2 }) + ngon(c, r * 0.22, 6, C.steel, { contrast: 0.2 });
}

// Plate seen edge-on (front view): a tall rounded slab centred on c.
export function plateEdge(c, r = 34, t = 14) {
  c = P(c);
  return rect(c.x - t / 2, c.y - r, t, 2 * r, '#4A505A', { hl: false }) + rect(c.x - t / 2 + 2, c.y - r * 0.62, t - 4, r * 1.24, '#5A616C', { hl: false });
}

// A few plates edge-on on a horn, stacked outward (dir = -1 left, +1 right).
export function plateStack(c, dir, sizes = [34, 29]) {
  c = P(c);
  let s = '';
  let x = c.x;
  for (const r of sizes) {
    s += plateEdge({ x, y: c.y }, r * 1.12, 14);
    x += dir * 15;
  }
  return s;
}

// Padded cushion as a thick slanted bar.
export const pad = (a, b, w) => bar(a, b, w, C.pad, { contrast: 0.32 });
export const frame = (a, b, w = 12) => bar(a, b, w, C.frame, { contrast: 0.3 });
export const dark = (a, b, w = 12) => bar(a, b, w, C.frameDark);
export const limeBar = (a, b, w = 14) => bar(a, b, w, C.lime);
export const steelBar = (a, b, w = 8) => bar(a, b, w, C.steel);
export const tower = (x, y, w, h) => rect(x, y, w, h, C.frame, { contrast: 0.22 });
export const padRect = (x, y, w, h) => rect(x, y, w, h, C.pad);

// Polyline of capsules (round joints come for free).
export function path(points, w, color) {
  let s = '';
  for (let i = 0; i < points.length - 1; i++) s += bar(points[i], points[i + 1], w, color);
  return s;
}

// Selectorized weight-stack cover seen from the front: black shell, silver badge, lime slot.
export function shroud(x, y, w, h, { slot = 0.56, badge = true } = {}) {
  let s = rect(x, y, w, h, C.frameDark, { hl: false });
  s += rect(x + 5, y + 5, w - 10, h - 10, '#24272D', { hl: false });
  const sw = Math.max(12, w * 0.16);
  const sx = x + w * slot;
  const sy = y + h * 0.16, sh = h * 0.74;
  s += rect(sx - 4, sy - 4, sw + 8, sh + 8, C.lime, { hl: false });
  s += rect(sx, sy, sw, sh, C.window, { hl: false });
  for (let i = 0; i < 7; i++) s += rect(sx + 2, sy + sh - 8 - i * 8, sw - 4, 6, C.plate, { hl: false });
  s += ngon([sx + sw + 1, sy + sh - 30], 3.5, 6, C.lime);
  if (badge) s += rect(x + w * 0.16, y + h * 0.2, w * 0.2, h * 0.22, '#C8CDD4', { hl: false });
  return s;
}

// Selector stack seen from the front, open (cable station).
export function stackFront(x, y, w, n = 10) {
  let s = '';
  for (let i = 0; i < n; i++) s += rect(x, y + i * 10, w, 9, C.plate, { hl: false });
  s += rect(x + w / 2 - 3, y - 4, 6, n * 10 + 4, C.steel, { hl: false });
  s += ngon([x + w / 2, y + 4 * 10 + 4], 4.5, 6, C.lime);
  return s;
}

// Dumbbell. end=true: seen end-on (a disc). Otherwise side-on along angle (deg).
export function dumbbell(c, { end = false, angle = 0, r = 15, half = 20 } = {}) {
  c = P(c);
  if (end) return ngon(c, r, 0, '#3E434B', { hl: true }) + ngon(c, r * 0.62, 0, '#2B2F35', { hl: false }) + ngon(c, r * 0.22, 0, C.steel, { hl: false });
  const u = { x: Math.cos((angle * Math.PI) / 180), y: Math.sin((angle * Math.PI) / 180) };
  const n = perp(u);
  const a = add(c, mul(u, -half)), b = add(c, mul(u, half));
  let s = bar(a, b, 6, C.steel);
  for (const e of [a, b]) s += bar(add(e, mul(n, -r)), add(e, mul(n, r)), 13, '#3E434B');
  return s;
}

// Small top-down hint of hand / foot positions. kind: 'grip' (bar + hands) or 'stance' (feet).
export function inset(x, y, kind, spread) {
  let s = rect(x - 44, y - 26, 88, 52, '#22252B', { hl: false });
  if (kind === 'grip') {
    s += bar([x - 34, y], [x + 34, y], 5, C.steel);
    for (const d of [-1, 1]) s += ngon([x + d * spread, y], 6.5, 0, C.lime, { hl: false });
  } else {
    for (const d of [-1, 1]) s += facet([[x + d * spread - 5, y - 15], [x + d * spread + 5, y - 15], [x + d * spread + 6, y + 15], [x + d * spread - 6, y + 15]], C.lime, { hl: false, maxR: 6 });
  }
  return s;
}

// Hourglass: marks slow-tempo variants (no text in the art).
export function hourglass(x, y, s = 1) {
  const k = (dx, dy) => [x + dx * s, y + dy * s];
  return (
    facet([k(-11, -16), k(11, -16), k(2, 0), k(11, 16), k(-11, 16), k(-2, 0)], C.lime, { hl: false, round: 0.3, maxR: 3 }) +
    facet([k(-6, -11), k(6, -11), k(0, -3)], '#1A1D23', { hl: false, round: 0.3, maxR: 2 }) +
    bar(k(-13, -17), k(13, -17), 4, C.lime) + bar(k(-13, 17), k(13, 17), 4, C.lime)
  );
}

export { norm, sub };
