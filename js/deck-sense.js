// Which cards belong together in a deck the app fills itself (Marko 2026-12-27). The first tag rule says what a deck
// MAY hold; this says what is worth holding with these heroes: a card whose fx asks for tags, heroes or card types
// counts only as far as the deck has them. No card is named here: it all comes from the fx, the tags and the costs.
// Same rules and numbers as game/rules/deck_sense.gd; change both together. A deck a player builds is never judged by it.
import { DECK_TYPES } from './parse.js';
import { anyColorTags, deckVerdict, firstTag, hasTrait, heroAliases, isColorless, norm, GENERAL } from './tags.js';

const NEED = { GRAVE: 8, DIG: 8, COST: 6, TAG: 6, NEXT_CARD: 3, MELT: 4, TRAIT_EQUIPPED: 4 };
const NEED_OTHER = 5;
const NEED_EQUIPMENT = 6;
const NEED_EVOLUTION = 5;
const FIT_MIN = 0.5;
const SHARE_MIN = 0.6;
const CAPS = { Equipment: 8, Assist: 6, Evolution: 6, general: 6, costly: 5 };
const COSTLY = 5;
const FIGHTERS = 18;
const ROUNDS = 6;
// Words before a {Tag} that ask for a hero, not for cards.
const HERO_WORDS = ['WITH', 'FOR', 'FROM', 'ALLIES', 'STOP_MOVES', 'EQUIP_OTHER'];

const isGeneral = c => norm(c.traits?.[0]) === GENERAL;
const hasBonus = c => Object.keys(c.bonus ?? {}).length > 0;
const costOf = c => c.cost ?? 0;
const fights = c => c.type === 'Action' && (hasBonus(c) || /^\s*BATTLE\b/m.test(c.fx ?? ''));

// Fills `cards` ({id: n}) up to `size` with cards that make sense, and returns them; the copies already there stay.
// Short when what makes sense runs out. focusColor/focus (0..1): the heroes of that colour get more of the deck.
export function senseFill(db, heroIds, cards, { size, limits, focusColor = null, focus = 0, rng = Math.random }) {
  const all = db.cards.filter(c => !c.deleted);
  const ids = new Map(all.map(c => [c.id, c]));
  const heroes = heroIds.map(id => ids.get(id)).filter(Boolean);
  const deckable = all.filter(c => DECK_TYPES.includes(c.type) && !c.token);
  const names = new Set(deckable.map(c => c.name));
  const evolutions = deckable.filter(c => c.type === 'Evolution');
  const combos = all.filter(c => c.type === 'Combo');
  const fixed = new Set(Object.keys(cards).filter(id => cards[id] > 0));
  const banned = new Set();
  const scale = size / 40;
  const cap = what => Math.max(2, Math.round(CAPS[what] * scale));
  const count = id => cards[id] ?? 0;
  const total = () => Object.values(cards).reduce((s, n) => s + n, 0);
  const inDeck = () => Object.keys(cards).filter(id => cards[id] > 0).map(id => ids.get(id)).filter(Boolean);

  // Card id -> { hero id: [Evolutions one of which must be in the deck first] }.
  const owners = new Map();
  for (const h of heroes) {
    const opens = [h, ...evolutions.filter(e => e.hero === h.name)].flatMap(anyColorTags);
    for (const c of deckable) {
      if (c.type !== 'Evolution' && !isColorless(c) && c.color !== h.color && !opens.length) continue;
      const v = deckVerdict(db, c, [h.id]);
      // Only an Evolution opens cards here. A card that hands out a tag ("Your Heroes gain {X}") would let the whole
      // pool of that tag into a deck whose heroes have nothing to do with it.
      const needs = v.ok ? [] : v.needs.filter(id => ids.get(id)?.type === 'Evolution');
      if (!v.ok && !needs.length) continue;
      if (!owners.has(c.id)) owners.set(c.id, {});
      owners.get(c.id)[h.id] = needs;
    }
  }
  const needsOf = (c, h) => owners.get(c.id)?.[h.id];
  const openFor = (c, h) => { const n = needsOf(c, h); return !!n && (!n.length || n.some(id => count(id) > 0)); };
  const named = new Map(deckable.map(c => [c.id, firstTag(db, c).heroes ?? []]));

  let hoped = new Map();
  let could = new Map();
  // Copies of cards like that: in the deck, and (hoping) half of those the heroes could still take.
  const countWhere = (key, ok, hope) => {
    const n = inDeck().filter(ok).reduce((s, c) => s + count(c.id), 0);
    if (!hope) return n;
    if (!could.has(key)) could.set(key, deckable.filter(c => owners.has(c.id) && !banned.has(c.id) && ok(c)).reduce((s, c) => s + limits[c.type], 0));
    return Math.max(n, Math.floor(could.get(key) / 2));
  };
  const share = (have, need) => { const s = Math.min(1, have / (need * scale)); return s >= SHARE_MIN ? s : 0; };
  const heroesWith = (tag, hope) => heroes.filter(h => heroAliases(h).includes(norm(tag)) || hasTrait(h, tag) ||
    evolutions.some(e => e.hero === h.name && hasTrait(e, tag) && (hope || count(e.id) > 0))).length;
  const combosReady = hope => combos.filter(k => (k.ingredients ?? []).every(id => count(id) > 0 || (hope && owners.has(id) && !banned.has(id)))).length;

  // One fx line: 0 (nothing to work with) .. 1, or -1 for a line that says nothing about the deck.
  function lineFit(c, line, hope) {
    const w = new Set(line.replace(/[:;]/g, ' ').split(/\s+/));
    if (['OWN_COST', 'MIN_COST', 'PERMANENT', 'BAN_TAG'].some(x => w.has(x)) || line.trim().endsWith(':')) return -1;
    if (w.has('GAIN_TAG')) return 0;
    if (w.has('BONUS') && isColorless(c) && !heroes.some(h => (c.bonusColors ?? []).includes(h.color) && needsOf(c, h))) {
      // "Instead" swaps a line that works anyway for a better one.
      return w.has('INSTEAD') ? -1 : 0;
    }
    if (w.has('OPP_TAG')) return 0.25;
    if (['OPP_EQUIPPED', 'OPP_PLAYED', 'REMOVE_EQUIP'].some(x => w.has(x)) || (w.has('NEGATE_LAST') && line.includes('{'))) return 0.5;
    const other = (key, ok) => countWhere(`${key} but ${c.id}`, x => x.id !== c.id && ok(x), hope);
    if (w.has('COST') && w.has('ME')) {
      if (w.has('EQUIPMENT')) return share(other('Equipment', x => x.type === 'Equipment'), NEED_EQUIPMENT);
      if (w.has('EVOLUTION')) return share(other('Evolution', x => x.type === 'Evolution'), NEED_EVOLUTION);
      if (w.has('COMBO')) return share(combosReady(hope), 2);
    }
    if (w.has('KEEP_TOKENS') || w.has('TOKEN') || (w.has('COST') && w.has('OPP'))) return 1;
    let worst = 1;
    let together = 0; // "{A} {B}" after one word is "A or B": they count together.
    let need = 0;
    for (const [, word, tags, n] of line.replaceAll('} {', '|').matchAll(/(\w+) \{([^}]+)\}(?: (\d+))?/g)) {
      for (const tag of tags.split('|')) {
        if (HERO_WORDS.includes(word)) {
          const want = word === 'ALLIES' ? Math.max(1, Number(n) || 0) : word === 'EQUIP_OTHER' ? 2 : 1;
          if (heroesWith(tag, hope) < want) worst = 0;
        } else if (names.has(tag)) {
          if (!countWhere(`name ${tag}`, x => x.name === tag, hope)) worst = 0;
        } else {
          together += other(`tag ${tag}`, x => hasTrait(x, tag));
          need = Math.max(need, NEED[word] ?? NEED_OTHER);
        }
      }
    }
    return need ? Math.min(worst, share(together, need)) : worst;
  }

  // The share of the card's lines that do something with these heroes and this deck.
  function rawFit(c, hope) {
    let sum = hasBonus(c) ? 1 : 0;
    let lines = sum;
    for (const line of String(c.fx ?? '').split('\n').filter(l => l.trim())) {
      const s = lineFit(c, line, hope);
      if (s < 0) continue;
      // "Play this card only if …" that the deck cannot count on: the rest of the card never happens.
      if (line.includes('REQUIRE') && s < 0.9) return 0;
      sum += s;
      lines++;
    }
    return lines ? sum / lines : 1;
  }
  const fit = (c, hope) => {
    if (!hope) return rawFit(c, false);
    if (!hoped.has(c.id)) hoped.set(c.id, rawFit(c, true));
    return hoped.get(c.id);
  };
  const copiesCard = c => String(c.fx ?? '').includes('COPIES');
  // Most copies of one card: the dear, the narrow and the general ones come in ones and twos.
  const most = c => (costOf(c) >= COSTLY || isGeneral(c) || (fit(c, true) < 0.75 && !copiesCard(c)) ? Math.min(2, limits[c.type]) : limits[c.type]);
  const between = (a, b) => a + Math.floor(rng() * (b - a + 1));
  const atOnce = c => {
    if (copiesCard(c)) return 4;
    if (c.type !== 'Action') return costOf(c) < COSTLY && rng() < 0.75 ? 2 : 1;
    return most(c) <= 2 ? between(1, 2) : between(2, 4);
  };

  function weight(c, h, wanted, fighters, deck) {
    const f = fit(c, true);
    if (f < FIT_MIN) return 0;
    let w = f * f;
    if (named.get(c.id).includes(h.name)) w *= 1.6;
    if (c.bonusColors?.length) w *= c.bonusColors.includes(h.color) ? 1.5 : 0.4;
    if (costOf(c) >= COSTLY) w *= 0.5;
    if (fights(c) && fighters < FIGHTERS * scale) w *= 2;
    // What an Evolution in the deck opened is why it is there.
    if (needsOf(c, h).length) w *= 3;
    // Every hero wants an Evolution, and one kind of it is plenty.
    if (c.type === 'Evolution') w *= deck.some(x => x.hero === c.hero) ? 0.2 : 4;
    if ((c.traits ?? []).some(t => wanted.has(t))) w *= 1.8;
    if (combos.some(k => k.ingredients?.includes(c.id) && k.ingredients.every(id => id === c.id || count(id) > 0))) w *= 2.5;
    return w;
  }

  // The next card: for the hero the deck has least for, now and then one anybody can use. Null when none is left.
  function draw(caps) {
    const deck = inDeck();
    const load = new Map(heroes.map(h => [h.id, 0]));
    const used = {};
    const use = (k, n) => { used[k] = (used[k] ?? 0) + n; };
    const wanted = new Set();
    let fighters = 0;
    for (const c of deck) {
      const n = count(c.id);
      use(c.type, n);
      if (isGeneral(c)) use('general', n);
      if (costOf(c) >= COSTLY) use('costly', n);
      if (fights(c)) fighters += n;
      const mine = heroes.filter(h => openFor(c, h));
      if (!isGeneral(c)) for (const h of mine) load.set(h.id, load.get(h.id) + n / mine.length);
      if (!String(c.fx ?? '').includes('GAIN_TAG')) for (const [, t] of String(c.fx ?? '').matchAll(/\{([^}]+)\}/g)) wanted.add(t);
    }
    const order = heroes.map(h => [h, (load.get(h.id) + rng()) / (h.color === focusColor ? 1 + 4 * focus : 1)]).sort((a, b) => a[1] - b[1]).map(x => x[0]);
    const full = k => (used[k] ?? 0) >= cap(k);
    let general = rng() < 0.12;
    for (let pass = 0; pass < 2; pass++, general = !general) {
      for (const h of order) {
        const from = [];
        let sum = 0;
        for (const c of deckable) {
          if (banned.has(c.id) || isGeneral(c) !== general || !openFor(c, h) || count(c.id) >= (caps ? most(c) : limits[c.type])) continue;
          if (caps && ((c.type in CAPS && full(c.type)) || (isGeneral(c) && full('general')) || (costOf(c) >= COSTLY && full('costly')))) continue;
          const w = weight(c, h, wanted, fighters, deck);
          if (w > 0) { from.push([c, w]); sum += w; }
        }
        let at = rng() * sum;
        for (const [c, w] of from) if ((at -= w) <= 0) return c;
        if (from.length) return from.at(-1)[0];
      }
    }
    return null;
  }

  for (let round = 0; round < ROUNDS; round++) {
    while (total() < size) {
      let c = draw(true);
      let top = c ? most(c) : 0;
      if (!c) {
        c = draw(false);
        if (!c) break;
        top = limits[c.type];
      }
      cards[c.id] = count(c.id) + Math.min(atOnce(c), top - count(c.id), size - total());
      hoped = new Map();
    }
    // Cards the finished deck gives nothing to work with, and those whose Evolution is not in it.
    const out = inDeck().filter(c => !fixed.has(c.id) && c.type !== 'Evolution' && (fit(c, false) < FIT_MIN || !heroes.some(h => openFor(c, h))));
    if (!out.length || round === ROUNDS - 1) break;
    for (const c of out) { banned.add(c.id); delete cards[c.id]; }
    hoped = new Map();
    could = new Map();
  }
  return cards;
}
