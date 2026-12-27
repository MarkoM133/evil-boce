// Random fill takes cards that do something with the chosen heroes (js/deck-sense.js). The same cases as
// game/tests/test_deck_sense.gd, on made-up cards.
import test from 'node:test';
import assert from 'node:assert/strict';
import { checkDeck, randomFill } from '../js/deck.js';

const HEROES = ['Ana', 'Bo', 'Cy'];
const hero = (id, color, traits) => ({ id, name: id, type: 'Hero', color, traits });
const card = (id, type, tag, more = {}) => ({ id, name: id, type, color: 'None', cost: 2, traits: [tag], text: '', bonus: {}, fx: '', ...more });

// Three heroes with plenty of plain cards of their own, and `extra`.
function db(...extra) {
  const cards = [hero('Ana', 'Red', ['Sailor']), hero('Bo', 'Blue', ['Sailor']), hero('Cy', 'Green', ['Monk'])];
  for (const h of HEROES) for (let i = 0; i < 5; i++) cards.push(card(`${h}-${i}`, 'Action', h, { bonus: { pwr: 2000 }, fx: 'BATTLE:' }));
  return { version: 1, cards: [...cards, ...extra] };
}

function seeded(seed) {
  let s = seed;
  return () => ((s = (s * 1103515245 + 12345) % 2147483648) / 2147483648);
}

function decks(d, cards = {}) {
  return Array.from({ length: 15 }, (_, i) => {
    const deck = randomFill(d, { heroes: HEROES, cards }, { rng: seeded(i * 7919 + 1) });
    const r = checkDeck(d, deck);
    assert.equal(r.count, 40);
    assert.ok(r.ready, r.problems.map(p => p.msg).join('; '));
    return deck.cards;
  });
}

const smith = (more = {}) => card('Smith', 'Assist', 'General', { fx: 'PASSIVE: COST ME -2 {Moon Metal}', ...more });

test('a discount for cards nobody has stays out, and comes in with cards for it', () => {
  assert.ok(decks(db(smith({ cost: 8 }))).every(c => !c.Smith));
  const moon = Array.from({ length: 5 }, (_, i) => card(`Moon-${i}`, 'Action', 'Sailor', { traits: ['Sailor', 'Moon Metal'], bonus: { pwr: 3000 }, fx: 'BATTLE:' }));
  assert.ok(decks(db(smith(), ...moon)).some(c => c.Smith));
});

test('a card that hands out a tag does not open the cards of that tag', () => {
  const d = db(hero('Dee', 'Yellow', ['Knight']),
    card('Banner', 'Assist', 'General', { cost: 8, fx: 'PASSIVE: GAIN_TAG ALL_FRIENDLY {Knight}' }),
    card('Joust', 'Action', 'Knight', { cost: 1, bonus: { pwr: 9000 }, fx: 'BATTLE:' }));
  assert.ok(decks(d).every(c => !c.Banner && !c.Joust));
});

test('a card that needs a graveyard it cannot have stays out', () => {
  assert.ok(decks(db(card('Rite', 'Action', 'Monk', { bonus: { pwr: 9000 }, fx: 'BATTLE: REQUIRE GRAVE {Ghost} 5' }))).every(c => !c.Rite));
});

test('what an Evolution opens comes only with it', () => {
  const all = decks(db(card('Cy, Awake', 'Evolution', 'Awake', { hero: 'Cy', color: 'Green' }),
    card('Third Eye', 'Action', 'Awake', { color: 'Green', bonus: { pwr: 6000 }, fx: 'BATTLE:' })));
  assert.ok(all.some(c => c['Third Eye']));
  assert.ok(all.every(c => !c['Third Eye'] || c['Cy, Awake']));
});

test('dear cards come in ones and twos', () => {
  assert.ok(decks(db(card('Comet', 'Action', 'Ana', { cost: 8, bonus: { pwr: 12000 }, fx: 'BATTLE:' }))).every(c => (c.Comet ?? 0) <= 2));
});

test('cards already in the deck stay, whatever they do', () => {
  assert.ok(decks(db(smith({ cost: 8 })), { Smith: 2 }).every(c => c.Smith === 2));
});
