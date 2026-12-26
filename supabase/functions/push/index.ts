// CampusPool push relay — Supabase Edge Function (free tier).
//
// Firebase's free Spark plan has no Cloud Functions, so this tiny function
// sends real push notifications (FCM HTTP v1) on the app's behalf:
//
//   POST { action: "notify", toUid, inboxId }
//     Pushes an in-app inbox message that the CALLER just wrote to another
//     user's inbox (users/{toUid}/inbox/{inboxId}). Verified: the inbox doc's
//     fromUid must equal the caller, be < 5 min old and not pushed before.
//
//   POST { action: "ridePosted", rideId }
//     Called by the driver after posting a ride. Matches it against everyone's
//     saved ride alerts (collection `alerts`) and notifies matching users.
//   POST { action: "ridesPosted", rideIds }
//     Same, for all dates of a repeating ride: at most one push per person.
//
//   POST { action: "deleteAccount" }
//     Permanently deletes the caller's account and data (delete_account.ts).
//     Needs a sign-in less than 10 minutes old.
//
// Auth: `Authorization: Bearer <Firebase ID token>` (verified against Google's
// public keys). Secrets: FIREBASE_SERVICE_ACCOUNT (service-account JSON).
// Deploy: supabase functions deploy push --no-verify-jwt --use-api
import { createRemoteJWKSet, importPKCS8, jwtVerify, SignJWT } from "npm:jose@5.9.6";
import { deleteAccount, DeleteBlocked } from "./delete_account.ts";

const sa = JSON.parse(Deno.env.get("FIREBASE_SERVICE_ACCOUNT") ?? "{}");
const PROJECT: string = sa.project_id ?? "campuspool-5820";
const FS = `https://firestore.googleapis.com/v1/projects/${PROJECT}/databases/(default)/documents`;
const JWKS = createRemoteJWKSet(new URL(
  "https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com",
));
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, content-type, apikey, x-client-info",
};

// ------------------------------------------------------------ google auth
let cached: { token: string; exp: number } | null = null;
async function accessToken(): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cached && cached.exp - 60 > now) return cached.token;
  const key = await importPKCS8(sa.private_key, "RS256");
  const assertion = await new SignJWT({
    scope: [
      "firebase.messaging",
      "datastore",
      "identitytoolkit",
      "firebase.database",
      "userinfo.email",
    ].map((s) => `https://www.googleapis.com/auth/${s}`).join(" "),
  })
    .setProtectedHeader({ alg: "RS256", typ: "JWT" })
    .setIssuer(sa.client_email).setAudience("https://oauth2.googleapis.com/token")
    .setIssuedAt(now).setExpirationTime(now + 3600).sign(key);
  const r = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion }),
  });
  const j = await r.json();
  if (!r.ok) throw new Error("oauth " + JSON.stringify(j));
  cached = { token: j.access_token, exp: now + (j.expires_in ?? 3600) };
  return cached.token;
}

async function caller(req: Request): Promise<{ uid: string; authTime: number; verified: boolean }> {
  const h = req.headers.get("authorization") ?? "";
  const jwt = h.replace(/^Bearer\s+/i, "");
  const { payload } = await jwtVerify(jwt, JWKS, {
    issuer: `https://securetoken.google.com/${PROJECT}`,
    audience: PROJECT,
  });
  return {
    uid: payload.sub as string,
    authTime: Number(payload.auth_time ?? 0),
    verified: payload.email_verified === true,
  };
}

// ------------------------------------------------------- firestore (REST)
type Json = Record<string, unknown>;
// deno-lint-ignore no-explicit-any
function decode(v: any): unknown {
  if (v == null) return null;
  if ("stringValue" in v) return v.stringValue;
  if ("integerValue" in v) return Number(v.integerValue);
  if ("doubleValue" in v) return v.doubleValue;
  if ("booleanValue" in v) return v.booleanValue;
  if ("timestampValue" in v) return new Date(v.timestampValue);
  if ("nullValue" in v) return null;
  if ("arrayValue" in v) return (v.arrayValue.values ?? []).map(decode);
  if ("mapValue" in v) return fields(v.mapValue.fields ?? {});
  return null;
}
// deno-lint-ignore no-explicit-any
function fields(f: any): Json {
  const o: Json = {};
  for (const k of Object.keys(f ?? {})) o[k] = decode(f[k]);
  return o;
}
function encode(v: unknown): Json {
  if (v === null || v === undefined) return { nullValue: null };
  if (typeof v === "string") return { stringValue: v };
  if (typeof v === "boolean") return { booleanValue: v };
  if (typeof v === "number") return Number.isInteger(v) ? { integerValue: String(v) } : { doubleValue: v };
  if (v instanceof Date) return { timestampValue: v.toISOString() };
  return { stringValue: String(v) };
}
async function getDoc(path: string): Promise<Json | null> {
  const r = await fetch(`${FS}/${path}`, { headers: { Authorization: `Bearer ${await accessToken()}` } });
  if (r.status === 404) return null;
  if (!r.ok) throw new Error(`get ${path}: ${r.status}`);
  const j = await r.json();
  return { ...fields(j.fields), _id: j.name.split("/").pop() };
}
async function patchDoc(path: string, data: Json) {
  const mask = Object.keys(data).map((k) => `updateMask.fieldPaths=${encodeURIComponent(k)}`).join("&");
  const body = { fields: Object.fromEntries(Object.entries(data).map(([k, v]) => [k, encode(v)])) };
  const r = await fetch(`${FS}/${path}?${mask}`, {
    method: "PATCH",
    headers: { Authorization: `Bearer ${await accessToken()}`, "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  if (!r.ok) throw new Error(`patch ${path}: ${r.status} ${await r.text()}`);
}
async function addDoc(collectionPath: string, data: Json): Promise<string> {
  const body = { fields: Object.fromEntries(Object.entries(data).map(([k, v]) => [k, encode(v)])) };
  const r = await fetch(`${FS}/${collectionPath}`, {
    method: "POST",
    headers: { Authorization: `Bearer ${await accessToken()}`, "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  if (!r.ok) throw new Error(`add ${collectionPath}: ${r.status}`);
  return (await r.json()).name.split("/").pop();
}
async function activeAlerts(): Promise<Json[]> {
  const r = await fetch(`${FS}:runQuery`, {
    method: "POST",
    headers: { Authorization: `Bearer ${await accessToken()}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      structuredQuery: {
        from: [{ collectionId: "alerts" }],
        where: { fieldFilter: { field: { fieldPath: "active" }, op: "EQUAL", value: { booleanValue: true } } },
        limit: 500,
      },
    }),
  });
  if (!r.ok) throw new Error(`alerts query: ${r.status}`);
  const rows = await r.json();
  // deno-lint-ignore no-explicit-any
  return rows.filter((x: any) => x.document).map((x: any) => ({
    ...fields(x.document.fields),
    _id: x.document.name.split("/").pop(),
  }));
}

// ------------------------------------------------------------------- push
async function pushTo(uid: string, title: string, body: string, data: Record<string, string>) {
  const priv = await getDoc(`users/${uid}/private/details`);
  const fids = ((priv?.fcmTokens as string[]) ?? []).filter((t) => typeof t === "string" && t.length > 0);
  let sent = 0;
  const stale: string[] = [];
  for (const fid of fids.slice(-5)) {
    const r = await fetch(`https://fcm.googleapis.com/v1/projects/${PROJECT}/messages:send`, {
      method: "POST",
      headers: { Authorization: `Bearer ${await accessToken()}`, "Content-Type": "application/json; UTF-8" },
      body: JSON.stringify({
        message: {
          // Classic registration tokens are long; Firebase Installation IDs are 22 chars.
          ...(fid.length > 64 ? { token: fid } : { fid }),
          notification: { title, body },
          data,
          android: { priority: "HIGH", notification: { channel_id: "campuspool_rides", sound: "default" } },
        },
      }),
    });
    if (r.ok) sent++;
    else {
      const t = await r.text();
      console.warn("fcm", r.status, t.slice(0, 200));
      if (r.status === 404 || t.includes("UNREGISTERED")) stale.push(fid);
    }
  }
  if (stale.length) {
    // Drop dead tokens so the list stays short.
    const keep = fids.filter((t) => !stale.includes(t));
    await fetch(`${FS}/users/${uid}/private/details?updateMask.fieldPaths=fcmTokens`, {
      method: "PATCH",
      headers: { Authorization: `Bearer ${await accessToken()}`, "Content-Type": "application/json" },
      body: JSON.stringify({ fields: { fcmTokens: { arrayValue: { values: keep.map((t) => ({ stringValue: t })) } } } }),
    }).catch(() => {});
  }
  return sent;
}

// ------------------------------------------------------------ alert match
function meters(aLat: number, aLng: number, bLat: number, bLng: number) {
  const R = 6371000, toR = Math.PI / 180;
  const dLat = (bLat - aLat) * toR, dLng = (bLng - aLng) * toR;
  const s = Math.sin(dLat / 2) ** 2 + Math.cos(aLat * toR) * Math.cos(bLat * toR) * Math.sin(dLng / 2) ** 2;
  return 2 * R * Math.asin(Math.sqrt(s));
}
// deno-lint-ignore no-explicit-any
function matches(alert: any, ride: any): boolean {
  const o = ride.origin ?? {}, d = ride.destination ?? {};
  if (alert.fromLat != null &&
      meters(alert.fromLat, alert.fromLng, o.lat, o.lng) > (alert.fromRadiusKm ?? 3) * 1000) return false;
  if (alert.toLat != null &&
      meters(alert.toLat, alert.toLng, d.lat, d.lng) > (alert.toRadiusKm ?? 3) * 1000) return false;
  if (alert.womenOnly === true && ride.womenOnly !== true) return false;
  // Pakistan is UTC+5 all year.
  const local = new Date((ride.departureAt as Date).getTime() + 5 * 3600 * 1000);
  const weekday = ((local.getUTCDay() + 6) % 7) + 1; // 1 = Monday … 7 = Sunday
  const days = (alert.days as number[]) ?? [];
  if (days.length && !days.includes(weekday)) return false;
  const minutes = local.getUTCHours() * 60 + local.getUTCMinutes();
  if (alert.afterMinutes != null && minutes < alert.afterMinutes) return false;
  if (alert.beforeMinutes != null && minutes > alert.beforeMinutes) return false;
  return true;
}

// --------------------------------------------------------------- handlers
async function notify(uid: string, body: Json) {
  const toUid = String(body.toUid ?? ""), inboxId = String(body.inboxId ?? "");
  if (!/^[\w-]{1,128}$/.test(toUid) || !/^[\w-]{1,128}$/.test(inboxId)) throw new Error("bad ids");
  const path = `users/${toUid}/inbox/${inboxId}`;
  const msg = await getDoc(path);
  if (!msg) return { sent: 0, reason: "missing" };
  if (msg.fromUid !== uid) throw new Error("not your message");
  if (msg.pushed === true) return { sent: 0, reason: "already pushed" };
  const created = msg.createdAt as Date | null;
  if (!created || Date.now() - created.getTime() > 5 * 60 * 1000) return { sent: 0, reason: "stale" };
  await patchDoc(path, { pushed: true });
  const sent = await pushTo(toUid, String(msg.title ?? "CampusPool"), String(msg.body ?? ""), {
    rideId: String(msg.rideId ?? ""),
    kind: String(msg.kind ?? ""),
  });
  return { sent };
}

async function ridesPosted(uid: string, ids: unknown[]) {
  const rideIds = ids.map(String).slice(0, 20);
  if (!rideIds.length || rideIds.some((id) => !/^[\w-]{1,128}$/.test(id))) throw new Error("bad ride id");
  const rides: Json[] = [];
  for (const id of rideIds) {
    const ride = await getDoc(`rides/${id}`);
    if (!ride) throw new Error("no ride");
    if (ride.driverId !== uid) throw new Error("not your ride");
    if (ride.alertsProcessed === true) continue;
    await patchDoc(`rides/${id}`, { alertsProcessed: true });
    rides.push(ride);
  }
  if (!rides.length) return { matched: 0, reason: "done" };
  const alerts = await activeAlerts();
  let matched = 0;
  const notified = new Set<string>();
  for (const a of alerts) {
    const owner = String(a.uid ?? "");
    if (!owner || owner === uid || notified.has(owner)) continue;
    // deno-lint-ignore no-explicit-any
    const hits = rides.filter((x) => matches(a, x)) as any[];
    if (!hits.length) continue;
    const r = hits[0], rideId = String(r._id);
    // Never about someone they blocked.
    if (await getDoc(`users/${owner}/blocks/${uid}`)) continue;
    if (r.myInstituteOnly === true) {
      const u = await getDoc(`users/${owner}`);
      if (u?.instituteId !== r.driverInstituteId) continue;
    }
    notified.add(owner);
    matched++;
    const title = "🔔 A ride matches your alert";
    const text = `${r.origin?.label ?? "Pickup"} → ${r.destination?.label ?? "Campus"} · ` +
      new Date((r.departureAt as Date).getTime() + 5 * 3600 * 1000).toISOString().slice(11, 16) +
      ` · ${r.seatsAvailable} seat(s)` + (hits.length > 1 ? ` · and ${hits.length - 1} more day(s)` : "");
    await addDoc(`users/${owner}/inbox`, {
      fromUid: uid, title, body: text, rideId, kind: "alert", read: false, pushed: true, createdAt: new Date(),
    });
    await pushTo(owner, title, text, { rideId, kind: "alert" });
  }
  return { matched };
}

async function removeAccount(uid: string) {
  const bearer = async () => ({ Authorization: `Bearer ${await accessToken()}` });
  // Provided to every Supabase Edge Function automatically.
  const supa = Deno.env.get("SUPABASE_URL")!, key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const storage = (path: string, method: string, body: unknown) =>
    fetch(`${supa}/storage/v1/object/${path}`, {
      method,
      headers: { Authorization: `Bearer ${key}`, apikey: key, "Content-Type": "application/json" },
      body: JSON.stringify(body),
    });
  const list = async (prefix: string) => {
    const r = await storage("list/verification-docs", "POST", { prefix, limit: 1000 });
    if (!r.ok) throw new Error(`storage list ${r.status}`);
    return (await r.json()) as { name: string }[];
  };
  return await deleteAccount(uid, {
    fs: FS,
    token: accessToken,
    deleteFiles: async (u) => {
      const paths: string[] = [];
      for (const layer of await list(u)) {
        for (const f of await list(`${u}/${layer.name}`)) paths.push(`${u}/${layer.name}/${f.name}`);
      }
      if (!paths.length) return;
      const r = await storage("verification-docs", "DELETE", { prefixes: paths });
      if (!r.ok) throw new Error(`storage delete ${r.status}`);
    },
    deleteLive: async (u) => {
      const r = await fetch(
        `https://${PROJECT}-default-rtdb.asia-southeast1.firebasedatabase.app/liveRides/${u}.json`,
        { method: "DELETE", headers: await bearer() },
      );
      if (!r.ok) throw new Error(`rtdb ${r.status}`);
    },
    deleteAuth: async (u) => {
      const r = await fetch(`https://identitytoolkit.googleapis.com/v1/projects/${PROJECT}/accounts:delete`, {
        method: "POST",
        headers: { ...(await bearer()), "Content-Type": "application/json" },
        body: JSON.stringify({ localId: u }),
      });
      if (!r.ok) throw new Error(`auth delete ${r.status}`);
    },
  });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    if (req.method !== "POST") return Response.json({ error: "POST only" }, { status: 405, headers: cors });
    const { uid, authTime, verified } = await caller(req);
    const body = await req.json() as Json;
    if (body.action === "deleteAccount") {
      if (Date.now() / 1000 - authTime > 600) throw new DeleteBlocked("Please sign in again to confirm.");
      return Response.json(await removeAccount(uid), { headers: cors });
    }
    if (!verified) throw new Error("email not verified");
    const result = body.action === "notify"
      ? await notify(uid, body)
      : body.action === "ridePosted"
      ? await ridesPosted(uid, [body.rideId])
      : body.action === "ridesPosted"
      ? await ridesPosted(uid, (body.rideIds as unknown[]) ?? [])
      : (() => { throw new Error("unknown action"); })();
    return Response.json(result, { headers: cors });
  } catch (e) {
    if (e instanceof DeleteBlocked) {
      return Response.json({ error: e.message, userMessage: e.message }, { status: 409, headers: cors });
    }
    console.error(e);
    return Response.json({ error: String((e as Error).message ?? e) }, { status: 400, headers: cors });
  }
});
