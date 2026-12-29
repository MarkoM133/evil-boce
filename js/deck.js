// Deck: pravila (§8 plana), random deck (§10) i deck kod. Bez I/O, isto za app i testove.
import { DECK_TYPES } from './parse.js';
import { senseFill } from './deck-sense.js';
import { deckVerdict, firstTag, hasTrait, heroAliases, norm, isColorless, tagsGiven, HEROES, TRAIT, INVALID, MIXED } from './tags.js';

export const DECK_SIZE = 40;
export const LIMITS = { Action: 4, Equipment: 4, Assist: 2, Evolution: 2 };
export const CODE_PREFIX = 'EB1';

const nCards = n => `${n} ${n === 1 ? 'card' : 'cards'}`;

export function emptyDeck(name = '') {
  return { name, heroes: [], cards: {} };
}

export function cardCount(deck) {
  return Object.values(deck.cards).reduce((s, n) => s + n, 0);
}

function byId(db) {
  return new Map(db.cards.map(c => [c.id, c]));
}

export function heroCards(db) {
  return db.cards.filter(c => c.type === 'Hero' && !c.deleted);
}

// Opisi tagova (data/traits.json) uz bazu; ne idu u cards.json. Pravilo prvog taga ih od 2026-11-16 ne čita.
export function setTraits(db, traits) {
  Object.defineProperty(db, 'traitList', { value: traits ?? [], enumerable: false, configurable: true, writable: true });
  return db;
}

// Evolution karte ovih heroja (sve iz baze), da se zna što bi deck mogao otključati.
export function heroEvolutions(db, heroIds) {
  const ids = byId(db);
  const names = new Set(heroIds.map(id => ids.get(id)?.name).filter(Boolean));
  // I sve karte koje daju tag u partiji: s njima u decku smiju i karte s tim prvim tagom (isto kao DeckCode.hero_evolutions).
  return db.cards.filter(c => !c.deleted && ((c.type === 'Evolution' && !c.token && names.has(c.hero)) ||
    (['Action', 'Equipment', 'Assist'].includes(c.type) && !c.token && tagsGiven(c).length))).map(c => c.id);
}

// Karte koje smiju u deck uz ove heroje i ove Evolution karte u decku (pravilo prvog taga, bez maknutih).
export function deckPool(db, heroIds, evolutionIds = []) {
  return db.cards.filter(c => !c.deleted && DECK_TYPES.includes(c.type) &&
    deckVerdict(db, c, heroIds, evolutionIds).ok);
}

// Zašto karta ne smije uz ove heroje ('' kad smije), i koje bi je Evolution karte otključale.
export function cardVerdict(db, card, heroIds, evolutionIds = []) {
  return deckVerdict(db, card, heroIds, evolutionIds);
}

// Evolution karte u decku (id-evi).
export function deckEvolutions(db, cards) {
  const ids = byId(db);
  // Evolution karte i karte koje daju tag u partiji: obje mijenjaju što heroji decka smiju igrati.
  return Object.entries(cards).filter(([id, n]) => n > 0 && (ids.get(id)?.type === 'Evolution' || tagsGiven(ids.get(id)).length)).map(([id]) => id);
}

// Filter bazena: unutar skupine "ili" (DQ1 ili DQ2), između skupina "i". Prazna skupina pušta sve.
export function poolFilter({ types = [], colors = [], sets = [], traits = [] }) {
  return c =>
    (!types.length || types.includes(c.type)) &&
    (!colors.length || colors.includes(c.color)) &&
    (!sets.length || sets.includes(c.id.split('-')[0])) &&
    (!traits.length || (c.traits ?? []).some(t => traits.includes(t)));
}

export function poolCapacity(pool) {
  return pool.reduce((s, c) => s + (LIMITS[c.type] ?? 0), 0);
}

export function slugify(name) {
  return name
    .normalize('NFD').replace(/[̀-ͯ]/g, '')
    .replace(/đ/g, 'd').replace(/Đ/g, 'D')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 60);
}

// problems: [{ level: 'error'|'warn', msg }]. ready = deck se može igrati (nema grešaka).
export function checkDeck(db, deck) {
  const ids = byId(db);
  const problems = [];
  const err = msg => problems.push({ level: 'error', msg });
  const warn = msg => problems.push({ level: 'warn', msg });

  const heroes = deck.heroes.map(id => ids.get(id));
  if (deck.heroes.length !== 3) err(`pick 3 heroes (now ${deck.heroes.length})`);
  if (new Set(deck.heroes).size !== deck.heroes.length) err('the same hero is picked twice');
  deck.heroes.forEach((id, i) => {
    if (!heroes[i]) err(`hero ${id} is not in the database`);
    else if (heroes[i].type !== 'Hero') err(`${id} is not a hero`);
    else if (heroes[i].deleted) warn(`hero ${heroes[i].name} was deleted from the database`);
  });

  const evolutions = deckEvolutions(db, deck.cards);
  const byType = {};
  const byColor = {};
  const curve = {};
  for (const [id, n] of Object.entries(deck.cards)) {
    if (!n) continue;
    const c = ids.get(id);
    if (!c) { err(`card ${id} is not in the database`); continue; }
    if (!DECK_TYPES.includes(c.type)) { err(`${c.name}: ${c.type} can't go in a deck`); continue; }
    if (c.deleted) warn(`${c.name} was deleted from the database`);
    // Boja, Evolution i prvi tag (tags.js): isto pravilo kao u igri.
    const v = cardVerdict(db, c, deck.heroes, evolutions);
    if (!v.ok) err(`${c.name}: ${v.why}`);
    if (n > LIMITS[c.type]) err(`${c.name}: ${n} copies, but ${c.type} allows at most ${LIMITS[c.type]}`);
    byType[c.type] = (byType[c.type] ?? 0) + n;
    byColor[c.color] = (byColor[c.color] ?? 0) + n;
    curve[c.cost] = (curve[c.cost] ?? 0) + n;
  }

  const count = cardCount(deck);
  const capacity = poolCapacity(deckPool(db, deck.heroes, heroEvolutions(db, deck.heroes)));
  if (count > DECK_SIZE) err(`${nCards(count)}, the maximum is ${DECK_SIZE}`);
  else if (count < DECK_SIZE) {
    if (deck.heroes.length === 3 && capacity < DECK_SIZE) {
      if (count < capacity) err(`${nCards(capacity - count)} missing (the pool of these heroes has only ${capacity})`);
      else warn(`the deck has ${nCards(count)} because the pool of these heroes has only ${capacity}`);
    } else {
      err(`${nCards(DECK_SIZE - count)} short of ${DECK_SIZE}`);
    }
  }

  return { ready: !problems.some(p => p.level === 'error'), problems, count, capacity, byType, byColor, curve };
}

// §10: popuni deck do 40 kartama koje s ovim herojima nešto rade (deck-sense.js, isto kao igra); kad takvih
// ponestane, bilo kojima koje smiju. focusColor/focus (0..1) pomiče težinu prema jednoj boji (klizač u builderu).
// Karte koje traže Evolution kartu (prvi tag je trait koji ima samo evolucija) ulaze tek kad je ta
// Evolution već u decku: bazen se računa iznova nakon svake dodane karte.
export function randomFill(db, deck, { focusColor = null, focus = 0, rng = Math.random } = {}) {
  const cards = senseFill(db, deck.heroes, { ...deck.cards }, { size: DECK_SIZE, limits: LIMITS, focusColor, focus, rng });
  let total = cardCount({ cards });
  const under = c => (cards[c.id] ?? 0) < LIMITS[c.type];
  const weight = color => (color === focusColor ? 1 + 4 * focus : 1);
  while (total < DECK_SIZE) {
    const pool = deckPool(db, deck.heroes, deckEvolutions(db, cards));
    const colors = [...new Set(pool.map(c => c.color))];
    const open = colors.filter(color => pool.some(c => c.color === color && under(c)));
    if (!open.length) break;
    let r = rng() * open.reduce((s, color) => s + weight(color), 0);
    const color = open.find(col => (r -= weight(col)) < 0) ?? open[open.length - 1];
    const candidates = pool.filter(c => c.color === color && under(c));
    const card = candidates[Math.floor(rng() * candidates.length)];
    const add = Math.min(rng() < 0.5 ? 1 : 2, LIMITS[card.type] - (cards[card.id] ?? 0), DECK_SIZE - total);
    cards[card.id] = (cards[card.id] ?? 0) + add;
    total += add;
  }
  return { ...deck, cards, missing: DECK_SIZE - total };
}

// EB1|v12|OP1-001,OP1-002,OP1-005|OP1-008*4,OP1-012*2
export function encodeDeck(deck, catalogVersion) {
  const cards = Object.entries(deck.cards)
    .filter(([, n]) => n > 0)
    .sort(([a], [b]) => a.localeCompare(b, undefined, { numeric: true }))
    .map(([id, n]) => `${id}*${n}`);
  return [CODE_PREFIX, `v${catalogVersion}`, deck.heroes.join(','), cards.join(',')].join('|');
}

export function decodeDeck(code) {
  const parts = code.trim().split('|');
  if (parts.length !== 4 || parts[0] !== CODE_PREFIX) throw new Error(`Deck code must start with ${CODE_PREFIX}| and have 4 parts`);
  const version = /^v(\d+)$/.exec(parts[1]);
  if (!version) throw new Error('Deck code: invalid catalog version');
  const heroes = parts[2] ? parts[2].split(',') : [];
  const cards = {};
  for (const item of parts[3] ? parts[3].split(',') : []) {
    const m = /^(.+)\*(\d+)$/.exec(item);
    if (!m) throw new Error(`Deck code: invalid part "${item}"`);
    cards[m[1]] = (cards[m[1]] ?? 0) + parseInt(m[2], 10);
  }
  return { catalogVersion: parseInt(version[1], 10), heroes, cards };
}

// Karte iz decka (heroji i karte) promijenjene nakon verzije baze s kojom je deck spremljen.
// changes: rezultat changesSince(changelog, deck.catalogVersion). Vraća [{ id, changes }] redom kao u decku.
export function deckChanges(deck, changes) {
  const ids = [...deck.heroes, ...Object.keys(deck.cards).filter(id => deck.cards[id] > 0)];
  return [...new Set(ids)]
    .map(id => ({ id, changes: (changes.get(id) ?? []).filter(c => c.kind !== 'new') }))
    .filter(x => x.changes.length);
}

// ---------- pravilo prvog taga: upozorenja i pokrivenost (kartice Import i Coverage) ----------

const MIN_OWN_CARDS = 8;

// Upozorenja pri uvozu (ne blokiraju): [{ id, msg }].
// 1. prvi tag nije General, alias ni tag koji nosi neki heroj; 2. heroj nema nijedan tag;
// 3. heroj smije manje od 8 različitih karata svoje boje; 4. alias heroja stoji na 2. ili kasnijem
// mjestu; 5. prvi tag je trait koji nema nijedan heroj ni Evolution te boje.
export function tagWarnings(db) {
  const out = [];
  const heroes = heroCards(db);
  const live = db.cards.filter(c => !c.deleted);
  for (const c of live.filter(c => DECK_TYPES.includes(c.type) && c.type !== 'Evolution')) {
    const k = firstTag(db, c);
    if (k.kind === INVALID) {
      out.push({ id: c.id, msg: k.tag ? `first tag "${k.tag}" is not General, a hero alias or a tag a hero carries` : 'no tags: the first tag says who may take the card' });
    } else if (k.kind === HEROES && k.unknown?.length) {
      out.push({ id: c.id, msg: `first tag "${k.tag}": ${k.unknown.map(u => `"${u}"`).join(', ')} is no hero yet, so the card counts for ${k.heroes.join(' and ')} only` });
    } else if (k.kind === TRAIT || k.kind === MIXED) {
      // "&" with traits (2026-11-15): a part that is nothing yet, and a trait nobody of that colour carries.
      if (k.unknown?.length) out.push({ id: c.id, msg: `first tag "${k.tag}": ${k.unknown.map(u => `"${u}"`).join(', ')} is no hero and no tag a hero carries yet, so the card counts for ${[...k.heroes, ...k.traits].join(' and ')} only` });
      const col = isColorless(c) ? '' : `${c.color} `;
      const held = t => live.some(x => (x.type === 'Hero' || x.type === 'Evolution') && (isColorless(c) || x.color === c.color) && hasTrait(x, t));
      const empty = k.traits.filter(t => !held(t));
      if (empty.length === k.traits.length && !k.heroes.length) out.push({ id: c.id, msg: `first tag ${k.traits.join(' or ')}: no ${col}hero or Evolution has it, so nobody can take the card` });
      else for (const t of empty) out.push({ id: c.id, msg: `first tag "${k.tag}": no ${col}hero or Evolution has ${t} yet` });
    }
    const later = (c.traits ?? []).slice(1).find(t => heroes.some(h => heroAliases(h).includes(norm(t))));
    if (later) out.push({ id: c.id, msg: `"${later}" is a hero's name but not the first tag; should it be first?` });
  }
  for (const h of heroes) {
    if (!(h.traits ?? []).some(t => String(t).trim())) out.push({ id: h.id, msg: 'the hero has no tags: only General cards and cards with its name are for it' });
    const own = deckPool(db, [h.id], heroEvolutions(db, [h.id])).filter(c => c.color === h.color || isColorless(c));
    if (own.length < MIN_OWN_CARDS) out.push({ id: h.id, msg: `${h.name} may take only ${own.length} different ${h.color} cards (fewer than ${MIN_OWN_CARDS})` });
  }
  return out;
}

// Pokrivenost po heroju: koliko karata svoje boje smije (i kopija), od toga signature / trait /
// general, i s koliko parova suigrača ima pun deck od 40.
export function coverage(db) {
  const heroes = heroCards(db);
  // Every rule of the deck asks for one hero that may take the card, so the pool of three heroes is what any of them may
  // take alone: worked out once for each hero, not for each three (that froze the page for minutes).
  const pools = heroes.map(h => new Set(deckPool(db, [h.id], heroEvolutions(db, [h.id]))));
  const pairs = ((heroes.length - 1) * (heroes.length - 2)) / 2;
  const full = heroes.map(() => 0);
  for (let i = 0; i < heroes.length; i++) {
    for (let j = i + 1; j < heroes.length; j++) {
      const two = new Set([...pools[i], ...pools[j]]);
      const both = poolCapacity([...two]);
      for (let k = j + 1; k < heroes.length; k++) {
        if (both < DECK_SIZE && both + poolCapacity([...pools[k]].filter(c => !two.has(c))) < DECK_SIZE) continue;
        for (const x of [i, j, k]) full[x]++;
      }
    }
  }
  return heroes.map((h, at) => {
    const own = [...pools[at]].filter(c => c.color === h.color || isColorless(c));
    const kinds = { signature: 0, trait: 0, general: 0, evolution: 0 };
    for (const c of own) {
      if (c.type === 'Evolution') { kinds.evolution++; continue; }
      const k = firstTag(db, c);
      // "Dai & Mage": Dai's signature card, a trait card for everyone else.
      if (k.kind === HEROES || (k.kind === MIXED && k.heroes.includes(h.name))) kinds.signature++;
      else if (k.kind === TRAIT || k.kind === MIXED) kinds.trait++;
      else kinds.general++;
    }
    return { id: h.id, name: h.name, color: h.color, cards: own.length, copies: poolCapacity(own), ...kinds, pairs, full: full[at] };
  });
}
