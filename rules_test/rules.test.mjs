// Security-rule tests for the critical CampusPool guarantees.
// Run from rules_test/:  npm test   (starts the Firestore emulator)
import { readFileSync } from 'node:fs';
import { test, before, after, beforeEach } from 'node:test';
import {
  initializeTestEnvironment, assertFails, assertSucceeds,
} from '@firebase/rules-unit-testing';
import {
  doc, getDoc, setDoc, updateDoc, addDoc, collection, query, where, getDocs,
  writeBatch, deleteDoc, Timestamp, serverTimestamp,
} from 'firebase/firestore';

let env;
const approvedAll = { institute: 'approved', studentId: 'approved', selfie: 'approved', license: 'approved', vehicle: 'approved' };
const riderOnly = { institute: 'approved', studentId: 'approved', selfie: 'approved', license: 'none', vehicle: 'none' };
const nothing = { institute: 'none', studentId: 'none', selfie: 'none', license: 'none', vehicle: 'none' };
const vehicle = { make: 'Suzuki', model: 'Cultus', color: 'White', plate: 'ICT-123', seats: 3 };

const ctx = (uid, email = `${uid}@nu.edu.pk`) =>
  env.authenticatedContext(uid, { email, email_verified: true }).firestore();

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-campuspool',
    firestore: { rules: readFileSync('../firestore.rules', 'utf8'), host: '127.0.0.1', port: 8080 },
  });
});
after(() => env.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (c) => {
    const db = c.firestore();
    await setDoc(doc(db, 'institutes/fast-isb'), {
      shortName: 'FAST', emailRegex: '^[^@]+@([a-z0-9-]+\\.)*(nu\\.edu\\.pk)$', active: true,
    });
    await setDoc(doc(db, 'users/driver'), { displayName: 'Dee', instituteId: 'fast-isb', gender: 'male', suspended: false, verification: approvedAll, vehicle });
    await setDoc(doc(db, 'users/rider'), { displayName: 'Ria', instituteId: 'fast-isb', gender: 'female', suspended: false, verification: riderOnly });
    await setDoc(doc(db, 'users/rider2'), { displayName: 'Ray', instituteId: 'fast-isb', gender: 'male', suspended: false, verification: riderOnly });
    await setDoc(doc(db, 'users/newbie'), { displayName: 'New', instituteId: 'fast-isb', gender: 'male', suspended: false, verification: nothing });
    await setDoc(doc(db, 'rides/r1'), {
      driverId: 'driver', driverName: 'Dee', driverInstituteId: 'fast-isb', vehicle,
      status: 'open', seatsTotal: 3, seatsAvailable: 3, farePerSeat: 150,
      womenOnly: false, myInstituteOnly: false,
      departureAt: Timestamp.fromMillis(Date.now() + 3600e3),
    });
  });
});

function bookBatch(db, uid, name, seats, available, { pin = '4821', newAvailable, extra = {} } = {}) {
  const b = writeBatch(db);
  b.set(doc(db, `rides/r1/bookings/${uid}`), {
    rideId: 'r1', riderId: uid, driverId: 'driver', riderName: name, riderInstituteId: 'fast-isb',
    riderBadges: [], seats, status: 'requested', pinAttempts: 0, createdAt: serverTimestamp(),
    ...extra,
  });
  b.set(doc(db, `rides/r1/bookings/${uid}/secret/pin`), { pin, riderId: uid });
  b.update(doc(db, 'rides/r1'), { seatsAvailable: newAvailable ?? available - seats, seatTxRider: uid });
  return b.commit();
}

test('unverified student cannot book', async () => {
  await assertFails(bookBatch(ctx('newbie'), 'newbie', 'New', 1, 3));
});

test('verified rider books atomically; seats decrement exactly', async () => {
  await assertSucceeds(bookBatch(ctx('rider'), 'rider', 'Ria', 2, 3));
});

test('cannot overbook or fudge the seat count', async () => {
  await assertSucceeds(bookBatch(ctx('rider'), 'rider', 'Ria', 2, 3));
  // only 1 seat left: asking for 2 must fail
  await assertFails(bookBatch(ctx('rider2'), 'rider2', 'Ray', 2, 1));
  // booking 1 seat but not decrementing must fail
  await assertFails(bookBatch(ctx('rider2'), 'rider2', 'Ray', 1, 1, { newAvailable: 1 }));
  // rider cannot just bump seatsAvailable
  await assertFails(updateDoc(doc(ctx('rider2'), 'rides/r1'), { seatsAvailable: 3, seatTxRider: 'rider2' }));
});

test('users cannot self-approve a layer, but can submit it as pending', async () => {
  const db = ctx('newbie');
  await assertFails(updateDoc(doc(db, 'users/newbie'), { 'verification.selfie': 'approved' }));
  await assertSucceeds(updateDoc(doc(db, 'users/newbie'), { 'verification.selfie': 'pending' }));
  await assertFails(updateDoc(doc(db, 'users/newbie'), { suspended: false, 'verification.license': 'approved' }));
});

test('institute layer auto-approves only for a matching verified email', async () => {
  const base = { displayName: 'Ali', instituteId: 'fast-isb', gender: 'male', wantsToDrive: false, suspended: false };
  await assertSucceeds(setDoc(doc(ctx('ok1', 'i21@nu.edu.pk'), 'users/ok1'),
    { ...base, verification: { ...nothing, institute: 'approved' } }));
  await assertFails(setDoc(doc(ctx('bad1', 'ali@gmail.com'), 'users/bad1'),
    { ...base, verification: { ...nothing, institute: 'approved' } }));
});

test('unverified driver cannot post rides', async () => {
  await assertFails(setDoc(doc(ctx('rider'), 'rides/r2'), {
    driverId: 'rider', driverName: 'Ria', driverInstituteId: 'fast-isb', vehicle,
    status: 'open', seatsTotal: 1, seatsAvailable: 1, farePerSeat: 100,
    womenOnly: false, myInstituteOnly: false, departureAt: Timestamp.fromMillis(Date.now() + 3600e3),
  }));
});

test('boarding PIN: secret to rider, server-checked, brute force capped', async () => {
  await assertSucceeds(bookBatch(ctx('rider'), 'rider', 'Ria', 1, 3, { pin: '4821' }));
  const drv = ctx('driver');
  const bk = doc(drv, 'rides/r1/bookings/rider');
  await assertFails(getDoc(doc(drv, 'rides/r1/bookings/rider/secret/pin')));
  await assertSucceeds(updateDoc(bk, { status: 'accepted', respondedAt: serverTimestamp() }));
  // cannot board without recording a correct guess first
  await assertFails(updateDoc(bk, { status: 'boarded', boardedAt: serverTimestamp() }));
  for (let i = 0; i < 5; i++) {
    await assertSucceeds(updateDoc(bk, { pinGuess: String(1000 + i), pinAttempts: i + 1, lastPinAt: serverTimestamp() }));
    await assertFails(updateDoc(bk, { status: 'boarded', boardedAt: serverTimestamp() }));
  }
  // sixth guess refused — even the right one
  await assertFails(updateDoc(bk, { pinGuess: '4821', pinAttempts: 6, lastPinAt: serverTimestamp() }));
});

test('boarding PIN: correct guess boards the rider', async () => {
  await assertSucceeds(bookBatch(ctx('rider'), 'rider', 'Ria', 1, 3, { pin: '4821' }));
  const bk = doc(ctx('driver'), 'rides/r1/bookings/rider');
  await assertSucceeds(updateDoc(bk, { status: 'accepted', respondedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(bk, { pinGuess: '4821', pinAttempts: 1, lastPinAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(bk, { status: 'boarded', boardedAt: serverTimestamp() }));
});

test('rider cancel releases exactly their seats', async () => {
  await assertSucceeds(bookBatch(ctx('rider'), 'rider', 'Ria', 2, 3));
  const db = ctx('rider');
  const b = writeBatch(db);
  b.update(doc(db, 'rides/r1/bookings/rider'), { status: 'cancelled', cancelledAt: serverTimestamp() });
  b.update(doc(db, 'rides/r1'), { seatsAvailable: 3, seatTxRider: 'rider' });
  await assertSucceeds(b.commit());
});

// ---------------------------------------------------------------- v1.1

test('rider can offer their own price only within 60%–150%', async () => {
  const ok = { offerFare: 120, counterFare: null, farePerSeat: 150, rideFrom: 'G-11', rideTo: 'FAST',
    pickup: { label: 'G-10 Markaz', lat: 33.67, lng: 73.01 } };
  await assertFails(bookBatch(ctx('rider'), 'rider', 'Ria', 1, 3, { extra: { ...ok, offerFare: 50 } }));
  await assertFails(bookBatch(ctx('rider'), 'rider', 'Ria', 1, 3, { extra: { ...ok, farePerSeat: 10 } }));
  await assertSucceeds(bookBatch(ctx('rider'), 'rider', 'Ria', 1, 3, { extra: ok }));
});

test('driver counter-offers in band; rider can accept exactly the counter', async () => {
  await assertSucceeds(bookBatch(ctx('rider'), 'rider', 'Ria', 1, 3, { extra: { offerFare: 100 } }));
  const drv = doc(ctx('driver'), 'rides/r1/bookings/rider');
  await assertFails(updateDoc(drv, { counterFare: 400 }));
  await assertSucceeds(updateDoc(drv, { counterFare: 130 }));
  const rid = doc(ctx('rider'), 'rides/r1/bookings/rider');
  await assertFails(updateDoc(rid, { offerFare: 90 }));
  await assertSucceeds(updateDoc(rid, { offerFare: 130 }));
  // another rider cannot touch it
  await assertFails(updateDoc(doc(ctx('rider2'), 'rides/r1/bookings/rider'), { offerFare: 130 }));
});

test('chat: only rider and driver can read and write', async () => {
  await assertSucceeds(bookBatch(ctx('rider'), 'rider', 'Ria', 1, 3));
  const msg = (uid) => ({ fromUid: uid, text: 'At the gate', createdAt: serverTimestamp() });
  await assertSucceeds(addDoc(collection(ctx('rider'), 'rides/r1/bookings/rider/messages'), msg('rider')));
  await assertSucceeds(addDoc(collection(ctx('driver'), 'rides/r1/bookings/rider/messages'), msg('driver')));
  await assertFails(addDoc(collection(ctx('rider2'), 'rides/r1/bookings/rider/messages'), msg('rider2')));
  await assertFails(getDocs(collection(ctx('rider2'), 'rides/r1/bookings/rider/messages')));
  // can't impersonate the other side
  await assertFails(addDoc(collection(ctx('rider'), 'rides/r1/bookings/rider/messages'), msg('driver')));
});

test('ride alerts are private to their owner', async () => {
  const a = { uid: 'rider', label: 'G-10 → FAST', fromLabel: 'G-10', fromLat: 33.67, fromLng: 73.01,
    toLabel: null, toLat: null, toLng: null, fromRadiusKm: 3, toRadiusKm: 3, days: [1, 2, 3, 4, 5],
    afterMinutes: 390, beforeMinutes: 510, womenOnly: false, active: true, updatedAt: serverTimestamp() };
  await assertSucceeds(setDoc(doc(ctx('rider'), 'alerts/a1'), a));
  await assertFails(setDoc(doc(ctx('rider2'), 'alerts/a2'), a));
  await assertFails(getDoc(doc(ctx('rider2'), 'alerts/a1')));
  await assertSucceeds(getDocs(query(collection(ctx('rider'), 'alerts'), where('uid', '==', 'rider'))));
});

test('inbox messages may carry a kind', async () => {
  await assertSucceeds(addDoc(collection(ctx('rider'), 'users/driver/inbox'), {
    fromUid: 'rider', title: 'Hi', body: 'msg', rideId: 'r1', kind: 'chat', read: false, createdAt: serverTimestamp(),
  }));
});

test('verified driver can post a ride with a stored road route', async () => {
  const base = {
    driverId: 'driver', driverName: 'Dee', driverInstituteId: 'fast-isb', vehicle,
    status: 'open', seatsTotal: 3, seatsAvailable: 3, farePerSeat: 150,
    womenOnly: false, myInstituteOnly: false, departureAt: Timestamp.fromMillis(Date.now() + 3600e3),
  };
  await assertSucceeds(setDoc(doc(ctx('driver'), 'rides/r9'),
    { ...base, routePolyline: 'abc', routeMeters: 12000, routeSeconds: 1500 }));
  await assertFails(setDoc(doc(ctx('driver'), 'rides/r10'), { ...base, alertsProcessed: true }));
});

// ------------------------------------------------------- v1.2: seats & safety

const inHours = (h) => Timestamp.fromMillis(Date.now() + h * 3600e3);
const newRide = (over = {}) => ({
  driverId: 'driver', driverName: 'Dee', driverInstituteId: 'fast-isb', vehicle,
  status: 'open', seatsTotal: 2, seatsAvailable: 2, farePerSeat: 150,
  womenOnly: false, myInstituteOnly: false, departureAt: inHours(3),
  seatMap: { f: 'open', rl: 'female', rr: 'open' }, ...over,
});

async function seed(path, data) {
  await env.withSecurityRulesDisabled((c) => setDoc(doc(c.firestore(), path), data));
}

function seatBatch(db, uid, name, genders, mapAfter, { available = 2, extra = {} } = {}) {
  const n = Object.keys(genders).length;
  const b = writeBatch(db);
  b.set(doc(db, `rides/s1/bookings/${uid}`), {
    rideId: 's1', riderId: uid, driverId: 'driver', riderName: name, riderInstituteId: 'fast-isb',
    riderBadges: [], seats: n, status: 'requested', pinAttempts: 0, createdAt: serverTimestamp(),
    seatGenders: genders, ...extra,
  });
  b.set(doc(db, `rides/s1/bookings/${uid}/secret/pin`), { pin: '4821', riderId: uid });
  b.update(doc(db, 'rides/s1'), { seatsAvailable: available - n, seatTxRider: uid, seatMap: mapAfter });
  return b.commit();
}

test('driver posts a seat map; empty seats must equal seats offered', async () => {
  const db = ctx('driver');
  await assertSucceeds(setDoc(doc(db, 'rides/n1'), newRide()));
  await assertFails(setDoc(doc(db, 'rides/n2'), newRide({ seatsTotal: 3, seatsAvailable: 3 })));
  await assertFails(setDoc(doc(db, 'rides/n3'), newRide({ seatMap: { f: 'open', rl: 'b_male', rr: 'open' } })));
  await assertFails(setDoc(doc(db, 'rides/n4'), newRide({ seatMap: { f: 'open', p: 'open' } })));
  await assertSucceeds(setDoc(doc(db, 'rides/n5'), newRide({
    seatsTotal: 1, seatsAvailable: 1, seatMap: { f: 'luggage', rl: 'male', rr: 'open' } })));
});

test('bike has exactly one passenger seat', async () => {
  const bike = { make: 'Honda', model: 'CD70', color: 'Red', plate: 'RIK-1', seats: 1, type: 'bike' };
  await seed('users/driver', { displayName: 'Dee', instituteId: 'fast-isb', gender: 'male', suspended: false, verification: approvedAll, vehicle: bike });
  const db = ctx('driver');
  const base = { vehicle: bike, seatsTotal: 1, seatsAvailable: 1 };
  await assertSucceeds(setDoc(doc(db, 'rides/b1'), newRide({ ...base, seatMap: { p: 'open' } })));
  await assertFails(setDoc(doc(db, 'rides/b2'), newRide({ ...base, seatMap: { f: 'open' } })));
  await assertFails(setDoc(doc(db, 'rides/b3'), newRide({ ...base, seatsTotal: 2, seatsAvailable: 2, seatMap: { p: 'open' } })));
});

test('rider books an exact seat, and everyone sees its gender', async () => {
  await seed('rides/s1', newRide());
  await assertSucceeds(seatBatch(ctx('rider'), 'rider', 'Ria', { f: 'female' }, { f: 'b_female', rl: 'female', rr: 'open' }));
  const seen = (await getDoc(doc(ctx('rider2'), 'rides/s1'))).data();
  if (seen.seatMap.f !== 'b_female') throw new Error('gender not visible');
  // who booked stays private
  await assertFails(getDoc(doc(ctx('rider2'), 'rides/s1/bookings/rider')));
});

test('rider cannot lie about gender, take a taken seat or touch other seats', async () => {
  await seed('rides/s1', newRide());
  const db = ctx('rider2'); // male
  await assertFails(seatBatch(db, 'rider2', 'Ray', { f: 'female' }, { f: 'b_female', rl: 'female', rr: 'open' }));
  await assertFails(seatBatch(db, 'rider2', 'Ray', { f: 'male' }, { f: 'b_female', rl: 'female', rr: 'open' }));
  await assertFails(seatBatch(db, 'rider2', 'Ray', { rl: 'male' }, { f: 'open', rl: 'b_male', rr: 'open' }));
  await assertFails(seatBatch(db, 'rider2', 'Ray', { f: 'male' }, { f: 'b_male', rl: 'open', rr: 'open' }));
  await assertFails(seatBatch(db, 'rider2', 'Ray', { zz: 'male' }, { f: 'open', rl: 'female', rr: 'open' }));
  // seat count without naming seats (what a pre-1.2 app would send)
  await assertFails(seatBatch(db, 'rider2', 'Ray', {}, { f: 'open', rl: 'female', rr: 'open' }));
  await assertSucceeds(seatBatch(db, 'rider2', 'Ray', { f: 'male', rr: 'female' }, { f: 'b_male', rl: 'female', rr: 'b_female' }));
});

test('releasing a seat frees exactly that seat', async () => {
  await seed('rides/s1', newRide());
  await assertSucceeds(seatBatch(ctx('rider'), 'rider', 'Ria', { f: 'female' }, { f: 'b_female', rl: 'female', rr: 'open' }));
  const release = (db, status, extra, seatMap) => {
    const b = writeBatch(db);
    b.update(doc(db, 'rides/s1/bookings/rider'), { status, ...extra });
    b.update(doc(db, 'rides/s1'), { seatsAvailable: 2, seatTxRider: 'rider', ...(seatMap ? { seatMap } : {}) });
    return b.commit();
  };
  const freed = { f: 'open', rl: 'female', rr: 'open' };
  const drv = ctx('driver'), rdr = ctx('rider');
  await assertFails(release(rdr, 'cancelled', { cancelledAt: serverTimestamp() }, null));
  await assertFails(release(rdr, 'cancelled', { cancelledAt: serverTimestamp() }, { ...freed, rl: 'open' }));
  await assertSucceeds(release(drv, 'rejected', { respondedAt: serverTimestamp() }, freed));
  // driver cannot edit the map on its own afterwards
  await assertFails(updateDoc(doc(drv, 'rides/s1'), { seatMap: { f: 'male', rl: 'female', rr: 'open' } }));
});

test('women-only: companions must be female too', async () => {
  await seed('rides/s1', newRide({ womenOnly: true }));
  const db = ctx('rider');
  await assertFails(seatBatch(db, 'rider', 'Ria', { f: 'female', rr: 'male' }, { f: 'b_female', rl: 'female', rr: 'b_male' }));
  await assertSucceeds(seatBatch(db, 'rider', 'Ria', { f: 'female', rr: 'female' }, { f: 'b_female', rl: 'female', rr: 'b_female' }));
});

test('expired licence: no new rides, and none dated after expiry', async () => {
  const drv = (licenseExpiresAt) => seed('users/driver', {
    displayName: 'Dee', instituteId: 'fast-isb', gender: 'male', suspended: false, verification: approvedAll, vehicle, licenseExpiresAt });
  const db = ctx('driver');
  await drv(inHours(-1));
  await assertFails(setDoc(doc(db, 'rides/l1'), newRide()));
  await drv(inHours(24));
  await assertSucceeds(setDoc(doc(db, 'rides/l2'), newRide()));
  await assertFails(setDoc(doc(db, 'rides/l3'), newRide({ departureAt: inHours(48) })));
  // changing the date needs a fresh review
  await assertFails(updateDoc(doc(db, 'users/driver'), { licenseExpiresAt: inHours(9999) }));
  await assertSucceeds(updateDoc(doc(db, 'users/driver'), { licenseExpiresAt: inHours(9999), 'verification.license': 'pending' }));
});

test('a repeating ride posts 20 dates in one batch', async () => {
  const db = ctx('driver');
  const b = writeBatch(db);
  for (let i = 0; i < 20; i++) b.set(doc(db, `rides/w${i}`), newRide({ seriesId: 'w', departureAt: inHours(24 * (i + 1)) }));
  await assertSucceeds(b.commit());
});

test('blocking stops bookings, chat and messages, and stays private', async () => {
  await seed('rides/s1', newRide());
  const after = { f: 'b_female', rl: 'female', rr: 'open' };
  await assertSucceeds(seatBatch(ctx('rider'), 'rider', 'Ria', { f: 'female' }, after));
  const say = (db, uid) => addDoc(collection(db, 'rides/s1/bookings/rider/messages'), { fromUid: uid, text: 'hi', createdAt: serverTimestamp() });
  await assertSucceeds(say(ctx('rider'), 'rider'));
  await assertSucceeds(setDoc(doc(ctx('driver'), 'users/driver/blocks/rider'), { name: 'Ria', createdAt: serverTimestamp() }));
  await assertFails(getDoc(doc(ctx('rider'), 'users/driver/blocks/rider')));
  await assertFails(say(ctx('rider'), 'rider'));
  await assertFails(say(ctx('driver'), 'driver'));
  await assertFails(addDoc(collection(ctx('rider'), 'users/driver/inbox'), {
    fromUid: 'rider', title: 't', body: 'b', rideId: 's1', read: false, createdAt: serverTimestamp() }));
  await seed('users/driver/blocks/rider2', { name: 'Ray' });
  const two = { ...after, rr: 'b_male' };
  await assertFails(seatBatch(ctx('rider2'), 'rider2', 'Ray', { rr: 'male' }, two, { available: 1 }));
  await assertSucceeds(deleteDoc(doc(ctx('driver'), 'users/driver/blocks/rider2')));
  await assertSucceeds(seatBatch(ctx('rider2'), 'rider2', 'Ray', { rr: 'male' }, two, { available: 1 }));
});
