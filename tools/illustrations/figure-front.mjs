// Mannequin seen from the front (or the back). Used for sideways movements
// (lateral raise, flyes, shrugs) where a side view would hide the motion.
// view: 'front' | 'back'. Muscles (front): chest, delts, traps, abs, lats, biceps, forearms, quads.
// Muscles (back): traps, upperBack, delts, lats, triceps, glutes, hamstrings, calves.
import { PALETTE as C, P, add, lerp, facet, limb, ngon, ik, line, pt } from './kit.mjs';
import { BONES } from './figure.mjs';

const W = { upperArm: [20, 15], forearm: [15, 11], thigh: [31, 21], shin: [20, 13] };

// IK with the middle joint bent outward (side: -1 viewer's left, +1 right).
function outward(s, h, l1, l2, side) {
  const a = ik(s, h, l1, l2, 1), b = ik(s, h, l1, l2, -1);
  return (a.x - b.x) * side >= 0 ? a : b;
}

/**
 * hands / ankles: [left, right] in screen space. shrug lifts the shoulders.
 * Index 0 is always the limb on the viewer's left.
 */
export function frontPose({ cx = 256, hipY = 262, hands, ankles, elbows = [], knees = [], shrug = 0, elbowIn = [false, false] }) {
  const sy = hipY - 108 - shrug;
  const shoulders = [{ x: cx - 34, y: sy }, { x: cx + 34, y: sy }];
  const hips = [{ x: cx - 14, y: hipY }, { x: cx + 14, y: hipY }];
  const head = { x: cx, y: hipY - 152 };
  hands = hands.map(P);
  ankles = ankles.map(P);
  const side = (i) => (i ? 1 : -1);
  const el = [0, 1].map((i) => (elbows[i] ? P(elbows[i]) : outward(shoulders[i], hands[i], BONES.upperArm, BONES.forearm, elbowIn[i] ? -side(i) : side(i))));
  // Nearly straight standing legs stay straight (no bow-legged look); only a real squat bends the knees out.
  const reach = BONES.thigh + BONES.shin;
  const kn = [0, 1].map((i) => {
    if (knees[i]) return P(knees[i]);
    const d = Math.hypot(ankles[i].x - hips[i].x, ankles[i].y - hips[i].y);
    return d > 0.9 * reach ? lerp(hips[i], ankles[i], 0.49) : outward(hips[i], ankles[i], BONES.thigh, BONES.shin, side(i));
  });
  return { cx, hipY, sy, shoulders, hips, head, hands, elbows: el, ankles, knees: kn };
}

export function frontFigure(j, { view = 'front', highlight = [], overHead = '' } = {}) {
  const { cx, sy, hipY } = j;
  const T = (dx, dy) => ({ x: cx + dx, y: sy + dy });
  const H = (dx, dy) => ({ x: cx + dx, y: hipY + dy });
  const has = (m) => highlight.includes(m);
  const M = C.muscle;
  let s = '';

  // Legs first: the torso covers the hip joints.
  for (let i = 0; i < 2; i++) {
    const d = i ? 1 : -1;
    const hip = j.hips[i], knee = j.knees[i], ank = j.ankles[i];
    s += limb(hip, knee, ...W.thigh, C.skin);
    if (view === 'front' && has('quads')) s += limb(lerp(hip, knee, 0.12), lerp(hip, knee, 0.86), 19, 13, M, { hl: false });
    if (view === 'back' && has('hamstrings')) s += limb(lerp(hip, knee, 0.22), lerp(hip, knee, 0.88), 18, 12, M, { hl: false });
    s += limb(knee, ank, ...W.shin, C.skin, { mid: 0.3 });
    if (view === 'back' && has('calves')) s += limb(lerp(knee, ank, 0.1), lerp(knee, ank, 0.55), 15, 10, M, { hl: false });
    s += facet([add(ank, { x: -9, y: -5 }), add(ank, { x: 9, y: -5 }), add(ank, { x: 10 + d * 3, y: 10 }), add(ank, { x: -10 + d * 3, y: 10 })], C.shoe, { maxR: 6 });
  }

  const outline = [T(-12, -12), T(-36, -6), T(-41, 6), T(-36, 34), H(-25, -46), H(-28, -8), H(-26, 10), H(0, 16), H(26, 10), H(28, -8), H(25, -46), T(36, 34), T(41, 6), T(36, -6), T(12, -12)];
  s += facet(outline, C.skin, { maxR: 16 });
  // Back view cue: spine groove and shoulder-blade edges (the mannequin has no face to tell front from back).
  if (view === 'back') {
    const groove = '#9AA1AB';
    s += line(T(0, 2), H(0, -8), groove, 2.5);
    for (const d of [-1, 1]) s += `<path d="M${pt(T(d * 9, 14))} Q${pt(T(d * 26, 16))} ${pt(T(d * 22, 46))}" fill="none" stroke="${groove}" stroke-width="2" stroke-linecap="round"/>`;
  }

  for (const d of [-1, 1]) {
    if (view === 'front') {
      if (has('chest')) s += facet([T(d * 3, 4), T(d * 30, 2), T(d * 34, 22), T(d * 20, 34), T(d * 4, 32)], M);
      if (has('traps')) s += facet([T(d * 9, -11), T(d * 31, -5), T(d * 15, 1)], M, { hl: false, maxR: 5 });
      if (has('lats')) s += facet([T(d * 36, 26), T(d * 33, 52), T(d * 25, 38)], M, { hl: false, maxR: 5 });
    } else {
      if (has('upperBack')) s += facet([T(d * 5, 10), T(d * 25, 8), T(d * 27, 36), T(d * 8, 44)], M);
      if (has('lats')) s += facet([T(d * 37, 22), T(d * 16, 44), H(d * 12, -38), H(d * 24, -44), T(d * 35, 44)], M);
      if (has('glutes')) s += ngon(H(d * 13, 4), 14, 0, M);
    }
  }
  if (view === 'front' && has('abs')) s += facet([T(-12, 40), T(12, 40), H(11, -4), H(-11, -4)], M, { maxR: 8 });
  if (view === 'back' && has('traps')) s += facet([T(0, -14), T(-31, -4), T(-12, 8), T(0, 46), T(12, 8), T(31, -4)], M, { maxR: 8 });

  s += limb(T(0, -4), lerp(T(0, -4), j.head, 0.75), 17, 14, C.skin, { bulge: 1 });
  s += ngon(j.head, 20, 7, C.skin);
  s += overHead;

  for (let i = 0; i < 2; i++) {
    const sh = j.shoulders[i], el = j.elbows[i], ha = j.hands[i];
    s += limb(sh, el, ...W.upperArm, C.skin);
    if (view === 'front' && has('biceps')) s += limb(lerp(sh, el, 0.25), lerp(sh, el, 0.88), 12, 10, M, { hl: false });
    if (view === 'back' && has('triceps')) s += limb(lerp(sh, el, 0.25), lerp(sh, el, 0.88), 12, 10, M, { hl: false });
    s += ngon(sh, 12.5, 0, has('delts') ? M : C.skin);
    s += limb(el, ha, ...W.forearm, C.skin);
    if (view === 'front' && has('forearms')) s += limb(lerp(el, ha, 0.15), lerp(el, ha, 0.7), 10, 8, M, { hl: false });
    s += ngon(ha, 7.5, 0, C.skin);
  }
  return s;
}
