// Pravilo prvog taga na zajedničkim slučajevima s igrom (game/tests/fixtures/first_tag_cases.json).
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { firstTag, deckVerdict, ruleWord } from '../js/tags.js';

const fx = JSON.parse(readFileSync(new URL('../game/tests/fixtures/first_tag_cases.json', import.meta.url), 'utf8'));
const db = { cards: fx.cards };
const byId = new Map(fx.cards.map(c => [c.id, c]));

test('prvi tag: vrsta (General, heroj, trait, nevažeći)', () => {
  for (const k of fx.kinds) {
    const got = firstTag(db, byId.get(k.card));
    assert.equal(got.kind, k.kind, k.card);
    if (k.heroes) assert.deepEqual(got.heroes, k.heroes, k.card);
    if (k.trait) assert.equal(got.trait, k.trait, k.card);
    if (k.traits) assert.deepEqual(got.traits, k.traits, k.card);
  }
});

test('prvi tag: smije li karta u deck (isti slučajevi kao u igri)', () => {
  for (const c of fx.cases) {
    const v = deckVerdict(db, byId.get(c.card), c.heroes, c.evolutions ?? []);
    assert.equal(v.ok, c.ok, `${c.card}: ${c.why} (${v.why})`);
    if (c.needs) assert.deepEqual(v.needs, [c.needs], c.card);
    if (c.says) assert.equal(v.why, c.says, c.card);
  }
});

test('upozorenja pri uvozu i pokrivenost', async () => {
  const { setTraits, tagWarnings, coverage } = await import('../js/deck.js');
  const d = setTraits({ cards: fx.cards }, []);
  const w = tagWarnings(d);
  const has = (id, part) => w.some(x => x.id === id && x.msg.includes(part));
  assert.ok(has('C-TYPO', 'first tag "Hakki"'), 'unknown first tag');
  assert.ok(has('C-NONE', 'no tags'), 'no tags');
  assert.ok(has('C-LATE', '"Alfa" is a hero'), 'alias in second place');
  assert.ok(has('H-DEL', 'the hero has no tags'), 'hero without a tag');
  assert.ok(has('H-BRA', 'only'), 'few own cards');
  assert.ok(!has('C-LATE', 'first tag "Crew A"'), 'a tag a hero carries is a first tag, no list needed');
  assert.ok(!has('C-HAKI', 'nobody can take'), 'Alfa (Red) has Haki');
  assert.ok(has('C-SWORD-B', 'nobody can take'), 'no Blue hero with Sword');
  const cov = coverage(d);
  const alfa = cov.find(r => r.id === 'H-ALF');
  assert.ok(alfa.signature >= 2 && alfa.general >= 1 && alfa.trait >= 1, JSON.stringify(alfa));
  assert.equal(alfa.pairs, 10, 'five other heroes make ten pairs');
});

// Colorless (2026-11-01): samo u web appu dok igra to ne zna; zajednički slučajevi s igrom dolaze s njezinom izvedbom.
test('colorless: any colour may take it, the first tag still counts', () => {
  const cards = [
    { id: 'H1', type: 'Hero', name: 'Luffy', color: 'Cyan', traits: ['Haki'] },
    { id: 'H2', type: 'Hero', name: 'Sanji', color: 'Purple', traits: ['Cook'] },
    { id: 'C1', type: 'Action', name: 'Taunt', color: 'None', bonusColors: ['Red'], traits: ['General'] },
    { id: 'C2', type: 'Action', name: 'Observation Haki', color: 'None', bonusColors: ['Cyan'], traits: ['Haki'] },
  ];
  const d = { cards };
  const by = id => cards.find(c => c.id === id);
  assert.equal(deckVerdict(d, by('C1'), ['H2']).ok, true, 'General colorless: any hero');
  assert.equal(deckVerdict(d, by('C2'), ['H1']).ok, true, 'Haki colorless: a Haki hero of another colour');
  const no = deckVerdict(d, by('C2'), ['H2']);
  assert.equal(no.ok, false, 'Haki colorless: still needs a Haki hero');
  assert.match(no.why, /needs a hero with Haki/);
});

test('a token is never a deck card, whatever its colour and tag (GDD 10, 2026-11-14)', () => {
  const d = { cards: [{ id: 'H1', name: 'Hero', type: 'Hero', color: 'Red', traits: [] },
    { id: 'A1', name: 'Card', type: 'Action', color: 'Red', traits: ['General'] },
    { id: 'A1-1', name: 'Token', type: 'Action', color: 'Red', traits: ['General'], token: true }] };
  assert.equal(deckVerdict(d, d.cards[1], ['H1']).ok, true);
  const no = deckVerdict(d, d.cards[2], ['H1']);
  assert.equal(no.ok, false);
  assert.match(no.why, /token/);
});

test('a tag may not be a word of the rules (Marko 2026-11-15)', () => {
  assert.equal(ruleWord('Hero'), 'Hero');
  assert.equal(ruleWord(' heroes '), 'Hero');
  assert.equal(ruleWord('Cores'), 'Core');
  assert.equal(ruleWord('HP'), 'HP');
  assert.equal(ruleWord('Brave Hero'), null);
  assert.equal(ruleWord('Mage & Hero'), 'Hero');
  assert.equal(ruleWord('Mage & Brave Hero'), null);
  assert.equal(ruleWord('Haki'), null);
  assert.equal(ruleWord('General'), null);
  assert.equal(ruleWord(''), null);
});

test('a card that gives a tag in the match lets cards of that tag into the deck (Marko 2026-11-22)', async () => {
  const { tagsGiven } = await import('../js/tags.js');
  const { heroEvolutions, deckEvolutions } = await import('../js/deck.js');
  assert.deepEqual(tagsGiven({ text: 'Preroll Phase: Your Heroes gain {Brave Hero} until the end of the turn.' }), ['Brave Hero']);
  assert.deepEqual(tagsGiven({ fx: 'PASSIVE: GAIN_TAG EQUIPPED {Mage}', text: 'whatever' }), ['Mage']);
  assert.deepEqual(tagsGiven({ text: 'Your Hero gets +2 Range.' }), []);
  assert.ok(heroEvolutions(db, ['H-ALF']).includes('G-STAND'), 'what a deck could unlock: the cards that give a tag too');
  assert.deepEqual(deckEvolutions(db, { 'G-STAND': 1, 'C-GEN': 2 }), ['G-STAND'], 'in the deck: the card that gives a tag counts');
});

// Coverage works out each hero's pool once (2026-12-28): the count of full decks has to match the rule asked for each three.
test('coverage counts the same full decks as the deck rule for each three heroes', async () => {
  const { coverage, deckPool, heroEvolutions, poolCapacity, DECK_SIZE } = await import('../js/deck.js');
  const heroes = ['Red', 'Blue', 'Green', 'Red', 'Blue'].map((color, i) => ({ id: `H${i}`, name: `Hero ${i}`, type: 'Hero', color, traits: [`Tag ${i % 3}`] }));
  const cards = [];
  const add = (n, color, tag, extra = {}) => { for (let i = 0; i < n; i++) cards.push({ id: `C${cards.length}`, name: `Card ${cards.length}`, type: 'Action', color, traits: [tag], ...extra }); };
  add(4, 'Red', 'General');
  add(3, 'Blue', 'Tag 1');
  add(2, 'Green', 'Tag 2');
  add(3, 'Red', 'Hero 0');
  add(2, 'None', 'Tag 0');
  add(1, 'Blue', 'Mage');
  cards.push({ id: 'E1', name: 'Hero 4, Mage', type: 'Evolution', color: 'Blue', hero: 'Hero 4', evo: 1, traits: ['Mage'] });
  const d = { cards: [...heroes, ...cards] };
  const want = Object.fromEntries(heroes.map(h => [h.id, 0]));
  for (let i = 0; i < 5; i++) for (let j = i + 1; j < 5; j++) for (let k = j + 1; k < 5; k++) {
    const ids = [i, j, k].map(x => heroes[x].id);
    if (poolCapacity(deckPool(d, ids, heroEvolutions(d, ids))) >= DECK_SIZE) ids.forEach(id => want[id]++);
  }
  const got = coverage(d);
  assert.deepEqual(Object.fromEntries(got.map(x => [x.id, x.full])), want);
  assert.ok(got.every(x => x.pairs === 6));
  assert.ok(new Set(Object.values(want)).size > 1, 'some threes are full and some are not');
});
