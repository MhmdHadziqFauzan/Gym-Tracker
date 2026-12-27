// Exercise scenes for E11 Dumbbell Rack + Bench (043-051) and E12 Smith Machine (052-057).
import { PALETTE as C, add, bar, ngon, line, shadow, arrow } from './kit.mjs';
import { mv, mvn, swing } from './motion.mjs';
import { pose, figure } from './figure.mjs';
import { frontPose, frontFigure } from './figure-front.mjs';
import { plate, pad, frame, dumbbell } from './parts.mjs';
import { smithFront, smithBar } from './equipment.mjs';

const db = (c, r = 15) => dumbbell(c, { end: true, r });
const handsOnTop = (hands) => hands.map((h) => ngon(h, 7.5, 0, C.skin)).join('');

// ---------- Benches (side view) ----------
function flatBench(x0 = 112, x1 = 322, y = 342) {
  return frame([x0 + 24, 434], [x0 + 24, y], 12) + frame([x1 - 24, 434], [x1 - 24, y], 12) + pad([x0, y], [x1, y], 18);
}
function inclineBench() {
  return frame([196, 434], [168, 300], 10) + pad([198, 362], [150, 205], 26) + frame([252, 434], [252, 376], 12) + pad([205, 368], [292, 364], 16) + frame([150, 434], [330, 434], 10);
}
function uprightBench() {
  return frame([220, 434], [220, 372], 14) + pad([182, 364], [270, 364], 18) + pad([180, 356], [178, 150], 26) + frame([150, 434], [300, 434], 10);
}

// Side view of the dumbbell rack, as context for the standing dumbbell moves.
function rackSide() {
  let s = frame([420, 434], [420, 300], 12) + frame([400, 434], [440, 434], 10);
  s += frame([386, 318], [452, 304], 10) + frame([382, 372], [456, 360], 10);
  s += db([400, 300], 13) + db([434, 292], 13) + db([398, 354], 15) + db([438, 346], 15);
  return s;
}

// Lying on the flat bench, head to the left. Hands straight above the shoulders.
const lying = (hand) => pose({ hip: [276, 318], shoulder: [162, 318], hand, ankle: [334, 427], toe: [362, 437] });
const inclined = (hand, farHand) => pose({ hip: [222, 350], shoulder: [180, 240], hand, farHand, ankle: [306, 428], toe: [336, 437] });
const seated = (hand, farHand) => pose({ hip: [212, 352], torsoAngleDeg: 0, hand, farHand, ankle: [300, 427], toe: [330, 437] });
const standing = (extra) => pose({ hip: [244, 262], torsoAngleDeg: -2, ankle: [250, 427], toe: [280, 437], ...extra });

// ---------- E12 Smith machine (side view): rails at railX ----------
function smithSide(railX) {
  let s = frame([92, 434], [92, 56], 16) + frame([430, 434], [430, 56], 16) + frame([92, 60], [430, 60], 14);
  s += frame([70, 434], [452, 434], 12);
  s += bar([railX, 66], [railX, 428], 6, C.steel);
  return s;
}
const smithPlate = (c, r = 30) => plate(c, r) + bar(add(c, { x: -6, y: -14 }), add(c, { x: 6, y: -14 }), 6, C.frameDark);

export const freeScenes = {
  // 043 Dumbbell Bench Press: lying on the flat bench, dumbbells pressed up. Chest + triceps.
  '043': () => {
    const j = lying(mv([196, 282], [166, 196]));
    let s = shadow(240, 440, 180, 9) + flatBench();
    s += figure(j, { highlight: ['chest', 'triceps'], overHead: db(j.hand) });
    s += arrow([214, 286], [226, 240], [210, 200]);
    return s;
  },
  // 044 Incline Dumbbell Press: inclined bench. Upper chest.
  '044': () => {
    const j = inclined(mv([228, 214], [200, 120]));
    let s = shadow(240, 440, 160, 9) + inclineBench();
    s += figure(j, { highlight: ['chest'], overHead: db(j.hand) });
    s += arrow([258, 222], [272, 170], [250, 124]);
    return s;
  },
  // 045 Dumbbell Shoulder Press: seated upright. Delts + triceps.
  '045': () => {
    const j = seated(mv([242, 212], [228, 116]));
    let s = shadow(240, 440, 150, 9) + uprightBench();
    s += figure(j, { highlight: ['delts', 'triceps'], overHead: db(j.hand) });
    s += arrow([272, 226], [288, 180], [272, 130]);
    return s;
  },
  // 046 Dumbbell Lateral Raise: seen from the front, arms raised to the sides. Side delts.
  '046': () => {
    const hands = [swing([222, 154], 119, 98, 174), swing([290, 154], 119, 82, 6)];
    const j = frontPose({ cx: 256, hipY: 262, hands, ankles: [[236, 428], [276, 428]] });
    let s = shadow(256, 440, 120, 9);
    s += frontFigure(j, { highlight: ['delts'] });
    s += hands.map((h) => db(h, 14)).join('') + handsOnTop(hands);
    s += arrow([150, 300], [104, 266], [96, 196]) + arrow([362, 300], [408, 266], [416, 196]);
    return s;
  },
  // 047 One-Arm Dumbbell Row: knee and hand on the bench, dumbbell pulled to the hip. Lats.
  '047': () => {
    const j = pose({ hip: [178, 250], shoulder: [282, 205], hand: mv([286, 326], [236, 248]), ankle: [202, 427], toe: [232, 437], farHand: [286, 326], farKnee: [184, 328], farAnkle: [102, 330], farToe: [84, 322] });
    let s = shadow(230, 440, 170, 9) + flatBench(80, 330, 340);
    s += figure(j, { highlight: ['lats', 'upperBack'], overHead: db(j.hand), farOffset: { x: 4, y: -2 } });
    s += arrow([270, 330], [282, 290], [266, 252]);
    return s;
  },
  // 048 Dumbbell Curl: standing, palms up. Biceps.
  '048': () => {
    const j = standing({ hand: swing([248, 212], 57, 74, -24), elbow: [248, 212] });
    let s = shadow(300, 440, 170, 9) + rackSide();
    s += figure(j, { highlight: ['biceps'], overHead: db(j.hand) });
    s += arrow([318, 270], [338, 226], [318, 184]);
    return s;
  },
  // 049 Dumbbell Hammer Curl: neutral grip, dumbbell seen lengthwise. Biceps + forearms.
  '049': () => {
    const j = standing({ hand: swing([248, 212], 57, 74, -24), elbow: [248, 212] });
    let s = shadow(300, 440, 170, 9) + rackSide();
    s += figure(j, { highlight: ['biceps', 'forearms'], overHead: dumbbell(j.hand, { angle: mvn(164, 66), r: 13, half: 18 }) });
    s += arrow([322, 272], [344, 226], [326, 182]);
    return s;
  },
  // 050 Overhead Dumbbell Triceps Extension: seated, one dumbbell overhead in both hands. Triceps.
  '050': () => {
    const j = pose({ hip: [212, 352], torsoAngleDeg: 0, hand: swing([217, 173], 61, -212, -85), elbow: [217, 173], ankle: [300, 427], toe: [330, 437] });
    let s = shadow(240, 440, 150, 9) + uprightBench();
    s += figure(j, { highlight: ['triceps'], overHead: dumbbell(add(j.hand, { x: 0, y: -8 }), { angle: 90, r: 13, half: 18 }) });
    s += arrow([170, 196], [150, 150], [176, 108]);
    return s;
  },
  // 051 Dumbbell Shrug: seen from the front, shoulders lifted toward the ears. Traps.
  '051': () => {
    const hands = [[212, mvn(284, 272)], [300, mvn(284, 272)]];
    const j = frontPose({ cx: 256, hipY: 262, hands, ankles: [[236, 428], [276, 428]], shrug: mvn(-2, 10) });
    let s = shadow(256, 440, 120, 9);
    s += frontFigure(j, { highlight: ['traps'] });
    s += hands.map((h) => db(h, 15)).join('') + handsOnTop(hands);
    s += arrow([176, 168], [168, 146], [180, 118]) + arrow([336, 168], [344, 146], [332, 118]);
    return s;
  },

  // 052 Smith Bench Press: flat bench, bar on the rails above the chest. Chest + triceps.
  '052': () => {
    const j = lying(mv([168, 288], [168, 200]));
    let s = shadow(260, 440, 200, 9) + smithSide(168) + flatBench();
    s += figure(j, { highlight: ['chest', 'triceps'], overHead: smithPlate(j.hand) });
    s += arrow([216, 290], [228, 244], [212, 204]);
    return s;
  },
  // 053 Smith Incline Press. Upper chest.
  '053': () => {
    const j = inclined(mv([202, 218], [202, 126]));
    let s = shadow(260, 440, 200, 9) + smithSide(202) + inclineBench();
    s += figure(j, { highlight: ['chest'], overHead: smithPlate(j.hand) });
    s += arrow([258, 228], [272, 176], [250, 130]);
    return s;
  },
  // 054 Smith Shoulder Press: upright bench, bar overhead in front of the face. Delts + triceps.
  '054': () => {
    const j = seated(mv([240, 206], [240, 120]));
    let s = shadow(260, 440, 200, 9) + smithSide(240) + uprightBench();
    s += figure(j, { highlight: ['delts', 'triceps'], overHead: smithPlate(j.hand) });
    s += arrow([290, 228], [306, 182], [290, 132]);
    return s;
  },
  // 055 Smith Bent-Over Row: hips hinged, bar pulled to the belly. Lats + upper back.
  '055': () => {
    const j = pose({ hip: [214, 262], shoulder: [308, 196], hand: mv([296, 318], [296, 268]), ankle: [262, 427], toe: [292, 437] });
    let s = shadow(260, 440, 200, 9) + smithSide(296);
    s += figure(j, { highlight: ['lats', 'upperBack'], overHead: smithPlate(add(j.hand, { x: 0, y: 4 })) });
    s += arrow([346, 360], [358, 322], [346, 288]);
    return s;
  },
  // 056 Smith Shrug: seen from the front between the rails. Traps.
  '056': () => {
    const hands = [[206, mvn(278, 266)], [306, mvn(278, 266)]];
    const j = frontPose({ cx: 256, hipY: 262, hands, ankles: [[236, 428], [276, 428]], shrug: mvn(-2, 10) });
    let s = smithFront({ bench: false, bar: false });
    s += frontFigure(j, { highlight: ['traps'] });
    s += smithBar(mvn(280, 268)) + handsOnTop(hands);
    s += arrow([176, 168], [168, 146], [180, 118]) + arrow([336, 168], [344, 146], [332, 118]);
    return s;
  },
  // 057 Smith Squat: bar on the upper back, squat down and drive up. Quads + glutes.
  '057': () => {
    const hip = mv([212, 330], [254, 263]);
    const lean = (mvn(28, 6) * Math.PI) / 180;
    const sh = [hip[0] + Math.sin(lean) * 115, hip[1] - Math.cos(lean) * 115];
    const j = pose({ hip, shoulder: sh, hand: [sh[0] - 14, sh[1] - 14], elbow: [sh[0] - 44, sh[1] + 38], ankle: [276, 427], toe: [306, 437] });
    let s = shadow(260, 440, 200, 9) + smithSide(242);
    s += figure(j, { highlight: ['quads', 'glutes'], overHead: smithPlate({ x: 242, y: sh[1] - 2 }, 26) });
    s += arrow([336, 330], [348, 282], [336, 236]);
    return s;
  },
};

export { line };
