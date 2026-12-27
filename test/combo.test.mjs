import { test } from 'node:test';
import assert from 'node:assert/strict';
import { decorate, comboColors, combosOf, isIngredient, comboProblems, touchedIngredients, nextComboId, ingredientList, ingredientTypes, isTable } from '../js/combo.js';
import { applyDrafts } from '../js/importer.js';
import { DECK_TYPES } from '../js/parse.js';

const cards = [
  { id: 'OP1-024', name: 'Thunder Bagua', type: 'Action', color: 'Blue' },
  { id: 'OP1-031', name: 'Ikoku', type: 'Action', color: 'Green' },
  { id: 'OP1-012', name: 'Wado Ichimonji', type: 'Equipment', color: 'Yellow' },
  { id: 'OP1-009', name: 'Observation Haki', type: 'Action', color: 'None' },
  { id: 'CB-001', name: 'Conquest of the Sea', type: 'Combo', ingredients: ['OP1-024', 'OP1-031'], extraCost: 2, introducedIn: 'OP1' },
];

test('a combo takes the colours and names of its two cards; its cards get the spark', () => {
  const c = decorate(cards[4], cards);
  assert.deepEqual(c.comboColors, ['Blue', 'Green']);
  assert.deepEqual(c.ingredientNames, ['Thunder Bagua (OP1-024)', 'Ikoku (OP1-031)']);
  assert.equal(decorate(cards[0], cards).comboMark, true);
  assert.equal(decorate(cards[2], cards).comboMark, undefined, 'not an ingredient: no spark');
  assert.ok(isIngredient(cards, 'OP1-031'));
  assert.deepEqual(combosOf(cards, 'OP1-024').map(c => c.id), ['CB-001']);
});

test('colourless cards add no colour; two of the same colour are one', () => {
  assert.deepEqual(comboColors(cards, { ingredients: ['OP1-009', 'OP1-024'] }), ['Blue']);
  assert.deepEqual(comboColors(cards, { ingredients: ['OP1-024', 'OP1-024'] }), ['Blue']);
  assert.deepEqual(comboColors(cards, { ingredients: ['OP1-009'] }), ['None']);
});

test('a combo needs two Action or Assist cards and an X; the same card twice is a pair too (2026-11-21)', () => {
  assert.deepEqual(comboProblems(cards, cards[4]), []);
  assert.match(comboProblems(cards, { ingredients: ['OP1-024', ''], extraCost: 1 })[0], /two or three/);
  assert.match(comboProblems(cards, { ingredients: ['OP1-024', ''], extraCost: 1, comboKind: 'team' })[0], /exactly two/);
  assert.deepEqual(comboProblems(cards, { ingredients: ['OP1-024', 'OP1-024'], extraCost: 1 }), []);
  assert.match(comboProblems(cards, { ingredients: ['OP1-024', 'OP1-012'], extraCost: 1 })[0], /only Action and Assist/);
  assert.match(comboProblems(cards, { ingredients: ['OP1-024', 'OP1-031'] })[0], /extra cost/);
});

test('changing a combo touches its old and new cards; codes count up', () => {
  assert.deepEqual(touchedIngredients({ ingredients: ['A', 'B'] }, { ingredients: ['B', 'C'] }), ['A', 'B', 'C']);
  assert.equal(nextComboId(cards), 'CB-002');
  assert.equal(nextComboId([]), 'CB-001');
});

test('Publish keeps the combo fields, makes the combo landscape, and a combo never counts as a deck card', () => {
  const db = { version: 3, cards: cards.slice(0, 4) };
  const { db: next } = applyDrafts(db, { 'CB-001': { new: true, ...cards[4], text: 'Battle Phase: x' } });
  const cb = next.cards.find(c => c.id === 'CB-001');
  assert.deepEqual(cb.ingredients, ['OP1-024', 'OP1-031']);
  assert.equal(cb.extraCost, 2);
  assert.equal(cb.introducedIn, 'OP1');
  assert.equal(cb.landscape, true);
  assert.equal(DECK_TYPES.includes('Combo'), false);
});

test('a solo combo may take three cards for no extra energy, a team combo never (Marko 2026-12-27)', () => {
  const three = { type: 'Combo', ingredients: ['OP1-024', 'OP1-031', 'OP1-024'], extraCost: 0 };
  assert.deepEqual(comboProblems(cards, three), []);
  assert.match(comboProblems(cards, { ...three, comboKind: 'team' })[0], /exactly two/);
  assert.match(comboProblems(cards, { ...three, ingredients: [...three.ingredients, 'OP1-031'] })[0], /two or three/);
});

test('a token is never part of a combo (GDD 10, 2026-11-14)', () => {
  const cards = [{ id: 'A1', name: 'One', type: 'Action', color: 'Red' }, { id: 'A1-1', name: 'Spark', type: 'Action', color: 'Red', token: true }];
  assert.match(comboProblems(cards, { ingredients: ['A1', 'A1-1'], extraCost: 1 }).join(' '), /token/);
});

test('a table combo is two or three different Assists and Equipment, paid for on its own (Marko 2026-12-26)', () => {
  const on = [...cards, { id: 'OP1-013', name: 'Sandai Kitetsu', type: 'Equipment', color: 'None' }, { id: 'OP1-014', name: 'Enma', type: 'Equipment', color: 'None' },
    { id: 'OP1-010', name: 'Rayleigh', type: 'Assist', color: 'Red' }];
  const c = (ingredients, x = 3) => ({ id: 'CB-009', type: 'Combo', comboKind: 'table', ingredients, extraCost: x });
  assert.deepEqual(comboProblems(on, c(['OP1-012', 'OP1-013', 'OP1-014'])), []);
  assert.deepEqual(comboProblems(on, c(['OP1-010', 'OP1-014'])), []);
  assert.match(comboProblems(on, c(['OP1-012', '']))[0], /two or three/);
  assert.match(comboProblems(on, c(['OP1-012', 'OP1-012']))[0], /different/);
  assert.match(comboProblems(on, c(['OP1-012', 'OP1-024']))[0], /only Assist and Equipment/);
  assert.match(comboProblems(on, { ...c(['OP1-012', 'OP1-013']), extraCost: undefined })[0], /No cost/);
  assert.equal(isTable(c([])), true);
  assert.equal(isTable(cards[4]), false);
  assert.deepEqual(ingredientTypes('table'), ['Assist', 'Equipment']);
  assert.deepEqual(ingredientTypes(null), ['Action', 'Assist']);
  // The third place is kept only when it is filled, and never for a team combo.
  assert.deepEqual(ingredientList(['A', 'B', 'C'], 'table'), ['A', 'B', 'C']);
  assert.deepEqual(ingredientList(['A', 'B', ''], 'table'), ['A', 'B']);
  assert.deepEqual(ingredientList(['A', 'B', 'C'], 'team'), ['A', 'B']);
  assert.deepEqual(ingredientList(['A', 'B', 'C'], undefined), ['A', 'B', 'C']);
  assert.deepEqual(ingredientList(undefined, 'solo'), ['', '']);
  assert.deepEqual(decorate(c(['OP1-012', 'OP1-013', 'OP1-014']), on).comboColors, ['Yellow']);
  assert.equal(decorate(c(['OP1-012', 'OP1-013', 'OP1-014']), on).ingredientNames.length, 3);
});
