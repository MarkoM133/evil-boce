// Portraits (Marko 2026-12-22): which part of a Hero's or Evolution's card picture the game shows in its hero panels,
// tiles and the end screen. data/portraits.json in the shared folder: { version, cards: { id: { x, y, h, art } } };
// x and y are the middle of the frame and h its height, all in 0..1 of the card picture; art says which art (and crop)
// it was set on, so a new picture asks for a look. A place may have a frame of its own beside it (match, end, pick, each
// { x, y, h }); one without shows the common frame. Saved on its own, without Publish; the game reads it at its start.
// cutOf is the same rule as game/ui/hero_slice.gd (portrait_region): change both. No I/O, the same for app and tests.
// An Assist may have a frame too (Marko 2026-12-22): the part of its picture the Assists box shows in a match, one frame
// and no places. Without one the game cuts the art itself (startPic).
// Since 2026-12-27 that frame is on the art itself, not on the card (whose rim it caught and whose crop it could not
// leave): `pic`, { x, y, h } in 0..1 of the art. The entry's own x, y, h stay the same place on the card, as near as the
// card has it, for a game that has no art file or is older.

export const PORTRAITS_PATH = 'data/portraits.json';
export const PORTRAIT_TYPES = ['Hero', 'Evolution'];
export const emptyPortraits = () => ({ version: 1, cards: {} });

// The picture on a hero card, in 0..1 of the card: a frame never leaves it.
export const ART_AREA = [0.016, 0.022, 0.427, 0.956];
export const MIN_H = 0.15;
export const MAX_H = ART_AREA[3];
export const START = { x: 0.23, y: 0.3, h: 0.4 };

// The picture on an Assist card under its name, in 0..1 of the card; the shape of a picture in the Assists box
// (width / height).
export const ASSIST_AREA = [0.08, 0.092, 0.839, 0.434];
export const ASSIST_ASPECT = 104 / 46;
export const ASSIST_MIN_H = 0.06;
// The whole art, and the smallest part of it a frame may show.
export const PIC_AREA = [0, 0, 1, 1];
export const PIC_MIN_H = 0.1;
export const isAssist = card => card?.type === 'Assist';
export const areaOf = card => (isAssist(card) ? ASSIST_AREA : ART_AREA);
export const minHeightOf = card => (isAssist(card) ? ASSIST_MIN_H : MIN_H);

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
export const maxHeight = (W, H, aspect, area = ART_AREA) => Math.min(area[3], (area[2] * W) / aspect / H) / clamp(1 / aspect, 1, 1.25);

// The part of a W × H card picture a slot of this aspect (width / height) shows: [x, y, w, h] in pixels. A slot taller
// than wide shows more height (the face stays as big as in the others), up to a quarter more.
// `area`: the picture the frame stays in (ART_AREA, or ASSIST_AREA for an Assist).
export function cutOf(W, H, aspect, frame, area = ART_AREA) {
  const f = frame ?? null;
  if (!f) {
    // What the game shows without a frame: a band near the top of the art.
    const [bx, by, bw, bh] = [0.03 * W, 0.1 * H, 0.41 * W, 0.62 * H];
    if (bw / bh < aspect) { const nh = bw / aspect; return [bx, by + (bh - nh) * 0.15, bw, nh]; }
    const nw = bh * aspect;
    return [bx + (bw - nw) / 2, by, nw, bh];
  }
  const [ax, ay, aw, ah] = [area[0] * W, area[1] * H, area[2] * W, area[3] * H];
  let h = f.h * H * clamp(1 / aspect, 1, 1.25);
  let w = h * aspect;
  const k = Math.min(1, aw / w, ah / h);
  w *= k;
  h *= k;
  return [clamp(f.x * W - w / 2, ax, ax + aw - w), clamp(f.y * H - h / 2, ay, ay + ah - h), w, h];
}

// The same cut as CSS for a box of this aspect with the card picture as its background, in percent of the box.
export function cutStyle(W, H, aspect, frame) {
  const [x, y, w, h] = cutOf(W, H, aspect, frame);
  const at = (from, room) => `${round(room > 0 ? (from / room) * 100 : 0)}%`;
  return { backgroundSize: `${round((W / w) * 100)}% auto`, backgroundPosition: `${at(x, W - w)} ${at(y, H - h)}` };
}

// A frame on a W × H card as the same place on its art, and back. `box`: the art's box on the card in pixels
// (layout.artBox), `crop`: the card's artCrop; the art is laid on the card as drawArt (render.js) lays it.
function artOnCard(art, crop, [bx, by, bw, bh]) {
  const c = { x: 0.5, y: 0.5, zoom: 1, ...crop };
  const s = Math.max(bw / art.width, bh / art.height) * Math.max(c.zoom, 0.05);
  const [w, h] = [art.width * s, art.height * s];
  return [bx + bw / 2 - c.x * w, by + bh / 2 - c.y * h, w, h];
}
export function toPic(frame, [W, H], art, crop, box) {
  const [ax, ay, aw, ah] = artOnCard(art, crop, box);
  const [x, y, w, h] = cutOf(W, H, ASSIST_ASPECT, frame, ASSIST_AREA);
  return tidyFrame({ x: (x + w / 2 - ax) / aw, y: (y + h / 2 - ay) / ah, h: h / ah }, PIC_AREA, PIC_MIN_H);
}
export function toCard(pic, [W, H], art, crop, box) {
  const [ax, ay, aw, ah] = artOnCard(art, crop, box);
  const [x, y, w, h] = cutOf(art.width, art.height, ASSIST_ASPECT, pic, PIC_AREA);
  return tidyFrame({ x: (ax + ((x + w / 2) / art.width) * aw) / W, y: (ay + ((y + h / 2) / art.height) * ah) / H, h: ((h / art.height) * ah) / H }, ASSIST_AREA, ASSIST_MIN_H);
}

// What the Assists box shows of an art nobody framed, and where a new frame starts: as wide as the art goes, near its top
// where the faces are, never squeezed (Marko 2026-12-27). The same rule as CardDb.start_pic in the game: change both.
export function startPic(W, H) {
  const h = Math.min(1, W / ASSIST_ASPECT / H);
  return { x: 0.5, y: (1 - h) * 0.15 + h / 2, h };
}

// A frame as it is kept: inside the picture, three decimals.
export function tidyFrame(f, area = ART_AREA, minH = MIN_H) {
  const h = clamp(Number(f?.h) || START.h, minH, area[3]);
  return { x: round(clamp(Number(f?.x) || 0, area[0], area[0] + area[2])), y: round(clamp(Number(f?.y) || 0, area[1], area[1] + area[3])), h: round(h) };
}

// Which picture a frame was set on: the art and how the card crops it.
export function artKey(card) {
  const c = { x: 0.5, y: 0.5, zoom: 1, ...card?.artCrop };
  return `${card?.art ?? ''}|${round(c.x)},${round(c.y)},${round(c.zoom)}`;
}

export const hasPortrait = card => PORTRAIT_TYPES.includes(card?.type) && !card.deleted && !!card.art;
// An Assist with a picture may have a frame; it needs none.
export const mayFrame = card => isAssist(card) && !card.deleted && !!card.art;

// 'ok', 'none' (no frame yet) or 'old' (the art changed since).
export function portraitState(card, doc) {
  const e = doc?.cards?.[card?.id];
  if (!e) return 'none';
  // A frame on the art itself does not mind how the card crops it.
  const same = e.pic ? k => k.split('|')[0] : k => k;
  return !e.art || same(e.art) === same(artKey(card)) ? 'ok' : 'old';
}

// `own`: { place: frame } for the places that do not show the common one; `pic`: an Assist's frame on its art.
export function withPortrait(doc, card, frame, own = {}, pic = null) {
  const places = isAssist(card) ? {} : Object.fromEntries(Object.keys(PLACES).filter(p => own[p]).map(p => [p, tidyFrame(own[p])]));
  return { ...emptyPortraits(), ...doc, cards: { ...doc?.cards, [card.id]: { ...tidyFrame(frame, areaOf(card), minHeightOf(card)), art: artKey(card), ...places, ...(isAssist(card) && pic ? { pic: tidyFrame(pic, PIC_AREA, PIC_MIN_H) } : {}) } } };
}

// The frame taken off a card: the game shows it as it does without one.
export function withoutPortrait(doc, id) {
  const cards = { ...doc?.cards };
  delete cards[id];
  return { ...emptyPortraits(), ...doc, cards };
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
