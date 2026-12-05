// The Cards tab groups evolutions behind their hero, as the card editor's sets do (Marko 2026-12-05; the look is the
// one chosen for the editor on 2026-11-15, mockup 1B). Pure, the same for the app and the tests.

const byCode = (a, b) => a.id.localeCompare(b.id, undefined, { numeric: true });

// The list in its order, each hero carrying the evolutions of it that are in the list too (by level, then code), from
// any set. An evolution whose hero is not in the list stays a card of its own where it was.
export function heroGroups(list) {
  const heroes = new Map();
  for (const c of list) if (c.type === 'Hero' && !heroes.has(c.name)) heroes.set(c.name, c);
  const evosOf = new Map();
  for (const c of list) {
    if (c.type !== 'Evolution' || !heroes.has(c.hero)) continue;
    const hero = heroes.get(c.hero);
    if (!evosOf.has(hero)) evosOf.set(hero, []);
    evosOf.get(hero).push(c);
  }
  const out = [];
  for (const c of list) {
    if (c.type === 'Evolution' && heroes.has(c.hero)) continue;
    const evos = evosOf.get(c);
    out.push(evos ? { card: c, evos: evos.sort((a, b) => (a.evo ?? 0) - (b.evo ?? 0) || byCode(a, b)) } : { card: c, evos: [] });
  }
  return out;
}

// The cards in the order they are shown: each hero, then its evolutions.
export const groupedOrder = groups => groups.flatMap(g => [g.card, ...g.evos]);
