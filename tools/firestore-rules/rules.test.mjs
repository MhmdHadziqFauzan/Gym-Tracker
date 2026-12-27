// Security rules (spec 5.3) against the local Firestore emulator.
// `npm test` here; needs the Firebase CLI and Java. The project name starts
// with "demo-", so nothing can reach the real project.
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, test } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  collection,
  collectionGroup,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  setDoc,
} from 'firebase/firestore';

let env;
before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-gym-tracker',
    firestore: {
      rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8'),
    },
  });
});
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled((c) =>
    setDoc(doc(c.firestore(), 'users/ana/sets/s1'), { reps: 10 }),
  );
});
after(() => env.cleanup());

const as = (uid) =>
  (uid ? env.authenticatedContext(uid) : env.unauthenticatedContext()).firestore();

const paths = [
  'users/ana',
  'users/ana/program_days/mon',
  'users/ana/sessions/2026-12-24',
  'users/ana/sets/s1',
  'users/ana/cardio/c1',
  'users/ana/body_weight/2026-12-24',
  'users/ana/nutrition/2026-12-24',
];

test('a user reads, writes and deletes their own data', async () => {
  for (const p of paths) {
    await assertSucceeds(setDoc(doc(as('ana'), p), { ok: true }));
    await assertSucceeds(getDoc(doc(as('ana'), p)));
    await assertSucceeds(deleteDoc(doc(as('ana'), p)));
  }
});

for (const [who, uid] of [['another user', 'budi'], ['a visitor', null]]) {
  test(`${who} gets nothing of it`, async () => {
    for (const p of paths) {
      await assertFails(getDoc(doc(as(uid), p)));
      await assertFails(setDoc(doc(as(uid), p), { hacked: true }));
      await assertFails(deleteDoc(doc(as(uid), p)));
    }
    await assertFails(getDocs(collection(as(uid), 'users/ana/sets')));
  });
}

test('nobody lists users or reads across users', async () => {
  await assertFails(getDocs(collection(as('ana'), 'users')));
  await assertFails(getDocs(collectionGroup(as('ana'), 'sets')));
});

test('every other path is closed', async () => {
  await assertFails(setDoc(doc(as('ana'), 'public/x'), { a: 1 }));
  await assertFails(getDoc(doc(as('ana'), 'public/x')));
});
