// Builds the app's seed assets from gym-tracker-spec.md (the single source of
// truth for the catalog and the default program) and copies the generated
// illustrations into assets/.
//
//   node tools/seed/build-seed.mjs
//
// Output:
//   assets/seed/equipment.json   (spec 4.1)
//   assets/seed/exercises.json   (spec 4.2, exercise kinds, muscles 4.3)
//   assets/seed/program.json     (spec 3 + default settings from 4.1 / 5.2)
//   assets/exercises/<code>.svg, assets/equipment_art/<ID>.svg
//
// The script fails loudly if the spec tables are inconsistent.

import { readFileSync, writeFileSync, mkdirSync, copyFileSync, existsSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const spec = readFileSync(join(root, 'gym-tracker-spec.md'), 'utf8').replace(/\r\n/g, '\n');

// 2 (2026-12-24): dumbbell rack 2,5-30 kg (owner). Migration in UserRepository.
// 3 (2026-12-24): Seated Leg Curl (070) in Full Body (owner).
// 4 (2026-12-24): Leg Day (program day `leg`) and a 7-exercise Full Body;
//   Leg Curl moves to Leg Day (owner, M4 review).
// 5 (2026-12-24): English catalog names, notes and day titles (owner: app in
//   English). Every program day is rewritten for existing users.
// 6 (2026-12-29): Seated Lat Pull (071) in Pull A and Pull B (owner). Added to
//   the days of existing users, not rewritten.
const SEED_VERSION = 6;

function fail(msg) {
  console.error(`build-seed: ${msg}`);
  process.exit(1);
}

/** Lines of the section that starts with `heading` and ends at the next heading of the same or higher level. */
function section(heading) {
  const lines = spec.split('\n');
  const start = lines.findIndex((l) => l.trim() === heading);
  if (start < 0) fail(`heading not found: ${heading}`);
  const level = heading.match(/^#+/)[0].length;
  const out = [];
  for (let i = start + 1; i < lines.length; i++) {
    const m = lines[i].match(/^(#+)\s/);
    if (m && m[1].length <= level) break;
    out.push(lines[i]);
  }
  return out;
}

/** Data rows of every markdown table in `lines` (header and separator skipped). */
function tableRows(lines) {
  const rows = [];
  let inTable = false;
  for (const line of lines) {
    if (!line.trim().startsWith('|')) {
      inTable = false;
      continue;
    }
    const cells = line.trim().slice(1, -1).split('|').map((c) => c.trim());
    if (!inTable) {
      inTable = true; // header row
      continue;
    }
    if (cells.every((c) => /^-+$/.test(c))) continue; // separator
    rows.push(cells);
  }
  return rows;
}

/** "001, 003, 064-067" -> ['001', '003', '064', '065', '066', '067'] */
function expandCodes(text) {
  const codes = [];
  for (const part of text.split(',').map((s) => s.trim()).filter(Boolean)) {
    const range = part.match(/^(\d{3})-(\d{3})$/);
    if (range) {
      for (let n = Number(range[1]); n <= Number(range[2]); n++) codes.push(String(n).padStart(3, '0'));
    } else if (/^\d{3}$/.test(part)) {
      codes.push(part);
    } else {
      fail(`bad code list item: ${part}`);
    }
  }
  return codes;
}

const stripParens = (s) => s.replace(/\s*\([^)]*\)\s*$/, '').trim();

// ---------------------------------------------------------------- equipment (4.1)
const DEFAULT_INCREMENT = { selectorized: 5, plate_loaded: 5, dumbbell: null, cardio: null };

const equipment = tableRows(section('### 4.1 Alat')).map(([id, name, codes, loadType, photos]) => {
  const type = loadType.split(/\s/)[0];
  if (!(type in DEFAULT_INCREMENT)) fail(`${id}: unknown load_type ${loadType}`);
  // "`a_1.jpg`, `_2.jpg`" -> ['a_1.jpg', 'a_2.jpg']
  const files = [...photos.matchAll(/`([^`]+)`/g)].map((m) => m[1]);
  const stem = files[0].replace(/_[^_]+\.jpg$/, '');
  return {
    id,
    name: stripParens(name),
    fullName: name,
    exerciseCodes: expandCodes(codes),
    loadType: type,
    defaultIncrementKg: DEFAULT_INCREMENT[type],
    photos: files.map((f, i) => (i > 0 && f.startsWith('_') ? stem + f : f)),
  };
});

// ---------------------------------------------------------------- exercises (4.2)
const kindLine = spec.split('\n').find((l) => l.startsWith('Tipe gerakan untuk rest default'));
if (!kindLine) fail('exercise kind line not found');
const kindList = (label) => {
  const m = kindLine.match(new RegExp(`\\*\\*${label}\\*\\* = ([0-9, -]+)`, 'i'));
  if (!m) fail(`kind list not found: ${label}`);
  return new Set(expandCodes(m[1].replace(/[.\s]+$/, '')));
};
const compound = kindList('compound');
const core = kindList('Core');
const cardio = kindList('Cardio');

// Trained muscles per exercise (4.3): primary = 1 set, secondary = half a set.
const MUSCLES = ['chest', 'shoulders', 'rearDelts', 'biceps', 'triceps', 'forearms', 'lats', 'upperBack', 'traps', 'lowerBack', 'abs', 'glutes', 'quads', 'hamstrings', 'calves'];
const muscleList = (text, code) => {
  const list = text === '-' ? [] : text.split(',').map((m) => m.trim());
  for (const m of list) if (!MUSCLES.includes(m)) fail(`${code}: unknown muscle ${m}`);
  return list;
};
const musclesOf = new Map();
for (const [codes, primary, secondary] of tableRows(section('### 4.3 Otot per gerakan'))) {
  for (const code of expandCodes(codes)) {
    if (musclesOf.has(code)) fail(`${code}: muscles listed twice`);
    musclesOf.set(code, { primary: muscleList(primary, code), secondary: muscleList(secondary, code) });
  }
}

const exercises = tableRows(section('### 4.2 Gerakan (kode = ID tetap, jangan diubah)')).map(
  ([code, name, equipmentId, note]) => {
    const override = note.match(/\(load_type: (\w+)\)/);
    if (!musclesOf.get(code)?.primary.length) fail(`${code}: no primary muscle (4.3)`);
    const exercise = {
      code,
      name,
      equipmentId,
      note: note.replace(/\s*\(load_type: \w+\)/, '').trim(),
      kind: compound.has(code) ? 'compound' : core.has(code) ? 'core' : cardio.has(code) ? 'cardio' : 'isolation',
    };
    exercise.muscles = musclesOf.get(code);
    if (override) exercise.loadTypeOverride = override[1];
    return exercise;
  },
);

// ---------------------------------------------------------------- program (3)
const DAY_IDS = { Senin: ['mon', 1], Selasa: ['tue', 2], Rabu: ['wed', 3], Kamis: ['thu', 4], Jumat: ['fri', 5] };
const programLines = section('## 3. Program latihan (seed)');

const treadmillDefaults = (() => {
  const line = section('### Setelan treadmill default').join(' ');
  const incline = line.match(/Incline (\d+(?:,\d+)?)/);
  const speed = line.match(/speed (\d+(?:,\d+)?)/);
  if (!incline || !speed) fail('treadmill defaults not found');
  return { incline: Number(incline[1].replace(',', '.')), speedKmh: Number(speed[1].replace(',', '.')) };
})();

/** "90-120 dtk" -> 120 (upper value, spec 3), "45 dtk" -> 45 */
const restSeconds = (text) => {
  const nums = text.match(/\d+/g);
  if (!nums) fail(`bad rest: ${text}`);
  return Number(nums[nums.length - 1]);
};

/** A program day from its spec section: exercise table and treadmill line. */
function parseDay(headingStart, dayName, dayId, weekday) {
  const heading = programLines.find((l) => l.startsWith(headingStart));
  if (!heading) fail(`program day not found: ${dayName}`);
  const lines = section(heading.trim());
  const exercisesOfDay = tableRows(lines).map(([code, , setsReps, rest]) => {
    const m = setsReps.match(/^(\d+)x(\d+)(?:-(\d+))?(.*)$/);
    if (!m) fail(`${dayName} ${code}: bad sets x reps "${setsReps}"`);
    const entry = {
      exerciseCode: code,
      sets: Number(m[1]),
      repsMin: Number(m[2]),
      repsMax: Number(m[3] ?? m[2]),
      restSeconds: restSeconds(rest),
    };
    if (m[4].trim()) entry.note = m[4].trim(); // e.g. "per side"
    return entry;
  });
  const tm = lines.join('\n').match(/Treadmill: `(\d{3})`[^,]*, (\d+) menit/);
  if (!tm) fail(`${dayName}: treadmill line not found`);
  return {
    dayId,
    weekday,
    title: stripParens(heading.replace(/^### (\w+:\s*)?/, '')),
    treadmill: { exerciseCode: tm[1], minutes: Number(tm[2]), ...treadmillDefaults },
    exercises: exercisesOfDay,
  };
}

const days = [];
for (const [dayName, [dayId, weekday]] of Object.entries(DAY_IDS)) {
  days.push(parseDay(`### ${dayName}:`, dayName, dayId, weekday));
}
// Saturday: optional incline walk 30-45 min (lower bound), Sunday: rest (spec 3).
days.push({
  dayId: 'sat',
  weekday: 6,
  title: 'Cardio (optional)',
  treadmill: { exerciseCode: '061', minutes: 30, ...treadmillDefaults },
  exercises: [],
});
days.push({ dayId: 'sun', weekday: 7, title: '', treadmill: null, exercises: [] });
// Leg Day has no weekday (2026-12-24): sorted after the week.
days.push(parseDay('### Leg Day', 'Leg Day', 'leg', 8));

const program = {
  seedVersion: SEED_VERSION,
  defaultSettings: {
    incrementOverrides: {},
    dumbbellWeightsKg: [2.5, 5, 7.5, 10, 12.5, 15, 17.5, 20, 25, 30],
    plateSizesKg: [2.5, 5, 10, 15, 20, 25],
    defaultRest: { compound: 120, isolation: 60, core: 45 },
  },
  days,
};

// ---------------------------------------------------------------- validation
const codes = exercises.map((e) => e.code);
if (equipment.length !== 16) fail(`expected 16 equipment, got ${equipment.length}`);
if (exercises.length !== 71) fail(`expected 71 exercises, got ${exercises.length}`);
codes.forEach((c, i) => {
  if (c !== String(i + 1).padStart(3, '0')) fail(`exercise codes not contiguous at ${c}`);
});
const equipmentIds = new Set(equipment.map((e) => e.id));
for (const ex of exercises) {
  if (!equipmentIds.has(ex.equipmentId)) fail(`${ex.code}: unknown equipment ${ex.equipmentId}`);
}
for (const eq of equipment) {
  const fromExercises = exercises.filter((e) => e.equipmentId === eq.id).map((e) => e.code);
  if (fromExercises.join() !== eq.exerciseCodes.join()) fail(`${eq.id}: code range does not match exercise table`);
}
for (const day of days) {
  for (const ex of day.exercises) if (!codes.includes(ex.exerciseCode)) fail(`${day.dayId}: unknown ${ex.exerciseCode}`);
  if (day.treadmill && !cardio.has(day.treadmill.exerciseCode)) fail(`${day.dayId}: treadmill code is not cardio`);
}

// ---------------------------------------------------------------- write
const svgDir = join(root, 'design', 'illustrations', 'svg');
const write = (rel, data) => {
  const path = join(root, rel);
  mkdirSync(dirname(path), { recursive: true });
  writeFileSync(path, JSON.stringify(data, null, 2) + '\n');
};
const copySvg = (name, destDir) => {
  const src = join(svgDir, `${name}.svg`);
  if (!existsSync(src)) fail(`missing illustration ${name}.svg (run tools/illustrations/render.mjs)`);
  mkdirSync(join(root, destDir), { recursive: true });
  copyFileSync(src, join(root, destDir, `${name}.svg`));
};

write('assets/seed/equipment.json', equipment);
write('assets/seed/exercises.json', exercises);
write('assets/seed/program.json', program);
equipment.forEach((e) => copySvg(e.id, 'assets/equipment_art'));
exercises.forEach((e) => copySvg(e.code, 'assets/exercises'));

console.log(
  `build-seed: ${equipment.length} equipment, ${exercises.length} exercises, ${days.length} program days, ` +
    `${equipment.length + exercises.length} illustrations copied`,
);
