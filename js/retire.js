// Retiring a card (Marko 2026-12-27): it leaves the game and the deck builder, but never the database. The card only
// gets `deleted: true`, so its code is never given to another card and old decks and replays still know what it was.
// No I/O, the same for the app and the tests.
import { combosOf } from './combo.js';

// The cards in play that need this one, each with what for: combos that name it, a hero's evolutions (unless another
// hero has the same name) and the tokens it makes.
export function usesOf(cards, card) {
  if (!card) return [];
  const live = (cards ?? []).filter(c => !c.deleted && c.id !== card.id);
  const out = combosOf(live, card.id).map(c => ({ card: c, why: 'combo' }));
  if (card.type === 'Hero' && !live.some(c => c.type === 'Hero' && c.name === card.name)) {
    for (const c of live) if (c.type === 'Evolution' && c.hero === card.name) out.push({ card: c, why: 'evolution' });
  }
  if (!card.token) for (const c of live) if (c.token && c.id.startsWith(`${card.id}-`)) out.push({ card: c, why: 'token' });
  return out;
}

const SAYS = { combo: 'is a combo with it', evolution: 'is its evolution', token: 'is its token' };

// One line for each: "CB-001 Big Wave is a combo with it".
export const useLines = uses => uses.map(({ card, why }) => `${card.id} ${card.name || 'New card'} ${SAYS[why]}`);

// The cards left without one they need once `ids` are published: `cards` is the database as it will be.
export function leftWithout(cards, ids) {
  const now = new Set(ids);
  return cards.filter(c => c.deleted).flatMap(gone => usesOf(cards, gone).filter(u => now.has(gone.id) || now.has(u.card.id))
    .map(u => ({ ...u, gone })));
}
