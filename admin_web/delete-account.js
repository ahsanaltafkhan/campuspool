// Lets people delete their account without the app (required by Google Play).
import { initializeApp } from 'https://www.gstatic.com/firebasejs/12.6.0/firebase-app.js';
import {
  getAuth, inMemoryPersistence, setPersistence, signInWithEmailAndPassword, signOut,
} from 'https://www.gstatic.com/firebasejs/12.6.0/firebase-auth.js';
import { firebaseConfig, supabaseConfig } from './config.js';

// A separate app instance, so an admin signed in to the panel isn't affected.
const auth = getAuth(initializeApp(firebaseConfig, 'delete-account'));
const $ = (id) => document.getElementById(id);

$('form').addEventListener('submit', async (e) => {
  e.preventDefault();
  const say = (t) => { $('msg').textContent = t; };
  $('go').disabled = true;
  say('Deleting…');
  try {
    await setPersistence(auth, inMemoryPersistence);
    const { user } = await signInWithEmailAndPassword(auth, $('email').value.trim(), $('password').value);
    const res = await fetch(`${supabaseConfig.url}/functions/v1/push`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${await user.getIdToken()}`,
        apikey: supabaseConfig.anonKey,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ action: 'deleteAccount' }),
    });
    const body = await res.json().catch(() => ({}));
    await signOut(auth);
    if (!res.ok) throw new Error(body.userMessage || 'Your account could not be deleted right now. Please try again later.');
    $('form').replaceChildren(Object.assign(document.createElement('p'), { textContent: 'Your account has been deleted.' }));
  } catch (err) {
    say(err.code?.startsWith('auth/') ? 'Email or password is incorrect.' : err.message);
    $('go').disabled = false;
  }
});
