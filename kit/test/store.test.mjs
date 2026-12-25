// Every app's App Store listing (apps/<app>/store/listing.json) and the script that sends it (kit/store/push-listing.mjs):
// the words fit Apple's limits, every question Apple asks about its age rating is answered, a run says what it would change and
// touches nothing Apple holds, and nothing here can submit an app.    node --test kit/test/store.test.mjs
import test from 'node:test';
import assert from 'node:assert/strict';
import path from 'node:path';
import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { generateKeyPairSync, verify } from 'node:crypto';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const read = (p) => readFileSync(path.join(ROOT, p), 'utf8');
const APPS = readdirSync(path.join(ROOT, 'apps')).filter((a) => existsSync(path.join(ROOT, 'apps', a, 'store/listing.json')));
const PUSH = path.join(ROOT, 'kit/store/push-listing.mjs');

test('nothing here can submit an app: that press is Kevin’s', () => {
  for (const door of ['reviewSubmission', 'appStoreVersionSubmission', 'betaAppReviewSubmission']) assert.ok(!readFileSync(PUSH, 'utf8').includes(door), door);
});

// The content questions in Apple's App Store Connect API spec 4.6.1 (December 2026). When the spec grows, add the new names and
// answer them in each listing.
const ASKED = ['advertising', 'ageAssurance', 'alcoholTobaccoOrDrugUseOrReferences', 'contests', 'datingAndRelationships', 'gambling', 'gamblingSimulated', 'gunsOrOtherWeapons', 'healthOrWellnessTopics', 'horrorOrFearThemes', 'lootBox', 'matureOrSuggestiveThemes', 'medicalOrTreatmentInformation', 'messagingAndChat', 'parentalControls', 'profanityOrCrudeHumor', 'sexualContentGraphicAndNudity', 'sexualContentOrNudity', 'sharedLocation', 'socialMedia', 'unrestrictedWebAccess', 'userGeneratedContent', 'violenceCartoonOrFantasy', 'violenceRealistic', 'violenceRealisticProlongedGraphicOrSadistic'];

for (const app of APPS) {
  const L = JSON.parse(read(`apps/${app}/store/listing.json`));
  const project = read(`apps/${app}/project.yml`);
  process.argv = [process.argv[0], 'the tests', app];
  const { main, token, requiredIn } = await import(`${PUSH}?app=${app}`);

  test(`${app}: the words fit, and it's the app the project builds`, () => {
    for (const [k, n] of [['name', 30], ['subtitle', 30], ['promotionalText', 170], ['description', 4000]]) assert.ok(L[k].length <= n, `${k} is ${L[k].length}, over ${n}`);
    assert.ok(Buffer.byteLength(L.keywords) <= 100, 'keywords');
    assert.ok(L.review.notes.length <= 4000, 'the reviewer’s notes');
    assert.ok(project.includes(`PRODUCT_BUNDLE_IDENTIFIER: ${L.bundleId}`), 'the bundle id');
    for (const k of ['supportUrl', 'privacyPolicyUrl', 'marketingUrl']) assert.match(L[k], /^https:\/\//, k);
  });
  test(`${app}: every question about its age rating is answered`, () => assert.deepEqual(Object.keys(L.ageRating.answers).sort(), [...ASKED].sort()));

  test(`${app}: Apple can check the token`, () => {
    const { privateKey, publicKey } = generateKeyPairSync('ec', { namedCurve: 'P-256' });
    const [h, b, s] = token({ keyId: 'KEY', issuer: 'issuer', p8: privateKey.export({ type: 'pkcs8', format: 'pem' }), now: 1.8e12 }).split('.');
    const said = JSON.parse(Buffer.from(b, 'base64url'));
    assert.ok(said.aud === 'appstoreconnect-v1' && said.exp - said.iat <= 1200);
    assert.ok(verify('sha256', Buffer.from(`${h}.${b}`), { key: publicKey, dsaEncoding: 'ieee-p1363' }, Buffer.from(s, 'base64url')));
  });

  // Against a stand-in for Apple's API, without --write: what a run says it would do, for each state a version can be in.
  const against = async (versions, age = L.ageRating.answers) => {
    const { privateKey } = generateKeyPairSync('ec', { namedCurve: 'P-256' });
    const was = { env: { ...process.env }, fetch: globalThis.fetch, log: console.log, error: console.error, code: process.exitCode };
    Object.assign(process.env, { ASC_KEY_ID: 'KEY', ASC_ISSUER_ID: 'issuer', ASC_KEY_P8: privateKey.export({ type: 'pkcs8', format: 'pem' }) });
    const seen = [], lines = [];
    const ok = (data) => new Response(JSON.stringify({ data, links: {} }), { status: 200 });
    globalThis.fetch = async (url, init = {}) => {
      const p = new URL(url).pathname;
      seen.push(`${init.method || 'GET'} ${p}`);
      if (p === '/v1/apps') return ok([{ id: 'a', attributes: { bundleId: L.bundleId, name: L.name, contentRightsDeclaration: L.contentRightsDeclaration } }]);
      if (p === '/v1/apps/a/appStoreVersions') return ok(versions);
      if (p === '/v1/apps/a/appInfos') return ok([{ id: 'i', attributes: { state: 'PREPARE_FOR_SUBMISSION' }, relationships: {} }]);
      if (p === '/v1/appInfos/i/appInfoLocalizations') return ok([]);
      if (p === '/v1/appInfos/i/ageRatingDeclaration') return ok({ id: 'g', attributes: age });
      if (p.endsWith('/appStoreVersionLocalizations')) return ok([]);
      if (p.endsWith('/appStoreReviewDetail')) return new Response('{"errors":[]}', { status: 404 });
      if (p === '/v1/apps/a/appPriceSchedule') return ok({ id: 's' });
      if (p === '/v1/appPriceSchedules/s/manualPrices') return ok([{ id: 'free' }]);
      if (p === '/v1/apps/a/betaGroups') return ok([]);
      if (p === '/v1/users') return ok([]);
      return new Response(JSON.stringify({ errors: [{ title: 'unexpected', detail: p }] }), { status: 500 });
    };
    console.log = console.error = (...a) => lines.push(a.join(' '));
    try { await main(); return { seen, out: lines.join('\n'), code: process.exitCode }; } finally {
      Object.assign(globalThis, { fetch: was.fetch }); console.log = was.log; console.error = was.error; process.env = was.env; process.exitCode = was.code;
    }
  };
  const version = (state, n = '1.0') => [{ id: 'v', attributes: { versionString: n, appVersionState: state, copyright: L.copyright } }];

  test(`${app}: a version being prepared gets the whole listing, and only says so without --write`, async () => {
    const r = await against(version('PREPARE_FOR_SUBMISSION'));
    for (const what of ['categories', 'app info', 'listing text', 'notes for the reviewer']) assert.match(r.out, new RegExp(`would set: ${what}`));
    assert.match(r.out, /Still yours in App Store Connect, by design: the App Privacy answers.*Submit for Review/);
    assert.ok(r.seen.every((s) => s.startsWith('GET ')), 'nothing written');
    assert.ok(!r.code, r.out);
  });
  test(`${app}: a version Apple holds is left alone, and one already out needs a new number`, async () => {
    const held = await against(version('WAITING_FOR_REVIEW'));
    assert.match(held.out, /is with Apple \(WAITING_FOR_REVIEW\): the listing is left alone/);
    assert.ok(!held.seen.some((s) => s.includes('appInfoLocalizations')) && !held.code);
    assert.match((await against(version('READY_FOR_DISTRIBUTION'))).out, /already out/);
    assert.match((await against(version('READY_FOR_DISTRIBUTION', '0.9'))).out, /would set: a new version 1\.0/);
  });
  test(`${app}: a question nobody has answered stops the run for a person`, async () => {
    const r = await against(version('PREPARE_FOR_SUBMISSION'), { ...L.ageRating.answers, someNewQuestion: null });
    assert.equal(r.code, 1);
    assert.match(r.out, /someNewQuestion/);
    assert.equal(requiredIn("PATCH /v1/x → 409 missing a required attribute: 'socialMedia'"), 'socialMedia');
  });
}
