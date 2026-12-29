// Exercise scenes for E01 Lat Pulldown (001-005, 071) and E02 Cable Station (006-021).
import { PALETTE as C, P, add, sub, mul, lerp, norm, perp, bar, ngon, line, shadow, arrow } from './kit.mjs';
import { mv, mvn, swing } from './motion.mjs';
import { pose, figure } from './figure.mjs';
import { frontPose, frontFigure } from './figure-front.mjs';
import { weightStack, pulley, pad, frame, tower, inset, path } from './parts.mjs';

// ---------- E01 Lat Pulldown (side view) ----------
const LAT_PULLEY = [222, 84];

function latMachine(j, { attach, handle, arrowPts, grip, rollerAccent = false, hl = ['lats'], farHand }) {
  const roller = add(lerp(j.hip, j.knee, 0.86), { x: 0, y: -26 });
  let s = shadow(290, 440, 190, 9);
  s += frame([110, 434], [440, 434], 12);
  s += tower(360, 104, 56, 330);
  s += weightStack(372, 150, 32, 264, { plates: 11, pinAt: 4, lift: mvn(0, 56) });
  s += frame([392, 110], [212, 74], 15);
  s += pulley(LAT_PULLEY, 12);
  s += pulley([392, 112], 10);
  s += line(LAT_PULLEY, attach, C.cable, 2);
  s += frame([248, 434], [248, 360], 12);
  s += pad([195, 352], [288, 352], 16);
  s += figure(j, { highlight: hl, overHead: handle });
  s += frame([360, roller.y], [roller.x, roller.y], 10);
  s += ngon(roller, 14, 8, C.pad, { contrast: 0.35 });
  if (rollerAccent) s += ngon(roller, 5, 0, C.lime);
  s += arrow(...arrowPts);
  if (grip) s += inset(84, 60, 'grip', grip);
  return s;
}

const latSeat = { hip: [240, 340], torsoAngleDeg: -8, ankle: [318, 426], toe: [348, 437] };
function wideBar(c) {
  return bar(add(c, { x: -26, y: 9 }), add(c, { x: 30, y: -11 }), 7, C.frameDark) +
    bar(add(c, { x: -26, y: 9 }), add(c, { x: -34, y: 22 }), 6, C.frameDark) +
    bar(add(c, { x: 30, y: -11 }), add(c, { x: 36, y: 2 }), 6, C.frameDark);
}
// Short handle seen end-on (straight bar, D-handle, V-handle grips).
const gripEnd = (c, r = 6) => ngon(c, r + 2, 0, C.frameDark) + ngon(c, r * 0.5, 0, C.steel, { hl: false });

// ---------- E02 Cable Station (side view) ----------
// Tower with an adjustable pulley column; side 'right' (figure faces it) or 'left' (behind the figure).
function cableTower(py, side = 'right') {
  const R = side === 'right';
  const tx = R ? 392 : 74;
  const colX = R ? 380 : 132;
  const pc = [R ? 366 : 146, py];
  let s = tower(tx, 50, 46, 384);
  s += weightStack(tx + 9, 150, 28, 264, { plates: 11, pinAt: 5, lift: mvn(0, 56) });
  s += bar([colX, 56], [colX, 430], 10, C.steel);
  s += bar([colX, py - 16], [colX, py + 14], 16, C.frameDark);
  s += pulley(pc, 11);
  return { svg: s, pulley: pc };
}

function cableScene({ py, side = 'right', j, hl, handle = '', cableTo, arrowPts, floor = [290, 470], behind = false, extra = '', front = '', grip }) {
  const t = cableTower(py, side);
  let s = shadow((floor[0] + floor[1]) / 2, 440, (floor[1] - floor[0]) / 2 + 10, 9);
  s += frame([floor[0], 434], [floor[1], 434], 12);
  s += t.svg;
  s += extra;
  const cable = cableTo ? line(t.pulley, cableTo, C.cable, 2) : '';
  if (behind) s += figure(j, { highlight: hl, overHead: handle, behindArm: cable });
  else s += cable + figure(j, { highlight: hl, overHead: handle });
  s += front;
  if (arrowPts) s += arrow(...arrowPts);
  if (grip) s += inset(84, 60, 'grip', grip);
  return s;
}

function rope(attach, hand) {
  return line(attach, add(hand, { x: 1, y: 8 }), '#6A717C', 6) + line(attach, add(hand, { x: 8, y: 4 }), '#555B65', 6) +
    ngon(add(hand, { x: 2, y: 16 }), 5, 6, '#6A717C') + ngon(attach, 4, 6, C.steel);
}
function ropeTo(attach, hand) {
  return line(attach, add(hand, { x: -2, y: 6 }), '#6A717C', 6) + line(attach, add(hand, { x: 4, y: 2 }), '#555B65', 6) + ngon(attach, 4, 6, C.steel);
}

// Front view of one cable column (for the sideways cable moves).
function columnFront(x, py) {
  let s = bar([x, 50], [x, 434], 20, C.frame);
  s += bar([x + 16, 56], [x + 16, 430], 9, C.steel);
  s += bar([x + 16, py - 16], [x + 16, py + 14], 16, C.frameDark);
  s += pulley([x + 16, py], 11);
  return s;
}

export const cableScenes = {
  // 001 Lat Pulldown: wide grip, bar pulled to the upper chest. Lats.
  '001': () => {
    const j = pose({ ...latSeat, hand: mv([240, 120], [256, 238]) });
    const c = add(j.hand, { x: 2, y: -3 });
    return latMachine(j, { attach: c, handle: wideBar(c), arrowPts: [[304, 140], [312, 180], [304, 214]], grip: 28 });
  },
  // 002 Seated Lat Pulldown: start position, thighs locked under the roller.
  '002': () => {
    const j = pose({ ...latSeat, hand: mv([236, 118], [256, 238]) });
    const c = add(j.hand, { x: 2, y: -3 });
    return latMachine(j, { attach: c, handle: wideBar(c), arrowPts: [[296, 110], [306, 160], [296, 214]], rollerAccent: true });
  },
  // 003 Close-Grip Lat Pulldown: V-handle, neutral grip.
  '003': () => {
    const j = pose({ ...latSeat, hand: mv([246, 122], [258, 236]) });
    const c = add(j.hand, { x: 0, y: -16 });
    const handle = bar(c, add(j.hand, { x: 6, y: 2 }), 6, C.frameDark) + bar(c, add(j.hand, { x: -6, y: 4 }), 6, C.frameDark) + gripEnd(j.hand);
    return latMachine(j, { attach: c, handle, arrowPts: [[304, 140], [312, 180], [304, 214]], grip: 7, hl: ['lats', 'biceps'] });
  },
  // 004 Reverse-Grip Lat Pulldown: underhand, shoulder width. Lats + biceps.
  '004': () => {
    const j = pose({ ...latSeat, hand: mv([242, 121], [254, 240]) });
    const c = add(j.hand, { x: 1, y: -3 });
    const handle = bar(add(c, { x: -18, y: 7 }), add(c, { x: 20, y: -7 }), 7, C.frameDark);
    return latMachine(j, { attach: c, handle, arrowPts: [[304, 140], [312, 180], [304, 214]], grip: 16, hl: ['lats', 'biceps'] });
  },
  // 005 Single-Arm Lat Pulldown: D-handle in one hand, other hand on the thigh.
  '005': () => {
    const j = pose({ ...latSeat, hand: mv([240, 120], [252, 232]), farHand: [300, 330] });
    const handle = line(add(j.hand, { x: -3, y: -14 }), j.hand, C.steel, 2) + gripEnd(j.hand);
    return latMachine(j, { attach: add(j.hand, { x: -3, y: -14 }), handle, arrowPts: [[300, 140], [308, 180], [300, 214]] });
  },

  // 071 Seated Lat Pull: same machine, low pulley, feet on the foot bar, handle pulled to the lower belly.
  '071': () => {
    const j = pose({ hip: [176, 366], torsoAngleDeg: mvn(14, -6), hand: mv([296, 326], [218, 326]), ankle: [306, 410], toe: [326, 397], kneeBend: -1 });
    const low = [352, 384];
    let s = shadow(270, 440, 200, 9);
    s += frame([84, 434], [448, 434], 12);
    s += tower(366, 104, 56, 330);
    s += weightStack(378, 150, 32, 264, { plates: 11, pinAt: 4, lift: mvn(0, 56) });
    // The pulldown bar hangs unused overhead: it is the same machine.
    s += frame([398, 110], [218, 74], 15);
    s += pulley([228, 84], 12) + pulley([398, 112], 10);
    s += line([228, 84], [228, 112], C.cable, 2) + wideBar({ x: 228, y: 116 });
    s += pad([106, 378], [226, 378], 16) + frame([166, 434], [166, 386], 14);
    s += bar([322, 432], [328, 386], 12, C.frameDark);
    s += pulley(low, 11);
    s += line(low, j.hand, C.cable, 2);
    s += figure(j, { highlight: ['lats', 'upperBack'], overHead: gripEnd(j.hand) });
    s += arrow([290, 286], [258, 274], [222, 284]);
    return s;
  },

  // 006 Seated Cable Row (V-handle): low pulley, handle pulled to the belly. Mid back.
  '006': () => {
    const j = pose({ hip: [184, 372], torsoAngleDeg: mvn(12, -6), hand: mv([302, 338], [234, 320]), ankle: [314, 414], toe: [334, 402], kneeBend: -1 });
    const extra = pad([140, 384], [232, 384], 18) + frame([186, 434], [186, 392], 14) + bar([330, 432], [336, 392], 12, C.frameDark);
    const handle = gripEnd(j.hand);
    return cableScene({ py: 396, j, hl: ['lats', 'upperBack'], handle, cableTo: j.hand, extra, arrowPts: [[300, 300], [270, 288], [236, 296]], floor: [120, 470] });
  },
  // 007 One-Arm Cable Row: split stance, mid pulley, elbow drives back.
  '007': () => {
    const j = pose({ hip: [222, 270], torsoAngleDeg: 22, hand: mv([350, 232], [268, 246]), ankle: [292, 426], toe: [322, 437], farAnkle: [176, 424], farToe: [204, 437], farHand: [296, 306] });
    return cableScene({ py: 236, j, hl: ['lats'], handle: gripEnd(j.hand), cableTo: j.hand, arrowPts: [[318, 206], [284, 194], [250, 204]], floor: [150, 470] });
  },
  // 008 Straight-Arm Pulldown: high pulley, arms straight, bar swept down to the thighs. Lats.
  '008': () => {
    const j = pose({ hip: [236, 262], torsoAngleDeg: 16, hand: swing([268, 151], 122, -12, 74), ankle: [252, 427], toe: [282, 437], elbowBend: 1 });
    const handle = bar(add(j.hand, { x: -3, y: 6 }), add(j.hand, { x: 4, y: -6 }), 7, C.frameDark);
    return cableScene({ py: 92, j, hl: ['lats'], handle, cableTo: j.hand, arrowPts: [[352, 178], [362, 232], [334, 286]] });
  },
  // 009 Face Pull (rope): high pulley, rope to the face, elbows high. Rear delts + upper back.
  '009': () => {
    const j = pose({ hip: [238, 262], torsoAngleDeg: -4, hand: mv([348, 124], [238, 114]), elbow: mv([290, 140], [214, 146]), ankle: [244, 427], toe: [274, 437] });
    return cableScene({ py: 126, j, hl: ['delts', 'upperBack'], handle: ropeTo(add(j.hand, { x: 44, y: 8 }), j.hand), cableTo: add(j.hand, { x: 44, y: 8 }), arrowPts: [[340, 160], [306, 150], [272, 138]] });
  },
  // 010 Cable Rear Delt Fly: seen from behind, one arm sweeps out wide. Rear delts.
  '010': () => {
    const j = frontPose({ cx: 250, hipY: 266, hands: [mv([292, 192], [104, 160]), [296, 296]], ankles: [[230, 428], [270, 428]] });
    let s = shadow(280, 440, 190, 9) + frame([110, 434], [470, 434], 12);
    s += columnFront(420, 140);
    // The cable crosses in front of the body (hidden), and shows again past the left shoulder.
    s += line([436, 140], j.hands[0], C.cable, 2);
    s += frontFigure(j, { view: 'back', highlight: ['delts', 'upperBack'] });
    s += line(lerp({ x: 436, y: 140 }, j.hands[0], Math.min(1, (436 - 206) / (436 - j.hands[0].x))), j.hands[0], C.cable, 2);
    s += ngon(j.hands[0], 8, 0, C.frameDark);
    s += arrow([206, 118], [150, 108], [104, 128]);
    return s;
  },
  // 011 Cable Lateral Raise (single arm): seen from the front, low pulley, arm raised to the side.
  '011': () => {
    const j = frontPose({ cx: 262, hipY: 266, hands: [[214, 276], swing([296, 158], mvn(116, 92), 80, 4)], ankles: [[242, 428], [282, 428]] });
    let s = shadow(270, 440, 200, 9) + frame([60, 434], [440, 434], 12);
    s += columnFront(70, 404);
    s += frontFigure(j, { highlight: ['delts'] });
    s += line([86, 404], j.hands[1], C.cable, 2);
    s += ngon(j.hands[1], 8, 0, C.frameDark);
    s += arrow([420, 274], [436, 214], [410, 160]);
    return s;
  },
  // 012 Cable Front Raise: back to the low pulley, straight arms raised forward. Front delts.
  '012': () => {
    const j = pose({ hip: [250, 262], torsoAngleDeg: -2, hand: swing([246, 147], 121, 74, 5), ankle: [254, 427], toe: [284, 437], elbowBend: 1 });
    return cableScene({ py: 404, side: 'left', j, hl: ['delts'], handle: gripEnd(j.hand), cableTo: j.hand, behind: true, arrowPts: [[392, 268], [414, 212], [394, 158]], floor: [60, 420] });
  },
  // 013 Triceps Rope Pushdown: elbows tucked, rope pushed down. Triceps.
  '013': () => {
    const j = pose({ hip: [250, 262], torsoAngleDeg: 10, hand: mv([318, 184], [298, 262]), ankle: [256, 427], toe: [286, 437] });
    const attach = add(j.hand, { x: 14, y: -36 });
    return cableScene({ py: 92, j, hl: ['triceps'], handle: rope(attach, j.hand), cableTo: attach, arrowPts: [[338, 200], [350, 240], [334, 282]] });
  },
  // 014 Triceps Straight Bar Pushdown.
  '014': () => {
    const j = pose({ hip: [250, 262], torsoAngleDeg: 10, hand: mv([318, 184], [300, 264]), ankle: [256, 427], toe: [286, 437] });
    const handle = bar(add(j.hand, { x: -4, y: 4 }), add(j.hand, { x: 6, y: -4 }), 7, C.frameDark);
    return cableScene({ py: 92, j, hl: ['triceps'], handle, cableTo: j.hand, arrowPts: [[338, 200], [350, 240], [334, 282]] });
  },
  // 015 Single-Arm Reverse Pushdown: underhand, one arm; the other hangs.
  '015': () => {
    const j = pose({ hip: [250, 262], torsoAngleDeg: 8, hand: mv([316, 184], [298, 266]), ankle: [256, 427], toe: [286, 437], farHand: [262, 338] });
    return cableScene({ py: 92, j, hl: ['triceps'], handle: gripEnd(j.hand), cableTo: j.hand, arrowPts: [[338, 200], [350, 240], [334, 282]] });
  },
  // 016 Overhead Triceps Extension (cable): back to the pulley, rope over the head, arms extended forward.
  '016': () => {
    const j = pose({ hip: [228, 266], torsoAngleDeg: 28, hand: swing([318, 120], 61, -170, -27), elbow: [318, 120], ankle: [290, 426], toe: [320, 437], farAnkle: [184, 424], farToe: [210, 437] });
    return cableScene({ py: 150, side: 'left', j, hl: ['triceps'], handle: ropeTo(add(j.hand, { x: -24, y: 4 }), j.hand), cableTo: add(j.hand, { x: -24, y: 4 }), behind: true, arrowPts: [[340, 160], [380, 150], [404, 112]], floor: [60, 420] });
  },
  // 017 Cable Curl (straight bar): low pulley, elbows at the sides. Biceps.
  '017': () => {
    const j = pose({ hip: [244, 262], torsoAngleDeg: -2, hand: swing([248, 212], 57, 74, -24), elbow: [248, 212], ankle: [250, 427], toe: [280, 437] });
    return cableScene({ py: 404, j, hl: ['biceps'], handle: gripEnd(j.hand), cableTo: j.hand, arrowPts: [[318, 270], [338, 226], [318, 184]] });
  },
  // 018 Cable Hammer Curl (rope): neutral grip. Biceps + forearms.
  '018': () => {
    const j = pose({ hip: [244, 262], torsoAngleDeg: -2, hand: swing([248, 212], 57, 74, -24), elbow: [248, 212], ankle: [250, 427], toe: [280, 437] });
    const attach = add(j.hand, { x: 20, y: 36 });
    const handle = line(attach, add(j.hand, { x: 2, y: 6 }), '#6A717C', 6) + line(attach, add(j.hand, { x: 8, y: 0 }), '#555B65', 6) + ngon(attach, 4, 6, C.steel);
    return cableScene({ py: 404, j, hl: ['biceps', 'forearms'], handle, cableTo: attach, arrowPts: [[340, 280], [356, 232], [334, 192]] });
  },
  // 019 Single-Arm Cable Curl: one D-handle; the other arm relaxed.
  '019': () => {
    const j = pose({ hip: [244, 262], torsoAngleDeg: -2, hand: swing([248, 212], 57, 74, -24), elbow: [248, 212], ankle: [250, 427], toe: [280, 437], farHand: [248, 340] });
    return cableScene({ py: 404, j, hl: ['biceps'], handle: gripEnd(j.hand), cableTo: j.hand, arrowPts: [[318, 270], [338, 226], [318, 184]] });
  },
  // 020 Cable Chest Fly (single arm): seen from the front, arm sweeps across the chest. Chest.
  '020': () => {
    const j = frontPose({ cx: 276, hipY: 266, hands: [mv([134, 178], [290, 214]), [334, 276]], ankles: [[256, 428], [296, 428]], elbowIn: [false, false] });
    let s = shadow(270, 440, 200, 9) + frame([60, 434], [440, 434], 12);
    s += columnFront(70, 150);
    s += frontFigure(j, { highlight: ['chest'] });
    s += line([86, 150], j.hands[0], C.cable, 2);
    s += ngon(j.hands[0], 8, 0, C.frameDark);
    s += arrow([170, 160], [220, 176], [262, 200]);
    return s;
  },
  // 021 Cable Crunch (rope): kneeling, rope beside the head, crunch down. Abs.
  '021': () => {
    const sh = swing([200, 346], 114, -64, -14);
    const at = (from, to) => {
      const o = mv(from, to);
      return [sh[0] + o[0], sh[1] + o[1]];
    };
    const j = pose({ hip: [200, 346], shoulder: sh, head: swing(sh, 35, -58, 7), hand: at([36, -22], [22, -22]), elbow: at([22, 26], [-10, 20]), knee: [230, 424], ankle: [142, 428], toe: [120, 436] });
    const attach = add(j.hand, { x: 8, y: -40 });
    const handle = line(attach, add(j.hand, { x: 4, y: 0 }), '#6A717C', 6) + ngon(attach, 4, 6, C.steel);
    return cableScene({ py: 92, j, hl: ['abs'], handle, cableTo: attach, arrowPts: [[262, 236], [306, 238], [334, 276]], floor: [100, 470] });
  },
};

export { P, sub, mul, norm, perp, path };
