// Writes design/illustrations/svg/<code>.svg and PNG previews on the app's dark background.
// Usage: node render.mjs [code ...]   (codes: 001-070 for exercises, E01-E16 for equipment)
// Contact sheets: preview/sheet-equipment.png and preview/sheet-<first>-<last>.png (12 exercises each).
import { writeFileSync, mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { Resvg } from '@resvg/resvg-js';
import { svg } from './kit.mjs';
import { scenes } from './scenes.mjs';
import { equipment } from './equipment.mjs';
import { motion, artT } from './motion.mjs';

const outRoot = join(dirname(fileURLToPath(import.meta.url)), '..', '..', 'design', 'illustrations');
const svgDir = join(outRoot, 'svg');
const pngDir = join(outRoot, 'preview');
mkdirSync(svgDir, { recursive: true });
mkdirSync(pngDir, { recursive: true });

const BG = '#1A1D23';
const png = (doc, width) => new Resvg(doc, { background: BG, fitTo: { mode: 'width', value: width } }).render().asPng();

const all = { ...equipment, ...scenes };
const requested = process.argv.slice(2);
const unknown = requested.filter((c) => !all[c]);
if (unknown.length) {
  console.error(`unknown code(s): ${unknown.join(', ')}`);
  process.exit(1);
}
const codes = requested.length ? requested : Object.keys(all).sort();

const bodies = {};
const body = (code) => {
  motion.t = artT[code] ?? 1;
  return (bodies[code] ??= all[code]());
};
for (const code of codes) {
  const doc = svg(body(code));
  writeFileSync(join(svgDir, `${code}.svg`), doc);
  writeFileSync(join(pngDir, `${code}.png`), png(doc, 768));
}

// Grid sheets for quick review; only the sheets that contain a rendered code are rebuilt.
function sheet(name, list, cols) {
  const rows = Math.ceil(list.length / cols);
  const cells = list
    .map((c, i) => `<g transform="translate(${(i % cols) * 512},${Math.floor(i / cols) * 512})">${body(c)}</g>`)
    .join('');
  const doc = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${cols * 512} ${rows * 512}">${cells}</svg>`;
  writeFileSync(join(pngDir, `${name}.png`), png(doc, cols * 300));
}
const equipCodes = Object.keys(equipment).sort();
const sceneCodes = Object.keys(scenes).sort();
const groups = [['sheet-equipment', equipCodes, 5]];
for (let i = 0; i < sceneCodes.length; i += 12) {
  const part = sceneCodes.slice(i, i + 12);
  groups.push([`sheet-${part[0]}-${part[part.length - 1]}`, part, 4]);
}
for (const [name, list, cols] of groups) if (list.some((c) => codes.includes(c))) sheet(name, list, cols);

console.log(`wrote ${codes.length} illustration(s)`);
