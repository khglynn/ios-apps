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
import { askAgain, token } from '../store/apple.mjs';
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
// It runs as on a laptop, whatever runs the tests: GitHub sets GITHUB_ACTIONS, and a test that wants GitHub's form passes `env`.
async function pretend(answer, run, env = {}) {
  const { privateKey } = generateKeyPairSync('ec', { namedCurve: 'P-256' });
  const was = { env: { ...process.env }, fetch: globalThis.fetch, log: console.log, error: console.error, code: process.exitCode };
  delete process.env.GITHUB_ACTIONS;
  Object.assign(process.env, { ASC_KEY_ID: 'KEY', ASC_ISSUER_ID: 'issuer', ASC_KEY_P8: privateKey.export({ type: 'pkcs8', format: 'pem' }) }, env);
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
// A made-up team with Lift and two more apps. `apple` holds what Apple has, and a write changes it the way Apple would: in its
// lists `lag` reads of the builds later, or at the next one.
const OWNER = 'owner@example.com', FRIEND = 'friend@example.com';
const build = (number, more = {}) => ({ number, processing: 'VALID', testing: 'IN_BETA_TESTING', expired: false, ...more });
const his = (state, more = {}) => ({ id: 't', email: OWNER, first: 'Own', last: 'Er', state, group: 'g', ...more });
askAgain.afterMs = 0;
const phone = ({ builds = [build('9.2')], groups = [{ id: 'g', inside: true, every: true }], testers = [his('INSTALLED')], onRead = () => {}, refuse, lag = 0, env } = {}, ...args) => {
  const apple = { builds, groups: [...groups], testers: [...testers], wrote: [], reads: 0, later: [] };
  const person = (t) => ({ type: 'betaTesters', id: t.id, attributes: { email: t.email, firstName: t.first, lastName: t.last, state: t.state, appDevices: (t.has ?? []).map((appBuildVersion) => ({ appBuildVersion })) } });
  const answer = (p, body, method, url) => {
    if (method !== 'GET') {
      apple.wrote.push(p);
      if (refuse) return new Response(JSON.stringify({ errors: [{ title: 'No', detail: `${OWNER} can't be added` }] }), { status: 409 });
      const soon = (run) => apple.later.push({ at: apple.reads + lag, run });
      if (p === '/v1/betaGroups') { soon(() => apple.groups.push({ id: 'new', inside: body.data.attributes.isInternalGroup, every: body.data.attributes.hasAccessToAllBuilds })); return { id: 'new' }; }
      if (p === '/v1/betaTesters') soon(() => apple.testers.push({ id: 'made', email: body.data.attributes.email, first: 'Own', last: 'Er', state: 'INVITED', group: body.data.relationships.betaGroups.data[0].id }));
      else if (p === '/v1/betaTesterInvitations') soon(() => { apple.testers[0].state = 'INVITED'; });
      else if (p.endsWith('/builds')) soon(() => { apple.builds.find((b) => b.number === body.data[0].id).groups = [p.split('/')[3]]; });
      else soon(() => { apple.testers.find((t) => t.id === body.data[0].id).group = p.split('/')[3]; });
      return new Response(null, { status: 204 });
    }
    if (p === '/v1/users') return [{ attributes: { username: FRIEND, firstName: 'Fri', lastName: 'End', roles: ['DEVELOPER'] } }, { attributes: { username: OWNER.toUpperCase(), firstName: 'Own', lastName: 'Er', roles: ['ACCOUNT_HOLDER', 'ADMIN'] } }];
    if (p === '/v1/apps') return [['s', 'secret', 'Secret'], ['f', 'festival', 'Festival'], ['a', 'lift', 'Lift']].map(([id, name, called]) => ({ id, attributes: { bundleId: `com.kevinhg.${name}`, name: called } }));
    if (p === '/v1/builds') {
      apple.reads++;
      apple.later = apple.later.filter((one) => (one.at < apple.reads ? (one.run(), false) : true));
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
  return pretend(answer, () => onHisPhone(args, { pause: async () => { if (++waits > 9) throw new Error('waited for ever'); } }), env).then((r) => ({ ...r, wrote: apple.wrote, waits }));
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
const answers = (status) => () => new Response(`{"errors":[{"title":"Said ${status}","detail":"for a bit"}]}`, { status });
const down = answers(503);
test('it waits for Apple to finish with a build, and through a bad moment, then puts him in the group', async () => {
  // Not there yet, still processing, three answers of Apple's own trouble (a read is asked three times before it counts), then there.
  const plan = ['none', 'PROCESSING', 'down', 'down', 'down'];
  let reads = 0;
  const onRead = (apple) => {
    const now = plan[reads++];
    if (now === 'down') return down();
    apple.builds = now === 'none' ? [] : [build('9.2', now === 'PROCESSING' ? { processing: 'PROCESSING' } : {})];
  };
  const r = await phone({ onRead, groups: [], testers: [] }, 'lift', '--build', '9.2', '--wait', '--fix');
  assert.equal(r.waits, 4, r.out);    // not there yet, processing, no answer, and a minute after adding him
  assert.deepEqual(r.wrote, ['/v1/betaGroups', '/v1/betaTesters']);
  assert.equal(r.code, 1, 'invited isn’t accepted');
  assert.match(r.out, /no Apple Account has accepted yet/);
});
test('a question Apple refuses ends at once and says what Apple said, rather than waiting as if it were down', async () => {
  for (const status of [400, 401, 403, 404]) {
    const r = await phone({ onRead: answers(status) }, 'lift', '--build', '9.2', '--wait', '--fix');
    assert.deepEqual([r.code, r.waits, r.wrote], [1, 0, []], r.out);
    assert.match(r.out, new RegExp(`Lift: Apple refused the question \\(GET /v1/builds.* → ${status} Said ${status}`));
  }
  const busy = await phone({ onRead: (apple) => (apple.reads <= 3 ? answers(429)() : null) }, 'lift', '--wait');
  assert.deepEqual([busy.code, busy.waits], [0, 1], 'too many at once is waited out');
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
  const no = await phone({ testers: [], refuse: true }, 'lift', '--wait', '--fix');
  assert.deepEqual([no.wrote.length, no.code, no.waits], [1, 1, 0], no.out);
  assert.match(no.out, /Lift: Kevin isn’t in the group that gets build 9\.2, and Apple didn’t take the change \(.*409 No: \(an address\) can't be added\)/);
});
test('--fix: each kind of repair once, so a build that needs two gets both', async () => {
  const r = await phone({ groups: [{ id: 'g', inside: true, every: false }], testers: [his('NOT_INVITED')] }, 'lift', '--fix');
  assert.deepEqual(r.wrote, ['/v1/betaGroups/g/relationships/builds', '/v1/betaTesterInvitations'], r.out);
  assert.equal(r.code, 1, 'invited isn’t accepted');
  assert.match(r.out, /no Apple Account has accepted yet/);
});
test('--fix: when Apple’s lists are slow to show a repair, it waits for them and doesn’t make it again', async () => {
  const slow = await phone({ testers: [his('ACCEPTED', { group: null })], lag: 2 }, 'lift', '--wait', '--fix');
  // A minute after the repair, then two more while Apple's list catches up.
  assert.deepEqual([slow.wrote, slow.code, slow.waits], [['/v1/betaGroups/g/relationships/betaTesters'], 0, 3], slow.out);
  assert.match(slow.out, /isn’t in the group that gets build 9\.2, though this run already put that right; asking again in a minute/);
  // By hand, with no --wait, it says so rather than claiming the repair never happened.
  const now = await phone({ testers: [his('ACCEPTED', { group: null })], lag: 5 }, 'lift', '--fix');
  assert.deepEqual([now.wrote.length, now.code], [1, 1], now.out);
  assert.match(now.out, /Lift: Kevin isn’t in the group that gets build 9\.2, though this run already put that right: Apple’s lists may not show it yet/);
});
test('the other apps are read, and never changed or counted unless nothing was asked for', async () => {
  const r = await phone({ onRead: (apple, app) => (app === 'f' ? down() : null) }, 'lift', '--fix');
  assert.equal(r.code, 0, 'trouble reading Festival doesn’t spoil Lift');
  assert.match(r.out, /Lift[^]*He can open it[^]*Festival[^]*Apple didn’t answer/);
  const all = await phone({ testers: [] }, '--fix');
  assert.deepEqual([all.wrote, all.code], [[], 1]);
  for (const app of ['Lift', 'Festival']) assert.match(all.out, new RegExp(`^Not on his phone\\. ${app}: `, 'm'));
  assert.doesNotMatch(all.out + r.out, /secret/i, 'an app with no folder here stays out of the public logs');
});
test('on GitHub, each reason is a line GitHub shows on the run’s own page', async () => {
  const r = await phone({ testers: [] }, '--fix');
  const gh = await phone({ testers: [], env: { GITHUB_ACTIONS: 'true' } }, '--fix');
  assert.match(r.out, /^Not on his phone\. Lift: /m, 'a laptop gets plain words');
  for (const app of ['Lift', 'Festival']) assert.match(gh.out, new RegExp(`^::error title=Not on his phone::${app}: Kevin isn’t in the group`, 'm'));
  assert.doesNotMatch(gh.out, /^Not on his phone\./m);
});
test('the logs are public: no address and no name in them', async () => {
  const r = await phone({ testers: [his('INVITED'), his('INSTALLED', { id: 'u', email: FRIEND, first: 'Fri', last: 'End', has: ['9.1'] }), his('ACCEPTED', { id: 'v', email: 'else@example.com' })] }, 'lift');
  assert.doesNotMatch(r.out, /@|Own|Fri/);
  assert.match(r.out, /^ {2}build 9\.2: VALID, IN_BETA_TESTING;/m, 'no version from Apple is left out, not printed as undefined');
  for (const who of [/Kevin, at the address that owns the team: INVITED/, /somebody else on the team: INSTALLED, has build 9\.1/, /Kevin’s name, at another address: ACCEPTED/]) assert.match(r.out, who);
});
