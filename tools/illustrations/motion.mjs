// Movement of a scene. Scenes are drawn at `motion.t`: 0 = stretched (start of
// the rep), 1 = contracted. The still art uses `artT[code]` (default 1).
// Treadmill scenes loop instead: `motion.phase` runs 0..1 per stride and is
// null for the still art.
export const motion = { t: 1, phase: null, animating: false };

/** Point between the stretched pose `a` and the contracted pose `b`. */
export const mv = (a, b) => [a[0] + (b[0] - a[0]) * motion.t, a[1] + (b[1] - a[1]) * motion.t];
/** Same for one number. */
export const mvn = (a, b) => a + (b - a) * motion.t;
/** Point at `r` from `c`, turning from `deg0` to `deg1` (0 = right, 90 = down). */
export function swing(c, r, deg0, deg1) {
  const a = (mvn(deg0, deg1) * Math.PI) / 180;
  const x = Array.isArray(c) ? c[0] : c.x, y = Array.isArray(c) ? c[1] : c.y;
  return [x + Math.cos(a) * r, y + Math.sin(a) * r];
}

/** Where the still art sits in the rep, for scenes not drawn contracted. */
export const artT = {
  '002': 0, '024': 0.63, '027': 0.52, '037': 0.5, '038': 0.5, '039': 0.5, '040': 0.5, '042': 0.3,
  '055': 0.56, '057': 0, '058': 0, '059': 0, '060': 0.8, '064': 0.5, '065': 0.5, '066': 0.5, '067': 0.5,
  '068': 0.45, '069': 0,
};

/** Seconds to lift and to lower. Lowering is slower: that is the tempo cue. */
export const tempo = { default: [0.9, 1.5], '024': [1, 3], '027': [1, 3], '051': [0.7, 1.1], '056': [0.7, 1.1], '060': [0.7, 1.2], '068': [0.7, 1.2] };
/** Seconds per stride of the looping treadmill scenes. */
export const strides = { '061': 1.25, '062': 1.45, '063': 0.95 };
