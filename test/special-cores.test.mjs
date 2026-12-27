import { test } from 'node:test';
import assert from 'node:assert/strict';
import { SPECIAL_CORES, coresMadeBy, makersOf, coreText, corePicture } from '../js/special-cores.js';

const [ladybug, arrow, meal] = SPECIAL_CORES;
const cards = [
  { id: 'JO1-048', name: 'Silver Chariot Requiem', fx: 'POSTROLL RANGE: SWAP_BODIES; ARROW_CORE' },
  { id: 'JO1-046', name: 'Ladybug Brooch', fx: 'PASSIVE: HEAL_MOD EQUIPPED 1 ABILITY\nPOSTROLL OPTIONAL RANGE: SACRIFICE; LADYBUG' },
  { id: 'JO1-009', name: 'Old', fx: 'LADYBUG', deleted: true },
  { id: 'OP1-001', name: 'Luffy', fx: 'ROLL: DMG +1' },
  { id: 'JO1-010', name: 'Later', fx: 'END: ladybug' },
];

test('a card makes the special cores its fx places', () => {
  assert.deepEqual(coresMadeBy(cards[0]).map(s => s.key), ['arrow']);
  assert.deepEqual(coresMadeBy(cards[1]).map(s => s.key), ['ladybug']);
  assert.deepEqual(coresMadeBy(cards[3]), []);
  assert.deepEqual(coresMadeBy({}), []);
});

test('a meal is a special core too: a cook of the player\'s choice or a random one makes it (2026-12-27)', () => {
  const cooks = [{ id: 'TS1-002', fx: 'END: MEAL RANDOM FOR {Miller}' }, { id: 'TS1-001', fx: 'POSTROLL RANGE: MEAL 2' }, { id: 'TS1-003', fx: 'POSTROLL: HEAL SELF 2' }];
  assert.deepEqual(makersOf(meal, cooks).map(c => c.id), ['TS1-001', 'TS1-002']);
  assert.deepEqual(coresMadeBy(cooks[0]).map(s => s.name), ['Meal']);
  assert.equal(coreText(meal, [{ name: 'Meal', text: 'A plate.' }]), 'A plate.');
});

test('a word that only contains the fx word does not count', () => {
  assert.deepEqual(coresMadeBy({ fx: 'POSTROLL: ARROW_CORES' }), []);
  assert.deepEqual(coresMadeBy({ fx: 'POSTROLL: LADYBUGS' }), []);
});

test('makers of a special core: live cards in code order', () => {
  assert.deepEqual(makersOf(ladybug, cards).map(c => c.id), ['JO1-010', 'JO1-046']);
  assert.deepEqual(makersOf(arrow, cards).map(c => c.id), ['JO1-048']);
  assert.deepEqual(makersOf(arrow, null), []);
});

test('the text comes from the Words term of the same name', () => {
  const terms = [{ name: 'arrow core', text: ' Ends every body swap. ' }, { name: 'Ladybug Core' }];
  assert.equal(coreText(arrow, terms), 'Ends every body swap.');
  assert.equal(coreText(ladybug, terms), '');
  assert.equal(coreText(arrow, undefined), '');
});

test('each special core has a picture', () => {
  for (const s of SPECIAL_CORES) {
    const u = corePicture(s.key);
    assert.match(u, /^data:image\/svg\+xml;utf8,/);
    assert.match(decodeURIComponent(u), /<svg[^>]*>.*<\/svg>$/);
  }
  assert.equal(new Set(SPECIAL_CORES.map(s => corePicture(s.key))).size, SPECIAL_CORES.length);
});
