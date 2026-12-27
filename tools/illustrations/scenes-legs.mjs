// Exercise scenes for E13 Hack Squat (058-060), E14 Treadmill (061-063), E15 Leg Press / Hack 2-in-1 (064-069)
// and E16 Seated Leg Curl (070).
import { PALETTE as C, P, add, sub, mul, norm, perp, bar, ngon, line, rect, facet, shadow, arrow } from './kit.mjs';
import { motion, mv, mvn, swing } from './motion.mjs';
import { pose, figure, BONES } from './figure.mjs';
import { plate, pad, frame, inset, path, tower, weightStack } from './parts.mjs';

// ---------- Hack squat (E13, and the hack mode of E15) ----------
// Torso lies back along the sled rails: direction from hip to shoulder.
const HACK_DIR = norm({ x: -0.57, y: -0.82 });

// rest: hip and ankle of the still art; rails and footplate stay there while the sled moves.
function hackScene({ hip, ankle, toe, hl, stance, arrowPts, lime = true, rest = { hip: [250, 318], ankle: [330, 404] } }) {
  hip = { x: hip[0], y: hip[1] };
  const restShoulder = add({ x: rest.hip[0], y: rest.hip[1] }, mul(HACK_DIR, BONES.torso));
  const shoulder = add(hip, mul(HACK_DIR, BONES.torso));
  const j = pose({ hip, shoulder, hand: add(shoulder, { x: 40, y: -10 }), elbow: add(shoulder, { x: 22, y: 40 }), ankle, toe });
  const back = perp(HACK_DIR); // (0.82,-0.57) faces the front; the pad sits on the other side
  const off = (p, k) => add(p, mul(back, -k));
  const accent = lime ? C.lime : C.frameDark;
  let s = shadow(260, 440, 200, 9);
  s += frame([80, 434], [430, 434], 12);
  // Rails behind the sled, parallel to the torso.
  const railTop = off(add(restShoulder, mul(HACK_DIR, 60)), 46);
  const railBottom = add(railTop, mul(HACK_DIR, -(428 - railTop.y) / -HACK_DIR.y));
  s += frame(railBottom, railTop, 16);
  s += frame([110, 434], off(add(restShoulder, mul(HACK_DIR, 56)), 46), 14);
  // Footplate under the feet.
  const plateC = { x: rest.ankle[0] + 6, y: rest.ankle[1] + 14 };
  s += frame([plateC.x + 40, 434], [plateC.x + 20, plateC.y + 4], 12);
  s += bar(add(plateC, { x: -36, y: 10 }), add(plateC, { x: 44, y: -6 }), 12, C.frameDark);
  // Sled: carriage bars, plate horn with a plate, back pad and shoulder pad.
  s += bar(off(hip, 30), off(add(shoulder, mul(HACK_DIR, 18)), 30), 12, accent);
  s += plate(off(add(hip, mul(HACK_DIR, 30)), 44), 30);
  s += pad(off(add(hip, mul(HACK_DIR, -14)), 22), off(add(shoulder, mul(HACK_DIR, 14)), 22), 26);
  const handle = bar(add(shoulder, { x: 30, y: -24 }), add(shoulder, { x: 50, y: -6 }), 8, C.steel);
  s += figure(j, { highlight: hl, overHead: ngon(add(shoulder, { x: 4, y: -14 }), 14, 0, C.pad) + bar(add(shoulder, { x: 4, y: -14 }), add(shoulder, { x: 34, y: -22 }), 10, accent) + handle });
  s += arrow(...arrowPts);
  if (stance) s += inset(84, 60, 'stance', stance);
  return s;
}

// ---------- Treadmill (E14) ----------
// deck: y at the back (x=120) and at the front (x=380).
function treadmill(yBack, yFront) {
  const yAt = (x) => yBack + ((yFront - yBack) * (x - 120)) / 260;
  let s = shadow(260, 440, 170, 9);
  s += frame([130, 434], [126, yAt(126) + 6], 10) + frame([372, 434], [372, yAt(372) + 6], 12);
  s += bar([112, yAt(112) + 8], [398, yAt(398) + 8], 22, C.frameDark);
  s += bar([118, yAt(118)], [384, yAt(384)], 6, '#2E3238');
  s += rect(372, yAt(372) - 16, 40, 30, C.frame);
  s += frame([388, yAt(388) - 8], [366, 196], 14);
  s += rect(340, 168, 56, 34, C.frameDark) + rect(346, 174, 44, 22, C.window, { hl: false }) + line([356, 186], [368, 180], C.lime, 3);
  s += bar([372, 252], [300, 254], 10, C.frameDark);
  return { svg: s, yAt };
}
function walker(yAt, { stride = 46, hl, lean = 4 }) {
  if (motion.phase !== null) return walkCycle(yAt, { stride, lean });
  const nx = 252 + stride, fx = 252 - stride;
  const ny = yAt(nx) - 8, fy = yAt(fx) - 10;
  const hipY = Math.min(ny, fy) - 160;
  return pose({
    hip: [250, hipY], torsoAngleDeg: lean,
    hand: [300, hipY + 26], farHand: [214, hipY + 72],
    ankle: [nx, ny], toe: [nx + 30, yAt(nx + 30) - 2],
    farAnkle: [fx, fy - 6], farToe: [fx + 24, yAt(fx + 24) - 1],
  });
}
// One frame of the walk. Each foot glides back with the belt for 60 % of the
// stride, then swings forward with a lift; the arms swing against the legs.
function walkCycle(yAt, { stride, lean }) {
  const foot = (p) => {
    p = ((p % 1) + 1) % 1;
    const ground = p < 0.6;
    const k = ground ? p / 0.6 : (p - 0.6) / 0.4;
    const ease = ground ? k : k * k * (3 - 2 * k);
    const x = ground ? 256 + stride - 2 * stride * ease : 256 - stride + 2 * stride * ease;
    const lift = ground ? Math.max(0, k - 0.75) * 34 : Math.sin(Math.PI * (0.25 + 0.75 * k)) * 17;
    // Heel strike: toes up. Push-off: toes down.
    const toe = ground ? (k < 0.18 ? -9 * (1 - k / 0.18) : k > 0.75 ? (k - 0.75) * 30 : 0) : 8 - 17 * k;
    const y = yAt(x) - 9 - lift;
    return { ankle: [x, y], toe: [x + 29, y + 7 + toe + (yAt(x + 29) - yAt(x))], side: (x - 256) / stride };
  };
  const near = foot(motion.phase), far = foot(motion.phase + 0.5);
  const hipY = yAt(252) - 167 + Math.cos(motion.phase * 4 * Math.PI) * 2.5;
  const hand = (s) => [258 - s * 38, hipY + 6 - Math.max(0, -s) * 26];
  return pose({
    hip: [250, hipY], torsoAngleDeg: lean,
    hand: hand(near.side), farHand: hand(far.side),
    ankle: near.ankle, toe: near.toe, farAnkle: far.ankle, farToe: far.toe,
  });
}
// Marks that run with the belt.
function beltMarks(yAt) {
  if (motion.phase === null) return '';
  let s = '';
  for (let i = 0; i < 6; i++) {
    const x = 128 + ((((i / 6 - motion.phase / 3) % 1) + 1) % 1) * 240;
    s += line([x, yAt(x)], [x + 10, yAt(x + 10)], '#565D68', 3);
  }
  return s;
}
// Corner icon instead of text: incline wedge, flat line, or interval bars.
function cardioIcon(kind) {
  let s = rect(40, 34, 88, 52, '#22252B', { hl: false });
  if (kind === 'incline') s += facet([[54, 74], [114, 74], [114, 48]], C.lime, { hl: false, maxR: 4 });
  if (kind === 'flat') s += bar([54, 66], [114, 66], 8, C.lime);
  if (kind === 'interval') [24, 12, 24, 12].forEach((h, i) => (s += rect(54 + i * 16, 76 - h, 10, h, i % 2 ? '#59606C' : C.lime, { hl: false })));
  return s;
}

// ---------- Leg press 45° (E15) ----------
const RAIL = norm({ x: 0.71, y: -0.71 });
function legPress({ ankle, toeUp = 26, hl, stance, farAnkle, farToe, calf = false }) {
  const hip = { x: 196, y: 372 };
  const shoulder = add(hip, mul(norm({ x: -0.72, y: -0.69 }), BONES.torso));
  const a = { x: ankle[0], y: ankle[1] };
  const toe = calf ? P(swing(a, toeUp, -154, -114)) : add(a, mul(norm({ x: -0.71, y: -0.71 }), toeUp));
  const j = pose({ hip, shoulder, hand: [212, 360], ankle: a, toe, kneeBend: -1, farAnkle, farToe });
  const plateC = add(calf ? toe : a, mul(RAIL, 12));
  const railEnd = add({ x: 300, y: 270 }, mul(RAIL, 162));
  const along = norm({ x: 0.71, y: 0.71 });
  let s = shadow(250, 440, 210, 9);
  s += frame([56, 434], [456, 434], 12);
  s += frame([236, 434], railEnd, 16);
  s += frame([440, 434], [440, 200], 14);
  s += frame([190, 434], [196, 398], 14);
  const sled = add(plateC, mul(RAIL, 30));
  s += bar(add(sled, mul(along, -40)), add(sled, mul(along, 44)), 16, C.frameDark);
  s += plate(add(sled, mul(RAIL, 18)), 32);
  s += bar(add(plateC, mul(along, -58)), add(plateC, mul(along, 52)), 13, C.frameDark);
  s += pad([174, 396], [240, 388], 18);
  s += pad(add(hip, { x: -14, y: 18 }), add(shoulder, { x: -36, y: -4 }), 26);
  s += figure(j, { highlight: hl, farHighlight: false });
  s += arrow(add(plateC, { x: -40, y: 70 }), add(plateC, { x: 0, y: 52 }), add(plateC, { x: 36, y: 22 }));
  if (stance) s += inset(84, 60, 'stance', stance);
  return s;
}

// ---------- Seated leg curl (E16) ----------
// Seated, thighs held under the roller, the ankle roller pulled down and back.
function legCurl() {
  const hip = { x: 214, y: 326 };
  const knee = { x: 298, y: 322 };
  const shin = P(swing([0, 0], 1, 22, 110.4));
  const ankle = add(knee, mul(shin, BONES.shin));
  const j = pose({ hip, torsoAngleDeg: -10, hand: [252, 312], knee, ankle, toe: swing(ankle, 25, -70, 18.4) });
  const calf = add(add(knee, mul(shin, 74)), mul(perp(shin), 16));
  let s = shadow(250, 440, 200, 9);
  s += frame([60, 434], [410, 434], 12);
  s += tower(66, 120, 50, 314) + weightStack(76, 166, 30, 248, { plates: 10, pinAt: 5, lift: mvn(0, 48) });
  s += frame([116, 290], [160, 290], 10);
  s += frame([230, 434], [230, 356], 16);
  s += pad([170, 350], [294, 350], 22);
  s += pad(add(hip, { x: -30, y: 2 }), add(j.shoulder, { x: -30, y: -8 }), 24);
  // Lever from the knee pivot to the ankle roller (behind the legs).
  s += frame([330, 434], [330, 304], 12);
  s += bar([330, 304], [300, 318], 10, C.frameDark);
  s += bar(knee, calf, 12, C.lime);
  s += ngon(calf, 15, 0, C.pad) + ngon(calf, 5, 0, C.steel);
  s += ngon(knee, 9, 0, C.steel);
  s += figure(j, { highlight: ["hamstrings"] });
  // Thigh hold-down roller, end-on, just above the knees.
  const roller = { x: 280, y: 296 };
  s += bar(roller, [332, 280], 9, C.frameDark);
  s += ngon(roller, 14, 0, C.pad) + ngon(roller, 5, 0, C.steel);
  s += arrow([368, 346], [364, 408], [316, 420]);
  return s;
}

export const legScenes = {
  // 058 Hack Squat: back on the sled, squat down and drive up. Quads + glutes.
  '058': () => hackScene({ hip: mv([250, 318], [222, 277.7]), ankle: [330, 404], toe: [360, 412], hl: ['quads', 'glutes'], stance: 18, arrowPts: [[312, 290], [292, 236], [252, 200]] }),
  // 059 Narrow-Stance Hack Squat: feet close together. Quads.
  '059': () => hackScene({ hip: mv([250, 318], [222, 277.7]), ankle: [330, 404], toe: [360, 412], hl: ['quads'], stance: 7, arrowPts: [[312, 290], [292, 236], [252, 200]] }),
  // 060 Hack Machine Calf Raise: legs straight, heels lifted on the platform edge. Calves.
  '060': () => hackScene({ rest: { hip: [300, 248], ankle: [334, 396] }, hip: mv([305, 256], [298, 246]), ankle: mv([330, 405], [335, 394]), toe: [360, 414], hl: ['calves'], arrowPts: [[300, 424], [296, 400], [312, 384]] }),

  // 061 Incline Walk: deck inclined. Glutes + calves.
  '061': () => {
    const t = treadmill(420, 392);
    return t.svg + beltMarks(t.yAt) + figure(walker(t.yAt, { stride: 46 }), { highlight: ['glutes', 'calves'] }) + cardioIcon('incline');
  },
  // 062 Easy Walk / Cooldown: flat deck, short relaxed stride.
  '062': () => {
    const t = treadmill(414, 414);
    return t.svg + beltMarks(t.yAt) + figure(walker(t.yAt, { stride: 32, lean: 1 }), { highlight: [] }) + cardioIcon('flat');
  },
  // 063 Interval Walk: brisk stride alternating with easy walking.
  '063': () => {
    const t = treadmill(418, 404);
    return t.svg + beltMarks(t.yAt) + figure(walker(t.yAt, { stride: 56, lean: 7 }), { highlight: ['quads', 'calves'] }) + cardioIcon('interval');
  },

  // 064 Leg Press 45°: feet on the plate, knees bent, push along the rails. Quads + glutes.
  '064': () => legPress({ ankle: mv([282, 288], [318, 252]), hl: ['quads', 'glutes'], stance: 18 }),
  // 065 Narrow-Stance Leg Press. Quads.
  '065': () => legPress({ ankle: mv([282, 288], [318, 252]), hl: ['quads'], stance: 7 }),
  // 066 Wide-Stance Leg Press. Glutes + inner thighs.
  '066': () => legPress({ ankle: mv([282, 288], [318, 252]), hl: ['glutes', 'quads'], stance: 30 }),
  // 067 Single-Leg Press: one foot on the plate, the other on the floor.
  '067': () => legPress({ ankle: mv([282, 288], [318, 252]), hl: ['quads', 'glutes'], farAnkle: [246, 424], farToe: [272, 434] }),
  // 068 Leg Press Calf Raise: legs straight, balls of the feet on the plate's lower edge. Calves.
  '068': () => legPress({ ankle: [306, 262], hl: ['calves'], calf: true, toeUp: 30 }),
  // 069 Hack Squat (back-rest mode of the 2-in-1): shoulders under the pads. Quads + glutes.
  '069': () => hackScene({ hip: mv([250, 318], [222, 277.7]), ankle: [330, 404], toe: [360, 412], hl: ['quads', 'glutes'], lime: false, arrowPts: [[312, 290], [292, 236], [252, 200]] }),

  // 070 Seated Leg Curl: thighs under the roller, heels pulled down and back. Hamstrings.
  '070': legCurl,
};

export { sub, path };
