import { test } from 'node:test';
import assert from 'node:assert/strict';
import { buildPack, manualPart, cardText, MANUAL_START, MANUAL_END } from '../tools/design-pack.mjs';

const db = {
  version: 3,
  cards: [
    { id: 'XX1-001', name: 'Hero A', type: 'Hero', color: 'Red', stats: { hp: 8, dmg: 3, pwr: 2000, rng: 2, kb: 1 }, wt: 2, traits: ['Crew', 'Sword'], aliases: ['A'], abilityNames: ['Slash'], text: 'Battle Phase: Hero A gets\n+1000 Power.' },
    { id: 'XX1-002', name: 'Evo A', type: 'Evolution', color: 'Red', hero: 'Hero A', evo: 1, cost: 2, stats: { hp: 10, dmg: 4, pwr: 3000, rng: 2, kb: 1 }, traits: ['Crew'], text: '' },
    { id: 'XX1-003', name: 'Cut', type: 'Action', color: 'Red', cost: 1, bonus: { pwr: 2000 }, traits: ['A'], text: 'Battle Phase:' },
    { id: 'XX1-004', name: 'Blade', type: 'Equipment', color: 'None', bonusColors: ['Red'], cost: 2, traits: ['Sword'], text: 'The equipped Hero gets +1 DMG.\nRed Bonus: They get an additional +1 DMG.' },
    { id: 'XX1-005', name: 'Shout', type: 'Action', color: 'Red', cost: 2, traits: ['General'], text: 'Preroll Phase: Gain 1 Energy.' },
    { id: 'Stage-001', name: 'Field', type: 'Stage', text: 'Each Hero on this Stage gets +1000 Power.\nTerrain: Ice', terrain: 'Ice' },
    { id: 'Core-001', name: '+2000 Power', type: 'Core', traits: ['Buff'], bonus: { pwr: 2000 } },
    { id: 'XX1-099', name: 'Gone', type: 'Action', color: 'Red', cost: 1, traits: ['A'], text: 'x', deleted: true },
  ],
};
const sets = [{ code: 'XX1', name: 'Test Set' }];

test('a hand line break inside a sentence becomes a space, a new effect a new line', () => {
  assert.equal(cardText('Battle Phase: Hero A gets\n+1000 Power.\nRed Bonus: more.'), 'Battle Phase: Hero A gets +1000 Power.\nRed Bonus: more.');
});

test('cards come grouped by set and hero, with the first tag marked and deleted cards left out', () => {
  const md = buildPack({ db, sets, gameVersion: '9.9.9', manual: 'Pravila ovdje.', now: new Date('2026-11-07T10:00:00Z') });
  assert.match(md, /karte verzija 3, 7 karata, igra 9\.9\.9/);
  assert.match(md, /### Set XX1: Test Set/);
  const hero = md.indexOf('#### Hero A (Red)');
  const trait = md.indexOf('#### Tag Sword');
  const general = md.indexOf('#### General');
  assert.ok(hero > 0 && general > hero && trait > general, 'hero first, then General and trait groups');
  // The hero's evolution and its signature card sit in its group.
  assert.ok(md.indexOf('XX1-002 Evo A') > hero && md.indexOf('XX1-003 Cut') > hero && md.indexOf('XX1-003 Cut') < general);
  assert.match(md, /Tagovi: \*\*A\*\* \(prvi\)/);
  assert.match(md, /Colorless \(bonus: Red\)/);
  assert.match(md, /Bonus kvadratići: \+2000 Power/);
  assert.doesNotMatch(md, /XX1-099/);
  // A stage's terrain is a field, not repeated in its text.
  assert.match(md, /Teren: Ice/);
  assert.doesNotMatch(md, /Terrain: Ice/);
  assert.match(md, /\| Hero A \| Red \| 1 \| 1 \|/, 'one own card and one evolution');
});

test('the hand-written rules survive a rebuild', () => {
  const first = buildPack({ db, sets, gameVersion: '1', manual: '\nRučni sažetak pravila.\n' });
  assert.ok(first.includes(`${MANUAL_START}\nRučni sažetak pravila.\n${MANUAL_END}`));
  const again = buildPack({ db, sets, gameVersion: '2', manual: manualPart(first) });
  assert.ok(again.includes('Ručni sažetak pravila.'));
  assert.equal(manualPart('no markers here'), '');
});

test('drafts from Card Studio get their own section: new cards by set, changes to published cards, and no section without drafts', () => {
  const drafts = {
    'XX1-006': { name: 'Borrowed', type: 'Evolution', color: 'Red', hero: 'Hero A', evo: 1, cost: 3, tempTurns: 2, stats: { hp: 0, dmg: 3, pwr: 4000, rng: 2, kb: 3 }, traits: ['Crew'], text: 'Hero A stays at 0 HP.', new: true, status: 'draft', who: 'Marko' },
    'XX1-007': { name: 'Spark', type: 'Action', token: true, color: 'Red', cost: 0, traits: ['A'], text: 'Battle Phase: Your Hero gets +1 DMG.', new: true, status: 'done' },
    'Stage-002': { name: 'Ruins', type: 'Stage', text: 'Abilities do not work.\nTerrain: Mirror', terrain: 'Mirror', introducedIn: 'XX1', new: true, status: 'draft' },
    'XX1-003': { cost: 2, status: 'draft', who: 'Marko' },
    'XX1-005': { art: 'art/XX1-005.png', who: 'Marko' },
    'XX1-008': { name: 'Dropped', type: 'Action', new: true, deleted: true },
  };
  const md = buildPack({ db, sets, gameVersion: '1', manual: 'x', drafts });
  const part = md.slice(md.indexOf('## 2a. Nacrti'), md.indexOf('## 3. Brojke'));
  assert.match(part, /### Novo u setu XX1: Test Set \(3\)/, 'the new Stage counts with the set it was introduced in');
  assert.match(part, /\*\*XX1-006 Borrowed\*\* · Evolution · Red · razina 1 · baza Hero A · Temporary 2 · cost 3\n/);
  assert.match(part, /\*\*XX1-007 Spark\*\* · Action · Token · Red · cost 0 · \*Ready\*/);
  assert.match(part, /\*\*Stage-002 Ruins\*\* · Stage\n {2}Teren: Mirror/);
  assert.match(part, /### Izmjene objavljenih karata \(1\)/, 'a draft that only changes the look is not a change for the chat');
  assert.match(part, /\*\*XX1-003 Cut\*\* · Action · Red · cost 2\n[^]*?Mijenja: cost/);
  assert.doesNotMatch(part, /Dropped|Shout/);
  // The published part and the balance numbers stay as published.
  assert.match(md.slice(0, md.indexOf('## 2a. Nacrti')), /\*\*XX1-003 Cut\*\* · Action · Red · cost 1/);
  assert.doesNotMatch(buildPack({ db, sets, gameVersion: '1', manual: 'x', drafts: {} }), /## 2a\. Nacrti/);
  assert.doesNotMatch(buildPack({ db, sets, gameVersion: '1', manual: 'x' }), /## 2a\. Nacrti/);
});
