import { test } from 'node:test';
import assert from 'node:assert/strict';
import { suggestOrder, keepOrder, savedOrder, openOrder, renameOrder, moveCards, moveGroup, newCodes, orderPlan } from '../js/card-order.js';

const sets = [
  { code: 'OX1', number: 1, series: 'Other' },
  { code: 'AA1', number: 2, series: 'Testland' },
  { code: 'AA2', number: 3, series: 'Testland' },
  { code: 'AA3', number: 4, series: 'Testland' },
];
const card = (id, type, tags, more = {}) => ({ id, type, name: id, traits: tags, ...more });
const base = [
  card('OX1-001', 'Action', ['Fist']),
  card('AA1-001', 'Hero', ['Knight', 'Mage'], { name: 'Ann' }),
  card('AA1-002', 'Hero', ['Mage'], { name: 'Bob', aliases: ['Bobby'] }),
  card('AA1-003', 'Action', ['Mage & Ann']), // Ann's card: it doesn't count as the first Mage card
  card('AA1-004', 'Action', ['Knight']),
  card('AA1-005', 'Action', ['Sage & Fist']),
  card('AA1-006', 'Action', ['Mage']),
];
const draft = [
  card('AA2-001', 'Action', ['Fist']),
  card('AA2-002', 'Action', ['General']),
  card('AA2-003', 'Action', ['Bobby']),
  card('AA2-004', 'Action', ['Dragon']),
  card('AA2-005', 'Evolution', ['Mage', 'Dragon'], { hero: 'Ann' }),
  card('AA2-006', 'Action', ['Mage']),
  card('AA2-007', 'Hero', ['Knight'], { name: 'Cid' }),
  card('AA2-008', 'Action', ['Ann']),
  card('AA2-009', 'Action', ['Knight & Mage']),
  card('AA2-010', 'Action', ['Brand new']),
  card('AA2-011', 'Action', []),
];
const suggest = (cards = draft, set = 'AA2') => suggestOrder({ set, sets, cards: [...base, ...cards], ids: cards.filter(c => c.id.startsWith(set)).map(c => c.id) });
const show = groups => groups.map(g => `${g.name}: ${g.ids.map(id => id.slice(4)).join(' ')}`);

test('heroes, their cards, then main tags as they first showed in the series, General last', () => {
  assert.deepEqual(show(suggest()), [
    'Heroes: 007',
    'Ann: 008 005 004', // her cards, her evolution, the cards of the tag only it carries
    'Bob: 003',
    'Knight: 009',
    'Fist: 001', // the second tag of AA1-005 counts; the other series' card doesn't
    'Mage: 006',
    'Brand new: 010',
    'General: 002 011',
  ]);
});

test('a later set does not decide the order of an earlier one', () => {
  const later = [card('AA3-001', 'Action', ['Zed']), card('AA3-002', 'Action', ['Yak'])];
  const now = [card('AA2-001', 'Action', ['Yak']), card('AA2-002', 'Action', ['Zed'])];
  assert.deepEqual(show(suggestOrder({ set: 'AA2', sets, cards: [...base, ...later, ...now], ids: ['AA2-001', 'AA2-002'] })), ['Yak: 001', 'Zed: 002']);
});

test('codes run from 001 and step over published ones; tokens follow their maker', () => {
  const groups = [{ key: 'a', ids: ['AA2-005', 'AA2-002'] }, { key: 'b', ids: ['AA2-004'] }];
  assert.deepEqual([...newCodes({ set: 'AA2', groups, published: new Set(['AA2-001', 'AA2-003']) }).values()], ['AA2-002', 'AA2-004', 'AA2-005']);
  assert.deepEqual(Object.fromEntries(orderPlan({ set: 'AA2', groups, tokens: ['AA2-005-1', 'AA2-009-1'] })), { 'AA2-005': 'AA2-001', 'AA2-004': 'AA2-003', 'AA2-005-1': 'AA2-001-1' });
});

test('a set in order has nothing to change', () => {
  const plan = orderPlan({ set: 'AA2', groups: suggest() });
  const after = draft.map(c => ({ ...c, id: plan.get(c.id) ?? c.id }));
  assert.equal(orderPlan({ set: 'AA2', groups: suggest(after) }).size, 0);
});

test('cards move together, to another group, and onto themselves', () => {
  const groups = [{ key: 'a', ids: ['1', '2', '3'] }, { key: 'b', ids: ['4'] }];
  assert.deepEqual(moveCards(groups, ['3', '1'], 'b', '4').map(g => g.ids), [['2'], ['1', '3', '4']]);
  assert.deepEqual(moveCards(groups, ['1', '2'], 'a', '2').map(g => g.ids), [['1', '2', '3'], ['4']]);
  assert.deepEqual(moveCards(groups, ['4'], 'a').map(g => g.ids), [['1', '2', '3', '4']], 'an empty group goes');
  assert.deepEqual(moveGroup(groups, 'b', 0).map(g => g.key), ['b', 'a']);
  assert.deepEqual(moveGroup(groups, 'a', 2).map(g => g.key), ['b', 'a']);
  assert.equal(moveGroup(groups, 'a', 1), groups);
});

test('what was moved by hand stays when the set is ordered again, and a new card goes to the end of its group', () => {
  let groups = moveGroup(suggest(), 't:Mage', 1);
  groups = moveCards(groups, ['AA2-001'], 'h:Bob', 'AA2-003');
  const plan = orderPlan({ set: 'AA2', groups });
  const saved = savedOrder(groups, new Set(['AA2-001']), plan);
  const after = draft.map(c => ({ ...c, id: plan.get(c.id) ?? c.id }));
  const again = openOrder(saved, suggest(after));
  assert.equal(orderPlan({ set: 'AA2', groups: again.groups }).size, 0, 'nothing to change');
  assert.deepEqual(again.hand, new Set([plan.get('AA2-001') ?? 'AA2-001']));

  const more = [...after, card('AA2-012', 'Action', ['Ann']), card('AA2-013', 'Action', ['Sage'])];
  const third = openOrder(saved, suggest(more)).groups;
  assert.equal(third.find(g => g.key === 'h:Ann').ids.at(-1), 'AA2-012');
  assert.deepEqual(third.map(g => g.name), ['Heroes', 'Mage', 'Ann', 'Bob', 'Knight', 'Sage', 'Brand new', 'General']);
});

test('a card thrown away leaves, one with a new tag changes group unless it was put there by hand', () => {
  const groups = [{ key: 'a', ids: ['1', '2'] }, { key: 'b', ids: ['3', '4'] }];
  const fresh = [{ key: 'a', name: 'a', ids: ['1', '3', '4'] }];
  assert.deepEqual(keepOrder(groups, new Set(['4']), fresh).map(g => [g.key, g.ids]), [['a', ['1', '3']], ['b', ['4']]]);
});

test('a card moved on its own later keeps the place of its code', () => {
  const doc = { sets: { AA2: { groups: [{ key: 't:Mage', ids: ['AA2-001', 'AA2-002', 'AA2-003'] }], hand: ['AA2-003'] } } };
  const moved = renameOrder(doc, new Map([['AA2-003', 'AA2-001'], ['AA2-001', 'AA2-002'], ['AA2-002', 'AA2-003']]));
  assert.deepEqual(moved.sets.AA2.hand, ['AA2-001']);
  const cards = [1, 2, 3].map(n => card(`AA2-00${n}`, 'Action', ['Mage']));
  assert.equal(orderPlan({ set: 'AA2', groups: openOrder(moved.sets.AA2, suggest(cards)).groups }).size, 0);
});
