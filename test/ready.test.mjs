import test from 'node:test';
import assert from 'node:assert/strict';
import { draftReady, withDraft, statusToSave, applyDrafts, fxWaits, markAllReady } from '../js/importer.js';

// Ready is the draft's own, and Marko's click (Marko 2026-11-29).

test('ready: a change to a published card is not ready until its draft says so', () => {
  const published = { id: 'DQ1-007', name: 'Crocodine', type: 'Hero', status: 'done', wt: 2 };
  // No draft: the card as published.
  assert.equal(withDraft(published, undefined), published);
  // A change with no status of its own: not ready, whatever the published card's status.
  assert.equal(draftReady({ wt: 3 }), false);
  assert.equal(withDraft(published, { wt: 3 }).status, 'draft');
  assert.equal(withDraft(published, { wt: 3 }).wt, 3);
  // Marked: ready.
  assert.equal(withDraft(published, { wt: 3, status: 'done' }).status, 'done');
  // A new card says its own status.
  assert.equal(withDraft({ id: 'DQ2-001' }, { new: true, name: 'New', status: 'draft' }).status, 'draft');
  assert.equal(withDraft({ id: 'DQ2-001' }, { new: true, name: 'New', status: 'done' }).status, 'done');
});

test('ready: only Marko\'s save keeps a card Ready; anyone else\'s change takes it off', () => {
  // The switch is off: not ready for anyone.
  assert.equal(statusToSave('draft', { marko: true }), 'draft');
  // Marko switched it on.
  assert.equal(statusToSave('done', { marko: true, changed: true }), 'done');
  // The other author: a change to a Ready card needs Marko's yes again.
  assert.equal(statusToSave('done', { marko: false, changed: true, wasReady: true }), 'draft');
  // Saving it with nothing changed keeps the Ready it had.
  assert.equal(statusToSave('done', { marko: false, changed: false, wasReady: true }), 'done');
  // And never gives one that was not there.
  assert.equal(statusToSave('done', { marko: false, changed: false, wasReady: false }), 'draft');
});

test('ready: Publish writes a marked change, and the card stays done in the game\'s file', () => {
  const db = { version: 3, cards: [{ id: 'DQ1-007', name: 'Crocodine', type: 'Hero', status: 'done', rev: 1 }] };
  const { db: next } = applyDrafts(db, { 'DQ1-007': { wt: 3, status: 'done' } });
  const card = next.cards.find(c => c.id === 'DQ1-007');
  assert.equal(card.wt, 3);
  assert.equal(card.status, 'done');
});

test('an fx nobody confirmed keeps the card back, Ready or not', () => {
  const base = { id: 'TS-001', type: 'Action', fx: 'BATTLE: DRAW ME 1', fxStatus: 'ok' };
  assert.equal(fxWaits(withDraft(base, { traits: ['General'] })), false);
  assert.equal(fxWaits(withDraft(base, { fx: 'BATTLE: DRAW ME 2', fxStatus: 'check', status: 'done' })), true);
  // Its text changed and the published fx waits to be read again.
  assert.equal(fxWaits(withDraft(base, { text: 'x', fxStatus: 'check' })), true);
  assert.equal(fxWaits(withDraft(base, { fxStatus: 'check', deleted: true })), false);
  assert.equal(fxWaits({ type: 'Core', fxStatus: 'check' }), false);
  assert.equal(fxWaits(undefined), false);
});

test('Ready all marks what the page showed and leaves the rest', () => {
  const cards = { A: { text: 'a', status: 'draft', updated: '1' }, B: { updated: '9' }, C: { updated: '1' }, D: { updated: '1' } };
  const r = markAllReady(cards, [{ id: 'A', updated: '1' }, { id: 'B', updated: '1' }, { id: 'C', updated: '1' }, { id: 'X', updated: '1' }], { at: '10', who: 'Marko', locked: id => id === 'C' });
  assert.deepEqual(r.done, ['A']);
  assert.deepEqual(r.skipped, ['B', 'C', 'X']);
  assert.deepEqual(r.cards.A, { text: 'a', status: 'done', updated: '10', who: 'Marko' });
  assert.deepEqual([r.cards.B, r.cards.D], [cards.B, cards.D]);
  assert.equal(cards.A.status, 'draft');
});
