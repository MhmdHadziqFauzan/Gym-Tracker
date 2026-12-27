// Equipment art: each machine seen from the front, without a person (E01-E16).
// Same scale as the exercise scenes (~200 px per metre, floor at y≈434-440).
// Each function returns the SVG body; exercise scenes that are drawn from the front reuse them.
import { motion } from './motion.mjs';
import { PALETTE as C, bar, ngon, line, rect, shadow, facet } from './kit.mjs';
import { pulley, frame, dark, limeBar, steelBar, padRect, path, shroud, stackFront, plateStack, plateEdge, dumbbell } from './parts.mjs';

const mirror = (x) => 512 - x;
const both = (fn) => fn(1) + fn(-1);
// x for side d (-1 left, +1 right) at distance dx from the centre line.
const X = (d, dx) => 256 + d * dx;

export const equipment = {
  // E01 Lat Pulldown (selectorized): stack tower, wide bar overhead, seat + thigh rollers.
  E01: () => {
    let s = shadow(256, 440, 190, 9);
    s += frame([96, 434], [416, 434], 12);
    s += shroud(206, 96, 100, 338, { slot: 0.58 });
    s += rect(228, 62, 56, 36, C.frame);
    s += pulley([256, 104], 12);
    s += line([256, 110], [256, 150], C.cable, 2);
    s += path([[118, 172], [196, 150], [316, 150], [394, 172]], 8, C.frameDark);
    s += both((d) => bar([X(d, 138), 172], [X(d, 150), 196], 11, C.pad));
    s += ngon([256, 150], 5, 0, C.steel);
    s += frame([256, 300], [256, 434], 16);
    s += steelBar([196, 308], [316, 308], 6);
    s += both((d) => bar([X(d, 18), 308], [X(d, 66), 308], 28, C.pad));
    s += padRect(192, 356, 128, 22);
    s += ngon([256, 400], 5, 0, C.lime);
    return s;
  },

  // E02 Cable Station: two uprights, adjustable pulley column, open selector stack.
  E02: () => {
    let s = shadow(256, 440, 170, 9);
    s += frame([112, 434], [400, 434], 12);
    s += rect(178, 250, 156, 176, C.frameDark, { hl: false });
    s += frame([168, 434], [168, 56], 18) + frame([344, 434], [344, 56], 18);
    s += frame([160, 60], [352, 60], 16);
    s += line([222, 72], [222, 420], C.steel, 3) + line([290, 72], [290, 420], C.steel, 3);
    s += stackFront(206, 320, 100, 10);
    s += rect(248, 66, 16, 366, C.steel, { hl: false });
    for (let y = 80; y < 420; y += 22) s += ngon([256, y], 2.6, 0, '#3A3F48', { hl: false });
    s += rect(238, 174, 36, 46, C.frameDark);
    s += ngon([232, 186], 5, 0, C.lime);
    s += pulley([256, 226], 13);
    s += line([256, 238], [256, 286], C.cable, 2);
    s += ngon([256, 290], 4, 0, C.steel);
    s += line([256, 292], [240, 312], C.steel, 2) + line([256, 292], [272, 312], C.steel, 2);
    s += bar([236, 314], [276, 314], 10, C.pad);
    s += path([[146, 300], [128, 300], [128, 330]], 9, C.pad);
    return s;
  },

  // E03 Seated Chest Press (selectorized): tall back pad, levers rising from a low pivot.
  E03: () => {
    let s = shadow(256, 440, 200, 9);
    s += frame([58, 434], [420, 434], 12);
    s += shroud(56, 106, 96, 328, { slot: 0.6 });
    s += frame([152, 404], [256, 404], 12);
    s += padRect(212, 132, 88, 196);
    s += padRect(200, 330, 112, 24);
    s += frame([256, 354], [256, 434], 16);
    s += ngon([256, 382], 5, 0, C.lime);
    s += both((d) => path([[X(d, 22), 420], [X(d, 84), 330], [X(d, 102), 252]], 14, C.frame));
    s += both((d) => path([[X(d, 102), 252], [X(d, 112), 214]], 11, C.frame) + bar([X(d, 112), 214], [X(d, 70), 204], 13, C.pad));
    s += ngon([256, 420], 9, 0, C.steel);
    return s;
  },

  // E04 Incline Chest Press (plate-loaded): black frame, lime arms with plate horns.
  E04: () => {
    let s = shadow(256, 440, 220, 9);
    s += frame([64, 434], [448, 434], 12);
    s += both((d) => frame([X(d, 150), 434], [X(d, 128), 100], 18));
    s += frame([128, 104], [384, 104], 16);
    s += padRect(214, 146, 84, 176);
    s += padRect(204, 330, 104, 24);
    s += frame([256, 354], [256, 434], 14);
    s += both((d) => steelBar([X(d, 110), 196], [X(d, 196), 196], 9) + plateStack([X(d, 182), 196], d, [32, 28]));
    s += both((d) => limeBar([X(d, 126), 106], [X(d, 104), 262], 20));
    s += both((d) => ngon([X(d, 126), 106], 9, 0, C.steel));
    s += both((d) => bar([X(d, 104), 262], [X(d, 66), 270], 11, C.steel));
    return s;
  },

  // E05 Shoulder Press (plate-loaded): upright back pad, lime tubes curving over the shoulders.
  E05: () => {
    let s = shadow(256, 440, 210, 9);
    s += frame([70, 434], [442, 434], 12);
    s += both((d) => frame([X(d, 120), 434], [X(d, 104), 270], 18));
    s += padRect(216, 116, 80, 208);
    s += padRect(204, 330, 104, 24);
    s += frame([256, 354], [256, 434], 14);
    s += both((d) => steelBar([X(d, 70), 112], [X(d, 158), 96], 9) + plateStack([X(d, 146), 98], d, [30, 26]));
    s += both((d) => path([[X(d, 30), 104], [X(d, 92), 140], [X(d, 110), 232]], 24, C.lime));
    s += both((d) => path([[X(d, 110), 236], [X(d, 118), 252], [X(d, 70), 252]], 10, C.lime) + steelBar([X(d, 104), 252], [X(d, 52), 252], 11));
    return s;
  },

  // E06 Seated Row (plate-loaded): chest pad, seat, lime lever frames, handles on top.
  E06: () => {
    let s = shadow(256, 440, 210, 9);
    s += frame([70, 434], [442, 434], 12);
    s += frame([256, 434], [256, 200], 14);
    s += padRect(216, 176, 80, 108);
    s += padRect(206, 330, 100, 24);
    s += both((d) => steelBar([X(d, 104), 404], [X(d, 184), 404], 9) + plateStack([X(d, 172), 404], d, [28]));
    s += both((d) => path([[X(d, 110), 404], [X(d, 96), 300], [X(d, 112), 210], [X(d, 124), 404]], 18, C.lime));
    s += both((d) => path([[X(d, 112), 214], [X(d, 98), 160]], 11, C.lime) + steelBar([X(d, 98), 160], [X(d, 58), 146], 13));
    return s;
  },

  // E07 Rear Delt / Pec Fly (selectorized): pivots at the top, handle arms each side.
  E07: () => flyMachine([124, 388]),

  // E08 Preacher Curl Bench + EZ bar: angled arm pad, two legs, EZ bar on the hooks.
  E08: () => {
    let s = shadow(256, 440, 200, 9);
    s += both((d) => frame([X(d, 104), 436], [X(d, 88), 270], 18) + rect(X(d, 104) - 20, 428, 40, 10, C.frameDark));
    s += frame([168, 360], [344, 360], 16);
    s += facet([[132, 214], [380, 214], [362, 290], [150, 290]], C.pad, { maxR: 14 });
    s += both((d) => rect(X(d, 92) - 6, 292, 12, 26, C.frameDark));
    s += path([[96, 306], [178, 306], [204, 296], [232, 314], [280, 314], [308, 296], [334, 306], [416, 306]], 6, C.steel);
    s += both((d) => rect(X(d, 168) - 7, 290, 14, 32, C.steel) + plateEdge([X(d, 186), 306], 30, 11));
    return s;
  },

  // E09 Pulldown Machine (plate-loaded, iso-lateral): lime arms overhead, handles above the seat.
  E09: () => {
    let s = shadow(256, 440, 210, 9);
    s += frame([70, 434], [442, 434], 12);
    s += both((d) => frame([X(d, 70), 434], [X(d, 60), 80], 18));
    s += frame([190, 84], [322, 84], 16);
    s += both((d) => path([[X(d, 50), 78], [X(d, 150), 104], [X(d, 168), 150]], 20, C.lime));
    s += both((d) => steelBar([X(d, 150), 96], [X(d, 214), 82], 9) + plateStack([X(d, 202), 84], d, [28]));
    s += both((d) => path([[X(d, 168), 150], [X(d, 150), 196]], 12, C.lime) + steelBar([X(d, 150), 196], [X(d, 120), 216], 12));
    s += frame([256, 434], [256, 300], 14);
    s += both((d) => bar([X(d, 14), 298], [X(d, 56), 298], 26, C.pad));
    s += padRect(204, 344, 104, 24);
    return s;
  },

  // E10 Standing Multi Flight: two dial discs, long arms down to the handles, step at the bottom.
  E10: () => multiFlight([[234, 300], [278, 300]]),

  // E11 Dumbbell Rack + Bench: two-tier rack, dumbbells seen end-on, flat bench in front.
  E11: () => {
    let s = shadow(256, 440, 220, 9);
    s += both((d) => frame([X(d, 170), 436], [X(d, 170), 280], 14) + rect(X(d, 170) - 18, 428, 36, 10, C.frameDark));
    s += frame([70, 290], [442, 290], 12);
    s += frame([70, 352], [442, 352], 12);
    for (let i = 0; i < 6; i++) s += dumbbell([102 + i * 62, 268], { end: true, r: 19 });
    for (let i = 0; i < 5; i++) s += dumbbell([118 + i * 69, 326], { end: true, r: 23 });
    s += padRect(206, 378, 100, 22);
    s += both((d) => frame([X(d, 34), 400], [X(d, 46), 434], 10));
    return s;
  },

  // E12 Smith Machine + adjustable bench: guide rails, bar with plates, bench in the middle.
  E12: () => smithFront(),

  // E13 Hack Squat (plate-loaded): lime carriage, back pad, shoulder pads, foot platform.
  E13: () => {
    let s = shadow(256, 440, 220, 9);
    s += facet([[150, 396], [362, 396], [392, 438], [120, 438]], C.frameDark, { maxR: 8 });
    s += frame([200, 400], [190, 250], 12) + frame([312, 400], [322, 250], 12);
    s += both((d) => path([[X(d, 92), 380], [X(d, 76), 200], [X(d, 70), 110]], 16, C.lime));
    s += limeBar([180, 230], [332, 230], 14);
    s += limeBar([176, 120], [336, 120], 12);
    s += both((d) => steelBar([X(d, 84), 250], [X(d, 176), 250], 9) + plateStack([X(d, 156), 250], d, [32, 28]));
    s += both((d) => steelBar([X(d, 90), 360], [X(d, 166), 360], 9) + plateStack([X(d, 146), 360], d, [24]));
    s += padRect(206, 54, 100, 172);
    s += padRect(212, 232, 88, 96);
    s += both((d) => bar([X(d, 52), 124], [X(d, 92), 124], 24, C.pad));
    s += both((d) => steelBar([X(d, 90), 114], [X(d, 150), 114], 12));
    return s;
  },

  // E14 Treadmill: deck, side rails, uprights, handlebars and a blank console.
  E14: () => {
    let s = shadow(256, 440, 170, 9);
    s += facet([[132, 404], [380, 404], [396, 438], [116, 438]], C.frameDark, { maxR: 10 });
    s += facet([[176, 350], [336, 350], [356, 412], [156, 412]], '#23262C', { maxR: 6, hl: false });
    s += both((d) => facet([[X(d, 92), 350], [X(d, 80), 350], [X(d, 96), 418], [X(d, 120), 418]], C.steel, { maxR: 4, hl: false }));
    s += rect(176, 332, 160, 22, C.frame);
    s += both((d) => frame([X(d, 92), 340], [X(d, 106), 176], 14));
    s += frame([140, 176], [372, 176], 14);
    s += both((d) => path([[X(d, 106), 178], [X(d, 128), 186], [X(d, 150), 228]], 13, C.frameDark));
    s += rect(188, 96, 136, 82, C.frameDark);
    s += rect(198, 106, 116, 62, C.window, { hl: false });
    s += ngon([256, 136], 18, 0, '#2C3036', { hl: false });
    s += line([244, 136], [262, 126], C.lime, 3);
    s += both((d) => rect(X(d, 40) - 5, 118, 10, 36, '#2C3036', { hl: false }));
    s += rect(248, 180, 16, 12, '#B5483A', { hl: false });
    return s;
  },

  // E15 Leg Press + Hack Squat 2-in-1 (plate-loaded): footplate in front, sled with back pad behind.
  E15: () => {
    let s = shadow(256, 440, 230, 9);
    s += frame([56, 434], [456, 434], 12);
    s += both((d) => frame([X(d, 186), 434], [X(d, 176), 70], 18));
    s += frame([86, 74], [426, 74], 16);
    s += both((d) => line([X(d, 116), 90], [X(d, 96), 420], C.steel, 5));
    s += padRect(208, 110, 96, 120);
    s += both((d) => bar([X(d, 34), 106], [X(d, 70), 106], 24, C.pad) + path([[X(d, 70), 98], [X(d, 90), 84], [X(d, 116), 84]], 8, C.frameDark));
    s += padRect(204, 236, 104, 30);
    s += both((d) => steelBar([X(d, 120), 200], [X(d, 210), 200], 9) + plateStack([X(d, 196), 200], d, [32, 28]));
    s += both((d) => steelBar([X(d, 120), 330], [X(d, 210), 330], 9) + plateStack([X(d, 196), 330], d, [26]));
    s += facet([[146, 290], [366, 290], [384, 410], [128, 410]], C.frameDark, { maxR: 10 });
    s += facet([[160, 302], [352, 302], [366, 398], [146, 398]], '#2E3238', { maxR: 6, hl: false });
    s += both((d) => frame([X(d, 92), 410], [X(d, 100), 434], 12));
    s += line([200, 320], [312, 320], C.lime, 3);
    return s;
  },

  // E16 Seated Leg Curl (selectorized, added 2026-12-24 from the owner's TRUE photo):
  // stack tower on the left, tall back pad, thigh hold-down roller above the
  // seat and the ankle roller on a lime lever below it.
  E16: () => {
    let s = shadow(256, 440, 200, 9);
    s += frame([64, 434], [430, 434], 12);
    s += shroud(64, 96, 92, 338, { slot: 0.6 });
    s += frame([156, 404], [256, 404], 12);
    s += padRect(210, 130, 92, 170);
    s += padRect(196, 304, 120, 26);
    s += frame([256, 330], [256, 434], 16);
    s += ngon([256, 380], 5, 0, C.lime);
    // Lever pivot on the right at knee height, rollers across the legs.
    s += frame([346, 434], [346, 296], 14);
    s += ngon([346, 296], 11, 0, C.steel);
    s += limeBar([346, 296], [346, 372], 14);
    s += steelBar([300, 280], [346, 290], 8);
    s += bar([190, 278], [304, 278], 28, C.pad);
    s += steelBar([306, 372], [346, 372], 8);
    s += bar([200, 372], [306, 372], 28, C.pad);
    s += both((d) => ngon([X(d, 64), 278], 6, 0, C.lime));
    return s;
  },
};

// E07 with the handle arms at screen x = hx[0], hx[1] (rotating about the top pivots).
export function flyMachine(hx, { grip = [216, 262], person = false } = {}) {
  let s = shadow(256, 440, 210, 9);
  s += frame([84, 434], [462, 434], 12);
  s += shroud(380, 170, 84, 264, { slot: 0.54 });
  s += frame([256, 434], [256, 96], 18);
  s += frame([150, 98], [362, 98], 18);
  s += rect(214, 72, 84, 30, C.frameDark);
  s += both((d) => ngon([X(d, 26), 102], 9, 0, C.lime));
  s += padRect(222, 132, 68, 196);
  s += padRect(208, 336, 96, 22);
  s += frame([256, 358], [380, 410], 10);
  if (!person) s += flyArms(hx, grip);
  return s;
}
// The two handle arms, drawn separately so a person can sit between machine and arms.
export function flyArms(hx, grip = [216, 262]) {
  let s = '';
  hx.forEach((x, i) => {
    const d = i ? 1 : -1;
    const px = X(d, 26);
    const reach = Math.abs(x - px);
    // The bend keeps its shape while the arm moves, so keyframes can blend.
    const knee = reach > 30 || motion.animating ? [[x - d * 12, 112], [x, 130]] : [[x, 112]];
    s += path([[px, 112], ...knee, [x, grip[0]]], 13, C.frame);
    s += bar([x, grip[0]], [x, grip[1]], 13, C.pad) + ngon([x, grip[1]], 6, 0, C.steel);
  });
  return s;
}

// E10 with the handle ends at the given points.
export function multiFlight(handles, { person = false } = {}) {
  let s = shadow(256, 440, 180, 9);
  s += rect(150, 420, 212, 16, C.frameDark);
  s += path([[124, 430], [124, 360], [146, 344], [366, 344], [388, 360], [388, 430]], 14, C.frame);
  s += both((d) => frame([X(d, 82), 344], [X(d, 82), 190], 16));
  s += both((d) => line([X(d, 64), 200], [X(d, 64), 340], C.steel, 4));
  s += stackFront(210, 236, 92, 9);
  s += rect(222, 54, 68, 70, C.pad);
  s += facet([[176, 196], [336, 196], [306, 226], [206, 226]], C.frameDark, { maxR: 10 });
  s += both((d) => ngon([X(d, 70), 148], 56, 0, C.frameDark) + ngon([X(d, 70), 148], 44, 0, '#2C3036', { hl: false }));
  for (const d of [-1, 1]) for (let i = 0; i < 9; i++) {
    const a = Math.PI * (1.1 + i * 0.1);
    s += line([X(d, 70) + Math.cos(a) * 46, 148 + Math.sin(a) * 46], [X(d, 70) + Math.cos(a) * 52, 148 + Math.sin(a) * 52], C.lime, 3);
  }
  s += both((d) => ngon([X(d, 70), 148], 13, 0, C.steel));
  if (!person) s += multiFlightArms(handles);
  return s;
}
export function multiFlightArms(handles) {
  return handles.map((h, i) => {
    const c = [X(i ? 1 : -1, 70), 148];
    const dx = h[0] - c[0], dy = h[1] - c[1], l = Math.hypot(dx, dy);
    const end = [h[0] + (dx / l) * 30, h[1] + (dy / l) * 30];
    return bar(c, h, 12, C.frameDark) + bar(h, end, 13, C.pad);
  }).join('') + both((d) => ngon([X(d, 70), 148], 13, 0, C.steel));
}

// E12 seen from the front. bench=false leaves room for a standing person; bar=false lets a scene draw the bar on top.
export function smithFront({ barY = 230, bench = true, bar: withBar = true } = {}) {
  let s = shadow(256, 440, 230, 9);
  s += frame([62, 434], [450, 434], 12);
  s += both((d) => frame([X(d, 176), 434], [X(d, 176), 52], 20));
  s += frame([72, 56], [440, 56], 16);
  s += both((d) => line([X(d, 146), 66], [X(d, 146), 428], C.steel, 5));
  s += both((d) => rect(X(d, 176) + (d > 0 ? 10 : -22), 150, 12, 8, C.lime, { hl: false }));
  if (bench) {
    s += padRect(222, 274, 68, 82);
    s += padRect(212, 362, 88, 22);
    s += both((d) => frame([X(d, 20), 384], [X(d, 44), 434], 10));
  }
  if (withBar) s += smithBar(barY);
  return s;
}
export function smithBar(y) {
  return both((d) => rect(X(d, 146) - 10, y - 16, 20, 30, C.frameDark)) + steelBar([52, y], [460, y], 7) + both((d) => plateStack([X(d, 184), y], d, [34, 30]));
}

export { mirror };
