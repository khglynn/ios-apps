// What the scripts in kit/store tell Apple and ask it.    node --test kit/test/store.test.mjs
// Every app's App Store listing (apps/<app>/store/listing.json) and the script that sends it (push-listing.mjs): the words fit
// Apple's limits, every question Apple asks about its age rating is answered, a run says what it would change and touches nothing
// Apple holds, and nothing here can submit an app. And on-his-phone.mjs: it says yes only when Kevin can open the build, and puts
// nobody but him in a testing group.
import test from 'node:test';
import assert from 'node:assert/strict';
import path from 'node:path';
import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { generateKeyPairSync, verify } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { token } from '../store/apple.mjs';
import { main as onHisPhone } from '../store/on-his-phone.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const read = (p) => readFileSync(path.join(ROOT, p), 'utf8');
const APPS = readdirSync(path.join(ROOT, 'apps')).filter((a) => existsSync(path.join(ROOT, 'apps', a, 'store/listing.json')));
const PUSH = path.join(ROOT, 'kit/store/push-listing.mjs');

test('nothing here can submit an app: that press is Kevin’s', () => {
  const store = readdirSync(path.join(ROOT, 'kit/store')).map((f) => read(`kit/store/${f}`)).join('\n');
  for (const door of ['reviewSubmission', 'appStoreVersionSubmission', 'betaAppReviewSubmission']) assert.ok(!store.includes(door), door);
});

test('Apple can check the token', () => {
  const { privateKey, publicKey } = generateKeyPairSync('ec', { namedCurve: 'P-256' });
  const [h, b, s] = token({ keyId: 'KEY', issuer: 'issuer', p8: privateKey.export({ type: 'pkcs8', format: 'pem' }), now: 1.8e12 }).split('.');
  const said = JSON.parse(Buffer.from(b, 'base64url'));
  assert.ok(said.aud === 'appstoreconnect-v1' && said.exp - said.iat <= 1200);
  assert.ok(verify('sha256', Buffer.from(`${h}.${b}`), { key: publicKey, dsaEncoding: 'ieee-p1363' }, Buffer.from(s, 'base64url')));
});

// Runs something against a stand-in for Apple. `answer(path, body, method, url)` gives what Apple would: the data, or a Response.
async function pretend(answer, run) {
  const { privateKey } = generateKeyPairSync('ec', { namedCurve: 'P-256' });
  const was = { env: { ...process.env }, fetch: globalThis.fetch, log: console.log, error: console.error, code: process.exitCode };
  Object.assign(process.env, { ASC_KEY_ID: 'KEY', ASC_ISSUER_ID: 'issuer', ASC_KEY_P8: privateKey.export({ type: 'pkcs8', format: 'pem' }) });
  const seen = [], lines = [];
  globalThis.fetch = async (url, init = {}) => {
    const p = new URL(url).pathname, method = init.method || 'GET';
    seen.push(`${method} ${p}`);
    const said = answer(p, init.body && JSON.parse(init.body), method, new URL(url));
    if (said instanceof Response) return said;
    if (said === undefined) return new Response(JSON.stringify({ errors: [{ title: 'unexpected', detail: p }] }), { status: 400 });
    return new Response(JSON.stringify(said.data ? said : { data: said, links: {} }), { status: 200 });
  };
  console.log = console.error = (...a) => lines.push(a.join(' '));
  try { const ended = await run(); return { seen, out: lines.join('\n'), code: ended ?? process.exitCode }; } finally {
    globalThis.fetch = was.fetch; console.log = was.log; console.error = was.error; process.env = was.env; process.exitCode = was.code;
  }
}

// The content questions in Apple's App Store Connect API spec 4.6.1 (December 2026). When the spec grows, add the new names and
// answer them in each listing.
const ASKED = ['advertising', 'ageAssurance', 'alcoholTobaccoOrDrugUseOrReferences', 'contests', 'datingAndRelationships', 'gambling', 'gamblingSimulated', 'gunsOrOtherWeapons', 'healthOrWellnessTopics', 'horrorOrFearThemes', 'lootBox', 'matureOrSuggestiveThemes', 'medicalOrTreatmentInformation', 'messagingAndChat', 'parentalControls', 'profanityOrCrudeHumor', 'sexualContentGraphicAndNudity', 'sexualContentOrNudity', 'sharedLocation', 'socialMedia', 'unrestrictedWebAccess', 'userGeneratedContent', 'violenceCartoonOrFantasy', 'violenceRealistic', 'violenceRealisticProlongedGraphicOrSadistic'];

for (const app of APPS) {
  const L = JSON.parse(read(`apps/${app}/store/listing.json`));
  const project = read(`apps/${app}/project.yml`);
  process.argv = [process.argv[0], 'the tests', app];
  const { main, requiredIn } = await import(`${PUSH}?app=${app}`);

  test(`${app}: the words fit, and it's the app the project builds`, () => {
    for (const [k, n] of [['name', 30], ['subtitle', 30], ['promotionalText', 170], ['description', 4000]]) assert.ok(L[k].length <= n, `${k} is ${L[k].length}, over ${n}`);
    assert.ok(Buffer.byteLength(L.keywords) <= 100, 'keywords');
    assert.ok(L.review.notes.length <= 4000, 'the reviewer’s notes');
    assert.ok(project.includes(`PRODUCT_BUNDLE_IDENTIFIER: ${L.bundleId}`), 'the bundle id');
    for (const k of ['supportUrl', 'privacyPolicyUrl', 'marketingUrl']) assert.match(L[k], /^https:\/\//, k);
  });
  test(`${app}: every question about its age rating is answered`, () => assert.deepEqual(Object.keys(L.ageRating.answers).sort(), [...ASKED].sort()));

  // Without --write: what a run says it would do, for each state a version can be in.
  const against = (versions, age = L.ageRating.answers) => pretend((p) => {
    if (p === '/v1/apps') return [{ id: 'a', attributes: { bundleId: L.bundleId, name: L.name, contentRightsDeclaration: L.contentRightsDeclaration } }];
    if (p === '/v1/apps/a/appStoreVersions') return versions;
    if (p === '/v1/apps/a/appInfos') return [{ id: 'i', attributes: { state: 'PREPARE_FOR_SUBMISSION' }, relationships: {} }];
    if (p === '/v1/appInfos/i/appInfoLocalizations') return [];
    if (p === '/v1/appInfos/i/ageRatingDeclaration') return { id: 'g', attributes: age };
    if (p.endsWith('/appStoreVersionLocalizations')) return [];
    if (p.endsWith('/appStoreReviewDetail')) return new Response('{"errors":[]}', { status: 404 });
    if (p === '/v1/apps/a/appPriceSchedule') return { id: 's' };
    if (p === '/v1/appPriceSchedules/s/manualPrices') return [{ id: 'free' }];
  }, main);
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

// ---- on his phone ------------------------------------------------------------
// A made-up team with Lift and one more app. `apple` holds what Apple has, and a write changes it the way Apple would.
const OWNER = 'owner@example.com', FRIEND = 'friend@example.com';
const build = (number, more = {}) => ({ number, processing: 'VALID', testing: 'IN_BETA_TESTING', expired: false, ...more });
const his = (state, more = {}) => ({ id: 't', email: OWNER, first: 'Own', last: 'Er', state, group: 'g', ...more });
const phone = ({ builds = [build('9.2')], groups = [{ id: 'g', inside: true, every: true }], testers = [his('INSTALLED')], onRead = () => {}, refuse } = {}, ...args) => {
  const apple = { builds, groups: [...groups], testers: [...testers], wrote: [] };
  const person = (t) => ({ type: 'betaTesters', id: t.id, attributes: { email: t.email, firstName: t.first, lastName: t.last, state: t.state, appDevices: (t.has ?? []).map((appBuildVersion) => ({ appBuildVersion })) } });
  const answer = (p, body, method, url) => {
    if (method !== 'GET') {
      apple.wrote.push(p);
      if (refuse) return new Response(JSON.stringify({ errors: [{ title: 'No', detail: `${OWNER} can't be added` }] }), { status: 409 });
      if (p === '/v1/betaGroups') { apple.groups.push({ id: 'new', inside: body.data.attributes.isInternalGroup, every: body.data.attributes.hasAccessToAllBuilds }); return { id: 'new' }; }
      if (p === '/v1/betaTesters') apple.testers.push({ id: 'made', email: body.data.attributes.email, first: 'Own', last: 'Er', state: 'INVITED', group: body.data.relationships.betaGroups.data[0].id });
      else if (p === '/v1/betaTesterInvitations') apple.testers[0].state = 'INVITED';
      else if (p.endsWith('/builds')) apple.builds.find((b) => b.number === body.data[0].id).groups = [p.split('/')[3]];
      else apple.testers.find((t) => t.id === body.data[0].id).group = p.split('/')[3];
      return new Response(null, { status: 204 });
    }
    if (p === '/v1/users') return [{ attributes: { username: FRIEND, firstName: 'Fri', lastName: 'End', roles: ['DEVELOPER'] } }, { attributes: { username: OWNER.toUpperCase(), firstName: 'Own', lastName: 'Er', roles: ['ACCOUNT_HOLDER', 'ADMIN'] } }];
    if (p === '/v1/apps') return [['s', 'secret', 'Secret'], ['f', 'festival', 'Festival'], ['a', 'lift', 'Lift']].map(([id, name, called]) => ({ id, attributes: { bundleId: `com.kevinhg.${name}`, name: called } }));
    if (p === '/v1/builds') {
      const said = onRead(apple, url.searchParams.get('filter[app]'));
      if (said) return said;
      return { data: apple.builds.map((b) => ({ id: b.number, attributes: { version: b.number, processingState: b.processing, expired: b.expired }, relationships: { buildBetaDetail: { data: { type: 'buildBetaDetails', id: b.number } }, betaGroups: { data: (b.groups ?? []).map((id) => ({ type: 'betaGroups', id })) } } })),
        included: apple.builds.map((b) => ({ type: 'buildBetaDetails', id: b.number, attributes: { internalBuildState: b.testing } })) };
    }
    if (p.endsWith('/betaGroups')) return apple.groups.map((g) => ({ id: g.id, attributes: { name: 'Mine', isInternalGroup: g.inside, hasAccessToAllBuilds: g.every } }));
    if (p === '/v1/betaTesters') return apple.testers.map(person);
    if (p.endsWith('/betaTesters')) return apple.testers.filter((t) => t.group === p.split('/')[3]).map(person);
  };
  let waits = 0;
  return pretend(answer, () => onHisPhone(args, { pause: async () => { if (++waits > 9) throw new Error('waited for ever'); } })).then((r) => ({ ...r, wrote: apple.wrote, waits }));
};

test('a build he accepted or has counts as on his phone', async () => {
  for (const state of ['ACCEPTED', 'INSTALLED']) {
    const r = await phone({ testers: [his(state)] }, 'lift', '--build', '9.2');
    assert.equal(r.code, 0, r.out);
    assert.match(r.out, /Lift[^]*He can open it/);
  }
});
test('every way Apple can have a build that he can’t open ends red, and says which', async () => {
  for (const [what, said] of [
    [{ testers: [his('INVITED')] }, /no Apple Account has accepted yet/],
    [{ testers: [his('REVOKED')] }, /invite is REVOKED/],
    [{ testers: [his(undefined)] }, /in no state at all/],
    [{ testers: [] }, /isn’t in the group/],
    [{ testers: [his('INSTALLED', { group: null })] }, /isn’t in the group/],
    [{ testers: [his('INSTALLED', { email: FRIEND })] }, /isn’t in the group/],
    [{ groups: [] }, /no testing group inside the team/],
    [{ groups: [{ id: 'g', inside: false, every: true }] }, /no testing group inside the team/],
    [{ groups: [{ id: 'g', inside: true, every: false }] }, /Kevin’s group doesn’t get build 9\.2/],
    [{ groups: [{ id: 'g', inside: true, every: false }], testers: [] }, /no testing group inside the team/],
    [{ builds: [build('9.2', { expired: true })] }, /has expired/],
    [{ builds: [build('9.2', { testing: 'EXPIRED' })] }, /has expired/],
    [{ builds: [build('9.2', { testing: 'MISSING_EXPORT_COMPLIANCE' })] }, /encryption question/],
    [{ builds: [build('9.2', { processing: 'INVALID' })] }, /turned build 9\.2 away/],
    [{ builds: [build('9.2', { processing: 'PROCESSING' })] }, /still working on build 9\.2/],
    [{ builds: [build('9.1')] }, /doesn’t list build 9\.2/],
    [{ builds: [] }, /doesn’t list build 9\.2/],
  ]) {
    const r = await phone(what, 'lift', '--build', '9.2');
    assert.equal(r.code, 1, r.out);
    assert.match(r.out, said);
    assert.deepEqual(r.wrote, [], 'nothing written without --fix');
  }
});
test('a group handed this build by name counts too', async () => {
  const r = await phone({ builds: [build('9.2', { groups: ['g'] })], groups: [{ id: 'g', inside: true, every: false }] }, 'lift', '--build', '9.2');
  assert.equal(r.code, 0, r.out);
});
const down = () => new Response('{"errors":[{"title":"Down","detail":"for a bit"}]}', { status: 400 });
test('it waits for Apple to finish with a build, and through a bad answer, then puts him in the group', async () => {
  let reads = 0;
  const onRead = (apple) => { reads++; apple.builds = reads === 1 ? [] : [build('9.2', reads === 2 ? { processing: 'PROCESSING' } : {})]; return reads === 3 ? down() : null; };
  const r = await phone({ onRead, groups: [], testers: [] }, 'lift', '--build', '9.2', '--wait', '--fix');
  assert.equal(r.waits, 4, r.out);    // not there yet, processing, no answer, and a minute after adding him
  assert.deepEqual(r.wrote, ['/v1/betaGroups', '/v1/betaTesters']);
  assert.equal(r.code, 1, 'invited isn’t accepted');
  assert.match(r.out, /no Apple Account has accepted yet/);
});
test('--fix: a tester Apple already knows is put back in, and an invite never sent is sent, once', async () => {
  const back = await phone({ testers: [his('ACCEPTED', { group: null })] }, 'lift', '--fix');
  assert.deepEqual([back.wrote, back.code], [['/v1/betaGroups/g/relationships/betaTesters'], 0], back.out);
  const sent = await phone({ testers: [his('NOT_INVITED')] }, 'lift', '--fix');
  assert.deepEqual([sent.wrote, sent.code], [['/v1/betaTesterInvitations'], 1], sent.out);
  const given = await phone({ groups: [{ id: 'other', inside: true, every: true }, { id: 'g', inside: true, every: false }] }, 'lift', '--fix');
  assert.deepEqual([given.wrote, given.code], [['/v1/betaGroups/g/relationships/builds'], 0], 'his own group is handed the build, and no second one is made');
  const waiting = await phone({ testers: [his('INVITED')] }, 'lift', '--fix');
  assert.deepEqual([waiting.wrote, waiting.code], [[], 1], 'an invite he has isn’t sent again');
  const no = await phone({ testers: [], refuse: true }, 'lift', '--fix');
  assert.deepEqual([no.wrote.length, no.code], [1, 1], no.out);
  assert.match(no.out, /Apple refused: .*\(an address\) can't be added/);
});
test('the other apps are read, and never changed or counted unless nothing was asked for', async () => {
  const r = await phone({ onRead: (apple, app) => (app === 'f' ? down() : null) }, 'lift', '--fix');
  assert.equal(r.code, 0, 'trouble reading Festival doesn’t spoil Lift');
  assert.match(r.out, /Lift[^]*He can open it[^]*Festival[^]*Apple didn’t answer/);
  const all = await phone({ testers: [] }, '--fix');
  assert.deepEqual([all.wrote, all.code], [[], 1]);
  for (const app of ['Lift', 'Festival']) assert.match(all.out, new RegExp(`Not on his phone. ${app}: `));
  assert.doesNotMatch(all.out + r.out, /secret/i, 'an app with no folder here stays out of the public logs');
});
test('the logs are public: no address and no name in them', async () => {
  const r = await phone({ testers: [his('INVITED'), his('INSTALLED', { id: 'u', email: FRIEND, first: 'Fri', last: 'End', has: ['9.1'] }), his('ACCEPTED', { id: 'v', email: 'else@example.com' })] }, 'lift');
  assert.doesNotMatch(r.out, /@|Own|Fri/);
  for (const who of [/Kevin, at the address that owns the team: INVITED/, /somebody else on the team: INSTALLED, has build 9\.1/, /Kevin’s name, at another address: ACCEPTED/]) assert.match(r.out, who);
});
