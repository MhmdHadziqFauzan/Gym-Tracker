// Style-independent geometry, palette and helpers shared by every drawing style.

export const PALETTE = {
  frame: '#3A3F48',
  frameDark: '#2A2E35',
  pad: '#34383F',
  steel: '#B8BEC6',
  lime: '#C6E23A',
  window: '#15171B',
  plate: '#4B515B',
  cable: '#8A9099',
  skin: '#C9CFD8',
  shoe: '#59606C',
  muscle: '#FF6B3D',
  shadow: '#0B0C0F',
};

export const P = (a) => (Array.isArray(a) ? { x: a[0], y: a[1] } : a);
export const add = (a, b) => ({ x: a.x + b.x, y: a.y + b.y });
export const sub = (a, b) => ({ x: a.x - b.x, y: a.y - b.y });
export const mul = (a, k) => ({ x: a.x * k, y: a.y * k });
export const lerp = (a, b, t) => ({ x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t });
export const len = (a) => Math.hypot(a.x, a.y);
export const dot = (a, b) => a.x * b.x + a.y * b.y;
export function norm(a) {
  const l = Math.hypot(a.x, a.y) || 1;
  return { x: a.x / l, y: a.y / l };
}
export const perp = (a) => ({ x: -a.y, y: a.x });
export const centroid = (pts) => mul(pts.reduce((s, p) => add(s, p), { x: 0, y: 0 }), 1 / pts.length);

// Light comes from the top-left in every illustration.
export const LIGHT = norm({ x: -0.5, y: -0.85 });

function hex2rgb(h) {
  h = h.replace('#', '');
  return [0, 2, 4].map((i) => parseInt(h.slice(i, i + 2), 16));
}
function rgb2hex(c) {
  return '#' + c.map((v) => Math.max(0, Math.min(255, Math.round(v))).toString(16).padStart(2, '0')).join('');
}
// f < 1 darkens, f > 1 blends toward white.
export function shade(hex, f) {
  const c = hex2rgb(hex);
  return f >= 1 ? rgb2hex(c.map((v) => v + (255 - v) * (f - 1))) : rgb2hex(c.map((v) => v * f));
}

export const r1 = (n) => Math.round(n * 10) / 10;
export const pt = (p) => `${r1(p.x)},${r1(p.y)}`;

export const rectPts = (x, y, w, h) => [{ x, y }, { x: x + w, y }, { x: x + w, y: y + h }, { x, y: y + h }];

// Two-bone inverse kinematics: returns the middle joint (elbow / knee).
export function ik(s, h, l1, l2, bend = 1) {
  s = P(s);
  h = P(h);
  const d = sub(h, s);
  const L = Math.min(len(d), l1 + l2 - 0.01);
  const a = (l1 * l1 - l2 * l2 + L * L) / (2 * L);
  const hh = Math.sqrt(Math.max(0, l1 * l1 - a * a));
  const u = norm(d);
  return add(add(s, mul(u, a)), mul(perp(u), hh * bend));
}

export function line(a, b, color, w = 2) {
  a = P(a);
  b = P(b);
  return `<line x1="${r1(a.x)}" y1="${r1(a.y)}" x2="${r1(b.x)}" y2="${r1(b.y)}" stroke="${color}" stroke-width="${w}" stroke-linecap="round"/>`;
}

export function svg(body, size = 512) {
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${size} ${size}" width="${size}" height="${size}">${body}</svg>`;
}
