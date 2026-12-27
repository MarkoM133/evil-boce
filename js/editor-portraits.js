// Card editor › Portraits (Marko 2026-12-22): every Hero and Evolution as the game shows it, those to check first; a
// click opens one in place. The same drawing serves Edit portrait on a card (editor.js). Under them the Assists, as the
// Assists box shows them: a frame there is a choice, not a must.
import { cutOf, assistCut, tidyFrame, hasPortrait, mayFrame, portraitState, frameOf, maxHeight, PLACES, START, MIN_H, MAX_H, ART_AREA, ASSIST_AREA, ASSIST_ASPECT, PIC_AREA, PIC_MIN_H, toPic, toCard } from './portraits.js';

// The game's hero colours (game/ui/palette.gd).
const COLOURS = { Red: '#e3120b', Cyan: '#22c7dd', Blue: '#2f6bff', Green: '#23b14d', Purple: '#c43bd6', Yellow: '#e8c21a' };
const colourOf = card => COLOURS[card.color] ?? '#8a8f98';

const canvasOf = (w, h) => {
  const c = document.createElement('canvas');
  c.width = w * 2;
  c.height = h * 2;
  c.style.width = `${w}px`;
  c.style.height = `${h}px`;
  return c;
};

const slant = (g, x, y, w, h, s) => {
  g.moveTo(x + s, y);
  g.lineTo(x + w, y);
  g.lineTo(x + w - s, y + h);
  g.lineTo(x, y + h);
  g.closePath();
};

// A tile that is all picture (end screen, hero pick, the open one).
export function drawTile(c, pic, frame, line = '#000', lw = 2) {
  const g = c.getContext('2d');
  const [w, h] = [c.width / 2, c.height / 2];
  g.setTransform(2, 0, 0, 2, 0, 0);
  g.clearRect(0, 0, w, h);
  g.save();
  g.beginPath();
  slant(g, 1, 1, w - 2, h - 2, Math.min(16, h * 0.24));
  g.clip();
  g.imageSmoothingQuality = 'high';
  g.drawImage(pic, ...cutOf(pic.width, pic.height, w / h, frame), 0, 0, w, h);
  g.restore();
  g.beginPath();
  slant(g, 1, 1, w - 2, h - 2, Math.min(16, h * 0.24));
  g.lineWidth = lw;
  g.strokeStyle = line;
  g.stroke();
}

// An Assist's picture in the Assists box of a match (game: _assist_pic), 104 × 46 with the game's lean. Without a
// frame the band is stretched, as the game does it. `area`: PIC_AREA when `pic` is the art itself.
export const ASSIST_TILE = [104, 46];
export function drawAssist(c, pic, frame, area = ASSIST_AREA, line = '#000', lw = 2) {
  const g = c.getContext('2d');
  const [w, h] = [c.width / 2, c.height / 2];
  const lean = (16 / 46) * h;
  g.setTransform(2, 0, 0, 2, 0, 0);
  g.clearRect(0, 0, w, h);
  g.save();
  g.beginPath();
  slant(g, 1, 1, w - 2, h - 2, lean);
  g.clip();
  g.imageSmoothingQuality = 'high';
  g.drawImage(pic, ...(frame ? cutOf(pic.width, pic.height, ASSIST_ASPECT, frame, area) : assistCut(pic.width, pic.height, null)), 0, 0, w, h);
  g.restore();
  g.beginPath();
  slant(g, 1, 1, w - 2, h - 2, lean);
  g.lineWidth = lw;
  g.strokeStyle = line;
  g.stroke();
}

// The hero's panel in a match (game/ui/hero_slice.gd), small.
const PANEL = [212, 58];
export function drawPanel(c, pic, frame, card) {
  const g = c.getContext('2d');
  const [W, H] = PANEL;
  const cut = 8;
  const span = 64;
  g.setTransform(c.width / W, 0, 0, c.width / W, 0, 0);
  g.clearRect(0, 0, W, H);
  g.beginPath();
  slant(g, 0, 0, W, H, cut);
  g.fillStyle = '#161513';
  g.fill();
  g.save();
  g.beginPath();
  slant(g, 0, 0, span, H, cut);
  g.clip();
  g.imageSmoothingQuality = 'high';
  g.drawImage(pic, ...cutOf(pic.width, pic.height, span / H, frame), 0, 0, span, H);
  g.restore();
  g.fillStyle = colourOf(card);
  g.beginPath();
  g.moveTo(W - 4, 0);
  g.lineTo(W, 0);
  g.lineTo(W - cut, H);
  g.lineTo(W - cut - 4, H);
  g.fill();
  const x0 = span + 6;
  const x1 = W - 12;
  const hp = Number(card.stats?.hp) || 0;
  g.fillStyle = '#f3efe7';
  g.font = '700 14px "Barlow Condensed", "Agency FB", sans-serif';
  g.textAlign = 'right';
  if (hp) g.fillText(`${hp}/${hp}`, x1, 19);
  g.textAlign = 'left';
  let n = card.name ?? '';
  while (g.measureText(n).width > x1 - x0 - 38 && n.length > 3) n = n.slice(0, -1);
  g.fillText(n === card.name ? n : `${n.trim()}…`, x0, 19);
  g.fillStyle = '#23b14d';
  for (let i = 0; i < hp; i++) g.fillRect(x0 + (i * (x1 - x0)) / hp, 26, Math.max(1, (x1 - x0) / hp - 1.5), 4);
  g.strokeStyle = '#4a453e';
  g.lineWidth = 1.3;
  for (let i = 0; i < 3; i++) {
    g.beginPath();
    slant(g, x0 + i * 22, 37, 19, 9, 5);
    g.stroke();
  }
}

// Setting a portrait (Marko 2026-12-22): one frame for all three places, and a place that is clicked gets its own, made
// with its first move; Reset gives it the common one back. { el, note, place, aspect(), frame(), max(), set(frame),
// draw(pic), result() }; onChange: the frame or the place changed.
export function createFaceEdit(h, card, saved, onChange) {
  const own = Object.fromEntries(Object.keys(PLACES).filter(p => saved?.[p]).map(p => [p, tidyFrame(saved[p])]));
  const canvases = { match: canvasOf(...PANEL), end: canvasOf(78, 101), pick: canvasOf(112, 66) };
  let common = tidyFrame(saved ?? START);
  let pic = null;
  const note = h('span', {});
  const face = {
    place: null,
    area: ART_AREA,
    minH: MIN_H,
    aspect: () => PLACES[face.place ?? 'match'].aspect,
    slant: () => ({ match: 0.14, end: 0.16, pick: 0.24 })[face.place ?? 'match'],
    max: () => (face.place && pic ? maxHeight(pic.width, pic.height, face.aspect()) : MAX_H),
    // A place's frame starts as what the place shows now, so nothing jumps.
    frame: () => (!face.place ? common : own[face.place] ?? (pic ? shown(face, common, pic) : common)),
    set(f) {
      if (face.place) own[face.place] = f;
      else common = f;
      changed();
    },
    draw(p) {
      pic = p;
      drawPanel(canvases.match, pic, own.match ?? common, card);
      drawTile(canvases.end, pic, own.end ?? common);
      drawTile(canvases.pick, pic, own.pick ?? common);
    },
    result: () => ({ frame: common, own }),
  };
  const select = p => { face.place = p; changed(); };
  const changed = () => { mark(); onChange(); };
  const cells = Object.entries(PLACES).map(([p, { label, where }]) => {
    const pick = h('button', { type: 'button', class: 'ce-face-pick', title: `Move only this one: ${where}`, onclick: () => select(face.place === p ? null : p) }, canvases[p]);
    const reset = h('button', { type: 'button', class: 'link', title: 'Back to the frame of all three', onclick: () => { delete own[p]; changed(); } }, 'Reset');
    const mine = h('span', { class: 'ce-face-own' }, 'own · ', reset);
    return { p, pick, mine, el: h('div', { class: 'ce-face-cell' }, h('span', { class: 'ce-face-label' }, label), pick, mine) };
  });
  const back = h('button', { type: 'button', class: 'link', onclick: () => select(null) }, 'Back to all three');
  const mark = () => {
    for (const c of cells) {
      c.pick.classList.toggle('active', c.p === face.place);
      c.pick.setAttribute('aria-pressed', String(c.p === face.place));
      c.mine.style.visibility = own[c.p] ? '' : 'hidden';
    }
    note.replaceChildren(...(face.place ? [`Moves only: ${PLACES[face.place].label}. `, back] : ['Moves all three; click one below to move it alone.']));
  };
  mark();
  face.el = h('div', { class: 'ce-face-previews' }, cells.map(c => c.el));
  face.note = note;
  return face;
}

// Setting an Assist's frame: one frame, for the Assists box, on the art itself (Marko 2026-12-27: on the card it caught
// the rim). The same shape of object as createFaceEdit's, so the card and the Portraits page move it the same way, but
// the picture given to draw is the art; `lay(size, box)` first tells how it lies on the card, so that a frame from
// before starts where it was. `big(canvas, pic)` draws it large.
export function createAssistEdit(h, card, saved, onChange) {
  const canvas = canvasOf(...ASSIST_TILE.map(x => x * 1.5));
  let frame = saved?.pic ? tidyFrame(saved.pic, PIC_AREA, PIC_MIN_H) : null;
  let pic = null;
  let on = null;
  const face = {
    place: 'assist',
    area: PIC_AREA,
    minH: PIC_MIN_H,
    aspect: () => ASSIST_ASPECT,
    slant: () => 16 / 46,
    max: () => (pic ? maxHeight(pic.width, pic.height, ASSIST_ASPECT, PIC_AREA) : 1),
    frame: () => frame ?? { x: 0.5, y: 0.4, h: 1 },
    lay(size, box) { on = [size, box]; },
    set(f) { frame = f; onChange(); },
    draw(p) {
      pic = p;
      // As wide as the picture goes, or where the frame on the card was.
      frame ??= saved ? toPic(saved, on[0], pic, card.artCrop, on[1]) : { x: 0.5, y: 0.4, h: 1 };
      frame = { ...frame, h: Math.min(frame.h, face.max()) };
      drawAssist(canvas, pic, frame, PIC_AREA);
    },
    big: (c, p) => drawAssist(c, p, frame, PIC_AREA, '#f4b62c', 3),
    result: () => ({ frame: toCard(frame, on[0], pic, card.artCrop, on[1]), own: {}, pic: frame }),
  };
  face.el = h('div', { class: 'ce-face-previews' }, h('div', { class: 'ce-face-cell' }, h('span', { class: 'ce-face-label' }, 'Assists box'), canvas));
  face.note = h('span', {}, 'What the Assists box shows in a match: any part of the art, also what the card cuts off.');
  return face;
}

// The card with the frame on it, the rest darkened.
export function drawFrameOn(c, pic, frame, aspect, lean, area = ART_AREA) {
  const g = c.getContext('2d');
  g.setTransform(1, 0, 0, 1, 0, 0);
  const [W, H] = [c.width, c.height];
  g.drawImage(pic, 0, 0, W, H);
  const [x, y, w, h] = cutOf(W, H, aspect, frame, area);
  g.beginPath();
  g.rect(0, 0, W, H);
  slant(g, x, y, w, h, h * lean);
  g.fillStyle = 'rgba(0, 0, 0, .6)';
  g.fill('evenodd');
  g.beginPath();
  slant(g, x, y, w, h, h * lean);
  g.lineWidth = W / 220;
  g.strokeStyle = '#f4b62c';
  g.stroke();
}

// Drag moves the frame, the wheel zooms. `follow`: the frame follows the pointer (on the card), else the picture does
// (in a tile). face: createFaceEdit's, pic() → the picture.
export function hookFrame(c, face, { pic, follow }) {
  let from = null;
  c.addEventListener('pointerdown', e => { from = { x: e.clientX, y: e.clientY, f: face.frame() }; c.setPointerCapture(e.pointerId); });
  c.addEventListener('pointermove', e => {
    if (!from || !pic()) return;
    const box = c.getBoundingClientRect();
    const [, , w, h] = follow ? [0, 0, 1, 1] : cutOf(pic().width, pic().height, face.aspect(), from.f, face.area).map((v, i) => v / (i % 2 ? pic().height : pic().width));
    const k = follow ? 1 : -1;
    face.set(shown(face, { ...from.f, x: from.f.x + (k * (e.clientX - from.x) * w) / box.width, y: from.f.y + (k * (e.clientY - from.y) * h) / box.height }, pic(), from.f.h));
  });
  const up = () => { from = null; };
  c.addEventListener('pointerup', up);
  c.addEventListener('pointercancel', up);
  c.addEventListener('wheel', e => { e.preventDefault(); const f = face.frame(); face.set(tidyFrame({ ...f, h: Math.min(face.max(), f.h * (e.deltaY < 0 ? 1 / 1.05 : 1.05)) }, face.area, face.minH)); }, { passive: false });
}

// The middle stays where the shown part really is, so dragging back from an edge answers at once.
// `h`: keep this height; without it the frame is no taller than what it shows.
function shown(face, f, pic, h = Math.min(f.h, maxHeight(pic.width, pic.height, face.aspect(), face.area))) {
  const [x, y, cw, ch] = cutOf(pic.width, pic.height, face.aspect(), f, face.area);
  return { x: (x + cw / 2) / pic.width, y: (y + ch / 2) / pic.height, h };
}

export const zoomInput = (h, face) => h('input', { type: 'range', 'aria-label': 'Zoom', min: 0, max: 1, step: 0.005, value: zoomValue(face),
  oninput: e => face.set(tidyFrame({ ...face.frame(), h: face.max() - Number(e.target.value) * (face.max() - face.minH) }, face.area, face.minH)) });
export const zoomValue = face => (face.max() - face.frame().h) / (face.max() - face.minH);

// ctx: { h, cards(), doc(), pictureOf(card) → canvas or image, artOf(card) → { art, size, box } (null: no file), canWrite, save(card, face), remove(card), refresh(), go(id), guard, render }
export function createPortraitsView(ctx) {
  const { h } = ctx;
  const v = { open: null, face: null, order: null };

  // A hero without a good portrait waits; an Assist only when its art changed under a frame it has.
  const waits = c => (hasPortrait(c) ? portraitState(c, ctx.doc()) !== 'ok' : mayFrame(c) && portraitState(c, ctx.doc()) === 'old');
  const waiting = () => ctx.cards().filter(waits).length;

  function openTile(card) {
    let pic = null;
    const big = h('canvas', { class: 'ce-face-drag' });
    const assist = mayFrame(card);
    const saved = ctx.doc()?.cards?.[card.id];
    const draw = () => {
      if (!pic) return;
      const a = v.face.aspect();
      const [w, tall] = [Math.min(270, Math.round(245 * a)), Math.min(245, Math.round(270 / a))];
      if (big.width !== w * 2 || big.height !== tall * 2) Object.assign(big, { width: w * 2, height: tall * 2, style: `width:${w}px;height:${tall}px` });
      v.face.draw(pic);
      if (assist) v.face.big(big, pic);
      else drawTile(big, pic, v.face.frame(), '#f4b62c', 3);
      zoom.value = zoomValue(v.face);
    };
    v.face = (assist ? createAssistEdit : createFaceEdit)(h, card, saved, draw);
    const zoom = zoomInput(h, v.face);
    hookFrame(big, v.face, { pic: () => pic, follow: false });
    (assist ? ctx.artOf(card).then(a => { if (a) v.face?.lay(a.size, a.box); return a?.art; }) : ctx.pictureOf(card)).then(p => { if (p && v.face) { pic = p; draw(); } }).catch(e => console.error(e));
    const close = () => { v.open = null; v.face = null; ctx.render(); };
    return h('div', { class: 'ce-face-open' },
      h('div', { class: 'ce-face-side' }, h('div', { class: 'ce-face-big' }, big), h('div', { class: 'ce-zoom' }, h('span', {}, 'ZOOM'), zoom)),
      h('div', { class: 'ce-face-side' },
        h('strong', {}, card.name), h('span', { class: 'small muted' }, `${card.id} · drag the picture, scroll to zoom`), h('span', { class: 'small muted' }, v.face.note),
        v.face.el,
        h('div', { class: 'ce-face-actions' },
          h('button', { class: 'primary', type: 'button', disabled: !ctx.canWrite(), onclick: () => ctx.guard(async () => { if (!pic) throw new Error('The picture is not here yet.'); await ctx.save(card, v.face); close(); }) }, 'Save'),
          h('button', { class: 'ghost', type: 'button', onclick: close }, 'Cancel'),
          assist && saved ? h('button', { class: 'link', type: 'button', disabled: !ctx.canWrite(), title: 'The game shows this Assist as it does without a frame', onclick: () => ctx.guard(async () => { await ctx.remove(card); close(); }) }, 'Remove frame') : null,
          h('button', { class: 'link', type: 'button', onclick: () => { v.open = v.face = null; ctx.go(card.id); } }, 'Open card'))));
  }

  function row(card) {
    if (v.open === card.id) return openTile(card);
    const state = portraitState(card, ctx.doc());
    const c = canvasOf(...PANEL.map(x => x * 1.25));
    ctx.pictureOf(card).then(p => drawPanel(c, p, frameOf(ctx.doc()?.cards?.[card.id], 'match'), card)).catch(e => console.error(e));
    return h('button', { class: 'ce-face-row', type: 'button', title: `${card.name}: move its picture`, onclick: () => { v.open = card.id; v.face = null; ctx.render(); } },
      c, h('span', { class: 'small' }, card.id, ' ',
        state === 'ok' ? h('span', { class: 'ce-face-ok' }, '✓') : h('b', { class: 'ce-face-check' }, state === 'old' ? 'CHECK: new art' : 'CHECK')));
  }

  function assistRow(card) {
    if (v.open === card.id) return openTile(card);
    const state = portraitState(card, ctx.doc());
    const c = canvasOf(...ASSIST_TILE.map(x => x * 1.5));
    const saved = ctx.doc()?.cards?.[card.id] ?? null;
    (saved?.pic ? ctx.artOf(card).then(a => a && drawAssist(c, a.art, saved.pic, PIC_AREA)) : ctx.pictureOf(card).then(p => drawAssist(c, p, saved))).catch(e => console.error(e));
    return h('button', { class: 'ce-face-row', type: 'button', title: `${card.name}: choose what the Assists box shows`, onclick: () => { v.open = card.id; v.face = null; ctx.render(); } },
      c, h('span', { class: 'small' }, card.id, ' ',
        state === 'ok' ? h('span', { class: 'ce-face-ok' }, '✓') : state === 'old' ? h('b', { class: 'ce-face-check' }, 'CHECK: new art') : h('span', { class: 'muted' }, 'no frame')));
  }

  function render() {
    // The order stays while the page is open: a saved one does not jump away.
    const list = ctx.cards().filter(hasPortrait);
    const assists = ctx.cards().filter(mayFrame);
    const bad = c => waits(c);
    if (!v.order || [...list, ...assists].some(c => !v.order.has(c.id))) {
      const by = (a, b) => a.id.localeCompare(b.id, undefined, { numeric: true });
      const sorted = l => [...l.filter(bad).sort(by), ...l.filter(c => !bad(c)).sort(by)];
      v.order = new Map([...sorted(list), ...sorted(assists)].map((c, i) => [c.id, i]));
      ctx.refresh();
    }
    list.sort((a, b) => v.order.get(a.id) - v.order.get(b.id));
    assists.sort((a, b) => v.order.get(a.id) - v.order.get(b.id));
    const n = waiting();
    return h('section', { class: 'ce-portraits' },
      h('div', { class: 'ce-face-head' }, h('h2', {}, 'Portraits'), n ? h('span', { class: 'ce-face-count' }, `${n} to check`) : null),
      h('p', { class: 'muted small' }, 'Every Hero and Evolution as the game shows it. Click one to move its picture. The game takes a saved portrait at its next start, without Publish.'),
      h('div', { class: 'ce-face-grid' }, list.map(row)),
      assists.length ? [h('h3', { class: 'ce-face-sub' }, 'Assists'),
        h('p', { class: 'muted small' }, 'Every Assist as the Assists box shows it in a match. A frame is a choice: without one the game shows the picture as it always did.'),
        h('div', { class: 'ce-face-grid' }, assists.map(assistRow))] : null);
  }

  return { render, waiting, reset: () => { v.order = null; v.open = null; v.face = null; } };
}
