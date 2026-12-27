// Exercise scenes for the chest / shoulder / back / arm machines: E03-E10 (022-042).
import { PALETTE as C, add, lerp, bar, ngon, line, shadow, arrow } from './kit.mjs';
import { mv, mvn, swing } from './motion.mjs';
import { pose, figure } from './figure.mjs';
import { frontPose, frontFigure } from './figure-front.mjs';
import { weightStack, plate, pad, frame, tower, inset, path, hourglass, steelBar, dumbbell } from './parts.mjs';
import { flyMachine, flyArms, multiFlight, multiFlightArms } from './equipment.mjs';

const gripEnd = (c, r = 6) => ngon(c, r + 2, 0, C.frameDark) + ngon(c, r * 0.5, 0, C.steel, { hl: false });
const handsOnTop = (hands) => hands.map((h) => ngon(h, 7.5, 0, C.skin)).join('');
const TEMPO = hourglass(452, 70, 1.1);

// ---------- E03 Seated Chest Press (selectorized) ----------
function chestPress({ hand, farHand, hl = ['chest', 'triceps'], arrowPts, tempo = false }) {
  const j = pose({ hip: [206, 352], torsoAngleDeg: 0, hand, farHand, ankle: [296, 427], toe: [326, 437] });
  let s = shadow(240, 440, 190, 9);
  s += frame([60, 434], [400, 434], 12);
  s += tower(66, 120, 50, 314) + weightStack(76, 166, 30, 248, { plates: 10, pinAt: 4, lift: mvn(0, 48) });
  s += line([116, 424], [360, 424], C.cable, 2);
  s += frame([214, 434], [214, 372], 14);
  s += pad([176, 364], [262, 364], 18);
  s += pad([172, 354], [176, 166], 26);
  s += path([[360, 422], [348, 330], [hand[0] + 4, hand[1] + 8]], 14, C.frame);
  s += ngon([360, 422], 8, 0, C.steel);
  s += figure(j, { highlight: hl, overHead: gripEnd(add(j.hand, { x: 2, y: 2 }), 7) });
  s += arrow(...arrowPts);
  if (tempo) s += TEMPO;
  return s;
}

// ---------- E04 Incline Chest Press (plate-loaded) ----------
function inclinePress({ hand, farHand, arrowPts, tempo = false }) {
  const j = pose({ hip: [222, 350], shoulder: [180, 240], hand, farHand, ankle: [306, 428], toe: [336, 437] });
  const pivot = { x: 120, y: 95 };
  const gripTop = add(j.hand, { x: 2, y: -16 });
  let s = shadow(260, 440, 200, 9);
  s += frame([90, 434], [420, 434], 12);
  s += frame([118, 434], [118, 88], 18);
  s += frame([196, 434], [168, 300], 10);
  s += pad([198, 362], [150, 205], 26);
  s += frame([252, 434], [252, 376], 12);
  s += pad([205, 368], [292, 364], 16);
  const handle = bar(add(j.hand, { x: -1, y: -16 }), add(j.hand, { x: 6, y: 22 }), 9, C.steel);
  s += figure(j, { highlight: ['chest'], overHead: handle });
  s += bar(pivot, gripTop, 16, C.lime);
  s += ngon(pivot, 10, 6, C.steel);
  s += plate(lerp(pivot, gripTop, 0.5), 28);
  s += arrow(...arrowPts);
  if (tempo) s += TEMPO;
  return s;
}

// ---------- E05 Shoulder Press (plate-loaded) ----------
function shoulderPress({ hand, farHand, neutral = false }) {
  const j = pose({ hip: [212, 352], torsoAngleDeg: 0, hand, farHand, ankle: [300, 427], toe: [330, 437] });
  let s = shadow(250, 440, 190, 9);
  s += frame([90, 434], [400, 434], 12);
  s += frame([118, 434], [128, 340], 16);
  s += frame([220, 434], [220, 372], 14);
  s += pad([182, 364], [270, 364], 18);
  s += pad([180, 356], [178, 150], 26);
  const grip = neutral ? bar(add(j.hand, { x: -13, y: 2 }), add(j.hand, { x: 13, y: -2 }), 9, C.steel) : gripEnd(j.hand, 7);
  s += figure(j, { highlight: ['delts', 'triceps'], overHead: grip });
  s += path([[128, 346], [140, 186], [hand[0] + 2, hand[1] - 8]], 18, C.lime);
  s += ngon([128, 346], 9, 0, C.steel);
  s += plate([140, 190], 30);
  s += arrow([272, 228], [288, 182], [272, 132]);
  return s;
}

// ---------- E06 Seated Row (plate-loaded) ----------
function seatedRow({ hand, elbow, farHand, hl = ['lats', 'upperBack'] }) {
  const j = pose({ hip: [206, 352], torsoAngleDeg: 6, hand, elbow, farHand, ankle: [296, 427], toe: [326, 437] });
  let s = shadow(260, 440, 190, 9);
  s += frame([110, 434], [430, 434], 12);
  s += path([[360, 420], [338, 330], [hand[0] + 10, hand[1] + 16]], 16, C.lime);
  s += ngon([360, 420], 9, 0, C.steel);
  s += plate([352, 386], 30);
  s += frame([212, 434], [212, 372], 14);
  s += pad([176, 364], [258, 364], 18);
  s += frame([268, 300], [318, 360], 12) + frame([318, 360], [318, 434], 14);
  s += pad([262, 222], [264, 300], 24);
  s += figure(j, { highlight: hl, overHead: bar(add(j.hand, { x: 0, y: -12 }), add(j.hand, { x: 2, y: 12 }), 9, C.steel) });
  s += arrow([350, 236], [318, 220], [284, 230]);
  return s;
}

// ---------- E07 Pec Fly / Rear Delt Fly (front view, seated) ----------
function flyScene({ hx, hands, view, hl, arrows }) {
  const j = frontPose({ cx: 256, hipY: 330, hands, ankles: [[228, 428], [284, 428]], knees: [[230, 362], [282, 362]] });
  let s = flyMachine(hx, { person: true });
  s += frontFigure(j, { view, highlight: hl });
  s += flyArms(hx);
  s += handsOnTop(hands.filter((h) => hx.includes(h[0])));
  for (const a of arrows) s += arrow(...a);
  return s;
}

// ---------- E08 Preacher Curl ----------
function preacher({ hand, farHand, grip, dumbbellGrip = false }) {
  const j = pose({ hip: [176, 344], torsoAngleDeg: 22, hand, elbow: [268, 282], farHand, ankle: [252, 427], toe: [282, 437] });
  let s = shadow(250, 440, 170, 9);
  s += frame([110, 434], [380, 434], 12);
  s += frame([170, 434], [170, 362], 14);
  s += pad([136, 354], [208, 354], 18);
  s += frame([268, 316], [306, 434], 14);
  const held = dumbbellGrip ? dumbbell(j.hand, { end: true, r: 15 }) : plate(j.hand, 26);
  s += figure(j, { highlight: ['biceps'], overHead: pad([230, 272], [292, 330], 26) + held });
  s += arrow([350, 318], [364, 276], [340, 236]);
  if (grip) s += inset(84, 60, 'grip', grip);
  return s;
}

// ---------- E09 Pulldown Machine (plate-loaded), used as a push-down / dip press ----------
// Seated, thighs under the roller, the hanging U-handles pushed from above down beside the hips.
function dipPress() {
  const j = pose({ hip: [232, 352], torsoAngleDeg: 4, hand: mv([262, 262], [274, 342]), elbow: mv([206, 284], [232, 300]), ankle: [318, 426], toe: [348, 437] });
  const pivot = [126, 110];
  const front = swing(pivot, 190.7, 4, 24.1), rear = swing(pivot, 38.5, 184.5, 204.6);
  let s = shadow(260, 440, 190, 9);
  s += frame([90, 434], [420, 434], 12);
  s += frame([120, 434], pivot, 18);
  s += frame([240, 434], [240, 372], 14);
  s += pad([198, 362], [286, 362], 18);
  s += frame([126, 300], [300, 318], 10);
  // Lever rotated down at the front; the rear horn (with a plate) swings up.
  s += path([rear, pivot, front], 18, C.lime);
  s += plate(rear, 30);
  s += ngon(pivot, 9, 0, C.steel);
  s += path([front, [front[0] - 6, front[1] + 94], [j.hand.x + 4, j.hand.y - 8]], 11, C.lime);
  const grip = bar(add(j.hand, { x: -6, y: -10 }), add(j.hand, { x: 6, y: 10 }), 9, C.steel);
  s += figure(j, { highlight: ['triceps', 'chest'], overHead: grip });
  s += ngon([300, 318], 14, 8, C.pad);
  s += arrow([330, 220], [342, 270], [324, 324]);
  return s;
}

export const machineScenes = {
  // 022 Seated Chest Press: handles pressed forward. Chest + triceps.
  '022': () => chestPress({ hand: mv([252, 250], [326, 238]), arrowPts: [[268, 204], [302, 192], [340, 204]] }),
  // 023 Single-Arm Chest Press: one arm presses, the other waits at the chest.
  '023': () => chestPress({ hand: mv([252, 250], [326, 238]), farHand: [252, 250], arrowPts: [[268, 204], [302, 192], [340, 204]] }),
  // 024 Slow-Tempo Chest Press: 3-second lowering (arrow toward the chest + hourglass).
  '024': () => chestPress({ hand: mv([252, 250], [326, 238]), arrowPts: [[344, 204], [306, 190], [268, 204]], tempo: true }),

  // 025 Incline Chest Press: reclined, pushing the handles forward-up. Upper chest.
  '025': () => inclinePress({ hand: mv([232, 240], [290, 212]), arrowPts: [[318, 252], [348, 240], [370, 212]] }),
  // 026 Single-Arm Incline Press (iso-lateral).
  '026': () => inclinePress({ hand: mv([232, 240], [290, 212]), farHand: [226, 232], arrowPts: [[318, 252], [348, 240], [370, 212]] }),
  // 027 Slow-Tempo Incline Press.
  '027': () => inclinePress({ hand: mv([232, 240], [290, 212]), arrowPts: [[370, 212], [348, 240], [318, 256]], tempo: true }),

  // 028 Shoulder Press: handles pressed overhead. Delts + triceps.
  '028': () => shoulderPress({ hand: mv([246, 214], [236, 118]) }),
  // 029 Single-Arm Shoulder Press.
  '029': () => shoulderPress({ hand: mv([246, 214], [236, 118]), farHand: [236, 214] }),
  // 030 Neutral-Grip Shoulder Press: palms facing in (handle seen lengthwise).
  '030': () => shoulderPress({ hand: mv([246, 214], [236, 118]), neutral: true }),

  // 031 Seated Row: chest on the pad, handles pulled back. Lats + upper back.
  '031': () => seatedRow({ hand: mv([332, 262], [278, 286]), elbow: mv([276, 256], [214, 300]) }),
  // 032 Single-Arm Seated Row.
  '032': () => seatedRow({ hand: mv([332, 262], [278, 286]), elbow: mv([276, 256], [214, 300]), farHand: [328, 270] }),
  // 033 Wide-Elbow Seated Row: elbows flared to shoulder height. Upper back + rear delts.
  '033': () => seatedRow({ hand: mv([332, 250], [276, 246]), elbow: mv([276, 250], [218, 250]), hl: ['upperBack', 'delts'] }),

  // 034 Pec Fly: seen from the front, handles brought together. Chest.
  '034': () => flyScene({ hx: mv([122, 390], [238, 274]), hands: [[mvn(122, 238), 238], [mvn(390, 274), 238]], view: 'front', hl: ['chest'], arrows: [[[150, 196], [176, 178], [214, 184]], [[362, 196], [336, 178], [298, 184]]] }),
  // 035 Rear Delt Fly: facing the pad (seen from behind), arms swept wide. Rear delts + upper back.
  '035': () => flyScene({ hx: mv([238, 274], [122, 390]), hands: [[mvn(238, 122), 238], [mvn(274, 390), 238]], view: 'back', hl: ['delts', 'upperBack'], arrows: [[[208, 176], [166, 160], [128, 178]], [[304, 176], [346, 160], [384, 178]]] }),
  // 036 Single-Arm Pec Fly: one handle in, the other hand rests on the thigh.
  '036': () => flyScene({ hx: [124, mvn(390, 274)], hands: [[232, 330], [mvn(390, 274), 238]], view: 'front', hl: ['chest'], arrows: [[[362, 196], [336, 178], [298, 184]]] }),

  // 037 EZ Bar Preacher Curl. Biceps.
  '037': () => preacher({ hand: swing([268, 282], 60, 40, -70), grip: 17 }),
  // 038 Close-Grip Preacher Curl.
  '038': () => preacher({ hand: swing([268, 282], 60, 40, -70), grip: 8 }),
  // 039 Wide-Grip Preacher Curl.
  '039': () => preacher({ hand: swing([268, 282], 60, 40, -70), grip: 28 }),
  // 040 Single-Arm Dumbbell Preacher Curl: the other arm rests on the pad.
  '040': () => preacher({ hand: swing([268, 282], 60, 40, -70), farHand: [300, 338], dumbbellGrip: true }),

  // 041 Pulldown Machine (push day): U-handles pushed from above down to the hips. Triceps + chest.
  '041': () => dipPress(),

  // 042 Standing Multi Flight (pull day): standing on the step facing the machine (seen from behind),
  // arms spread wide and pulled down toward the centre in front of the hips. Lats.
  '042': () => {
    const hands = [mv([134, 196], [210, 300]), mv([378, 196], [302, 300])];
    const j = frontPose({ cx: 256, hipY: 248, hands, ankles: [[238, 412], [274, 412]] });
    let s = multiFlight(hands, { person: true });
    s += multiFlightArms(hands);
    s += frontFigure(j, { view: 'back', highlight: ['lats'] });
    s += handsOnTop(hands);
    s += arrow([132, 268], [146, 330], [214, 348]) + arrow([380, 268], [366, 330], [298, 348]);
    return s;
  },
};

export { steelBar };
