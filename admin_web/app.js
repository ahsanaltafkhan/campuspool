// CampusPool Admin — static, no build step. Deploy with `firebase deploy --only hosting`.
import { initializeApp } from 'https://www.gstatic.com/firebasejs/12.6.0/firebase-app.js';
import {
  getAuth, onAuthStateChanged, signInWithEmailAndPassword, signOut,
} from 'https://www.gstatic.com/firebasejs/12.6.0/firebase-auth.js';
import {
  getFirestore, collection, query, where, orderBy, limit, onSnapshot, doc, getDoc,
  getDocs, writeBatch, updateDoc, setDoc, serverTimestamp,
} from 'https://www.gstatic.com/firebasejs/12.6.0/firebase-firestore.js';
import { createClient } from 'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2/+esm';
import { firebaseConfig, supabaseConfig } from './config.js';

const app = initializeApp(firebaseConfig);
const auth = getAuth(app);
const db = getFirestore(app);
// Supabase trusts our Firebase ID token (Third-Party Auth); admin read access
// is granted by public.campuspool_admins in supabase/storage_policies.sql.
const supa = createClient(supabaseConfig.url, supabaseConfig.anonKey, {
  accessToken: async () => (auth.currentUser ? auth.currentUser.getIdToken() : null),
});

const $ = (s) => document.querySelector(s);
const esc = (v) => String(v ?? '').replace(/[&<>"']/g, (c) => ({
  '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
}[c]));
const LAYERS = ['institute', 'studentId', 'selfie', 'license', 'vehicle'];
const LABEL = { institute: 'Institute', studentId: 'ID', selfie: 'Selfie', license: 'License', vehicle: 'Vehicle' };
let unsub = [];
const userCache = new Map();

function toast(msg) {
  const t = $('#toast');
  t.textContent = msg;
  t.classList.add('show');
  setTimeout(() => t.classList.remove('show'), 2600);
}

function fmtTime(ts) {
  return ts?.toDate ? ts.toDate().toLocaleString() : '—';
}

async function getUser(uid) {
  if (userCache.has(uid)) return userCache.get(uid);
  const [pub, priv] = await Promise.all([
    getDoc(doc(db, 'users', uid)),
    getDoc(doc(db, 'users', uid, 'private', 'details')),
  ]);
  const u = { uid, ...(pub.data() || {}), private: priv.data() || {} };
  userCache.set(uid, u);
  return u;
}

function badges(u) {
  const v = u.verification || {};
  return LAYERS.map((l) => `<span class="badge ${esc(v[l] || 'none')}">${LABEL[l]} ${v[l] === 'approved' ? '✓' : ''}</span>`).join('');
}

async function signedUrls(paths) {
  const out = {};
  for (const [label, path] of Object.entries(paths || {})) {
    const { data, error } = await supa.storage.from(supabaseConfig.bucket).createSignedUrl(path, 300);
    out[label] = error ? null : data.signedUrl;
  }
  return out;
}

// ------------------------------------------------------------------ auth
onAuthStateChanged(auth, async (user) => {
  unsub.forEach((u) => u());
  unsub = [];
  document.querySelectorAll('.view').forEach((v) => (v.hidden = true));
  $('#tabs').hidden = true;
  if (!user) {
    $('#login').hidden = false;
    $('#who').textContent = '';
    return;
  }
  const isAdmin = (await getDoc(doc(db, 'admins', user.uid)).catch(() => null))?.exists();
  if (!isAdmin) {
    $('#login').hidden = false;
    $('#loginError').textContent = `Not an admin. Add a document admins/${user.uid} in the Firebase console.`;
    await signOut(auth);
    return;
  }
  $('#login').hidden = true;
  $('#tabs').hidden = false;
  $('#who').innerHTML = `${esc(user.email)} · <button class="ghost" id="logout">Sign out</button>`;
  $('#logout').onclick = () => signOut(auth);
  showTab('queue');
});

$('#loginForm').addEventListener('submit', async (e) => {
  e.preventDefault();
  $('#loginError').textContent = '';
  try {
    await signInWithEmailAndPassword(auth, $('#email').value, $('#password').value);
  } catch (err) {
    $('#loginError').textContent = err.message;
  }
});

document.querySelectorAll('#tabs button').forEach((b) => {
  b.onclick = () => showTab(b.dataset.tab);
});

function showTab(tab) {
  unsub.forEach((u) => u());
  unsub = [];
  document.querySelectorAll('#tabs button').forEach((b) => b.classList.toggle('active', b.dataset.tab === tab));
  document.querySelectorAll('.view').forEach((v) => (v.hidden = v.id !== `view-${tab}`));
  ({ queue: loadQueue, users: loadUsers, incidents: loadIncidents, institutes: loadInstitutes })[tab]();
}

// ------------------------------------------------------- verification
$('#layerFilter').onchange = () => showTab('queue');

function loadQueue() {
  const layer = $('#layerFilter').value;
  const q = query(collection(db, 'verificationRequests'), where('status', '==', 'pending'), orderBy('submittedAt'), limit(50));
  unsub.push(onSnapshot(q, async (snap) => {
    const root = $('#queue');
    const docs = snap.docs.filter((d) => !layer || d.data().layer === layer);
    if (!docs.length) {
      root.innerHTML = '<p class="muted">Queue is empty 🎉</p>';
      return;
    }
    root.innerHTML = '';
    for (const d of docs) root.appendChild(await requestCard(d.id, d.data()));
  }, (err) => toast(err.message)));
}

async function requestCard(id, r) {
  const u = await getUser(r.uid);
  const el = document.createElement('article');
  el.className = 'card';
  const [dd, mm, yy] = String(r.meta?.expiry || '').split('/').map(Number);
  const expired = yy && new Date(yy, mm - 1, dd + 1) <= new Date();
  const meta = Object.entries(r.meta || {}).map(([k, v]) => `<dt>${esc(k)}</dt><dd>${esc(v)}${
    k === 'expiry' && expired ? ' <span class="badge rejected">Expired</span>' : ''}</dd>`).join('');
  const priv = r.layer === 'studentId' && u.private.registrationNumber
    ? `<dt>Reg. no. (private)</dt><dd>${esc(u.private.registrationNumber)}</dd>` : '';
  el.innerHTML = `
    <div class="row"><strong>${esc(u.displayName || r.uid)}</strong><span class="badge pending">${esc(LABEL[r.layer] || r.layer)}</span></div>
    <div class="muted">${esc(u.instituteId)} · ${esc(u.gender)} · ${esc(u.private.email || '')}</div>
    <div>${badges(u)}</div>
    <dl>${meta}${priv}<dt>Submitted</dt><dd>${fmtTime(r.submittedAt)}</dd><dt>UID</dt><dd>${esc(r.uid)}</dd></dl>
    <div class="thumbs muted">Loading documents…</div>
    <div class="actions"><input placeholder="Note (required to reject)"><button class="danger">Reject</button><button class="ok">Approve</button></div>`;
  const urls = await signedUrls(r.docPaths);
  const thumbs = el.querySelector('.thumbs');
  thumbs.classList.remove('muted');
  thumbs.innerHTML = Object.entries(urls).map(([label, url]) => url
    ? `<figure><img src="${esc(url)}" alt="${esc(label)}" data-full="${esc(url)}"><figcaption>${esc(label)}</figcaption></figure>`
    : `<figure><div class="error">${esc(label)}: no access</div></figure>`).join('') || '<span class="muted">No documents</span>';
  thumbs.querySelectorAll('img').forEach((img) => {
    img.onclick = () => {
      $('#lightbox img').src = img.dataset.full;
      $('#lightbox').showModal();
    };
  });
  const note = el.querySelector('input');
  el.querySelector('.ok').onclick = () => decide(id, r, 'approved', note.value, el);
  el.querySelector('.danger').onclick = () => {
    if (!note.value.trim()) return toast('Add a note explaining the rejection.');
    decide(id, r, 'rejected', note.value, el);
  };
  return el;
}

async function decide(id, r, status, note, el) {
  el.querySelectorAll('button').forEach((b) => (b.disabled = true));
  try {
    const batch = writeBatch(db);
    batch.update(doc(db, 'verificationRequests', id), {
      status, note: note.trim() || null, reviewedAt: serverTimestamp(), reviewerId: auth.currentUser.uid,
    });
    batch.update(doc(db, 'users', r.uid), {
      [`verification.${r.layer}`]: status,
      [`verificationNotes.${r.layer}`]: note.trim() || (status === 'approved' ? 'Approved' : ''),
    });
    await batch.commit();
    userCache.delete(r.uid);
    toast(`${LABEL[r.layer]} ${status}`);
  } catch (err) {
    toast(err.message);
    el.querySelectorAll('button').forEach((b) => (b.disabled = false));
  }
}

// ---------------------------------------------------------------- users
const USERS_MAX = 200;
let users = [];

/** Lists the newest accounts; the search box and filter narrow the list. */
async function loadUsers() {
  const root = $('#users');
  root.innerHTML = '<p class="muted">Loading users…</p>';
  try {
    const snap = await getDocs(query(collection(db, 'users'), orderBy('createdAt', 'desc'), limit(USERS_MAX)));
    users = await Promise.all(snap.docs.map(async (d) => {
      const priv = await getDoc(doc(db, 'users', d.id, 'private', 'details'));
      const u = { uid: d.id, ...d.data(), private: priv.data() || {} };
      userCache.set(d.id, u);
      return u;
    }));
    renderUsers();
  } catch (err) {
    root.innerHTML = `<p class="error">Couldn't load users: ${esc(err.message)}</p>`;
  }
}

const USER_FILTERS = {
  all: () => true,
  drivers: (u) => !!u.vehicle,
  pending: (u) => Object.values(u.verification || {}).includes('pending'),
  suspended: (u) => u.suspended === true,
};

function renderUsers() {
  const root = $('#users');
  const term = $('#userSearch').value.trim().toLowerCase();
  const keep = USER_FILTERS[$('#userFilter').value];
  const shown = users.filter((u) => keep(u) && [
    u.displayName, u.private.email, u.uid, u.instituteId, u.department, u.vehicle?.plate,
  ].some((v) => String(v ?? '').toLowerCase().includes(term)));
  $('#userCount').textContent = users.length >= USERS_MAX
    ? `${shown.length} of the newest ${USERS_MAX}` : `${shown.length} of ${users.length}`;
  root.replaceChildren(...shown.map(userCard));
  if (!shown.length) root.innerHTML = '<p class="muted">No matching users.</p>';
}

$('#userSearch').oninput = renderUsers;
$('#userFilter').onchange = renderUsers;
// Enter also opens an exact Firebase UID that is older than the loaded list.
$('#userSearch').onkeydown = async (e) => {
  const uid = e.target.value.trim();
  if (e.key !== 'Enter' || !/^[A-Za-z0-9]{20,128}$/.test(uid) || users.some((u) => u.uid === uid)) return;
  try {
    const u = await getUser(uid);
    if (u.verification) $('#users').replaceChildren(userCard(u));
    else userCache.delete(uid);
  } catch (err) {
    toast(err.message);
  }
};

function userCard(u) {
  const el = document.createElement('article');
  el.className = 'card';
  el.innerHTML = `
    <div class="row"><strong>${esc(u.displayName || '(no profile)')}</strong>
      <span class="badge ${u.suspended ? 'rejected' : 'approved'}">${u.suspended ? 'Suspended' : 'Active'}</span></div>
    <div class="muted">${esc(u.instituteId)} · ${esc(u.department)} · ${esc(u.private.email || '')}</div>
    <div>${badges(u)}</div>
    <dl><dt>UID</dt><dd>${esc(u.uid)}</dd><dt>Joined</dt><dd>${fmtTime(u.createdAt)}</dd>
      ${u.vehicle ? `<dt>Vehicle</dt><dd>${esc(u.vehicle.color)} ${esc(u.vehicle.make)} ${esc(u.vehicle.model)} · ${esc(u.vehicle.plate)}</dd>` : ''}
      ${u.suspendedReason ? `<dt>Reason</dt><dd>${esc(u.suspendedReason)}</dd>` : ''}</dl>
    <div class="actions"><input placeholder="Suspension reason"><button class="${u.suspended ? 'ok' : 'danger'}">${u.suspended ? 'Reinstate' : 'Suspend'}</button></div>`;
  el.querySelector('button').onclick = async () => {
    const reason = el.querySelector('input').value.trim();
    if (!u.suspended && !reason) return toast('Give a reason for suspension.');
    try {
      await updateDoc(doc(db, 'users', u.uid), { suspended: !u.suspended, suspendedReason: u.suspended ? null : reason });
      toast(u.suspended ? 'Reinstated' : 'Suspended');
      userCache.delete(u.uid);
      const fresh = await getUser(u.uid);
      users = users.map((x) => (x.uid === u.uid ? fresh : x));
      el.replaceWith(userCard(fresh));
    } catch (err) {
      toast(err.message);
    }
  };
  return el;
}

// ------------------------------------------------------------ incidents
function loadIncidents() {
  const q = query(collection(db, 'incidents'), where('status', '==', 'open'), orderBy('createdAt', 'desc'), limit(100));
  unsub.push(onSnapshot(q, async (snap) => {
    const root = $('#incidents');
    if (snap.empty) {
      root.innerHTML = '<p class="muted">No open incidents.</p>';
      return;
    }
    root.innerHTML = '';
    for (const d of snap.docs) {
      const i = d.data();
      const reporter = await getUser(i.reporterId);
      const el = document.createElement('article');
      el.className = 'card';
      const loc = i.location ? `https://www.openstreetmap.org/?mlat=${i.location.lat}&mlon=${i.location.lng}#map=17/${i.location.lat}/${i.location.lng}` : null;
      el.innerHTML = `
        <div class="row"><strong>${i.type === 'sos' ? '🚨 SOS' : esc(i.category)}</strong><span class="muted">${fmtTime(i.createdAt)}</span></div>
        <dl><dt>Reporter</dt><dd>${esc(reporter.displayName)} (${esc(i.reporterId)})</dd>
          ${i.aboutUid || i.driverId ? `<dt>About</dt><dd>${esc(i.aboutUid || i.driverId)}</dd>` : ''}
          ${i.rideId ? `<dt>Ride</dt><dd>${esc(i.rideId)}</dd>` : ''}
          ${i.route ? `<dt>Route</dt><dd>${esc(i.route)}</dd>` : ''}
          ${i.vehicle ? `<dt>Vehicle</dt><dd>${esc(i.vehicle.color)} ${esc(i.vehicle.make)} ${esc(i.vehicle.model)} · ${esc(i.vehicle.plate)}</dd>` : ''}
          ${loc ? `<dt>Location</dt><dd><a href="${esc(loc)}" target="_blank" rel="noopener">Open map</a></dd>` : ''}</dl>
        ${i.description ? `<p>${esc(i.description)}</p>` : ''}
        <div class="actions"><button class="ok">Mark resolved</button></div>`;
      el.querySelector('button').onclick = () => updateDoc(doc(db, 'incidents', d.id), {
        status: 'resolved', resolvedAt: serverTimestamp(), resolvedBy: auth.currentUser.uid,
      }).then(() => toast('Resolved')).catch((e) => toast(e.message));
      root.appendChild(el);
    }
  }, (err) => toast(err.message)));
}

// ----------------------------------------------------------- institutes
function loadInstitutes() {
  unsub.push(onSnapshot(collection(db, 'institutes'), (snap) => {
    const root = $('#institutes');
    root.innerHTML = snap.empty
      ? '<p class="muted">Not seeded yet — press “Seed”. Until then, Institute ✓ cannot be auto-verified.</p>'
      : snap.docs.sort((a, b) => a.data().shortName.localeCompare(b.data().shortName)).map((d) => {
        const i = d.data();
        return `<div class="card row"><div><strong>${esc(i.shortName)}</strong> · ${esc(i.name)}<div class="muted">${esc(i.campus)} · ${esc((i.emailDomains || []).join(', '))}</div></div><code>${esc(d.id)}</code></div>`;
      }).join('');
  }));
}

$('#seed').onclick = async () => {
  const list = await (await fetch('institutes.json')).json();
  const batch = writeBatch(db);
  for (const { id, ...rest } of list) batch.set(doc(db, 'institutes', id), rest, { merge: true });
  await batch.commit();
  toast(`Seeded ${list.length} institutes`);
};

// Keep setDoc import used for manual tooling in the console.
window.cpAdmin = { db, doc, setDoc };
