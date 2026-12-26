// Apple's App Store Connect API, for the scripts beside this one. The key is the one kit/bin/testflight takes: ASC_KEY_ID,
// ASC_ISSUER_ID, and ASC_KEY_P8 (what's in the .p8 file) or ASC_KEY_PATH (where it is).
import { readFileSync } from 'node:fs';
import { createPrivateKey, sign } from 'node:crypto';

const API = 'https://api.appstoreconnect.apple.com';

// Apple's token: a JWT signed with the key (ES256), good for 20 minutes.
export function token({ keyId, issuer, p8, now = Date.now() }) {
  const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
  const head = b64({ alg: 'ES256', kid: keyId, typ: 'JWT' });
  const t = Math.floor(now / 1000);
  const body = b64({ iss: issuer, iat: t, exp: t + 1200, aud: 'appstoreconnect-v1' });
  const sig = sign('sha256', Buffer.from(`${head}.${body}`), { key: createPrivateKey(p8), dsaEncoding: 'ieee-p1363' });
  return `${head}.${body}.${sig.toString('base64url')}`;
}

function key() {
  const { ASC_KEY_ID: keyId, ASC_ISSUER_ID: issuer, ASC_KEY_P8, ASC_KEY_PATH } = process.env;
  const p8 = ASC_KEY_P8 || (ASC_KEY_PATH ? readFileSync(ASC_KEY_PATH, 'utf8') : '');
  const missing = [!keyId && 'ASC_KEY_ID', !issuer && 'ASC_ISSUER_ID', !p8 && 'ASC_KEY_PATH or ASC_KEY_P8'].filter(Boolean);
  if (missing.length) { console.error(`not set: ${missing.join(', ')}`); process.exit(2); }
  return { keyId, issuer, p8 };
}

let jwt = null;
let jwtAt = 0;
// A read Apple fumbles (too many at once, or an error of its own) is asked again, this long after. A write never is. An answer it
// refuses comes back as an error carrying Apple's status, so the caller can tell a refusal from a bad moment.
export const askAgain = { afterMs: 5000 };
export async function api(method, url, body, tries = method === 'GET' ? 3 : 1) {
  if (!jwt || Date.now() - jwtAt > 15 * 60 * 1000) { jwt = token(key()); jwtAt = Date.now(); }
  const res = await fetch(url.startsWith('http') ? url : API + url, {
    method,
    headers: { Authorization: `Bearer ${jwt}`, ...(body ? { 'Content-Type': 'application/json' } : {}) },
    body: body ? JSON.stringify(body) : undefined,
  }).catch((e) => { if (tries > 1) return { status: 503 }; throw e; });
  if (tries > 1 && (res.status === 429 || res.status >= 500)) {
    await new Promise((r) => setTimeout(r, askAgain.afterMs));
    return api(method, url, body, tries - 1);
  }
  if (res.status === 204) return null;
  const text = await res.text();
  let json = null;
  try { json = text ? JSON.parse(text) : null; } catch { if (res.ok) throw new Error(`${method} ${url} → ${res.status}, not JSON`); }
  if (!res.ok) {
    const why = (json && json.errors || []).map((e) => `${e.title}: ${e.detail}${e.source && e.source.pointer ? ` [${e.source.pointer}]` : ''}`).join('; ') || text.slice(0, 300);
    throw Object.assign(new Error(`${method} ${url} → ${res.status} ${why}`), { status: res.status });
  }
  return json;
}
export const get = (url) => api('GET', url);
export async function getAll(url) {
  const out = [];
  for (let next = url; next;) { const page = await get(next); out.push(...page.data); next = page.links && page.links.next; }
  return out;
}
