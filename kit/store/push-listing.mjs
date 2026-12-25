// An app's App Store listing: sends apps/<app>/store/listing.json and its screenshots to App Store Connect, through
// Apple's API with the team's key.
//
//   node kit/store/push-listing.mjs voting                       read only: says what it would change
//   node kit/store/push-listing.mjs voting --write               makes those changes
//   node kit/store/push-listing.mjs voting --write --build 261223.1830
//                                                                also puts that TestFlight build on the version
//                                                                (--wait: give Apple time to process it first)
//
// The key is the one kit/bin/testflight takes: ASC_KEY_ID, ASC_ISSUER_ID, and ASC_KEY_P8 (what's in the .p8 file) or
// ASC_KEY_PATH (where it is). It needs the App Manager role or above.
//
// Every step reads first and writes only what differs, so a second run changes nothing (except an age-rating answer Apple
// doesn't read back, UNREAD below, sent again with the same value). It NEVER submits an app for review: that press is
// Kevin's, in App Store Connect, because it publishes the app. What Apple's API can't set, the App Privacy answers, is
// typed in once by hand (listing.json `privacy`).
//
// It comes from Festival Navigator's native/store/push-listing.mjs, which has run against the real App Store Connect.
import path from 'node:path';
import { createHash, createPrivateKey, sign } from 'node:crypto';
import { existsSync, readFileSync, statSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const args = process.argv.slice(2);
const APP = args[0] || '';
const STORE = path.join(ROOT, 'apps', APP, 'store');
if (!/^[a-z0-9-]+$/.test(APP) || !existsSync(path.join(STORE, 'listing.json'))) {
  console.error('push-listing: which app? node kit/store/push-listing.mjs <app>, one with apps/<app>/store/listing.json');
  process.exit(2);
}
const L = JSON.parse(readFileSync(path.join(STORE, 'listing.json'), 'utf8'));
const WRITE = args.includes('--write');
const BUILD = args.includes('--build') ? args[args.indexOf('--build') + 1] : null;
const SHOTS_DIR = path.resolve(args.includes('--shots') ? args[args.indexOf('--shots') + 1] : path.join(STORE, 'screenshots'));
const API = 'https://api.appstoreconnect.apple.com';
// Versions Apple still lets us edit; anything else is live or in review.
// Age rating: the overrides, the kids band, the developer's age-rating page
// and Korea's GRAC number are settings, not questions about the content; the
// retired ones Apple still reads out but no longer asks. The GRAC number is
// for an app that holds an official rating from Korea's game rating board, to
// override Apple's Korean rating; this one holds none, so it stays empty and
// is never sent.
export const NOT_A_QUESTION = /override|kidsAgeBand|koreaAgeRating|developerAgeRatingInfoUrl|gracRatingClassificationNumber/i;
const RETIRED = new Set(['seventeenPlus', 'gamblingAndContests']);
// Questions Apple requires on a change but may not read back (socialMedia,
// asked since September 2026: run 50691931968 got a 409 for leaving it out
// of a PATCH). listing.json's answer to one of these is sent even when the
// read doesn't show the question.
const UNREAD = new Set(['socialMedia', 'socialMediaAgeRestricted']);
// Follow-up questions that only apply after a yes to another: with that
// answered no, a blank follow-up is not a question for anyone.
export const FOLLOW_UP = { socialMediaAgeRestricted: 'socialMedia' };
// The question a refused change says Apple requires (a 409 naming it), or null.
export const requiredIn = (message) => (/ 409 .*required attribute.*'([A-Za-z]+)'/.exec(message) || [])[1] || null;
// What App Store Connect still needs that this script won't answer for a
// person: said at the end, and the run ends red.
const unanswered = [];
// What a person types in App Store Connect that this run found missing: said
// at the end, not a failure.
const stillYours = [];
const CONTACT = [['contactFirstName', 'first name'], ['contactLastName', 'last name'], ['contactPhone', 'phone'], ['contactEmail', 'email']];
const EDITABLE = new Set(['PREPARE_FOR_SUBMISSION', 'DEVELOPER_REJECTED', 'REJECTED', 'METADATA_REJECTED', 'INVALID_BINARY']);
// Versions Apple is done with: out, replaced or pulled. Any other state that
// isn't EDITABLE is one Apple holds (waiting for or in review, approved and
// waiting to go out), and while one is held Apple refuses a new version.
const DONE_WITH = new Set(['READY_FOR_SALE', 'READY_FOR_DISTRIBUTION', 'REPLACED_WITH_NEW_VERSION', 'DEVELOPER_REMOVED_FROM_SALE', 'REMOVED_FROM_SALE']);

// ---- the key and Apple's token (ES256 JWT, 20 minutes) -------------------
export function token({ keyId, issuer, p8, now = Date.now() }) {
  const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
  const head = b64({ alg: 'ES256', kid: keyId, typ: 'JWT' });
  const t = Math.floor(now / 1000);
  const body = b64({ iss: issuer, iat: t, exp: t + 1200, aud: 'appstoreconnect-v1' });
  const sig = sign('sha256', Buffer.from(`${head}.${body}`), { key: createPrivateKey(p8), dsaEncoding: 'ieee-p1363' });
  return `${head}.${body}.${sig.toString('base64url')}`;
}

function key() {
  const keyId = process.env.ASC_KEY_ID;
  const issuer = process.env.ASC_ISSUER_ID;
  let p8 = process.env.ASC_KEY_P8 || '';
  if (!p8 && process.env.ASC_KEY_PATH) p8 = readFileSync(process.env.ASC_KEY_PATH, 'utf8');
  const missing = [!keyId && 'ASC_KEY_ID', !issuer && 'ASC_ISSUER_ID', !p8 && 'ASC_KEY_PATH or ASC_KEY_P8'].filter(Boolean);
  if (missing.length) { console.error(`push-listing: not set: ${missing.join(', ')}`); process.exit(2); }
  return { keyId, issuer, p8 };
}

let jwt = null;
let jwtAt = 0;
async function api(method, url, body) {
  if (!jwt || Date.now() - jwtAt > 15 * 60 * 1000) { jwt = token(key()); jwtAt = Date.now(); }
  const res = await fetch(url.startsWith('http') ? url : API + url, {
    method,
    headers: { Authorization: `Bearer ${jwt}`, ...(body ? { 'Content-Type': 'application/json' } : {}) },
    body: body ? JSON.stringify(body) : undefined,
  });
  if (res.status === 204) return null;
  const text = await res.text();
  let json = null;
  try { json = text ? JSON.parse(text) : null; } catch { if (res.ok) throw new Error(`${method} ${url} → ${res.status}, not JSON`); }
  if (!res.ok) {
    const why = (json && json.errors || []).map((e) => `${e.title}: ${e.detail}${e.source && e.source.pointer ? ` [${e.source.pointer}]` : ''}`).join('; ') || text.slice(0, 300);
    throw new Error(`${method} ${url} → ${res.status} ${why}`);
  }
  return json;
}
const get = (url) => api('GET', url);
async function getAll(url) {
  const out = [];
  for (let next = url; next;) { const page = await get(next); out.push(...page.data); next = page.links && page.links.next; }
  return out;
}

// ---- reporting: one line per change, made or proposed ---------------------
const changes = [];
async function change(what, run) {
  changes.push(what);
  console.log(`${WRITE ? 'set' : 'would set'}: ${what}`);
  if (WRITE) return run();
  return null;
}
// The attributes of `want` that differ from `have` (strings compared as given).
const differing = (have, want) => Object.fromEntries(Object.entries(want).filter(([k, v]) => v !== undefined && (have || {})[k] !== v));

// The version a build of this app carries: its own project.yml's, else the one all of them start from.
function marketingVersion() {
  for (const f of [`apps/${APP}/project.yml`, 'kit/app.yml']) {
    const m = /^\s*MARKETING_VERSION:\s*"?([\d.]+)"?/m.exec(readFileSync(path.join(ROOT, f), 'utf8'));
    if (m) return m[1];
  }
  throw new Error('no MARKETING_VERSION in kit/app.yml');
}

// ---- the steps ------------------------------------------------------------
export async function main() {
  // Each run says only what it found (the tests run main() more than once).
  unanswered.length = 0; stillYours.length = 0; changes.length = 0;
  const apps = await get(`/v1/apps?filter[bundleId]=${encodeURIComponent(L.bundleId)}`);
  const app = apps.data.find((a) => a.attributes.bundleId === L.bundleId);
  if (!app) throw new Error(`no app with bundle ${L.bundleId} in App Store Connect`);
  console.log(`app: ${app.attributes.name} (${app.id})`);

  // The app record: content rights.
  const rights = differing(app.attributes, { contentRightsDeclaration: L.contentRightsDeclaration });
  if (Object.keys(rights).length) await change(`content rights: ${L.contentRightsDeclaration}`, () => api('PATCH', `/v1/apps/${app.id}`, { data: { type: 'apps', id: app.id, attributes: rights } }));

  // The version first, because it decides what Apple lets this run change.
  // An editable one (preparing, or sent back) takes the listing. One Apple
  // holds (waiting for or in review, approved and waiting to go out) locks
  // the listing and refuses a new version: the run leaves the listing alone,
  // does the app-wide steps and ends green, since the build it uploaded is in
  // TestFlight all the same. With every version live, a new one is made for a
  // new MARKETING_VERSION; the same one as the live version has nothing to take.
  const versionString = marketingVersion();
  const stateOf = (v) => v.attributes.appVersionState || v.attributes.appStoreState;
  const versions = await getAll(`/v1/apps/${app.id}/appStoreVersions?filter[platform]=IOS`);
  let version = versions.find((v) => EDITABLE.has(stateOf(v)));
  const held = !version && versions.find((v) => !DONE_WITH.has(stateOf(v)));
  if (held) {
    console.log(`version ${held.attributes.versionString} is with Apple (${stateOf(held)}): the listing is left alone this run.`);
  } else if (!version) {
    if (versions.some((v) => v.attributes.versionString === versionString)) {
      console.log(`version ${versionString} is already out: a higher MARKETING_VERSION in apps/${APP}/project.yml makes the next one.`);
    } else {
      const made = await change(`a new version ${versionString}`, () => api('POST', '/v1/appStoreVersions', {
        data: { type: 'appStoreVersions', attributes: { platform: 'IOS', versionString, copyright: L.copyright }, relationships: { app: { data: { type: 'apps', id: app.id } } } },
      }));
      if (made) version = made.data;
      else console.log('(the listing needs that version first: run with --write)');
    }
  }
  if (version) await listing(app, version, versionString);
  await price(app);
  await kevinTests(app);
  if (BUILD && version) await attachBuild(app, version);
  else if (BUILD) console.log(`build ${BUILD}: no version Apple lets it go on right now; it is in TestFlight all the same.`);

  console.log(changes.length ? `${changes.length} ${WRITE ? 'changed' : 'to change (run with --write)'}.` : 'Nothing to change: App Store Connect matches listing.json.');
  console.log(`Still yours in App Store Connect, by design: ${['the App Privacy answers (typed in once, listing.json "privacy")', ...stillYours, 'Submit for Review'].join('; ')}.`);
  if (unanswered.length) {
    console.error(`push-listing: Apple asks what listing.json doesn't answer: ${unanswered.join('; ')}. A person answers it there, then run again.`);
    process.exitCode = 1;
  }
}

// Everything that follows one editable version: app info, the age rating,
// the version's own fields, the words, the reviewer notes, the screenshots.
async function listing(app, version, versionString) {
  // App info (the half that is not per version): categories, name, subtitle,
  // privacy policy, age rating. The editable one is the one not yet live.
  const infos = await getAll(`/v1/apps/${app.id}/appInfos?include=primaryCategory,secondaryCategory`);
  const info = infos.find((i) => !['READY_FOR_DISTRIBUTION', 'READY_FOR_SALE'].includes(i.attributes.state || i.attributes.appStoreState)) || infos[0];
  const cat = (rel) => info.relationships && info.relationships[rel] && info.relationships[rel].data && info.relationships[rel].data.id;
  if (cat('primaryCategory') !== L.primaryCategory || cat('secondaryCategory') !== L.secondaryCategory) {
    await change(`categories: ${L.primaryCategory}, ${L.secondaryCategory}`, () => api('PATCH', `/v1/appInfos/${info.id}`, {
      data: { type: 'appInfos', id: info.id, relationships: {
        primaryCategory: { data: { type: 'appCategories', id: L.primaryCategory } },
        secondaryCategory: { data: { type: 'appCategories', id: L.secondaryCategory } },
      } },
    }));
  }
  const infoLocs = await getAll(`/v1/appInfos/${info.id}/appInfoLocalizations`);
  const infoLoc = infoLocs.find((x) => x.attributes.locale === L.locale);
  const infoWant = { name: L.name, subtitle: L.subtitle, privacyPolicyUrl: L.privacyPolicyUrl };
  if (!infoLoc) {
    await change(`app info (${L.locale}): name, subtitle, privacy policy`, () => api('POST', '/v1/appInfoLocalizations', {
      data: { type: 'appInfoLocalizations', attributes: { locale: L.locale, ...infoWant }, relationships: { appInfo: { data: { type: 'appInfos', id: info.id } } } },
    }));
  } else {
    const d = differing(infoLoc.attributes, infoWant);
    if (Object.keys(d).length) await change(`app info: ${Object.keys(d).join(', ')}`, () => api('PATCH', `/v1/appInfoLocalizations/${infoLoc.id}`, { data: { type: 'appInfoLocalizations', id: infoLoc.id, attributes: d } }));
  }

  // Age rating: the answers listing.json gives, a person's statement to Apple.
  // A question Apple asks that the list doesn't answer is never answered here:
  // the run says which and ends red once the rest is done, so someone reads it
  // and adds it to listing.json.
  const age = (await get(`/v1/appInfos/${info.id}/ageRatingDeclaration`)).data;
  const answers = L.ageRating.answers;
  const asked = (k) => !RETIRED.has(k) && (k in age.attributes || UNREAD.has(k));
  const ageWant = Object.fromEntries(Object.entries(answers).filter(([k]) => asked(k)));
  for (const k of Object.keys(answers)) if (!asked(k)) console.log(`age rating: Apple no longer asks "${k}"; take it out of listing.json`);
  for (const [k, v] of Object.entries(age.attributes)) {
    if (k in answers || NOT_A_QUESTION.test(k) || RETIRED.has(k)) continue;
    if (FOLLOW_UP[k] && answers[FOLLOW_UP[k]] === false) continue;
    if (v === null) unanswered.push(`age-rating question "${k}"`);
  }
  const ageD = differing(age.attributes, ageWant);
  // Only listing.json's own keys are ever sent, so a question Apple has
  // retired (it may still read out) is never named in the PATCH.
  // A question Apple requires that neither its read nor listing.json names
  // comes back as a 409 naming it: a new question for a person, so it joins
  // the unanswered list (the run ends red, naming it and saying both places
  // it goes, since Apple's read won't show it) instead of stopping the rest
  // of the listing here.
  if (Object.keys(ageD).length) {
    await change(`age rating: ${Object.keys(ageD).join(', ')}`, () => api('PATCH', `/v1/ageRatingDeclarations/${age.id}`, { data: { type: 'ageRatingDeclarations', id: age.id, attributes: ageD } }).catch((e) => {
      const q = requiredIn(e.message);
      if (!q) throw e;
      if (!unanswered.some((u) => u.startsWith(`age-rating question "${q}"`))) {
        unanswered.push(`age-rating question "${q}" (Apple requires it but doesn't read it back: answer it in listing.json and add it to UNREAD in push-listing.mjs; the age rating stays as it was until then)`);
      }
    }));
  }

  console.log(`version: ${version.attributes.versionString} (${version.attributes.appVersionState || version.attributes.appStoreState})`);
  // A build attaches only to a version of its own number (MARKETING_VERSION).
  const vD = differing(version.attributes, { copyright: L.copyright, versionString });
  if (Object.keys(vD).length) await change(`version: ${Object.entries(vD).map(([k, v]) => `${k} ${v}`).join(', ')}`, () => api('PATCH', `/v1/appStoreVersions/${version.id}`, { data: { type: 'appStoreVersions', id: version.id, attributes: vD } }));
  if (WRITE && vD.versionString) version.attributes.versionString = vD.versionString;

  // The words on the listing.
  const locs = await getAll(`/v1/appStoreVersions/${version.id}/appStoreVersionLocalizations`);
  let loc = locs.find((x) => x.attributes.locale === L.locale);
  const locWant = { description: L.description, keywords: L.keywords, promotionalText: L.promotionalText, supportUrl: L.supportUrl, marketingUrl: L.marketingUrl };
  if (!loc) {
    const made = await change(`listing text (${L.locale})`, () => api('POST', '/v1/appStoreVersionLocalizations', {
      data: { type: 'appStoreVersionLocalizations', attributes: { locale: L.locale, ...locWant }, relationships: { appStoreVersion: { data: { type: 'appStoreVersions', id: version.id } } } },
    }));
    loc = made && made.data;
  } else {
    const d = differing(loc.attributes, locWant);
    if (Object.keys(d).length) await change(`listing text: ${Object.keys(d).join(', ')}`, () => api('PATCH', `/v1/appStoreVersionLocalizations/${loc.id}`, { data: { type: 'appStoreVersionLocalizations', id: loc.id, attributes: d } }));
  }

  // Notes for the reviewer. Contact details (Apple shows them only to its
  // reviewers) come from ASC_REVIEW_* when set, else stay as typed in App
  // Store Connect.
  const contact = Object.fromEntries([
    ['contactFirstName', process.env.ASC_REVIEW_FIRST_NAME], ['contactLastName', process.env.ASC_REVIEW_LAST_NAME],
    ['contactEmail', process.env.ASC_REVIEW_EMAIL], ['contactPhone', process.env.ASC_REVIEW_PHONE],
  ].filter(([, v]) => v));
  const reviewWant = { notes: L.review.notes, demoAccountRequired: L.review.demoAccountRequired, ...contact };
  let review = null;
  try { review = (await get(`/v1/appStoreVersions/${version.id}/appStoreReviewDetail`)).data; } catch (e) { if (!/404/.test(e.message)) throw e; }
  if (!review) {
    await change('notes for the reviewer', () => api('POST', '/v1/appStoreReviewDetails', {
      data: { type: 'appStoreReviewDetails', attributes: reviewWant, relationships: { appStoreVersion: { data: { type: 'appStoreVersions', id: version.id } } } },
    }));
  } else {
    const d = differing(review.attributes, reviewWant);
    if (Object.keys(d).length) await change(`reviewer details: ${Object.keys(d).join(', ')}`, () => api('PATCH', `/v1/appStoreReviewDetails/${review.id}`, { data: { type: 'appStoreReviewDetails', id: review.id, attributes: d } }));
  }
  // Apple takes no submission without a contact for its reviewers. Typed in
  // App Store Connect once by Kevin (or set through ASC_REVIEW_*): until it
  // is, the run says so in its last lines, not as a failure.
  const has = { ...(review ? review.attributes : {}), ...contact };
  const lacking = CONTACT.filter(([k]) => !has[k]).map(([, words]) => words);
  if (lacking.length) stillYours.push(`the reviewer's contact (${lacking.join(', ')}), under App Review Information`);

  if (loc) await screenshots(loc);
}

// Screenshots: the set for listing.json's display type holds exactly the
// files named there, in that order. A file already up with the same name and
// checksum stays; anything else is replaced. Our own uploads only: this set
// holds nothing but what this script put there.
async function screenshots(loc) {
  const files = L.screenshots.files.map((f) => path.join(SHOTS_DIR, f));
  const absent = files.filter((f) => !existsSync(f));
  if (absent.length) { console.log(`screenshots: skipped, not in apps/${APP}/store/screenshots yet: ${absent.map((f) => path.basename(f)).join(', ')}`); return; }
  const md5 = (f) => createHash('md5').update(readFileSync(f)).digest('hex');
  const sets = await getAll(`/v1/appStoreVersionLocalizations/${loc.id}/appScreenshotSets`);
  let set = sets.find((s) => s.attributes.screenshotDisplayType === L.screenshots.displayType);
  const have = set ? await getAll(`/v1/appScreenshotSets/${set.id}/appScreenshots`) : [];
  const same = have.length === files.length && have.every((s, i) => s.attributes.fileName === path.basename(files[i])
    && s.attributes.sourceFileChecksum === md5(files[i]) && (s.attributes.assetDeliveryState || {}).state === 'COMPLETE');
  if (same) return;
  await change(`screenshots (${L.screenshots.displayType}): ${files.map((f) => path.basename(f)).join(', ')}`, async () => {
    if (!set) {
      set = (await api('POST', '/v1/appScreenshotSets', { data: { type: 'appScreenshotSets', attributes: { screenshotDisplayType: L.screenshots.displayType }, relationships: { appStoreVersionLocalization: { data: { type: 'appStoreVersionLocalizations', id: loc.id } } } } })).data;
    }
    for (const s of have) await api('DELETE', `/v1/appScreenshots/${s.id}`);
    const ids = [];
    for (const f of files) {
      const bytes = readFileSync(f);
      const shot = (await api('POST', '/v1/appScreenshots', { data: { type: 'appScreenshots', attributes: { fileName: path.basename(f), fileSize: statSync(f).size }, relationships: { appScreenshotSet: { data: { type: 'appScreenshotSets', id: set.id } } } } })).data;
      for (const op of shot.attributes.uploadOperations) {
        const headers = Object.fromEntries((op.requestHeaders || []).map((h) => [h.name, h.value]));
        const put = await fetch(op.url, { method: op.method, headers, body: bytes.subarray(op.offset, op.offset + op.length) });
        if (!put.ok) throw new Error(`upload of ${path.basename(f)} → ${put.status}`);
      }
      await api('PATCH', `/v1/appScreenshots/${shot.id}`, { data: { type: 'appScreenshots', id: shot.id, attributes: { uploaded: true, sourceFileChecksum: md5(f) } } });
      ids.push(shot.id);
    }
    await api('PATCH', `/v1/appScreenshotSets/${set.id}/relationships/appScreenshots`, { data: ids.map((id) => ({ type: 'appScreenshots', id })) });
    // Apple checks each upload after it lands: wait for its word, and say
    // what it refused (a run that left a refused shot is not done).
    const until = Date.now() + 5 * 60 * 1000;
    for (const id of ids) {
      for (;;) {
        const s = (await get(`/v1/appScreenshots/${id}`)).data.attributes;
        const d = s.assetDeliveryState || {};
        if (d.state === 'COMPLETE') break;
        if (d.state === 'FAILED') throw new Error(`Apple refused screenshot ${s.fileName}: ${(d.errors || []).map((e) => e.description || e.code).join('; ')}`);
        if (Date.now() > until) throw new Error(`screenshot ${s.fileName}: Apple still ${d.state} after 5 minutes`);
        await new Promise((r) => setTimeout(r, 5000));
      }
    }
  });
}

// Free, set once: a price schedule with the US free tier as its base.
async function price(app) {
  if (L.price !== 'free') throw new Error('listing.json price: only "free" is handled');
  let schedule = null;
  try { schedule = (await get(`/v1/apps/${app.id}/appPriceSchedule`)).data; } catch (e) { if (!/404/.test(e.message)) throw e; }
  if (schedule) {
    const prices = await getAll(`/v1/appPriceSchedules/${schedule.id}/manualPrices?include=appPricePoint`).catch(() => []);
    if (prices.length) return; // already priced; this script never changes a price once set
  }
  const points = await getAll(`/v1/apps/${app.id}/appPricePoints?filter[territory]=USA&limit=200`);
  const free = points.find((p) => Number(p.attributes.customerPrice) === 0);
  if (!free) throw new Error('no free price point for the US');
  // '${free}' is Apple's own syntax for a resource made in the same request
  // (a local id the `included` block defines), not a template string.
  await change('price: free', () => api('POST', '/v1/appPriceSchedules', {
    data: { type: 'appPriceSchedules', relationships: {
      app: { data: { type: 'apps', id: app.id } },
      baseTerritory: { data: { type: 'territories', id: 'USA' } },
      manualPrices: { data: [{ type: 'appPrices', id: '${free}' }] },
    } },
    included: [{ type: 'appPrices', id: '${free}', attributes: { startDate: null }, relationships: { appPricePoint: { data: { type: 'appPricePoints', id: free.id } } } }],
  }));
}

// Kevin gets every build in TestFlight on his own phone before anyone else:
// an internal group (team members only, no Apple review) holding the team's
// account holder. Apple emails him the TestFlight invite once. A convenience,
// so a refusal here is said and the run goes on.
const INTERNAL_GROUP = 'Kevin';
async function kevinTests(app) {
  try {
    const groups = await getAll(`/v1/apps/${app.id}/betaGroups`);
    let group = groups.find((g) => g.attributes.isInternalGroup && g.attributes.name === INTERNAL_GROUP);
    const holders = (await getAll('/v1/users?filter[roles]=ACCOUNT_HOLDER')).map((u) => u.attributes);
    if (!holders.length) { console.log('TestFlight: no account holder found to add'); return; }
    const testers = group ? (await getAll(`/v1/betaGroups/${group.id}/betaTesters`)).map((t) => String(t.attributes.email).toLowerCase()) : [];
    const missing = holders.filter((h) => !testers.includes(String(h.username).toLowerCase()));
    if (group && !missing.length) return;
    await change(`TestFlight: an internal group "${INTERNAL_GROUP}" with the account holder, on every build`, async () => {
      if (!group) {
        group = (await api('POST', '/v1/betaGroups', { data: { type: 'betaGroups', attributes: { name: INTERNAL_GROUP, isInternalGroup: true, hasAccessToAllBuilds: true }, relationships: { app: { data: { type: 'apps', id: app.id } } } } })).data;
      }
      for (const h of missing) {
        await api('POST', '/v1/betaTesters', { data: { type: 'betaTesters', attributes: { email: h.username, firstName: h.firstName, lastName: h.lastName }, relationships: { betaGroups: { data: [{ type: 'betaGroups', id: group.id }] } } } });
      }
    });
  } catch (e) {
    console.log(`TestFlight: could not set up the internal group (${e.message}); add yourself in App Store Connect, TestFlight, Internal Testing`);
  }
}

// The build on the version: a TestFlight build Apple has finished with. With
// --wait, give Apple up to WAIT_MIN to process a build just uploaded (it
// usually takes 5 to 30 minutes); past that, say so and leave it for the next
// run (or --build by hand) rather than fail a run whose upload worked.
const WAIT_MIN = 25;
async function attachBuild(app, version) {
  const until = Date.now() + (args.includes('--wait') ? WAIT_MIN * 60 * 1000 : 0);
  for (;;) {
    const builds = await getAll(`/v1/builds?filter[app]=${app.id}&filter[version]=${encodeURIComponent(BUILD)}`);
    const b = builds.find((x) => x.attributes.processingState === 'VALID');
    const bad = builds.find((x) => ['FAILED', 'INVALID'].includes(x.attributes.processingState));
    if (bad) throw new Error(`build ${BUILD}: Apple says ${bad.attributes.processingState} (its email says why)`);
    if (b) {
      // App Store Connect draws the app's icon from its newest processed
      // build, so a blank icon there means none has landed, or this one
      // carried no icon. Say which.
      const icon = b.attributes.iconAssetToken;
      console.log(`build ${BUILD}: processed; ${icon && icon.templateUrl ? `Apple has its icon (${icon.width}×${icon.height})` : 'Apple has NO icon for it: App Store Connect will show a blank one'}`);
      const now = await get(`/v1/appStoreVersions/${version.id}/build`).catch(() => null);
      if (now && now.data && now.data.id === b.id) return;
      await change(`build ${BUILD} on version ${version.attributes.versionString}`, () => api('PATCH', `/v1/appStoreVersions/${version.id}/relationships/build`, { data: { type: 'builds', id: b.id } }));
      return;
    }
    if (Date.now() >= until) {
      console.log(`build ${BUILD}: ${builds.length ? `still ${builds[0].attributes.processingState} at Apple` : 'not at Apple yet'}; not put on the version. Next run, or: push-listing.mjs --write --build ${BUILD}`);
      return;
    }
    console.log(`build ${BUILD}: waiting for Apple to finish processing it…`);
    await new Promise((r) => setTimeout(r, 60 * 1000));
  }
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  main().catch((e) => { console.error(`push-listing: ${e.message}`); process.exit(1); });
}
