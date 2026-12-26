#!/usr/bin/env node
// Can Kevin open it? Apple taking a build doesn't put it on his phone: Apple has to finish with it, a testing group has to get
// it, he has to be in that group, and he has to have accepted. This reads all of that back.
//
//   node kit/store/on-his-phone.mjs                      every app in apps/; changes nothing
//   node kit/store/on-his-phone.mjs lift                 the same, and only Lift decides whether it ends well
//   node kit/store/on-his-phone.mjs lift --build 261226.223 --wait --fix
//                                                        what kit/bin/testflight runs last: that build, once Apple has finished
//                                                        with it, putting Kevin in Lift's group if he isn't there
//
// It ends 0 only when he can open what it was asked about. What it can't see is his phone: Apple says an invite was accepted, not
// by which Apple Account, and TestFlight there may be signed in to another one.
//
// The runs' logs are public. Testers are told apart by what they are to the team, never by a name or an address.
import { readdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { api, get, getAll } from './apple.mjs';

// Only apps with a folder here (Festival has one, for its tips). One that isn't public yet stays out of the logs.
const OURS = readdirSync(new URL('../../apps/', import.meta.url)).map((name) => `com.kevinhg.${name}`);
// Apple usually takes 5 to 30 minutes over a build. The whole job has 45 (testflight.yml), and building takes about 5.
const MINUTE = 60 * 1000, PATIENCE = 35 * MINUTE;
const same = (a, b) => Boolean(a) && String(a).toLowerCase() === String(b).toLowerCase();
const unnamed = (text) => String(text).replace(/[^\s'"<(]+@[^\s'">)]+/g, '(an address)');
const day = (when) => (when ? `${new Date(when).toISOString().slice(0, 16).replace('T', ' ')} UTC` : 'a day Apple doesn’t say');

// ---- what Apple has ---------------------------------------------------------
export async function look(app) {
  const { data, included = [] } = await get(`/v1/builds?filter[app]=${app.id}&sort=-uploadedDate&limit=10&include=buildBetaDetail,preReleaseVersion,betaGroups`);
  const linked = (one, name) => [one.relationships?.[name]?.data ?? []].flat();
  const about = (one, name) => included.find((i) => linked(one, name).some((l) => l.type === i.type && l.id === i.id))?.attributes ?? {};
  const builds = data.map((b) => ({
    id: b.id, number: b.attributes.version, version: about(b, 'preReleaseVersion').version, processing: b.attributes.processingState, expired: b.attributes.expired,
    sent: b.attributes.uploadedDate, until: b.attributes.expirationDate, testing: about(b, 'buildBetaDetail').internalBuildState, groups: linked(b, 'betaGroups').map((g) => g.id),
  }));
  const groups = (await getAll(`/v1/apps/${app.id}/betaGroups?limit=200`)).map((g) => ({
    id: g.id, name: g.attributes.name, inside: g.attributes.isInternalGroup, every: g.attributes.hasAccessToAllBuilds, made: g.attributes.createdDate,
  }));
  const testers = new Map();
  const add = (t, group) => {
    const { email, firstName, lastName, state, appDevices } = t.attributes;
    if (!testers.has(t.id)) testers.set(t.id, { id: t.id, email, name: `${firstName} ${lastName}`, state, has: (appDevices ?? []).map((d) => d.appBuildVersion).filter(Boolean), groups: [] });
    if (group) testers.get(t.id).groups.push(group);
  };
  for (const g of groups) for (const t of await getAll(`/v1/betaGroups/${g.id}/betaTesters?limit=200`)) add(t, g.id);
  for (const t of await getAll(`/v1/betaTesters?filter[apps]=${app.id}&limit=200`)) add(t);
  return { builds, groups, testers: [...testers.values()] };
}

// ---- whether he can open it -------------------------------------------------
// `wait` is what Apple sorts out by itself in a while, `fix` what this script can put right.
export function judge({ builds, groups, testers }, kevin, wanted) {
  const no = (why, more) => ({ open: false, why, ...more });
  const b = wanted ? builds.find((x) => x.number === wanted) : builds.find((x) => x.processing === 'VALID') ?? builds[0];
  if (!b) return no(wanted ? `Apple doesn’t list build ${wanted} yet` : 'Apple has no build of it', { wait: Boolean(wanted) });
  const it = `build ${b.number}`;
  if (b.processing === 'PROCESSING') return no(`Apple is still working on ${it}`, { wait: true });
  if (b.processing !== 'VALID') return no(`Apple turned ${it} away (${b.processing}); its email to Kevin says why`);
  if (b.expired || b.testing === 'EXPIRED') return no(`${it} has expired, or somebody stopped it; a new build is the way back`);
  if (/EXPORT_COMPLIANCE/.test(b.testing)) return no(`Apple is holding ${it} over its encryption question (${b.testing}); ITSAppUsesNonExemptEncryption in kit/app.yml answers it`);
  if (b.testing === 'PROCESSING_EXCEPTION') return no(`Apple couldn’t get ${it} ready for testing (${b.testing})`);

  const inside = groups.filter((g) => g.inside), gets = inside.filter((g) => g.every || b.groups.includes(g.id));
  const hisIn = (some) => testers.find((t) => same(t.email, kevin.email) && t.groups.some((id) => some.some((g) => g.id === id)));
  const he = hisIn(gets), group = inside.find((g) => hisIn([g]));
  if (!he && group) return no(`Kevin’s group doesn’t get ${it}`, { fix: 'build', group, build: b });
  if (!gets.length) return no(`no testing group inside the team gets ${it}`, { fix: 'group' });
  if (!he) return no(`Kevin isn’t in the group that gets ${it}`, { fix: 'tester', group: gets[0] });
  if (b.testing !== 'IN_BETA_TESTING') return no(`Apple hasn’t given ${it} to his group yet (${b.testing})`, { wait: true });
  if (he.state === 'NOT_INVITED') return no('Kevin is in the group, and Apple never sent him the invite', { fix: 'invite', he });
  if (he.state === 'INVITED') return no('Apple has invited Kevin, and no Apple Account has accepted yet. That tap is his: the invite’s View in TestFlight button, on his phone');
  if (!['ACCEPTED', 'INSTALLED'].includes(he.state)) return no(`Apple says Kevin’s invite is ${he.state ?? 'in no state at all'}`);
  return { open: true, why: he.has.includes(b.number) ? `Kevin has ${it}` : `${it} is there for Kevin in TestFlight${he.has.length ? `; he has ${he.has.join(', ')}` : ''}` };
}

// ---- in words ---------------------------------------------------------------
export function tell(app, { builds, groups, testers }, team, kevin) {
  const who = (t) => (same(t.email, kevin.email) ? 'Kevin, at the address that owns the team' : same(t.name, kevin.name) ? 'Kevin’s name, at another address'
    : team.some((u) => same(u.email, t.email)) ? 'somebody else on the team' : 'somebody outside the team');
  const called = (g) => (g.inside ? `“${g.name}”` : 'a group outside the team');
  return [
    `${app.attributes.name} (${app.attributes.bundleId})`,
    ...(builds.length ? builds.slice(0, 5).map((b) => `  build ${b.number}${b.version ? `, version ${b.version}` : ''}: ${b.processing}, ${b.testing}${b.expired ? ', EXPIRED' : ''}; sent ${day(b.sent)}, opens until ${day(b.until)}`) : ['  no build']),
    ...(groups.length ? groups.map((g) => `  group ${called(g)}, made ${day(g.made)}, ${g.every ? 'gets every build' : `gets the builds it’s given: ${builds.filter((b) => b.groups.includes(g.id)).map((b) => b.number).join(', ') || 'none of these'}`}`) : ['  no testing group']),
    ...(testers.length ? testers.map((t) => `  tester: ${who(t)}: ${t.state ?? 'no state given'}${t.has.length ? `, has build ${t.has.join(', ')}` : ''}; in ${groups.filter((g) => t.groups.includes(g.id)).map(called).join(' and ') || 'no group'}`) : ['  no tester']),
  ];
}

// ---- putting him in ---------------------------------------------------------
// Only ever Kevin, the team's account holder. Apple emails him the invite.
async function put(app, { fix, group, he, build }, testers, kevin) {
  const link = (type, id) => ({ data: { type, id } });
  if (fix === 'build') return api('POST', `/v1/betaGroups/${group.id}/relationships/builds`, { data: [{ type: 'builds', id: build.id }] });
  if (fix === 'invite') return api('POST', '/v1/betaTesterInvitations', { data: { type: 'betaTesterInvitations', relationships: { app: link('apps', app.id), betaTester: link('betaTesters', he.id) } } });
  const into = group ?? (await api('POST', '/v1/betaGroups', { data: { type: 'betaGroups', attributes: { name: 'Kevin', isInternalGroup: true, hasAccessToAllBuilds: true }, relationships: { app: link('apps', app.id) } } })).data;
  const known = testers.find((t) => same(t.email, kevin.email));
  if (known) return api('POST', `/v1/betaGroups/${into.id}/relationships/betaTesters`, { data: [{ type: 'betaTesters', id: known.id }] });
  return api('POST', '/v1/betaTesters', { data: { type: 'betaTesters', attributes: { email: kevin.email, firstName: kevin.first, lastName: kevin.last }, relationships: { betaGroups: { data: [{ type: 'betaGroups', id: into.id }] } } } });
}

export async function main(args, { pause = (ms) => new Promise((r) => setTimeout(r, ms)) } = {}) {
  const at = args.indexOf('--build'), build = at < 0 ? null : args[at + 1];
  const asked = args.filter((a, i) => !a.startsWith('--') && (at < 0 || i !== at + 1)).map((name) => `com.kevinhg.${name}`);
  const team = (await getAll('/v1/users?limit=200')).map(({ attributes: u }) => ({ email: u.username, first: u.firstName, last: u.lastName, name: `${u.firstName} ${u.lastName}`, roles: u.roles }));
  const kevin = team.find((u) => u.roles.includes('ACCOUNT_HOLDER'));
  if (!kevin) throw new Error('Apple names nobody as the team’s account holder');
  const apps = (await getAll('/v1/apps?limit=200')).filter((a) => OURS.includes(a.attributes.bundleId));
  for (const id of asked) if (!apps.some((a) => a.attributes.bundleId === id)) throw new Error(`Apple has no app called ${id}`);
  console.log(`${team.length} on the team, ${apps.length} apps`);

  const wrong = [];
  for (const app of apps.sort((a, b) => asked.includes(b.attributes.bundleId) - asked.includes(a.attributes.bundleId))) {
    const mine = asked.includes(app.attributes.bundleId), until = Date.now() + (mine && args.includes('--wait') ? PATIENCE : 0);
    // Each kind of repair is made once. Seeing the same one wanted again means Apple's lists haven't caught up, so it waits.
    let seen = { builds: [], groups: [], testers: [] }, said;
    const mayFix = mine && args.includes('--fix'), made = new Set();
    for (;;) {
      try { seen = await look(app); said = judge(seen, kevin, mine ? build : null); } catch (e) {
        // Too busy, Apple's own trouble or no network is waited out. Any other refusal means the question is wrong: say so now.
        const passing = !e.status || e.status === 429 || e.status >= 500;
        said = { open: false, why: `Apple ${passing ? 'didn’t answer' : 'refused the question'} (${unnamed(e.message)})`, wait: passing };
      }
      const again = made.has(said.fix);
      if (said.fix && mayFix && !again) {
        made.add(said.fix);
        console.log([...tell(app, seen, team, kevin), `  ${said.why}: putting that right`].join('\n'));
        try { await put(app, said, seen.testers, kevin); } catch (e) {
          said = { open: false, why: `${said.why}, and Apple didn’t take the change (${unnamed(e.message)})` };
          break;
        }
        await pause(MINUTE);    // for Apple's own lists to catch up
      } else if ((said.wait || again) && Date.now() < until) {
        console.log(`${said.why}${again ? ', though this run already put that right' : ''}; asking again in a minute`);
        await pause(MINUTE);
      } else {
        if (again) said.why += ', though this run already put that right: Apple’s lists may not show it yet';
        break;
      }
    }
    console.log([...tell(app, seen, team, kevin), `  → ${said.open ? 'He can open it' : 'He CAN’T open it'}: ${said.why}.`].join('\n'));
    if (!said.open && (mine || !asked.length)) wrong.push(`${app.attributes.name}: ${said.why}`);
  }
  for (const one of wrong) loud(one);
  return wrong.length ? 1 : 0;
}
// GitHub shows an ::error:: line on the run's own page, so nobody has to open the log to know why it's red.
const loud = (why) => console.log(`${process.env.GITHUB_ACTIONS ? '::error title=Not on his phone::' : 'Not on his phone. '}${why}`);

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  main(process.argv.slice(2)).then((code) => { process.exitCode = code; }, (e) => { loud(`couldn’t ask Apple: ${unnamed(e.message)}`); process.exitCode = 1; });
}
