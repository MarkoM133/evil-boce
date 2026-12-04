import { test } from 'node:test';
import assert from 'node:assert/strict';
import { SPECIAL_CORES, coresMadeBy, makersOf, coreText, corePicture } from '../js/special-cores.js';

const [ladybug, arrow] = SPECIAL_CORES;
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
  assert.notEqual(corePicture('ladybug'), corePicture('arrow'));
});
