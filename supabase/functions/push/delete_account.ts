// Permanent account deletion. The app and the public web page
// (admin_web/delete-account.html) both call this through the push function.
//
// Runs with the service account because the owner may not delete their own
// verification requests or ID photos under the security rules. Safe to run
// again after a failure: the sign-in account is removed last.
//
// Deps are injected so rules_test/delete_account.test.mjs can run this exact
// code against the Firestore emulator.

export interface Deps {
  /** …/v1/projects/{p}/databases/(default)/documents */
  fs: string;
  token: () => Promise<string>;
  /** Remove every verification photo of the user. */
  deleteFiles: (uid: string) => Promise<void>;
  /** Remove live location (best effort). */
  deleteLive: (uid: string) => Promise<void>;
  /** Remove the Firebase sign-in account. */
  deleteAuth: (uid: string) => Promise<void>;
  now?: () => number;
}

// deno-lint-ignore no-explicit-any
type Doc = { name: string; fields: any };

export class DeleteBlocked extends Error {}

const GONE = "Deleted user";

export async function deleteAccount(uid: string, d: Deps) {
  const root = d.fs.slice(d.fs.indexOf("projects/"));
  const now = (d.now ?? Date.now)();

  async function call(url: string, init: RequestInit = {}) {
    const r = await fetch(url, {
      ...init,
      headers: { Authorization: `Bearer ${await d.token()}`, "Content-Type": "application/json" },
    });
    if (r.status === 404) return null;
    if (!r.ok) throw new Error(`firestore ${r.status}: ${(await r.text()).slice(0, 200)}`);
    return await r.json();
  }
  /** Every document matching field == value (pages of 300). */
  async function where(collectionId: string, field: string, value: string, all = false): Promise<Doc[]> {
    const out: Doc[] = [];
    for (let offset = 0;; offset += 300) {
      const rows = await call(`${d.fs}:runQuery`, {
        method: "POST",
        body: JSON.stringify({
          structuredQuery: {
            from: [{ collectionId, allDescendants: all }],
            where: { fieldFilter: { field: { fieldPath: field }, op: "EQUAL", value: { stringValue: value } } },
            // The bookings collection group is indexed as riderId + createdAt.
            ...(all ? { orderBy: [{ field: { fieldPath: "createdAt" }, direction: "DESCENDING" }] } : {}),
            offset,
            limit: 300,
          },
        }),
      }) ?? [];
      const docs = rows.filter((x: { document?: Doc }) => x.document).map((x: { document: Doc }) => x.document);
      out.push(...docs);
      if (docs.length < 300) return out;
    }
  }
  async function list(path: string): Promise<Doc[]> {
    const out: Doc[] = [];
    let page = "";
    do {
      const j = await call(`${d.fs}/${path}?pageSize=300${page ? `&pageToken=${page}` : ""}`);
      out.push(...(j?.documents ?? []));
      page = j?.nextPageToken ?? "";
    } while (page);
    return out;
  }
  const rel = (name: string) => name.slice(name.indexOf("/documents/") + "/documents/".length);
  const str = (v: string) => ({ stringValue: v });

  // deno-lint-ignore no-explicit-any
  const writes: any[] = [];
  const del = (path: string) => writes.push({ delete: `${root}/${path}` });
  // deno-lint-ignore no-explicit-any
  const patch = (path: string, fields: any) =>
    writes.push({
      update: { name: `${root}/${path}`, fields },
      updateMask: { fieldPaths: Object.keys(fields) },
      currentDocument: { exists: true },
    });
  async function flush() {
    while (writes.length) {
      await call(`${d.fs}:commit`, { method: "POST", body: JSON.stringify({ writes: writes.splice(0, 300) }) });
    }
  }

  // 1. Nobody may vanish in the middle of a ride or leave people waiting.
  const drove = await where("rides", "driverId", uid);
  const recent = (ts?: string) => !!ts && new Date(ts).getTime() > now - 12 * 3600e3;
  for (const r of drove) {
    const s = r.fields.status?.stringValue;
    if ((s === "open" || s === "active") && recent(r.fields.departureAt?.timestampValue)) {
      throw new DeleteBlocked("Cancel or complete your upcoming rides first, then delete your account.");
    }
  }
  const booked = await where("bookings", "riderId", uid, true);
  for (const b of booked) {
    const s = b.fields.status?.stringValue;
    if (["requested", "accepted", "boarded"].includes(s) && recent(b.fields.departureAt?.timestampValue)) {
      const ride = await call(`${d.fs}/${rel(b.name).split("/bookings/")[0]}`);
      if (["open", "active"].includes(ride?.fields?.status?.stringValue)) {
        throw new DeleteBlocked("Cancel your upcoming bookings first, then delete your account.");
      }
    }
  }

  // 2. ID photos first: the most sensitive data goes before anything else.
  await d.deleteFiles(uid);

  // 3. Shared records stay for the other people on them, without this person.
  const mineIn = async (booking: string) => {
    for (const m of await list(`${booking}/messages`)) {
      if (m.fields.fromUid?.stringValue === uid) del(rel(m.name));
    }
  };
  for (const b of booked) {
    const p = rel(b.name);
    patch(p, { riderName: str(GONE), pickup: { nullValue: null }, riderBadges: { arrayValue: {} } });
    del(`${p}/secret/pin`);
    await mineIn(p);
  }
  for (const r of drove) {
    const p = rel(r.name);
    const v = r.fields.vehicle?.mapValue?.fields ?? {};
    patch(p, {
      driverName: str(GONE),
      driverBadges: { arrayValue: {} },
      notes: { nullValue: null },
      vehicle: { mapValue: { fields: { ...v, plate: str("") } } },
      // Long-forgotten rides that were never closed.
      ...(["open", "active"].includes(r.fields.status?.stringValue) ? { status: str("cancelled") } : {}),
    });
    for (const b of await list(`${p}/bookings`)) await mineIn(rel(b.name));
  }
  for (const r of await where("ratings", "toUid", uid)) del(rel(r.name));
  for (const r of await where("ratings", "fromUid", uid)) patch(rel(r.name), { comment: { nullValue: null } });

  // 4. Everything that is only theirs. Safety reports (`incidents`) are kept,
  //    as the privacy policy explains.
  for (const c of ["alerts", "verificationRequests"]) {
    for (const x of await where(c, "uid", uid)) del(rel(x.name));
  }
  for (const c of ["private", "inbox", "blocks"]) {
    for (const x of await list(`users/${uid}/${c}`)) del(rel(x.name));
  }
  del(`users/${uid}`);
  await flush();

  await d.deleteLive(uid).catch((e) => console.warn("live", e));
  await d.deleteAuth(uid);
  return { deleted: true };
}
