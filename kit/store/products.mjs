#!/usr/bin/env node
// node kit/store/products.mjs <app>: from the app's products.json, writes the file Xcode's test store reads
// (apps/<app>/store/Products.storekit) and prints what to type into App Store Connect. It talks to nobody.
// What a tip costs isn't in this repo: Apple holds it, and the app shows what Apple says. The test store's amounts are made up.
import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const at = (app, file) => fileURLToPath(new URL(`../../apps/${app}/${file}`, import.meta.url));
export const products = (app) => JSON.parse(readFileSync(at(app, 'App/products.json'), 'utf8'));
export const storekitFile = (app) => at(app, 'store/Products.storekit');
const short = (text) => createHash('sha256').update(text).digest('hex').slice(0, 8).toUpperCase();

const madeUp = (one) => ({ 1: '3.33', 2: '2.22', 3: '1.11' })[one.level] ?? '1.11';

export function storekit(app) {
  const { group, products: all } = products(app), groupID = short(`com.kevinhg.${app} ${group}`);
  const common = (one) => ({
    displayPrice: madeUp(one), familyShareable: false, internalID: short(one.id),
    localizations: [{ description: one.about, displayName: one.name, locale: 'en_US' }],
    productID: one.id, referenceName: one.name,
  });
  const monthly = all.filter((one) => one.kind === 'monthly').map((one) => ({
    adHocOffers: [], codeOffers: [], ...common(one), groupNumber: one.level, introductoryOffer: null,
    recurringSubscriptionPeriod: 'P1M', subscriptionGroupID: groupID, type: 'RecurringSubscription', winbackOffers: [],
  }));
  return `${JSON.stringify({
    identifier: short(app),
    nonRenewingSubscriptions: [],
    products: all.filter((one) => one.kind !== 'monthly').map((one) => ({ ...common(one), type: one.kind === 'tip' ? 'Consumable' : 'NonConsumable' })),
    settings: { _failTransactionsEnabled: false, _locale: 'en_US', _storefront: 'USA', _storeKitErrors: [] },
    subscriptionGroups: monthly.length ? [{ id: groupID, localizations: [], name: group, subscriptions: monthly }] : [],
    version: { major: 4, minor: 0 },
  }, null, 2)}\n`;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const app = process.argv[2];
  if (!app) { console.error('which app?'); process.exit(2); }
  writeFileSync(storekitFile(app), storekit(app));
  const { group, products: all } = products(app);
  console.log(`${app}: wrote ${storekitFile(app)}\n\nIn App Store Connect, Monetization > Subscriptions: a group called "${group}", and in it\n`);
  for (const one of all) console.log(`  ${one.id}\n    level ${one.level}, 1 month, "${one.name}", "${one.about}", Family Sharing off\n`);
}
