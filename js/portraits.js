// Portraits (Marko 2026-12-22): which part of a Hero's or Evolution's card picture the game shows in its hero panels,
// tiles and the end screen. data/portraits.json in the shared folder: { version, cards: { id: { x, y, h, art } } };
// x and y are the middle of the frame and h its height, all in 0..1 of the card picture; art says which art (and crop)
// it was set on, so a new picture asks for a look. A place may have a frame of its own beside it (match, end, pick, each
// { x, y, h }); one without shows the common frame. Saved on its own, without Publish; the game reads it at its start.
// cutOf is the same rule as game/ui/hero_slice.gd (portrait_region): change both. No I/O, the same for app and tests.

export const PORTRAITS_PATH = 'data/portraits.json';
export const PORTRAIT_TYPES = ['Hero', 'Evolution'];
export const emptyPortraits = () => ({ version: 1, cards: {} });

// The picture on a hero card, in 0..1 of the card: a frame never leaves it.
export const ART_AREA = [0.016, 0.022, 0.427, 0.956];
export const MIN_H = 0.15;
export const MAX_H = ART_AREA[3];
export const START = { x: 0.23, y: 0.3, h: 0.4 };

const clamp = (v, a, b) => Math.min(b, Math.max(a, v));
const round = v => Math.round(v * 1000) / 1000;

// The places with a frame of their own if they want one: the match panel, the end screen (and other tall tiles), the hero
// pick (and other wide tiles). `aspect` is the shape they are framed in.
export const PLACES = {
  match: { label: 'In a match', where: 'the hero panels in a match', aspect: 64 / 58 },
  end: { label: 'End screen', where: 'the end screen and the tall pictures before a match', aspect: 78 / 101 },
  pick: { label: 'Hero pick', where: 'the hero pick, decks and other wide pictures', aspect: 112 / 66 },
};
export const frameOf = (entry, place) => entry?.[place] ?? entry ?? null;

// The tallest frame of this shape that still changes the picture: past it the art is as wide as it gets.
export const maxHeight = (W, H, aspect) => Math.min(ART_AREA[3], (ART_AREA[2] * W) / aspect / H) / clamp(1 / aspect, 1, 1.25);

// The part of a W × H card picture a slot of this aspect (width / height) shows: [x, y, w, h] in pixels. A slot taller
// than wide shows more height (the face stays as big as in the others), up to a quarter more.
export function cutOf(W, H, aspect, frame) {
  const f = frame ?? null;
  if (!f) {
    // What the game shows without a frame: a band near the top of the art.
    const [bx, by, bw, bh] = [0.03 * W, 0.1 * H, 0.41 * W, 0.62 * H];
    if (bw / bh < aspect) { const nh = bw / aspect; return [bx, by + (bh - nh) * 0.15, bw, nh]; }
    const nw = bh * aspect;
    return [bx + (bw - nw) / 2, by, nw, bh];
  }
  const [ax, ay, aw, ah] = [ART_AREA[0] * W, ART_AREA[1] * H, ART_AREA[2] * W, ART_AREA[3] * H];
  let h = f.h * H * clamp(1 / aspect, 1, 1.25);
  let w = h * aspect;
  const k = Math.min(1, aw / w, ah / h);
  w *= k;
  h *= k;
  return [clamp(f.x * W - w / 2, ax, ax + aw - w), clamp(f.y * H - h / 2, ay, ay + ah - h), w, h];
}

// A frame as it is kept: inside the picture, three decimals.
export function tidyFrame(f) {
  const h = clamp(Number(f?.h) || START.h, MIN_H, MAX_H);
  return { x: round(clamp(Number(f?.x) || 0, ART_AREA[0], ART_AREA[0] + ART_AREA[2])), y: round(clamp(Number(f?.y) || 0, ART_AREA[1], ART_AREA[1] + ART_AREA[3])), h: round(h) };
}

// Which picture a frame was set on: the art and how the card crops it.
export function artKey(card) {
  const c = { x: 0.5, y: 0.5, zoom: 1, ...card?.artCrop };
  return `${card?.art ?? ''}|${round(c.x)},${round(c.y)},${round(c.zoom)}`;
}

export const hasPortrait = card => PORTRAIT_TYPES.includes(card?.type) && !card.deleted && !!card.art;

// 'ok', 'none' (no frame yet) or 'old' (the art changed since).
export function portraitState(card, doc) {
  const e = doc?.cards?.[card?.id];
  if (!e) return 'none';
  return !e.art || e.art === artKey(card) ? 'ok' : 'old';
}

// `own`: { place: frame } for the places that do not show the common one.
export function withPortrait(doc, card, frame, own = {}) {
  const places = Object.fromEntries(Object.keys(PLACES).filter(p => own[p]).map(p => [p, tidyFrame(own[p])]));
  return { ...emptyPortraits(), ...doc, cards: { ...doc?.cards, [card.id]: { ...tidyFrame(frame), art: artKey(card), ...places } } };
}

// A card got a new code: its frame goes along, and so does the name of its art file. `plan`: old → new code,
// `renamed`: old → new art path.
export function movePortraits(doc, plan, renamed = new Map()) {
  const cards = {};
  const leaving = new Set(plan.keys());
  for (const [id, e] of Object.entries(doc?.cards ?? {})) if (!leaving.has(id) && ![...plan.values()].includes(id)) cards[id] = e;
  for (const [from, to] of plan) if (doc?.cards?.[from]) cards[to] = { ...doc.cards[from] };
  for (const e of Object.values(cards)) {
    const [art, crop] = String(e.art ?? '').split('|');
    if (renamed.has(art)) e.art = `${renamed.get(art)}|${crop}`;
  }
  return { ...emptyPortraits(), ...doc, cards };
}
