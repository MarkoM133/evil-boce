import test from 'node:test';
import assert from 'node:assert/strict';
import { pieceCard } from '../js/look.js';
import { applyDrafts } from '../js/importer.js';

test('look: an Evolution is drawn as its hero\'s ball, at its own weight when it names one', () => {
  const hero = { id: 'OP1-005', type: 'Hero', name: 'Kaido', color: 'Blue', wt: 3, ballColor: '#123456' };
  const plain = { id: 'OP1-012', type: 'Evolution', hero: 'Kaido', color: 'Blue' };
  const giant = { ...plain, id: 'OP1-013', wt: 4 };
  assert.equal(pieceCard(hero, null), hero);
  // No weight named: the hero's ball as it is.
  assert.equal(pieceCard(plain, hero), hero);
  // Its own weight on the hero's ball: the colours stay the hero's.
  assert.deepEqual(pieceCard(giant, hero), { ...hero, wt: 4 });
  // The hero is not known (a new Evolution whose hero is not written yet): the card itself stands in.
  assert.deepEqual(pieceCard(giant, undefined), giant);
});

test('look: Publish carries an Evolution\'s weight, and takes it off again when the draft says so', () => {
  const db = { version: 1, cards: [
    { id: 'OP1-005', name: 'Kaido', type: 'Hero', color: 'Blue', wt: 3, rev: 1 },
    { id: 'OP1-012', name: 'Kaido, Dragon', type: 'Evolution', hero: 'Kaido', color: 'Blue', evo: 1, rev: 1 },
  ] };
  const { db: grown } = applyDrafts(db, { 'OP1-012': { wt: 4 } });
  const evo = grown.cards.find(c => c.id === 'OP1-012');
  assert.equal(evo.wt, 4);
  assert.equal(evo.rev, 2, 'the weight is a game field: the card has changed for the game');
  const { db: back } = applyDrafts(grown, { 'OP1-012': { wt: null } });
  assert.equal('wt' in back.cards.find(c => c.id === 'OP1-012'), false, 'none named again: its hero\'s');
});
