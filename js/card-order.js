// Order codes (Marko and his co-author 2026-12-27, mockup order-codes, variant A): a set made in any order gets its
// codes in one go. The order it suggests is the one the finished sets have: heroes, every hero's cards (its evolution
// after them, then the cards of a tag only that evolution carries), then cards by main tag, General last. Main tags go
// in the order they first showed in the series, counting only cards that belong to no hero.
// What a person moved by hand is remembered (data/editor/order.json) and stays when the set is ordered again.
// Pure: js/order-view.js shows it, the Card editor applies the plan (applyCodes).

const setOf = id => id.split('-')[0];
const isToken = id => id.split('-').length > 2;
const makerOf = id => id.split('-').slice(0, 2).join('-');
const byCode = (a, b) => a.localeCompare(b, undefined, { numeric: true });
const HEROES = 'heroes';
const GENERAL = 'General';

const mainTags = card => {
  const parts = String(card.traits?.[0] ?? '').split('&').map(t => t.trim()).filter(Boolean);
  return parts.length ? parts : [GENERAL];
};

export const groupName = key => (key === HEROES ? 'Heroes' : key.slice(2));

// cards: every live card, drafts included; sets: the set list ({ code, number, series, name }) in order;
// ids: the cards to order (the set's unpublished ones, no tokens). Returns [{ key, name, ids }].
export function suggestOrder({ set, cards, sets, ids }) {
  const series = s => (s?.series ?? '').trim() || s?.name || s?.code;
  const mine = sets.find(s => s.code === set);
  const family = sets.filter(s => s.code === set || series(s) === series(mine)).map(s => s.code);
  const place = id => { const i = family.indexOf(setOf(id)); return i < 0 ? family.length : i; };
  const all = cards.filter(c => !isToken(c.id)).sort((a, b) => place(a.id) - place(b.id) || byCode(a.id, b.id));
  const heroes = all.filter(c => c.type === 'Hero');
  const evos = all.filter(c => c.type === 'Evolution');
  const heroByTag = t => heroes.find(x => x.name === t || (x.aliases ?? []).includes(t));
  // A tag no hero carries, but an evolution does: its cards go with that evolution.
  const evoByTag = t => (heroes.some(x => (x.traits ?? []).includes(t)) ? null : evos.find(e => (e.traits ?? []).includes(t) && heroes.some(x => x.name === e.hero)));

  // Where a card belongs: { key, evo } (evo: the evolution it stands behind).
  const home = c => {
    if (c.type === 'Hero') return { key: HEROES };
    if (c.type === 'Evolution') return { key: `h:${c.hero}`, evo: c };
    const tags = mainTags(c);
    for (const t of tags) { const x = heroByTag(t); if (x) return { key: `h:${x.name}` }; }
    for (const t of tags) { const e = evoByTag(t); if (e) return { key: `h:${e.hero}`, evo: e }; }
    return { key: `t:${tags[0]}` };
  };

  const seen = [];
  const upTo = family.indexOf(set);
  for (const c of all) {
    if (place(c.id) > upTo || !home(c).key.startsWith('t:')) continue;
    for (const t of mainTags(c)) if (t !== GENERAL && !seen.includes(t)) seen.push(t);
  }
  const rank = key => {
    if (key === HEROES) return -1;
    if (key.startsWith('h:')) { const i = heroes.findIndex(x => x.name === key.slice(2)); return i < 0 ? heroes.length : i; }
    return heroes.length + 1 + (key === `t:${GENERAL}` ? seen.length : seen.indexOf(key.slice(2)));
  };

  const inSet = new Set(ids);
  const groups = new Map();
  for (const c of all) {
    if (!inSet.has(c.id)) continue;
    const { key, evo } = home(c);
    // Own cards, then each evolution with its cards behind it.
    const sub = !evo ? [0, 0, '', 0] : [inSet.has(evo.id) ? 1 : 0, evo.evo ?? 0, evo.id, evo === c ? 0 : 1];
    if (!groups.has(key)) groups.set(key, []);
    groups.get(key).push({ id: c.id, sub });
  }
  const order = (a, b) => a.sub[0] - b.sub[0] || a.sub[1] - b.sub[1] || byCode(a.sub[2], b.sub[2]) || a.sub[3] - b.sub[3] || byCode(a.id, b.id);
  return [...groups].sort((a, b) => rank(a[0]) - rank(b[0]))
    .map(([key, list]) => ({ key, name: groupName(key), ids: list.sort(order).map(x => x.id) }));
}

// An arrangement kept up with the set: cards that are gone leave it, a new card goes to the end of its group, and a
// card whose tag changed moves to its new group unless it was put there by hand. fresh: suggestOrder as it is now.
export function keepOrder(groups, hand, fresh) {
  const homeOf = new Map(fresh.flatMap(g => g.ids.map(id => [id, g.key])));
  const out = groups.map(g => ({ key: g.key, name: groupName(g.key), ids: g.ids.filter(id => homeOf.has(id) && (hand.has(id) || homeOf.get(id) === g.key)) }));
  const placed = new Set(out.flatMap(g => g.ids));
  let before = -1;
  for (const g of fresh) {
    const missing = g.ids.filter(id => !placed.has(id));
    let at = out.findIndex(x => x.key === g.key);
    if (at < 0 && missing.length) { at = before + 1; out.splice(at, 0, { key: g.key, name: g.name, ids: [] }); }
    if (at < 0) continue;
    out[at].ids.push(...missing);
    before = at;
  }
  return out.filter(g => g.ids.length);
}

// What order.json holds for a set after Apply, and back. A card moved later on its own ("Move to another code")
// keeps the place its code gives it, so inside a group the codes decide.
export const savedOrder = (groups, hand, plan = new Map()) => ({
  groups: groups.map(g => ({ key: g.key, ids: g.ids.map(id => plan.get(id) ?? id) })), hand: [...hand].map(id => plan.get(id) ?? id),
});
export function openOrder(saved, fresh) {
  if (!saved?.groups?.length) return { groups: fresh, hand: new Set() };
  const live = new Set(fresh.flatMap(g => g.ids));
  const hand = new Set((saved.hand ?? []).filter(id => live.has(id)));
  return { groups: keepOrder(saved.groups.map(g => ({ key: g.key, ids: [...g.ids].sort(byCode) })), hand, fresh), hand };
}

// order.json after codes changed some other way (Move to another code, Make token of…): the same cards, new codes.
export function renameOrder(doc, plan) {
  const sets = {};
  for (const [code, one] of Object.entries(doc?.sets ?? {})) sets[code] = savedOrder(one.groups ?? [], one.hand ?? [], plan);
  return { ...doc, sets };
}

// Cards put before the card `before` (null: at the end) of the group `to`, in the order they stand now.
export function moveCards(groups, ids, to, before = null) {
  const picked = new Set(ids);
  const list = groups.flatMap(g => g.ids).filter(id => picked.has(id));
  const target = groups.find(g => g.key === to);
  if (!target || !list.length) return groups;
  while (before && picked.has(before)) before = target.ids[target.ids.indexOf(before) + 1] ?? null;
  return groups.map(g => {
    const rest = g.ids.filter(id => !picked.has(id));
    if (g.key !== to) return { ...g, ids: rest };
    const at = before ? rest.indexOf(before) : -1;
    rest.splice(at < 0 ? rest.length : at, 0, ...list);
    return { ...g, ids: rest };
  }).filter(g => g.ids.length);
}

// A whole group put before the group at place `to` (groups.length: at the end).
export function moveGroup(groups, key, to) {
  const from = groups.findIndex(g => g.key === key);
  if (from < 0 || to === from || to === from + 1) return groups;
  const out = [...groups];
  const [g] = out.splice(from, 1);
  out.splice(to > from ? to - 1 : to, 0, g);
  return out;
}

export const sameOrder = (a, b) => JSON.stringify(a.map(g => [g.key, g.ids])) === JSON.stringify(b.map(g => [g.key, g.ids]));

// Map(card → its code in this order), every card. Codes run from 001; a published card's code is stepped over.
export function newCodes({ set, groups, published = new Set() }) {
  const out = new Map();
  let n = 0;
  for (const id of groups.flatMap(g => g.ids)) {
    let code;
    do { n += 1; code = `${set}-${String(n).padStart(3, '0')}`; } while (published.has(code));
    out.set(id, code);
  }
  return out;
}

// Map(old code → new code) of the cards whose code changes, tokens with the card that makes them.
export function orderPlan({ set, groups, published = new Set(), tokens = [] }) {
  const plan = new Map([...newCodes({ set, groups, published })].filter(([a, b]) => a !== b));
  for (const id of tokens) if (plan.has(makerOf(id))) plan.set(id, plan.get(makerOf(id)) + id.slice(makerOf(id).length));
  return plan;
}
