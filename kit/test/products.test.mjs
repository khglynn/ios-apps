// What each app sells (apps/<app>/App/products.json): the ids follow one pattern, the words fit where Apple puts them, and Xcode's
// test store has the very same things.    node --test kit/test/products.test.mjs
import test from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { products, storekit, storekitFile } from '../store/products.mjs';

const ROOT = fileURLToPath(new URL('../..', import.meta.url));
const APPS = readdirSync(`${ROOT}/apps`).filter((app) => existsSync(`${ROOT}/apps/${app}/App/products.json`));
const SIZES = ['small', 'medium', 'large'];

test('every app that takes a tip sells the same three', () => {
  assert.deepEqual(APPS.sort(), ['eachie', 'festival', 'lift', 'voting']);          // Gut is only for him
  const shape = (app) => products(app).products.map(({ id, ...rest }) => ({ ...rest, id: id.replace(`.${app}.`, '.') }));
  for (const app of APPS) assert.deepEqual(shape(app), shape('lift'), app);
});

for (const app of APPS) {
  const { sheet, group, products: all, ...rest } = products(app);

  test(`${app}: ids are com.kevinhg.<app>.tip.monthly.<size>, for good once Apple has them`, () => {
    assert.deepEqual(all.map((one) => one.id), SIZES.map((size) => `com.kevinhg.${app}.tip.monthly.${size}`));
    const project = `${ROOT}/apps/${app}/project.yml`;
    if (existsSync(project)) assert.match(readFileSync(project, 'utf8'), new RegExp(`PRODUCT_BUNDLE_IDENTIFIER: com\\.kevinhg\\.${app}\\s`), 'its bundle id');
  });

  test(`${app}: a bigger tip is a higher level, so moving up starts at once and moving down waits for the month to end`, () => {
    assert.ok(all.every((one) => one.kind === 'monthly'));
    assert.deepEqual(all.map((one) => one.level), [3, 2, 1], 'small, medium, large');
  });

  test(`${app}: no amount is written down here, because this repo is public and Apple's price is the one that counts`, () => {
    assert.ok(all.every((one) => !('price' in one)));
  });

  test(`${app}: the words fit, and Apple takes them`, () => {
    for (const one of all) {
      assert.ok(one.name.length >= 2 && one.name.length <= 30, 'a name is 2 to 30 characters');
      assert.ok(one.about.length <= 45, 'a description is 45 at most');
      assert.match(one.name + one.about + group, /^[\x20-\x7e]+$/, 'no accents, emoji or curly quotes');
    }
    assert.deepEqual(Object.keys(rest), []);
  });

  test(`${app}: the sheet has every word it needs, and never asks for a cause`, () => {
    for (const word of ['button', 'title', 'words', 'line', 'privacy']) assert.ok(sheet[word]?.trim(), word);
    assert.match(sheet.privacy, /^https:\/\//);
    assert.match(sheet.line, /[.!]$/, 'a "Since December 2026." comes after it');
    // Raising money for a cause is another rule (3.2.2), and for a ballot guide another law.
    assert.doesNotMatch(`${sheet.button} ${sheet.title} ${sheet.line}`, /donat|contribut|support|fund|cause|charit/i);
    assert.doesNotMatch(sheet.words.replace('It isn’t a political donation', ''), /donat|contribut|support|fund|cause|charit/i);
  });

  test(`${app}: Xcode's test store has the same things`, () => {
    assert.equal(existsSync(storekitFile(app)) && readFileSync(storekitFile(app), 'utf8'), storekit(app), `run: node kit/store/products.mjs ${app}`);
  });
}
