import { test } from 'node:test';
import assert from 'node:assert/strict';
import { layoutCols, dragCards, dragDeck, makeBig, makeUsual, unfoldCards, cleanPrefs, GAP, STRIP, DECK, CLAUDE } from '../js/deck-cols.js';

const WIDE = 1684;
const LAPTOP = 1080;
const sum = l => l.cards + l.claude + l.deck + 2 * GAP;

test('columns fill the width and never go under their least', () => {
  for (const total of [610, 636, 700, 860, LAPTOP, 1300, WIDE, 2600]) for (const claude of [undefined, 10, 430, 900, 5000]) for (const deck of [undefined, 100, 900]) for (const cardsFold of [false, true]) for (const deckFold of [false, true]) {
    const l = layoutCols(total, { claude, deck, cardsFold, deckFold });
    assert.equal(sum(l), total);
    if (l.cardsFold) assert.equal(l.cards, STRIP);
    else assert.ok(l.cards >= 230 && l.claude >= CLAUDE.least, `${total} ${JSON.stringify(l)}`);
    assert.ok(l.claude >= CLAUDE.least);
    assert.ok(l.deckFold ? l.deck === STRIP : l.deck >= DECK.least && l.deck <= DECK.most);
  }
  assert.equal(layoutCols(WIDE).claude, CLAUDE.usual);
  assert.equal(layoutCols(860).noRoom, true);
  assert.equal(layoutCols(860).noDeck, false);
  assert.equal(layoutCols(636).noDeck, true);
  assert.equal(layoutCols(LAPTOP).noRoom, false);
});

test('the line follows the mouse, and folds the cards when it is pulled all the way', () => {
  const at = layoutCols(WIDE);
  const wider = layoutCols(WIDE, dragCards(WIDE, {}, -200));
  assert.equal(wider.claude, at.claude + 200);
  assert.equal(wider.cards, at.cards - 200);
  assert.equal(wider.deck, at.deck);
  const folded = dragCards(WIDE, {}, -at.cards);
  assert.equal(folded.cardsFold, true);
  // Pulled back out of the strip, and from it by a click.
  assert.equal(layoutCols(WIDE, dragCards(WIDE, folded, 300)).cards, STRIP + 300);
  assert.equal(layoutCols(WIDE, unfoldCards(WIDE, folded)).claude, CLAUDE.usual);
  assert.ok(layoutCols(WIDE, unfoldCards(WIDE, { claude: 5000, cardsFold: true })).cards >= 312);
  // To the right Claude keeps its least width.
  assert.equal(layoutCols(WIDE, dragCards(WIDE, {}, 3000)).claude, CLAUDE.least);
});

test('the deck line: Claude gets what the deck loses, the cards stay', () => {
  const at = layoutCols(WIDE);
  for (const dx of [40, -60, 400]) {
    const l = layoutCols(WIDE, dragDeck(WIDE, {}, dx));
    assert.equal(l.cards, at.cards, String(dx));
  }
  assert.equal(dragDeck(WIDE, {}, 400).deckFold, true);
});

test('Bigger and Smaller', () => {
  const big = makeBig(WIDE, {});
  assert.equal(layoutCols(WIDE, big).cards, 312);
  assert.equal(layoutCols(WIDE, big).big, true);
  assert.equal(layoutCols(WIDE, makeUsual(big)).claude, CLAUDE.usual);
  assert.equal(layoutCols(WIDE).big, false);
  // On a laptop two cards in a row are the usual size already, so Bigger folds the cards.
  assert.equal(layoutCols(LAPTOP).big, false);
  assert.equal(makeBig(LAPTOP, {}).cardsFold, true);
});

test('what the browser remembers is checked', () => {
  assert.deepEqual(cleanPrefs({ claude: 'x', deck: -4, cardsFold: 1 }), { claude: undefined, deck: undefined, cardsFold: false, deckFold: false });
  assert.deepEqual(cleanPrefs(null), cleanPrefs({}));
  assert.equal(cleanPrefs({ claude: 500, deckFold: true }).claude, 500);
});
