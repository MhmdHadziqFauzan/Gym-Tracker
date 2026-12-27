// Moving exercise pictures: assets/motion/<code>.json for the Dart painter
// (lib/app/widgets/exercise_motion.dart).
//
//   node animate.mjs [code ...] [--preview]
//
// Every scene is drawn at several moments of the rep. The shapes stay the same
// and only their numbers move, so a file is one display list plus the numbers
// per keyframe; the app interpolates between them at full frame rate.
//
// {
//   "loop": false,          rep (there and back) or endless stride
//   "up": 0.9, "down": 1.5  seconds to lift and to lower ("up" = stride if loop)
//   "still": 1,             where the still picture sits, 0..1
//   "ops": [[kind, colour, muscle, commands, extra, numbers], ...]
// }
// kind: p = filled path, s = stroked path, e = ellipse, r = rounded rect,
// l = line. `numbers` is one list for a fixed shape, a list of lists (one per
// keyframe) for a moving one.
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { Resvg } from '@resvg/resvg-js';
import { PALETTE, shade } from './kit.mjs';
import { scenes } from './scenes.mjs';
import { artT, motion, strides, tempo } from './motion.mjs';

const root = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const REP_KEYS = 7;
const LOOP_KEYS = 20;

const args = process.argv.slice(2);
const preview = args.includes('--preview');
const wanted = args.filter((a) => !a.startsWith('--'));
const codes = wanted.length ? wanted : Object.keys(scenes).sort();

const muscleColours = new Set([0.93, 1.14].flatMap((f) => [1, 0.66].map((d) => shade(PALETTE.muscle, f * d))));

function parse(body) {
  const ops = [];
  for (const [, tag, raw] of body.matchAll(/<(\w+) ([^>]*?)\/>/g)) {
    const a = Object.fromEntries([...raw.matchAll(/([\w-]+)="([^"]*)"/g)].map((m) => [m[1], m[2]]));
    const n = (...keys) => keys.map((k) => Number(a[k] ?? 0));
    const fill = a.fill ?? 'none';
    if (tag === 'path') {
      const cmds = a.d.replace(/[^A-Za-z]/g, '');
      const nums = (a.d.match(/-?\d*\.?\d+/g) ?? []).map(Number);
      if (fill === 'none') ops.push({ k: 's', c: a.stroke, cmds, extra: Number(a['stroke-width']), nums });
      else ops.push({ k: 'p', c: fill, cmds, extra: 0, nums });
    } else if (tag === 'ellipse') ops.push({ k: 'e', c: fill, cmds: '', extra: Number(a.opacity ?? 1), nums: n('cx', 'cy', 'rx', 'ry') });
    else if (tag === 'rect') ops.push({ k: 'r', c: fill, cmds: '', extra: 0, nums: n('x', 'y', 'width', 'height', 'rx') });
    else if (tag === 'line') ops.push({ k: 'l', c: a.stroke, cmds: '', extra: Number(a['stroke-width']), nums: n('x1', 'y1', 'x2', 'y2') });
    else throw new Error(`unknown element <${tag}>`);
  }
  return ops;
}

function draw(code, at) {
  const looping = strides[code] !== undefined;
  motion.animating = true;
  motion.t = looping ? 1 : at;
  motion.phase = looping ? at : null;
  const body = scenes[code]();
  motion.animating = false;
  motion.t = 1;
  motion.phase = null;
  return body;
}

const outDir = join(root, 'assets', 'motion');
mkdirSync(outDir, { recursive: true });
let bytes = 0;
for (const code of codes) {
  const looping = strides[code] !== undefined;
  const count = looping ? LOOP_KEYS : REP_KEYS;
  // A loop ends where it started, so its last keyframe is left out.
  const frames = Array.from({ length: count }, (_, i) => parse(draw(code, looping ? i / count : i / (count - 1))));
  const first = frames[0];
  for (const f of frames) {
    if (f.length !== first.length) throw new Error(`${code}: ${f.length} shapes instead of ${first.length}`);
    f.forEach((op, i) => {
      if (op.k !== first[i].k || op.cmds !== first[i].cmds || op.nums.length !== first[i].nums.length) throw new Error(`${code}: shape ${i} changes its form`);
    });
  }
  const ops = first.map((op, i) => {
    const keys = frames.map((f) => f[i].nums);
    const fixed = keys.every((k) => k.every((v, j) => v === keys[0][j]));
    return [op.k, op.c, muscleColours.has(op.c) ? 1 : 0, op.cmds, op.extra, fixed ? keys[0] : keys];
  });
  const [up, down] = looping ? [strides[code], 0] : (tempo[code] ?? tempo.default);
  const json = JSON.stringify({ loop: looping, up, down, still: artT[code] ?? 1, ops });
  bytes += json.length;
  writeFileSync(join(outDir, `${code}.json`), json);
}
console.log(`wrote ${codes.length} motion file(s), ${Math.round(bytes / 1024)} KB`);

if (preview) {
  // Rows of 0 %, 50 % and 100 % of the rep, 4 exercises per row.
  const per = 12, cell = 512;
  for (let s = 0; s < codes.length; s += per) {
    const part = codes.slice(s, s + per);
    const body = part
      .flatMap((code, i) => [0, 0.5, 1].map((at, k) => {
        const x = ((i % 2) * 3 + k) * cell, y = Math.floor(i / 2) * cell;
        const p = strides[code] !== undefined ? [0, 0.3, 0.6][k] : at;
        return `<g transform="translate(${x},${y})">${draw(code, p)}</g>`;
      }))
      .join('');
    const w = 6 * cell, h = Math.ceil(part.length / 2) * cell;
    const doc = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${w} ${h}">${body}</svg>`;
    writeFileSync(
      join(root, 'design', 'illustrations', 'preview', `motion-${part[0]}-${part.at(-1)}.png`),
      new Resvg(doc, { background: '#1A1D23', fitTo: { mode: 'width', value: 1320 } }).render().asPng(),
    );
  }
}
