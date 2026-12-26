// Runs the real deletion code (supabase/functions/push/delete_account.ts)
// against the Firestore emulator. Needs Node 22.18+ (runs TypeScript directly).
import { test, before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc, Timestamp } from 'firebase/firestore';
import { deleteAccount, DeleteBlocked } from '../supabase/functions/push/delete_account.ts';

const project = 'demo-campuspool-delete';
let env, calls;
const at = (h) => Timestamp.fromMillis(Date.now() + h * 3600e3);
const deps = () => ({
  fs: `http://127.0.0.1:8080/v1/projects/${project}/databases/(default)/documents`,
  token: async () => 'owner', // emulator admin
  deleteFiles: async (u) => { calls.push(`files:${u}`); },
  deleteLive: async () => { throw new Error('offline'); }, // must not stop deletion
  deleteAuth: async (u) => { calls.push(`auth:${u}`); },
});
const seed = (docs) => env.withSecurityRulesDisabled(async (c) => {
  for (const [p, d] of Object.entries(docs)) await setDoc(doc(c.firestore(), p), d);
});
const read = async (p) => {
  let out;
  await env.withSecurityRulesDisabled(async (c) => { out = (await getDoc(doc(c.firestore(), p))).data(); });
  return out;
};

before(async () => { env = await initializeTestEnvironment({ projectId: project, firestore: { host: '127.0.0.1', port: 8080, rules: "rules_version='2'; service cloud.firestore { match /databases/{d}/documents { match /{x=**} { allow read, write: if false; } } }" } }); });
after(() => env.cleanup());
beforeEach(async () => { calls = []; await env.clearFirestore(); });

const booking = (riderId, status, h, extra = {}) => ({ riderId, riderName: 'Name', driverId: 'd', status, seats: 1, createdAt: at(-1), departureAt: at(h), pickup: { label: 'Home' }, ...extra });

test('deletes everything personal, anonymises shared rides, leaves others alone', async () => {
  await seed({
    'users/me': { displayName: 'Me' }, 'users/me/private/details': { email: 'x' }, 'users/me/private/places': { places: [] },
    'users/me/inbox/a': { title: 't' }, 'users/me/blocks/z': { name: 'Z' }, 'users/other': { displayName: 'Other' },
    'verificationRequests/me_selfie': { uid: 'me' }, 'verificationRequests/other_selfie': { uid: 'other' },
    'alerts/a1': { uid: 'me' }, 'alerts/a2': { uid: 'other' },
    'rides/rode': { driverId: 'other', driverName: 'Other', status: 'completed', departureAt: at(-48) },
    'rides/rode/bookings/me': booking('me', 'completed', -48), 'rides/rode/bookings/me/secret/pin': { pin: '1' },
    'rides/rode/bookings/me/messages/m1': { fromUid: 'me', text: 'hi' }, 'rides/rode/bookings/me/messages/m2': { fromUid: 'other', text: 'yo' },
    'rides/drove': { driverId: 'me', driverName: 'Me', status: 'completed', departureAt: at(-24), vehicle: { make: 'Suzuki', plate: 'ABC-1', seats: 3 } },
    'rides/drove/bookings/other': booking('other', 'completed', -24), 'rides/drove/bookings/other/messages/m3': { fromUid: 'me', text: 'hey' },
    'ratings/r1': { fromUid: 'other', toUid: 'me', stars: 5 }, 'ratings/r2': { fromUid: 'me', toUid: 'other', stars: 4, comment: 'private words' },
    'incidents/i1': { reporterId: 'me', type: 'sos' },
  });
  assert.deepEqual(await deleteAccount('me', deps()), { deleted: true });
  for (const p of ['users/me', 'users/me/private/details', 'users/me/private/places', 'users/me/inbox/a', 'users/me/blocks/z', 'verificationRequests/me_selfie', 'alerts/a1', 'rides/rode/bookings/me/secret/pin', 'rides/rode/bookings/me/messages/m1', 'rides/drove/bookings/other/messages/m3', 'ratings/r1']) assert.equal(await read(p), undefined, p);
  for (const p of ['users/other', 'verificationRequests/other_selfie', 'alerts/a2', 'rides/rode/bookings/me/messages/m2', 'incidents/i1']) assert.ok(await read(p), p);
  const b = await read('rides/rode/bookings/me');
  assert.equal(b.riderName, 'Deleted user'); assert.equal(b.pickup, null); assert.equal(b.status, 'completed');
  const r = await read('rides/drove');
  assert.equal(r.driverName, 'Deleted user'); assert.equal(r.vehicle.plate, ''); assert.equal(r.vehicle.make, 'Suzuki');
  const g = await read('ratings/r2'); assert.equal(g.stars, 4); assert.equal(g.comment, null);
  assert.equal((await read('rides/rode')).driverName, 'Other');
  assert.deepEqual(calls, ['files:me', 'auth:me']); // sign-in account goes last
});

test('refuses while a ride or booking is coming up, touching nothing', async () => {
  await seed({ 'users/me': { displayName: 'Me' }, 'rides/u': { driverId: 'me', status: 'open', departureAt: at(5) } });
  await assert.rejects(deleteAccount('me', deps()), DeleteBlocked);
  await seed({ 'users/r': { displayName: 'R' }, 'rides/v': { driverId: 'x', status: 'open', departureAt: at(5) }, 'rides/v/bookings/r': booking('r', 'accepted', 5) });
  await assert.rejects(deleteAccount('r', deps()), DeleteBlocked);
  assert.ok(await read('users/me')); assert.ok(await read('users/r'));
  assert.deepEqual(calls, []);
});

test('a cancelled ride or a forgotten old one does not block deletion', async () => {
  await seed({
    'users/r': { displayName: 'R' }, 'rides/c': { driverId: 'x', status: 'cancelled', departureAt: at(5) },
    'rides/c/bookings/r': booking('r', 'accepted', 5), 'rides/old': { driverId: 'r', status: 'open', departureAt: at(-72) },
  });
  await deleteAccount('r', deps());
  assert.equal((await read('rides/old')).status, 'cancelled');
});
