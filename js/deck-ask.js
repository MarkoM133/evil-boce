// Claude in the deck builder (Marko 2026-12-27): what a proposed change to a deck is, and whether it may be made.
// The server checks Claude's answer with this and the app checks it again on the deck as it stands, so an illegal deck
// never gets through. No I/O, the same for app, server and tests.
import { cardVerdict, deckEvolutions, cardCount, LIMITS, DECK_SIZE } from './deck.js';

// The longest question, and how many earlier questions go along with a new one.
export const MAX_QUESTION = 600;
export const MAX_TURNS = 6;

// [{ id, n }] with known cards only, whole numbers, each card once.
function cleanList(ids, list) {
  const out = new Map();
  for (const x of Array.isArray(list) ? list : []) {
    const n = Math.floor(Number(x?.n));
    if (ids.has(x?.id) && n > 0) out.set(x.id, Math.min(DECK_SIZE, (out.get(x.id) ?? 0) + n));
  }
  return [...out].map(([id, n]) => ({ id, n }));
}

// Swaps as the app may use them: { title, out: [{ id, n }], in: [{ id, n }], why }.
export function cleanSwaps(db, swaps) {
  const ids = new Set(db.cards.map(c => c.id));
  return (Array.isArray(swaps) ? swaps : [])
    .map(s => ({ title: String(s?.title ?? ''), out: cleanList(ids, s?.out), in: cleanList(ids, s?.in), why: String(s?.why ?? '') }))
    .filter(s => s.out.length || s.in.length);
}

// What is not allowed among these cards (a deck that is only short is fine: it is still being built).
export function illegalCards(db, heroes, cards) {
  const ids = new Map(db.cards.map(c => [c.id, c]));
  const evolutions = deckEvolutions(db, cards);
  const out = [];
  for (const [id, n] of Object.entries(cards)) {
    if (!n) continue;
    const c = ids.get(id);
    if (!c) { out.push(`${id} is not in the database`); continue; }
    if (c.deleted) out.push(`${c.name} was deleted from the database`);
    const v = cardVerdict(db, c, heroes, evolutions);
    if (!v.ok) out.push(`${c.name}: ${v.why}`);
    else if (n > LIMITS[c.type]) out.push(`${c.name}: ${n} copies, but ${c.type} allows at most ${LIMITS[c.type]}`);
  }
  return out;
}

const total = (swaps, side) => swaps.reduce((s, x) => s + x[side].reduce((k, y) => k + y.n, 0), 0);

// The deck after these swaps: { cards, before, after, added, removed, errors }. Only what the change itself breaks is
// an error; a card that was already wrong before it is not the change's fault.
export function trySwaps(db, deck, swaps) {
  const cards = { ...deck.cards };
  const names = new Map(db.cards.map(c => [c.id, c.name]));
  const errors = [];
  for (const s of swaps) for (const { id, n } of s.out) {
    if ((cards[id] ?? 0) < n) errors.push(`${names.get(id) ?? id} is not in the deck ${n === 1 ? 'any more' : `${n} times`}`);
    cards[id] = Math.max(0, (cards[id] ?? 0) - n);
  }
  for (const s of swaps) for (const { id, n } of s.in) cards[id] = (cards[id] ?? 0) + n;
  for (const id of Object.keys(cards)) if (!cards[id]) delete cards[id];
  const had = new Set(illegalCards(db, deck.heroes, deck.cards));
  errors.push(...illegalCards(db, deck.heroes, cards).filter(e => !had.has(e)));
  const before = cardCount(deck);
  const after = cardCount({ cards });
  if (after > DECK_SIZE && after > before) errors.push(`${after} cards, the maximum is ${DECK_SIZE}`);
  return { cards, before, after, added: total(swaps, 'in'), removed: total(swaps, 'out'), errors };
}

// The swaps that may be made together, taken in order; the rest is left out.
export function legalSwaps(db, deck, swaps) {
  const kept = [];
  for (const s of swaps) if (!trySwaps(db, deck, [...kept, s]).errors.length) kept.push(s);
  return kept;
}

const cards = n => `${n} ${n === 1 ? 'card' : 'cards'}`;

// The words on the button that makes the change.
export function changeLabel({ added, removed }) {
  if (!removed) return `Add ${cards(added)}`;
  if (!added) return `Remove ${cards(removed)}`;
  return `Change ${cards(Math.max(added, removed))}`;
}

// The same once it is made.
export function changedLabel({ added, removed }) {
  return `${cards(Math.max(added, removed))} ${!removed ? 'added' : !added ? 'removed' : 'changed'}`;
}
