import { test } from 'node:test';
import assert from 'node:assert/strict';
import { usesOf, useLines, leftWithout } from '../js/retire.js';
import { comboProblems } from '../js/combo.js';
import { applyDrafts, changelogEntry } from '../js/importer.js';

// Retire card and the combo that cannot be paid (Marko 2026-12-27); the cards here are made up.
const cards = [
  { id: 'TS1-001', name: 'Miller', type: 'Hero', color: 'Blue', rev: 1, deleted: false },
  { id: 'TS1-002', name: 'Miller, Grown', type: 'Evolution', hero: 'Miller', color: 'Blue', rev: 1, deleted: false },
  { id: 'TS1-003', name: 'Red Wagon', type: 'Assist', color: 'Red', cost: 2, rev: 1, deleted: false },
  { id: 'TS1-004', name: 'Blue Wagon', type: 'Assist', color: 'Blue', cost: 3, rev: 3, deleted: false },
  { id: 'TS1-004-1', name: 'Wheel', type: 'Action', token: true, color: 'Blue', cost: 0, rev: 1, deleted: false },
  { id: 'TS1-005', name: 'Push', type: 'Action', color: 'Blue', cost: 2, rev: 1, deleted: false },
  { id: 'CB-001', name: 'Two Wagons', type: 'Combo', ingredients: ['TS1-003', 'TS1-004'], extraCost: 2, rev: 1, deleted: false },
];
const db = { version: 5, cards };

test('retire: Publish marks the card, keeps it and its code, and the history says so; it can come back', () => {
  const { db: next, bumped } = applyDrafts(db, { 'TS1-004': { deleted: true, status: 'done' } });
  const gone = next.cards.find(c => c.id === 'TS1-004');
  assert.equal(gone.deleted, true);
  assert.equal(gone.name, 'Blue Wagon');
  assert.equal(gone.rev, 4);
  assert.equal(next.cards.length, cards.length);
  assert.ok(bumped);
  assert.equal(changelogEntry(db, next).cards.find(c => c.id === 'TS1-004').kind, 'deleted');
  const { db: back } = applyDrafts(next, { 'TS1-004': { deleted: false, status: 'done' } });
  assert.equal(back.cards.find(c => c.id === 'TS1-004').deleted, false);
  assert.equal(changelogEntry(next, back).cards.find(c => c.id === 'TS1-004').kind, 'restored');
});

test('retire: what still needs the card is named', () => {
  assert.deepEqual(useLines(usesOf(cards, cards[3])), ['CB-001 Two Wagons is a combo with it', 'TS1-004-1 Wheel is its token']);
  assert.deepEqual(usesOf(cards, cards[0]).map(u => u.card.id), ['TS1-002']);
  // Another hero of that name still has the evolution.
  assert.deepEqual(usesOf([...cards, { id: 'TS2-001', name: 'Miller', type: 'Hero' }], cards[0]), []);
  // A retired combo needs nothing.
  assert.deepEqual(usesOf(cards.map(c => (c.type === 'Combo' ? { ...c, deleted: true } : c)), cards[2]), []);
});

test('retire: Publish names only what this Publish leaves behind', () => {
  const after = applyDrafts(db, { 'TS1-003': { deleted: true } }).db.cards;
  assert.deepEqual(leftWithout(after, ['TS1-003']).map(u => [u.gone.id, u.card.id]), [['TS1-003', 'CB-001']]);
  assert.deepEqual(leftWithout(after, ['TS1-005']), []);
  assert.deepEqual(leftWithout(cards, ['TS1-003']), []);
});

test('combo: a retired card, and more Energy than a player has, are problems', () => {
  const gone = cards.map(c => (c.id === 'TS1-003' ? { ...c, deleted: true } : c));
  assert.match(comboProblems(gone, cards[6])[0], /Red Wagon \(TS1-003\) is retired/);
  assert.deepEqual(comboProblems(cards, cards[6]), [], '7 Energy can be paid');
  const three = { ...cards[6], ingredients: ['TS1-003', 'TS1-004', 'TS1-003'] };
  assert.deepEqual(comboProblems(cards, { ...three, extraCost: 1 }), [], '8 is still fine');
  assert.deepEqual(comboProblems(cards, three), ['Costs 9 Energy together (2 + 3 + 2 + 2), a full turn has 8: is it a Table combo?']);
  // With an Action in it, it cannot be a Table combo.
  assert.match(comboProblems(cards, { ...three, ingredients: ['TS1-003', 'TS1-004', 'TS1-005'] })[0], /only with a Core or a discount$/);
  // A Table combo pays only X.
  assert.deepEqual(comboProblems(cards, { ...cards[6], comboKind: 'table', extraCost: 8 }), []);
});
