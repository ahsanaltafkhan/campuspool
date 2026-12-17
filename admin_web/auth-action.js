// Handles Firebase Auth email links (verify email, reset password, recover email).
// Firebase points its email links here (Authentication → Templates → action URL),
// because links sent from the Android app carry no usable web API key.
import { initializeApp } from 'https://www.gstatic.com/firebasejs/12.6.0/firebase-app.js';
import {
  getAuth, applyActionCode, checkActionCode, verifyPasswordResetCode, confirmPasswordReset,
} from 'https://www.gstatic.com/firebasejs/12.6.0/firebase-auth.js';
import { firebaseConfig } from './config.js';

const auth = getAuth(initializeApp(firebaseConfig));
const root = document.getElementById('root');
const params = new URLSearchParams(location.search);
const mode = params.get('mode');
const code = params.get('oobCode');

const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const show = (title, msg, cls = '') => { root.innerHTML = `<h1>${esc(title)}</h1><p class="${cls}">${esc(msg)}</p>`; };
const friendly = (e) => ({
  'auth/expired-action-code': 'This link has expired. Open CampusPool and tap “Resend email”.',
  'auth/invalid-action-code': 'This link was already used or is invalid. Open CampusPool and tap “Resend email”.',
  'auth/user-disabled': 'This account has been disabled.',
  'auth/weak-password': 'Please choose a stronger password (at least 8 characters).',
}[e?.code] || 'Something went wrong. Please try again from the app.');

async function verifyEmail() {
  await applyActionCode(auth, code);
  show('Email verified ✓', 'You can go back to the CampusPool app now and tap “I’ve verified”.', 'ok');
}

async function recoverEmail() {
  const info = await checkActionCode(auth, code);
  await applyActionCode(auth, code);
  show('Email restored', `Your sign-in email was changed back to ${info.data.email}. Consider resetting your password.`, 'ok');
}

async function resetPassword() {
  const email = await verifyPasswordResetCode(auth, code);
  root.innerHTML = `<h1>Reset password</h1><p>For ${esc(email)}</p>
    <form id="f"><input id="p1" type="password" placeholder="New password" minlength="8" required autocomplete="new-password">
    <input id="p2" type="password" placeholder="Repeat new password" minlength="8" required autocomplete="new-password">
    <button type="submit">Save password</button><p id="m" class="err"></p></form>`;
  document.getElementById('f').addEventListener('submit', async (ev) => {
    ev.preventDefault();
    const p1 = document.getElementById('p1').value;
    const m = document.getElementById('m');
    if (p1 !== document.getElementById('p2').value) { m.textContent = 'Passwords do not match.'; return; }
    try {
      await confirmPasswordReset(auth, code, p1);
      show('Password changed ✓', 'Sign in to CampusPool with your new password.', 'ok');
    } catch (e) { m.textContent = friendly(e); }
  });
}

(async () => {
  try {
    if (!code) return show('Link incomplete', 'This link is missing its code. Open the link from the email again, or resend it from the app.', 'err');
    if (mode === 'verifyEmail') return await verifyEmail();
    if (mode === 'resetPassword') return await resetPassword();
    if (mode === 'recoverEmail') return await recoverEmail();
    show('Unknown link', 'This link type is not supported.', 'err');
  } catch (e) {
    show('Could not complete', friendly(e), 'err');
  }
})();
