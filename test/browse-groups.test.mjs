import { test } from 'node:test';
import assert from 'node:assert/strict';
import { heroGroups, groupedOrder } from '../js/browse-groups.js';

const hyunckel = { id: 'DQ1-004', type: 'Hero', name: 'Hyunckel' };
const dai = { id: 'DQ1-001', type: 'Hero', name: 'Dai' };
const spear = { id: 'DQ2-013', type: 'Evolution', name: 'Hyunckel, Dark Armor Spear', hero: 'Hyunckel', evo: 1 };
const armor = { id: 'DQ1-030', type: 'Evolution', name: 'Hyunckel, Armor', hero: 'Hyunckel', evo: 2 };
const fist = { id: 'DQ2-007', type: 'Evolution', name: 'Dai, Fist Crest', hero: 'Dai', evo: 1 };
const action = { id: 'DQ1-020', type: 'Action', name: 'Slash' };

test('an evolution from another set goes behind its hero, by level', () => {
  const groups = heroGroups([dai, hyunckel, armor, action, fist, spear]);
  assert.deepEqual(groups.map(g => [g.card.id, g.evos.map(e => e.id)]), [
    ['DQ1-001', ['DQ2-007']],
    ['DQ1-004', ['DQ2-013', 'DQ1-030']],
    ['DQ1-020', []],
  ]);
  assert.deepEqual(groupedOrder(groups).map(c => c.id), ['DQ1-001', 'DQ2-007', 'DQ1-004', 'DQ2-013', 'DQ1-030', 'DQ1-020']);
});

test('an evolution whose hero is filtered out stays where it was', () => {
  const groups = heroGroups([dai, action, spear, fist]);
  assert.deepEqual(groups.map(g => [g.card.id, g.evos.length]), [['DQ1-001', 1], ['DQ1-020', 0], ['DQ2-013', 0]]);
});

test('nothing is lost or doubled', () => {
  const list = [spear, action, hyunckel, fist, armor, dai];
  const out = groupedOrder(heroGroups(list));
  assert.equal(out.length, list.length);
  assert.deepEqual(new Set(out), new Set(list));
});
