// Day-type icons: a body figure with the trained muscles lit (owner,
// 2026-12-24: "vector bentuk tubuh ... otot tertentu").
//
//   node day-icons.mjs
//
// Writes:
//   assets/icons/day_{push,pull,leg,full_body}.svg
//   design/brand/day-types-preview.png
//
// Every shape is drawn in `currentColor`, so Flutter tints the icon with
// one colour (SvgTheme.currentColor) and three tones come from opacity:
// body 0.2, other muscles 0.32, trained muscles 1. Push, leg and full
// body show the front, pull shows the back. 48 x 48, symmetric around
// x = 24: the left half is drawn and mirrored.

import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { Resvg } from '@resvg/resvg-js';

const root = join(dirname(fileURLToPath(import.meta.url)), '..', '..');

const BODY = 0.2;
const REST = 0.32;

const mirror = (shape) =>
  `${shape}<g transform="translate(48 0) scale(-1 1)">${shape}</g>`;
const limb = (x1, y1, x2, y2, w) =>
  `<path d="M${x1} ${y1} L${x2} ${y2}" stroke="currentColor" stroke-width="${w}" stroke-linecap="round"/>`;
const ellipse = (cx, cy, rx, ry, angle = 0) =>
  `<ellipse cx="${cx}" cy="${cy}" rx="${rx}" ry="${ry}" transform="rotate(${angle} ${cx} ${cy})"/>`;

// ------------------------------------------------------------------ body --

const body = `
  <g opacity="${BODY}" fill="currentColor">
    <circle cx="24" cy="5.2" r="4"/>
    <rect x="22.1" y="8" width="3.8" height="4.4" rx="1.2"/>
    ${mirror(`
      <path d="M24 11.2 L19.6 11.7 Q15.9 12.2 15.3 14.6 L15.6 17.2 Q17.4 18.4 17.9 20.5
               L18.3 24.6 Q17.6 27 17.6 29.4 L24 30.4 Z"/>
      ${limb(15.9, 14.4, 13.9, 22.4, 3.9)}
      ${limb(13.9, 22.4, 12.6, 29.6, 3.2)}
      <circle cx="12.4" cy="31.2" r="1.8"/>
      ${limb(20.7, 29.6, 20.3, 38.4, 5.6)}
      ${limb(20.3, 38.4, 20.5, 45.2, 3.7)}
      <path d="M18.6 44.6 H22.6 Q23.4 46.6 21.4 46.8 H18.6 Q17.6 46.6 18.6 44.6 Z"/>
    `)}
  </g>`;

// ------------------------------------------------------------- muscles --

// Front view.
const front = {
  shoulders: mirror(ellipse(16.2, 14.9, 2.1, 2.8, 28)),
  chest: mirror(
    `<path d="M23.3 13.1 L19.6 13.2 Q18.2 13.8 18.1 16.4 Q18.6 18.8 20.8 19.1 L23.3 18.6 Z"/>`,
  ),
  arms: mirror(ellipse(14.55, 19.9, 1.7, 2.9, 14) + ellipse(13.15, 26.4, 1.4, 2.8, 9)),
  abs: mirror(
    `<rect x="21.5" y="19.9" width="2.1" height="2.4" rx="0.8"/>
     <rect x="21.4" y="22.8" width="2.2" height="2.4" rx="0.8"/>
     <rect x="21.3" y="25.7" width="2.3" height="2.9" rx="0.9"/>
     <path d="M18.9 20.6 L20.6 21.2 L20.7 27 L18.9 25.4 Z"/>`,
  ),
  quads: mirror(ellipse(20.6, 33.8, 2.55, 4.6, 3)),
  calves: mirror(ellipse(20.2, 41.6, 1.6, 2.9, -2)),
};

// Back view.
const back = {
  traps: `<path d="M24 9.8 L20 12.6 L24 18.6 L28 12.6 Z"/>`,
  shoulders: front.shoulders,
  lats: mirror(
    `<path d="M21.2 15.7 Q19 15.3 18.1 17.7 L19 24.2 Q21 26.2 23.2 26.8 L23.2 20.6 Z"/>`,
  ),
  arms: front.arms,
  glutes: mirror(ellipse(21.2, 30.3, 2.7, 2.3)),
  hamstrings: mirror(ellipse(20.5, 35.4, 2.35, 3.8, 3)),
  calves: mirror(ellipse(20.2, 41.4, 1.75, 3, -2)),
};

/** [view, names of the trained muscles] */
const plans = {
  push: [front, ['shoulders', 'chest', 'arms']],
  pull: [back, ['traps', 'shoulders', 'lats', 'arms']],
  leg: [front, ['quads', 'calves']],
  full_body: [front, Object.keys(front)],
};

const icon = ([view, lit]) => {
  const group = (names, opacity) =>
    `<g fill="currentColor"${opacity < 1 ? ` opacity="${opacity}"` : ''}>${names
      .map((n) => view[n])
      .join('')}</g>`;
  const rest = Object.keys(view).filter((n) => !lit.includes(n));
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">${body}${
    rest.length ? group(rest, REST) : ''
  }${group(lit, 1)}</svg>`.replace(/\s+/g, ' ');
};

export const dayIcons = Object.fromEntries(
  Object.entries(plans).map(([name, plan]) => [name, icon(plan)]),
);

// ---------------------------------------------------------------- write --

function write(path, data) {
  const full = join(root, path);
  mkdirSync(dirname(full), { recursive: true });
  writeFileSync(full, data);
  console.log('wrote', path);
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  for (const [name, svg] of Object.entries(dayIcons)) {
    write(`assets/icons/day_${name}.svg`, svg);
  }
  // Preview: large and small, lime on the app surface, light on lime.
  const inner = (svg, color) =>
    svg.replace(/<\/?svg[^>]*>/g, '').replaceAll('currentColor', color);
  const cells = Object.values(dayIcons)
    .map(
      (svg, i) => `
      <g transform="translate(${16 + i * 112} 16) scale(2)">${inner(svg, '#CCFF00')}</g>
      <g transform="translate(${40 + i * 112} 128)">${inner(svg, '#F0F2F5')}</g>
      <rect x="${36 + i * 112}" y="186" width="56" height="56" rx="14" fill="#CCFF00"/>
      <g transform="translate(${46 + i * 112} 196) scale(0.75)">${inner(svg, '#0A0A0A')}</g>`,
    )
    .join('');
  const preview = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 464 256">
    <rect width="464" height="256" fill="#0F1115"/>${cells}</svg>`;
  write(
    'design/brand/day-types-preview.png',
    new Resvg(preview, { fitTo: { mode: 'width', value: 1392 } }).render().asPng(),
  );
}
