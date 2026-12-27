// Mannequin seen from the side. A pose is a set of joint positions;
// the body is built around them. `highlight` colours the target muscles.
// Muscles: chest, lats, upperBack, traps, abs, lowerBack, delts, biceps, triceps, forearms,
//          glutes, quads, hamstrings, calves.
import { PALETTE as C, P, add, sub, mul, lerp, norm, perp, facet, torsoShape, joint, limb, halfLimb, ngon, ik } from './kit.mjs';

export const BONES = { torso: 115, neck: 38, upperArm: 65, forearm: 60, thigh: 84, shin: 90 };

const W = { upperArm: [20, 15], forearm: [15, 11], thigh: [31, 21], shin: [20, 13] };
const FAR_DIM = 0.66;

function torso(H, S, fx, dim, highlight) {
  const u = norm(sub(S, H));
  let nf = perp(u);
  if (nf.x * fx < 0 || (Math.abs(nf.x) < 1e-6 && nf.y > 0)) nf = mul(nf, -1);
  const at = (t, f) => add(lerp(H, S, t), mul(nf, f));
  const p = {
    hipBack: at(0, -20), waistBack: at(0.25, -18), midBack: at(0.5, -21), latBack: at(0.74, -24),
    shBack: add(at(1, -15), mul(u, 4)), neck: add(at(1, 1), mul(u, 12)), chestTop: add(at(1, 17), mul(u, 3)),
    chestFront: at(0.74, 27), midFront: at(0.5, 22), bellyFront: at(0.28, 21), hipFront: at(0, 18),
  };
  let s = torsoShape(
    [p.midBack, p.latBack, p.shBack, p.neck, p.chestTop, p.chestFront, p.midFront],
    [p.hipBack, p.waistBack, p.midBack, p.midFront, p.bellyFront, p.hipFront],
    [p.hipBack, p.waistBack, p.midBack, p.latBack, p.shBack, p.neck, p.chestTop, p.chestFront, p.midFront, p.bellyFront, p.hipFront],
    C.skin,
    { dim },
  );
  const hl = {
    chest: [p.chestTop, p.chestFront, at(0.6, 20), at(0.68, 6), add(at(1, 5), mul(u, 2))],
    lats: [p.latBack, at(0.9, -14), at(0.8, -4), at(0.55, -8), at(0.42, -19)],
    upperBack: [add(at(1, -14), mul(u, 2)), at(0.82, -22), at(0.66, -21), at(0.7, -12), at(0.94, -6)],
    traps: [add(at(1, -2), mul(u, 13)), add(at(1, -14), mul(u, 5)), at(0.86, -19), at(0.92, -9)],
    lowerBack: [at(0.48, -20), at(0.12, -19), at(0.12, -11), at(0.46, -12)],
    abs: [at(0.52, 20), at(0.3, 19), at(0.08, 15), at(0.1, 4), at(0.5, 8)],
  };
  for (const k of highlight) if (hl[k]) s += facet(hl[k], C.muscle, { dim });
  return { svg: s, nf, u };
}

// Shoe built along the ankle→toe direction, so it also works on angled footplates.
function foot(ank, toe, knee, dim) {
  const d = norm(sub(toe, ank));
  let up = perp(d);
  const k = sub(knee, ank);
  if (up.x * k.x + up.y * k.y < 0) up = mul(up, -1);
  const at = (p, along, upw) => add(add(p, mul(d, along)), mul(up, upw));
  return facet([at(ank, -6, 6), at(ank, 7, 4), at(toe, 0, 5), at(toe, 3, -3), at(ank, -10, -3)], C.shoe, { dim });
}

function leg(j, o, fx, dim, highlight) {
  const hip = o(j.hip), knee = o(j.knee), ank = o(j.ankle), toe = o(j.toe);
  let s = limb(hip, knee, ...W.thigh, C.skin, { dim });
  if (highlight.includes('quads')) s += halfLimb(hip, knee, ...W.thigh, frontSide(hip, knee, j.nf), C.muscle, { dim });
  if (highlight.includes('hamstrings')) s += halfLimb(hip, knee, ...W.thigh, -frontSide(hip, knee, j.nf), C.muscle, { dim });
  s += joint(knee, 10, C.skin, { dim });
  s += limb(knee, ank, ...W.shin, C.skin, { dim, mid: 0.3 });
  if (highlight.includes('calves')) s += halfLimb(knee, ank, ...W.shin, calfSide(knee, ank, toe), C.muscle, { dim, mid: 0.3 });
  return s + foot(ank, toe, knee, dim);
}

// Which side (+1 / -1) of segment a→b faces the body's front (nf = torso front normal).
function frontSide(a, b, nf) {
  const n = perp(norm(sub(b, a)));
  return n.x * nf.x + n.y * nf.y >= 0 ? 1 : -1;
}
// The calf sits on the side of the shin away from the toes.
function calfSide(knee, ank, toe) {
  const n = perp(norm(sub(ank, knee)));
  const t = sub(toe, ank);
  return n.x * t.x + n.y * t.y >= 0 ? -1 : 1;
}

function arm(j, o, nf, dim, highlight) {
  const sh = o(j.shoulder), el = o(j.elbow), ha = o(j.hand);
  const back = -frontSide(sh, el, nf);
  let s = limb(sh, el, ...W.upperArm, C.skin, { dim });
  if (highlight.includes('triceps')) s += halfLimb(sh, el, ...W.upperArm, back, C.muscle, { dim });
  if (highlight.includes('biceps')) s += halfLimb(sh, el, ...W.upperArm, -back, C.muscle, { dim });
  s += highlight.includes('delts') ? ngon(sh, 12, 7, C.muscle, { dim }) : joint(sh, 12, C.skin, { dim });
  s += joint(el, 7.5, C.skin, { dim });
  s += limb(el, ha, ...W.forearm, C.skin, { dim });
  if (highlight.includes('forearms')) s += halfLimb(el, ha, ...W.forearm, -back, C.muscle, { dim });
  s += ngon(ha, 7.5, 6, C.skin, { dim, rot: 0.3 });
  return s;
}

// Hands never leave the arm: pulled back to a nearly straight reach.
function within(shoulder, hand) {
  const d = sub(hand, shoulder);
  const max = BONES.upperArm + BONES.forearm - 1;
  const l = Math.hypot(d.x, d.y);
  return l <= max ? hand : add(shoulder, mul(d, max / l));
}

/**
 * Build a pose from a few anchors. Elbow/knee are solved with IK unless given.
 * anchors: hip, shoulder (or torsoAngleDeg), hand, ankle, toe, fx (+1 faces right)
 * Optional far-side overrides (other arm / leg): farHand, farElbow, farAnkle, farToe, farKnee.
 */
export function pose(a) {
  const fx = a.fx ?? 1;
  const hip = P(a.hip);
  const shoulder = a.shoulder
    ? P(a.shoulder)
    : add(hip, { x: Math.sin((a.torsoAngleDeg * Math.PI) / 180) * BONES.torso * fx, y: -Math.cos((a.torsoAngleDeg * Math.PI) / 180) * BONES.torso });
  const u = norm(sub(shoulder, hip));
  const head = a.head ? P(a.head) : add(shoulder, mul(u, BONES.neck));
  const hand = within(shoulder, P(a.hand));
  const ankle = P(a.ankle);
  const elbow = a.elbow ? P(a.elbow) : ik(shoulder, hand, BONES.upperArm, BONES.forearm, a.elbowBend ?? 1);
  const knee = a.knee ? P(a.knee) : ik(hip, ankle, BONES.thigh, BONES.shin, a.kneeBend ?? -1);
  const j = { fx, hip, shoulder, head, hand, elbow, ankle, knee, toe: P(a.toe) };
  // Far limbs default to the near ones; overrides give asymmetric poses (single arm, split stance).
  j.far = { ...j };
  if (a.farHand) {
    j.far.hand = within(shoulder, P(a.farHand));
    j.far.elbow = a.farElbow ? P(a.farElbow) : ik(shoulder, j.far.hand, BONES.upperArm, BONES.forearm, a.farElbowBend ?? a.elbowBend ?? 1);
  }
  if (a.farAnkle) {
    j.far.ankle = P(a.farAnkle);
    j.far.toe = P(a.farToe ?? [a.farAnkle[0] + 30 * fx, a.farAnkle[1] + 10]);
    j.far.knee = a.farKnee ? P(a.farKnee) : ik(hip, j.far.ankle, BONES.thigh, BONES.shin, a.farKneeBend ?? a.kneeBend ?? -1);
  }
  return j;
}

/**
 * Draw the mannequin. Layer order: far leg, far arm, torso, near leg, head, overHead, near arm.
 * farHighlight: also colour the far limbs (bilateral exercises where the far side is visible).
 */
export function figure(j, { highlight = [], farOffset = { x: 7, y: -4 }, farArm = true, farLeg = true, overHead = '', farHighlight = false, behindArm = '' } = {}) {
  const near = (p) => p;
  const far = (p) => add(p, farOffset);
  const t = torso(j.hip, j.shoulder, j.fx, 1, highlight);
  const fj = { ...j.far, nf: t.nf };
  const nj = { ...j, nf: t.nf };
  const farHL = farHighlight ? highlight : [];
  let s = '';
  if (farLeg) s += leg(fj, far, j.fx, FAR_DIM, farHL);
  if (farArm) s += arm(fj, far, t.nf, FAR_DIM, farHL);
  s += behindArm;
  s += t.svg;
  s += leg(nj, near, j.fx, 1, highlight);
  if (highlight.includes('glutes')) s += ngon(add(add(j.hip, mul(t.nf, -11)), mul(t.u, -3)), 14, 0, C.muscle);
  const neckBase = add(j.shoulder, mul(t.u, 10));
  s += limb(neckBase, lerp(neckBase, j.head, 0.75), 15, 13, C.skin, { bulge: 1 });
  s += ngon(j.head, 20, 7, C.skin, { irregular: 0.06, rot: -0.4, contrast: 0.32 });
  s += overHead;
  s += arm(nj, near, t.nf, 1, highlight);
  return s;
}
